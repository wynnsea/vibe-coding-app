import 'dart:ui' show PathMetric, lerpDouble;

import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Adaptive palette for the 3-lane Git branch graph loader matching both
/// Ethereal Light Pastel and Midnight Glass Dark Mode.
class _GitGraphPalette {
  const _GitGraphPalette({
    required this.mainColor,
    required this.topBranchColor,
    required this.bottomBranchColor,
    required this.mergeEmerald,
    required this.nodeFill,
    required this.labelColor,
    required this.packetCore,
  });

  factory _GitGraphPalette.of(BuildContext context) {
    final dark = AppColors.isDark(context);
    if (dark) {
      return const _GitGraphPalette(
        mainColor: Color(0xFFF3F5FF),
        topBranchColor: Color(0xFFA78BFA),
        bottomBranchColor: Color(0xFF2DD4BF),
        mergeEmerald: Color(0xFF34D399),
        nodeFill: Color(0xFF0E1226),
        labelColor: Color(0xFF9EA6C9),
        packetCore: Colors.white,
      );
    }
    return const _GitGraphPalette(
      mainColor: Color(0xFF2D3154),
      topBranchColor: AppColors.primary,
      bottomBranchColor: AppColors.tintTealFg,
      mergeEmerald: AppColors.tintGreenFg,
      nodeFill: Color(0xFFF3F0FC),
      labelColor: AppColors.textMuted,
      packetCore: Colors.white,
    );
  }

  final Color mainColor;
  final Color topBranchColor;
  final Color bottomBranchColor;
  final Color mergeEmerald;
  final Color nodeFill;
  final Color labelColor;
  final Color packetCore;
}

/// Standalone animated 3-lane Git branch graph loader (`main` center lane,
/// upper violet feature branch, lower cyan/teal feature branch, hollow commit
/// nodes, and glowing CI light packets gliding across every lane).
class GitGraphLoader extends StatefulWidget {
  const GitGraphLoader({
    super.key,
    this.height = 84,
    this.mainBranch = 'main',
    this.topBranch = 'feat/agent',
    this.bottomBranch = 'feat/diff',
    this.caption,
    this.compact = false,
  });

  final double height;
  final String mainBranch;
  final String topBranch;
  final String bottomBranch;
  final String? caption;
  final bool compact;

  @override
  State<GitGraphLoader> createState() => _GitGraphLoaderState();
}

class _GitGraphLoaderState extends State<GitGraphLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.disableAnimationsOf(context);
    _reduceMotion = reduce;
    if (reduce) {
      if (_controller.isAnimating) {
        _controller.stop();
      }
      _controller.value = 0.35;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = _GitGraphPalette.of(context);
    final labelStyle = AppTheme.monoStyle(
      fontSize: 10,
      fontWeight: FontWeight.w500,
      color: palette.labelColor,
      height: 1.1,
    );

    return Semantics(
      label: widget.caption ?? 'Memuat',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          RepaintBoundary(
            child: SizedBox(
              height: widget.height,
              width: double.infinity,
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  return CustomPaint(
                    painter: _GitGraphPainter(
                      reveal: 1.0,
                      packetPhase: _reduceMotion ? 0.35 : _controller.value,
                      mergeProgress: 0.0,
                      compact: widget.compact,
                      mainBranch: widget.mainBranch,
                      topBranch: widget.topBranch,
                      bottomBranch: widget.bottomBranch,
                      palette: palette,
                      labelStyle: labelStyle,
                    ),
                  );
                },
              ),
            ),
          ),
          if (widget.caption != null) ...[
            const SizedBox(height: 6),
            Text(
              widget.caption!,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.adaptiveTextSecondary(context),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

enum _RefreshStage { idle, dragging, armed, refreshing, merging }

/// Pull-to-refresh wrapper displaying the animated 3-lane Git branch graph
/// header above a scrollable child.
///
/// Handles both Android [ClampingScrollPhysics] ([OverscrollNotification]) and
/// iOS/desktop [BouncingScrollPhysics] (negative [ScrollUpdateNotification]).
class GitGraphRefreshView extends StatefulWidget {
  const GitGraphRefreshView({
    super.key,
    required this.onRefresh,
    required this.child,
    this.mainBranch = 'main',
    this.topBranch = 'feat/agent',
    this.bottomBranch = 'feat/diff',
    this.triggerDistance = 74,
    this.maxPullExtent = 104,
  });

  final Future<void> Function() onRefresh;
  final Widget child;
  final String mainBranch;
  final String topBranch;
  final String bottomBranch;
  final double triggerDistance;
  final double maxPullExtent;

  @override
  State<GitGraphRefreshView> createState() => _GitGraphRefreshViewState();
}

class _GitGraphRefreshViewState extends State<GitGraphRefreshView>
    with TickerProviderStateMixin {
  late final AnimationController _packetController;
  late final AnimationController _mergeController;
  late final AnimationController _collapseController;

  _RefreshStage _stage = _RefreshStage.idle;
  double _pullOffset = 0.0;
  double _collapseFrom = 0.0;
  bool _mergeHapticFired = false;

  @override
  void initState() {
    super.initState();
    _packetController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    _mergeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 540),
    )..addListener(_onMergeTick);
    _collapseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    )..addListener(_onCollapseTick);
  }

  void _onMergeTick() {
    if (!mounted) return;
    if (!_mergeHapticFired && _mergeController.value >= 0.80) {
      _mergeHapticFired = true;
      HapticFeedback.selectionClick();
    }
    setState(() {});
  }

  void _onCollapseTick() {
    if (!mounted) return;
    final t = Curves.easeOutCubic.transform(_collapseController.value);
    setState(() {
      _pullOffset = lerpDouble(_collapseFrom, 0.0, t) ?? 0.0;
    });
  }

  @override
  void dispose() {
    _mergeController.removeListener(_onMergeTick);
    _collapseController.removeListener(_onCollapseTick);
    _packetController.dispose();
    _mergeController.dispose();
    _collapseController.dispose();
    super.dispose();
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    if (_stage == _RefreshStage.refreshing || _stage == _RefreshStage.merging) {
      return false;
    }

    if (notification is OverscrollNotification) {
      if (notification.overscroll < 0 && notification.dragDetails != null) {
        if (_collapseController.isAnimating) {
          _collapseController.stop();
        }
        _updatePull(
          (_pullOffset + (-notification.overscroll) * 0.58).clamp(
            0.0,
            widget.maxPullExtent,
          ),
        );
      }
    } else if (notification is ScrollUpdateNotification) {
      if (notification.metrics.pixels < 0 && notification.dragDetails != null) {
        if (_collapseController.isAnimating) {
          _collapseController.stop();
        }
        _updatePull(
          ((-notification.metrics.pixels) * 0.72).clamp(
            0.0,
            widget.maxPullExtent,
          ),
        );
      } else if ((notification.scrollDelta ?? 0) > 0 && _pullOffset > 0) {
        _updatePull(
          (_pullOffset - notification.scrollDelta!).clamp(
            0.0,
            widget.maxPullExtent,
          ),
        );
      }
    } else if (notification is ScrollEndNotification ||
        (notification is UserScrollNotification &&
            notification.direction == ScrollDirection.idle)) {
      if (_stage == _RefreshStage.armed) {
        _startRefresh();
      } else if (_stage == _RefreshStage.dragging && _pullOffset > 0) {
        _collapseToZero();
      } else if (_pullOffset <= 0 && _stage != _RefreshStage.idle) {
        setState(() => _stage = _RefreshStage.idle);
      }
    }

    return false;
  }

  void _updatePull(double nextOffset) {
    final armed = nextOffset >= widget.triggerDistance;
    final nextStage = nextOffset <= 0
        ? _RefreshStage.idle
        : (armed ? _RefreshStage.armed : _RefreshStage.dragging);

    if (nextStage == _RefreshStage.armed && _stage != _RefreshStage.armed) {
      HapticFeedback.lightImpact();
    }

    if (nextOffset != _pullOffset || nextStage != _stage) {
      setState(() {
        _pullOffset = nextOffset;
        _stage = nextStage;
      });
    }
  }

  Future<void> _collapseToZero() async {
    if (!mounted) return;
    if (_pullOffset <= 0.5) {
      setState(() {
        _pullOffset = 0.0;
        _stage = _RefreshStage.idle;
      });
      return;
    }
    _collapseFrom = _pullOffset;
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(() {
        _pullOffset = 0.0;
        _stage = _RefreshStage.idle;
      });
      return;
    }
    await _collapseController.forward(from: 0.0);
    if (!mounted) return;
    setState(() {
      _pullOffset = 0.0;
      _stage = _RefreshStage.idle;
    });
  }

  Future<void> _startRefresh() async {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    setState(() {
      _stage = _RefreshStage.refreshing;
      _pullOffset = 90.0;
    });
    if (!reduceMotion) {
      _packetController.repeat();
    } else {
      _packetController.value = 0.35;
    }

    final startedAt = DateTime.now();
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) {
        if (!reduceMotion) {
          final elapsed = DateTime.now().difference(startedAt);
          const minSpin = Duration(milliseconds: 480);
          if (elapsed < minSpin) {
            await Future<void>.delayed(minSpin - elapsed);
          }
        }
        if (mounted) {
          _mergeHapticFired = false;
          setState(() => _stage = _RefreshStage.merging);
          if (reduceMotion) {
            _mergeController.value = 1.0;
          } else {
            await _mergeController.forward(from: 0.0);
            if (mounted) {
              await Future<void>.delayed(const Duration(milliseconds: 140));
            }
          }
          if (mounted) {
            _packetController.stop();
            _packetController.value = 0.0;
            await _collapseToZero();
            if (mounted) {
              _mergeController.value = 0.0;
              setState(() => _stage = _RefreshStage.idle);
            }
          }
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = _GitGraphPalette.of(context);
    final labelStyle = AppTheme.monoStyle(
      fontSize: 10,
      fontWeight: FontWeight.w500,
      color: palette.labelColor,
      height: 1.1,
    );
    final headerHeight = _pullOffset.clamp(0.0, widget.maxPullExtent);
    final reveal = (_stage == _RefreshStage.refreshing ||
            _stage == _RefreshStage.merging)
        ? 1.0
        : (headerHeight / widget.triggerDistance).clamp(0.0, 1.0);

    return Column(
      children: [
        ClipRect(
          child: SizedBox(
            height: headerHeight,
            width: double.infinity,
            child: headerHeight > 1.0
                ? RepaintBoundary(
                    child: AnimatedBuilder(
                      animation: Listenable.merge([
                        _packetController,
                        _mergeController,
                      ]),
                      builder: (context, _) {
                        return CustomPaint(
                          painter: _GitGraphPainter(
                            reveal: reveal,
                            packetPhase: _packetController.value,
                            mergeProgress: _stage == _RefreshStage.merging
                                ? _mergeController.value
                                : 0.0,
                            compact: false,
                            mainBranch: widget.mainBranch,
                            topBranch: widget.topBranch,
                            bottomBranch: widget.bottomBranch,
                            palette: palette,
                            labelStyle: labelStyle,
                          ),
                        );
                      },
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ),
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: _handleScrollNotification,
            child: widget.child,
          ),
        ),
      ],
    );
  }
}

class _GitGraphPainter extends CustomPainter {
  const _GitGraphPainter({
    required this.reveal,
    required this.packetPhase,
    required this.mergeProgress,
    required this.compact,
    required this.mainBranch,
    required this.topBranch,
    required this.bottomBranch,
    required this.palette,
    required this.labelStyle,
  });

  final double reveal;
  final double packetPhase;
  final double mergeProgress;
  final bool compact;
  final String mainBranch;
  final String topBranch;
  final String bottomBranch;
  final _GitGraphPalette palette;
  final TextStyle labelStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 8 || h <= 8 || reveal <= 0.01) return;

    final yMain = h * 0.50;
    final yTop = h * 0.24;
    final yBottom = h * 0.76;

    final strokeW = compact ? 1.8 : 2.2;
    final nodeRadius = compact ? 3.4 : 4.6;
    final nodeStroke = compact ? 1.7 : 2.1;

    final mainReveal = (reveal / 0.75).clamp(0.0, 1.0);
    final topReveal = ((reveal - 0.14) / 0.76).clamp(0.0, 1.0);
    final bottomReveal = ((reveal - 0.28) / 0.72).clamp(0.0, 1.0);

    final mkTop = mergeProgress > 0
        ? Curves.easeInOutCubic.transform(
            (mergeProgress / 0.58).clamp(0.0, 1.0),
          )
        : 0.0;
    final mkBot = mergeProgress > 0
        ? Curves.easeInOutCubic.transform(
            ((mergeProgress - 0.16) / 0.58).clamp(0.0, 1.0),
          )
        : 0.0;
    final greenT = mergeProgress > 0.55
        ? Curves.easeInOutCubic.transform(
            ((mergeProgress - 0.55) / 0.43).clamp(0.0, 1.0),
          )
        : 0.0;

    // 1. Build lane paths
    final mainPath = Path()
      ..moveTo(0, yMain)
      ..lineTo(w, yMain);

    final topActivePath = Path()
      ..moveTo(0.08 * w, yMain)
      ..cubicTo(0.125 * w, yMain, 0.125 * w, yTop, 0.17 * w, yTop);
    if (mkTop == 0.0) {
      topActivePath.lineTo(w, yTop);
    } else {
      topActivePath.lineTo(0.66 * w, yTop);
      final targetY = lerpDouble(yTop, yMain, mkTop)!;
      topActivePath.cubicTo(
        0.73 * w,
        yTop,
        0.74 * w,
        targetY,
        0.80 * w,
        targetY,
      );
    }

    final topRightTail = Path()
      ..moveTo(0.66 * w, yTop)
      ..lineTo(w, yTop);

    final bottomActivePath = Path()
      ..moveTo(0.25 * w, yMain)
      ..cubicTo(0.295 * w, yMain, 0.295 * w, yBottom, 0.34 * w, yBottom);
    if (mkBot == 0.0) {
      bottomActivePath.lineTo(w, yBottom);
    } else {
      bottomActivePath.lineTo(0.66 * w, yBottom);
      final targetY = lerpDouble(yBottom, yMain, mkBot)!;
      bottomActivePath.cubicTo(
        0.73 * w,
        yBottom,
        0.74 * w,
        targetY,
        0.80 * w,
        targetY,
      );
    }

    final bottomRightTail = Path()
      ..moveTo(0.66 * w, yBottom)
      ..lineTo(w, yBottom);

    // Paint lanes
    final mainPaint = Paint()
      ..color = palette.mainColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.round;

    final topPaint = Paint()
      ..color = palette.topBranchColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.round;

    final bottomPaint = Paint()
      ..color = palette.bottomBranchColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.round;

    final drawnMain = _extractRevealedPath(mainPath, mainReveal);
    final drawnTop = _extractRevealedPath(topActivePath, topReveal);
    final drawnBottom = _extractRevealedPath(bottomActivePath, bottomReveal);

    if (drawnMain != null) {
      canvas.drawPath(drawnMain, mainPaint);
    }
    if (mkTop > 0 && mkTop < 1.0 && topReveal > 0.7) {
      canvas.drawPath(
        topRightTail,
        Paint()
          ..color = palette.topBranchColor.withValues(alpha: 1.0 - mkTop)
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeW
          ..strokeCap = StrokeCap.round,
      );
    }
    if (drawnTop != null) {
      canvas.drawPath(drawnTop, topPaint);
    }
    if (mkBot > 0 && mkBot < 1.0 && bottomReveal > 0.7) {
      canvas.drawPath(
        bottomRightTail,
        Paint()
          ..color = palette.bottomBranchColor.withValues(alpha: 1.0 - mkBot)
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeW
          ..strokeCap = StrokeCap.round,
      );
    }
    if (drawnBottom != null) {
      canvas.drawPath(drawnBottom, bottomPaint);
    }

    // 2. Emerald merge sweep when branches finish converging into main
    if (greenT > 0.0) {
      final emeraldSweep = Path()
        ..moveTo(lerpDouble(0.80 * w, 0.06 * w, greenT)!, yMain)
        ..lineTo(lerpDouble(0.80 * w, w, greenT)!, yMain);
      canvas.drawPath(
        emeraldSweep,
        Paint()
          ..color = palette.mergeEmerald.withValues(alpha: 0.28 * greenT)
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeW * 2.8
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawPath(
        emeraldSweep,
        Paint()
          ..color = palette.mergeEmerald.withValues(alpha: 0.92 * greenT)
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeW + 0.4
          ..strokeCap = StrokeCap.round,
      );
    }

    // 3. Glowing CI light packets across all 3 lanes
    final mainPacketPositions = <double>[
      packetPhase % 1.0,
      (packetPhase + 0.52) % 1.0,
    ];
    final topPacketPositions = <double>[
      (packetPhase * 1.15 + 0.22) % 1.0,
      (packetPhase * 1.15 + 0.74) % 1.0,
    ];
    final bottomPacketPositions = <double>[
      (packetPhase * 0.95 + 0.40) % 1.0,
    ];

    final mainPacketX = <double>[];
    final topPacketX = <double>[];
    final bottomPacketX = <double>[];

    if (reveal >= 0.92 && mergeProgress < 0.75) {
      final packetAlpha = mergeProgress <= 0.45
          ? 1.0
          : (1.0 - (mergeProgress - 0.45) / 0.30).clamp(0.0, 1.0);

      _drawLanePackets(
        canvas,
        path: mainPath,
        positions: mainPacketPositions,
        color: palette.mainColor,
        alpha: packetAlpha,
        outNormalizedX: mainPacketX,
        width: w,
      );
      _drawLanePackets(
        canvas,
        path: topActivePath,
        positions: topPacketPositions,
        color: palette.topBranchColor,
        alpha: packetAlpha,
        outNormalizedX: topPacketX,
        width: w,
      );
      _drawLanePackets(
        canvas,
        path: bottomActivePath,
        positions: bottomPacketPositions,
        color: palette.bottomBranchColor,
        alpha: packetAlpha,
        outNormalizedX: bottomPacketX,
        width: w,
      );
    }

    // 4. Hollow commit circles with packet proximity bloom
    const mainNodes = [0.06, 0.19, 0.31, 0.54, 0.67, 0.80];
    const topNodes = [0.22, 0.34, 0.46, 0.59, 0.72];
    const bottomNodes = [0.37, 0.49, 0.62];

    for (final nx in mainNodes) {
      final threshold = (nx * 0.72).clamp(0.02, 0.75);
      final pop = reveal >= 1.0
          ? 1.0
          : Curves.easeOutBack.transform(
              ((mainReveal - threshold) / 0.22).clamp(0.0, 1.0),
            );
      if (pop <= 0.01) continue;
      final isMergeNode = nx == 0.80 && greenT > 0.0;
      final bloom = _packetBloom(nx, mainPacketX);
      _drawCommitNode(
        canvas,
        center: Offset(nx * w, yMain),
        baseRadius: nodeRadius * pop,
        strokeWidth: nodeStroke,
        ringColor: isMergeNode ? palette.mergeEmerald : palette.mainColor,
        bloom: isMergeNode ? 0.8 * greenT : bloom,
      );
    }

    for (final nx in topNodes) {
      final fadeOut = (nx > 0.66 && mkTop > 0) ? (1.0 - mkTop) : 1.0;
      if (fadeOut <= 0.02) continue;
      final threshold = ((nx - 0.08) * 0.78).clamp(0.05, 0.78);
      final pop = reveal >= 1.0
          ? 1.0
          : Curves.easeOutBack.transform(
              ((topReveal - threshold) / 0.22).clamp(0.0, 1.0),
            );
      if (pop <= 0.01) continue;
      _drawCommitNode(
        canvas,
        center: Offset(nx * w, yTop),
        baseRadius: nodeRadius * pop,
        strokeWidth: nodeStroke,
        ringColor: palette.topBranchColor.withValues(alpha: fadeOut),
        bloom: _packetBloom(nx, topPacketX) * fadeOut,
      );
    }

    for (final nx in bottomNodes) {
      final threshold = ((nx - 0.25) * 0.85).clamp(0.05, 0.78);
      final pop = reveal >= 1.0
          ? 1.0
          : Curves.easeOutBack.transform(
              ((bottomReveal - threshold) / 0.22).clamp(0.0, 1.0),
            );
      if (pop <= 0.01) continue;
      _drawCommitNode(
        canvas,
        center: Offset(nx * w, yBottom),
        baseRadius: nodeRadius * pop,
        strokeWidth: nodeStroke,
        ringColor: palette.bottomBranchColor,
        bloom: _packetBloom(nx, bottomPacketX),
      );
    }

    // Pop in emerald merge commit dot at convergence point (0.80 * w, yMain)
    if (mergeProgress > 0.68) {
      final mergeS = Curves.easeOutBack.transform(
        ((mergeProgress - 0.68) / 0.24).clamp(0.0, 1.0),
      );
      _drawCommitNode(
        canvas,
        center: Offset(0.80 * w, yMain),
        baseRadius: (nodeRadius + 1.0) * mergeS,
        strokeWidth: nodeStroke + 0.3,
        ringColor: palette.mergeEmerald,
        bloom: 1.0 * greenT,
      );
    }

    // 5. Monospace branch labels
    if (!compact && reveal > 0.45) {
      final labelAlpha = ((reveal - 0.45) / 0.35).clamp(0.0, 1.0);
      final mergedLabelFade = (1.0 - mkTop).clamp(0.0, 1.0);
      final style = labelStyle.copyWith(
        color: palette.labelColor.withValues(alpha: labelAlpha),
      );

      _drawBranchLabel(
        canvas,
        text: _truncateBranch(mainBranch),
        offset: Offset(0.06 * w - 4, yMain + 9),
        style: style,
      );
      if (mergedLabelFade > 0.05) {
        _drawBranchLabel(
          canvas,
          text: _truncateBranch(topBranch),
          offset: Offset(0.22 * w - 4, yTop - 17),
          style: labelStyle.copyWith(
            color: palette.labelColor.withValues(
              alpha: labelAlpha * mergedLabelFade,
            ),
          ),
        );
      }
      final botFade = (1.0 - mkBot).clamp(0.0, 1.0);
      if (botFade > 0.05) {
        _drawBranchLabel(
          canvas,
          text: _truncateBranch(bottomBranch),
          offset: Offset(0.37 * w - 4, yBottom + 9),
          style: labelStyle.copyWith(
            color: palette.labelColor.withValues(
              alpha: labelAlpha * botFade,
            ),
          ),
        );
      }
    }
  }

  Path? _extractRevealedPath(Path path, double fraction) {
    if (fraction <= 0.0) return null;
    if (fraction >= 1.0) return path;
    final metrics = path.computeMetrics();
    final out = Path();
    for (final metric in metrics) {
      out.addPath(
        metric.extractPath(0.0, metric.length * fraction),
        Offset.zero,
      );
    }
    return out;
  }

  void _drawLanePackets(
    Canvas canvas, {
    required Path path,
    required List<double> positions,
    required Color color,
    required double alpha,
    required List<double> outNormalizedX,
    required double width,
  }) {
    if (alpha <= 0.01) return;
    final iterator = path.computeMetrics().iterator;
    if (!iterator.moveNext()) return;
    final PathMetric metric = iterator.current;
    final totalLen = metric.length;
    if (totalLen <= 1.0) return;

    final tailLen = totalLen * 0.12;
    final glowRadius = compact ? 7.5 : 10.5;
    final coreRadius = compact ? 2.2 : 3.0;

    for (final pos in positions) {
      final headOffset = (totalLen * pos).clamp(0.0, totalLen);
      final tangent = metric.getTangentForOffset(headOffset);
      if (tangent == null) continue;
      final head = tangent.position;
      outNormalizedX.add((head.dx / width).clamp(0.0, 1.0));

      // Comet tail
      final tailStart = (headOffset - tailLen).clamp(0.0, totalLen);
      final tailTangent = metric.getTangentForOffset(tailStart);
      if (tailTangent != null && headOffset - tailStart > 2.0) {
        final tailPath = metric.extractPath(tailStart, headOffset);
        final tailPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = compact ? 2.4 : 3.0
          ..strokeCap = StrokeCap.round
          ..shader = LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              color.withValues(alpha: 0.0),
              color.withValues(alpha: 0.88 * alpha),
              palette.packetCore.withValues(alpha: alpha),
            ],
          ).createShader(Rect.fromPoints(tailTangent.position, head));
        canvas.drawPath(tailPath, tailPaint);
      }

      // Radial gradient glow (zero MaskFilter.blur for OPPO GPU smoothness)
      final glowPaint = Paint()
        ..shader = RadialGradient(
          colors: [
            palette.packetCore.withValues(alpha: 0.90 * alpha),
            color.withValues(alpha: 0.55 * alpha),
            color.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.42, 1.0],
        ).createShader(Rect.fromCircle(center: head, radius: glowRadius));
      canvas.drawCircle(head, glowRadius, glowPaint);

      // Crisp core dot
      canvas.drawCircle(
        head,
        coreRadius,
        Paint()..color = palette.packetCore.withValues(alpha: alpha),
      );
    }
  }

  double _packetBloom(double nx, List<double> packetXs) {
    var best = 0.0;
    for (final px in packetXs) {
      final dist = (nx - px).abs();
      if (dist < 0.055) {
        final strength = 1.0 - (dist / 0.055);
        if (strength > best) best = strength;
      }
    }
    return best;
  }

  void _drawCommitNode(
    Canvas canvas, {
    required Offset center,
    required double baseRadius,
    required double strokeWidth,
    required Color ringColor,
    required double bloom,
  }) {
    final radius = baseRadius * (1.0 + 0.18 * bloom);
    if (bloom > 0.05) {
      final haloRadius = radius * 2.2;
      canvas.drawCircle(
        center,
        haloRadius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              ringColor.withValues(alpha: 0.36 * bloom),
              ringColor.withValues(alpha: 0.0),
            ],
          ).createShader(Rect.fromCircle(center: center, radius: haloRadius)),
      );
    }

    canvas.drawCircle(center, radius, Paint()..color = palette.nodeFill);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = ringColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );
  }

  String _truncateBranch(String raw) {
    final trimmed = raw.trim();
    if (trimmed.length <= 14) return trimmed;
    return '${trimmed.substring(0, 13)}…';
  }

  void _drawBranchLabel(
    Canvas canvas, {
    required String text,
    required Offset offset,
    required TextStyle style,
  }) {
    if (text.isEmpty) return;
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    painter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _GitGraphPainter oldDelegate) {
    return oldDelegate.reveal != reveal ||
        oldDelegate.packetPhase != packetPhase ||
        oldDelegate.mergeProgress != mergeProgress ||
        oldDelegate.compact != compact ||
        oldDelegate.mainBranch != mainBranch ||
        oldDelegate.topBranch != topBranch ||
        oldDelegate.bottomBranch != bottomBranch ||
        oldDelegate.palette.mainColor != palette.mainColor ||
        oldDelegate.palette.nodeFill != palette.nodeFill;
  }
}
