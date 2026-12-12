import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/animation/animation.dart';
import '../../../../core/network/wynn_bridge_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass_surface.dart';
import '../../../../core/widgets/motion_widgets.dart';
import '../../../ai_avatar/domain/avatar_mood.dart';
import '../../../ai_avatar/presentation/widgets/wynn_ai_avatar.dart';
import '../../domain/entities/workspace_entities.dart';

/// Hero status card at the top of Home Dashboard with live server telemetry
/// (CPU, RAM, Disk, Uptime), pulsing online beacon, Hero-linked AI orb, and springy tap response.
class HostHeroCard extends StatelessWidget {
  const HostHeroCard({
    super.key,
    required this.status,
    required this.changedFilesCount,
    required this.onTap,
    this.systemStats,
    this.tokenBudgetProgress = 0,
    this.tokenUsageLabel = '',
  });

  final HostStatus status;
  final int changedFilesCount;
  final VoidCallback onTap;
  final SystemStats? systemStats;
  final double tokenBudgetProgress;
  final String tokenUsageLabel;

  @override
  Widget build(BuildContext context) {
    final statusColor = switch (status.connectionState) {
      HostConnectionState.connected => AppColors.tintGreenFg,
      HostConnectionState.connecting => AppColors.tintAmberFg,
      HostConnectionState.disconnected => AppColors.diffDelText,
    };
    final stats = systemStats;
    final hasTelemetry = stats != null && stats.hasTelemetry;
    final secondary = AppColors.adaptiveTextSecondary(context);

    return BouncyTap(
      onTap: onTap,
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
        borderRadius: 26,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Overline kecil: status sesi host.
                      Row(
                        children: [
                          if (status.connectionState ==
                              HostConnectionState.disconnected)
                            Container(
                              width: 7,
                              height: 7,
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.diffDelText,
                              ),
                            )
                          else
                            PulsingDot(size: 6.5, color: statusColor),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'SESI HOST AKTIF',
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.fade,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                                color: secondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // Nama repo sebagai judul; boleh dua baris, tidak
                      // dipotong di tengah.
                      Text(
                        status.repoFullName,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              fontSize: 16,
                              height: 1.25,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 84,
                  height: 96,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.topCenter,
                    children: [
                      const WynnAiAvatar(
                        size: AvatarSize.md,
                        customSize: 76,
                        heroTag: 'wynn-agent-orb',
                        showBubbleOnTap: true,
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: IgnorePointer(
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.isDark(context)
                                      ? const Color(0xFF232846)
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(99),
                                  boxShadow: [
                                    BoxShadow(
                                      color: statusColor.withValues(
                                        alpha: 0.18,
                                      ),
                                      blurRadius: 8,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: RollingText(
                                  status.connectionLabel.toUpperCase(),
                                  alignment: Alignment.center,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.3,
                                    color: statusColor,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (hasTelemetry)
              Row(
                children: [
                  Expanded(
                    child: _MeterTile(
                      label: 'CPU',
                      percent: stats.cpuPercent,
                      detail: '${stats.cpuCores} core',
                      color: AppColors.tintBlueFg,
                      bg: AppColors.tintBlueBg,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MeterTile(
                      label: 'RAM',
                      percent: stats.memPercent,
                      detail:
                          '${_gb(stats.memUsedGb)}/${_gb(stats.memTotalGb)}G',
                      color: AppColors.tintPurpleFg,
                      bg: AppColors.tintPurpleBg,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MeterTile(
                      label: 'Disk',
                      percent: stats.diskPercent,
                      detail:
                          '${_gb(stats.diskUsedGb)}/${_gb(stats.diskTotalGb)}G',
                      color: AppColors.tintAmberFg,
                      bg: AppColors.tintAmberBg,
                    ),
                  ),
                ],
              )
            else
              _TokenBudgetBar(
                label: tokenUsageLabel.isNotEmpty
                    ? tokenUsageLabel
                    : 'Branch: ${status.branch}',
                progress: tokenBudgetProgress,
              ),
          ],
        ),
      ),
    );
  }

  /// `2.2`, `15.6`, `106`: satu desimal hanya untuk angka kecil.
  static String _gb(double value) =>
      value >= 100 ? value.round().toString() : value.toStringAsFixed(1);
}

/// Kartu terpisah di bawah [HostHeroCard]: info sesi host dalam kolom
/// sejajar (label kecil + nilai) dengan pemisah tipis.
class HostSessionInfoCard extends StatelessWidget {
  const HostSessionInfoCard({
    super.key,
    required this.status,
    required this.changedFilesCount,
    this.systemStats,
  });

  final HostStatus status;
  final int changedFilesCount;
  final SystemStats? systemStats;

  @override
  Widget build(BuildContext context) {
    final stats = systemStats;
    final items = <(String, String)>[
      ('Branch', status.branch),
      if (status.isConnected) ...[
        ('Diff', '$changedFilesCount file'),
        ('Latency', '${status.latencyMs} ms'),
      ],
      if (stats != null && stats.hasTelemetry && stats.uptimeLabel.isNotEmpty)
        ('Uptime', stats.uptimeLabel),
    ];
    final divider = AppColors.adaptiveBorder(context).withValues(alpha: 0.6);
    return GlassCard(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      borderRadius: 20,
      child: IntrinsicHeight(
        child: Row(
          children: [
            for (final (i, (label, value)) in items.indexed) ...[
              if (i > 0)
                VerticalDivider(width: 1, thickness: 1, color: divider),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Column(
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.adaptiveTextSecondary(context),
                        ),
                      ),
                      const SizedBox(height: 3),
                      // Diperkecil bila sempit, tidak dipotong "…".
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          value,
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.adaptiveTextPrimary(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MetaItem extends StatelessWidget {
  const _MetaItem({required this.icon, required this.label, this.style});

  final IconData icon;
  final String label;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: style?.color),
        const SizedBox(width: 3),
        Flexible(child: Text(label, style: style)),
      ],
    );
  }
}

/// Meter telemetri server: label, persen yang bergulung, bar pegas, dan
/// detail kecil (core / GB).
class _MeterTile extends StatelessWidget {
  const _MeterTile({
    required this.label,
    required this.percent,
    required this.detail,
    required this.color,
    required this.bg,
  });

  final String label;
  final double percent;
  final String detail;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final value = percent.clamp(0, 100).round();
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
      decoration: BoxDecoration(
        color: isDark ? color.withValues(alpha: 0.14) : bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
              const Spacer(),
              Flexible(
                flex: 3,
                child: RollingNumber(
                  value: value,
                  suffix: '%',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: SizedBox(
              height: 5,
              child: SpringBuilder(
                from: 0,
                value: value / 100,
                spring: MotionSprings.smooth,
                builder: (context, t, _) => Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: color.withValues(alpha: 0.16)),
                    FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: t.clamp(0.0, 1.0),
                      child: ColoredBox(color: color),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              detail,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: AppColors.adaptiveTextSecondary(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bar budget token AI, dipakai saat telemetri server belum tersedia.
class _TokenBudgetBar extends StatelessWidget {
  const _TokenBudgetBar({required this.label, required this.progress});

  final String label;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final textColor = Theme.of(context).textTheme.bodyMedium?.color;
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
              ),
            ),
            const SizedBox(width: 6),
            RollingNumber(
              value: (progress * 100).round(),
              suffix: '%',
              rollOnFirstBuild: true,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: textColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: SizedBox(
            height: 8,
            child: SpringBuilder(
              from: 0,
              value: progress.clamp(0.0, 1.0),
              spring: MotionSprings.smooth,
              builder: (context, t, _) => Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: AppColors.primarySoft),
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: t.clamp(0.0, 1.0),
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: AppColors.progressGradient,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 2x2 Quick Metric card with bouncy tap micro-interaction and animated circular gauge.
class QuickMetricCard extends StatelessWidget {
  const QuickMetricCard({
    super.key,
    required this.metric,
    required this.onTap,
    this.iconHeroTag,
  });

  final QuickMetric metric;
  final VoidCallback onTap;

  /// Bila diisi, ikon kartu menjadi shared element yang terbang ke halaman
  /// tujuan.
  final Object? iconHeroTag;

  (Color bg, Color fg, IconData icon) _toneConfig() {
    return switch (metric.tone) {
      MetricTone.purple => (
        AppColors.tintPurpleBg,
        AppColors.tintPurpleFg,
        Icons.auto_awesome_rounded,
      ),
      MetricTone.green => (
        AppColors.tintGreenBg,
        AppColors.tintGreenFg,
        Icons.difference_rounded,
      ),
      MetricTone.amber => (
        AppColors.tintAmberBg,
        AppColors.tintAmberFg,
        Icons.terminal_rounded,
      ),
      MetricTone.blue => (
        AppColors.tintBlueBg,
        AppColors.tintBlueFg,
        Icons.hub_rounded,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon) = _toneConfig();

    return BouncyTap(
      onTap: onTap,
      child: GlassCard(
        padding: const EdgeInsets.all(15),
        borderRadius: 22,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Ikon di kiri, cincin di kanan: teks di bawahnya mendapat
            // lebar kartu penuh sehingga tidak terpotong.
            Row(
              children: [
                _maybeHero(MetricIconBadge(icon: icon, color: fg, bg: bg)),
                const Spacer(),
                _CircularRingGauge(
                  progress: metric.progressPercent / 100,
                  label: metric.ringLabel,
                  color: fg,
                  trackColor: bg,
                ),
              ],
            ),
            const Spacer(),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                metric.title,
                maxLines: 1,
                softWrap: false,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: 12.2,
                  fontWeight: FontWeight.w600,
                  color: AppColors.adaptiveTextSecondary(context),
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              metric.subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontSize: 13.5,
                height: 1.25,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

extension on QuickMetricCard {
  Widget _maybeHero(Widget child) {
    final tag = iconHeroTag;
    if (tag == null) return child;
    return SharedElement(
      tag: tag,
      flightShuttleBuilder: SharedElementShuttles.crossFade,
      child: child,
    );
  }
}

class _CircularRingGauge extends StatelessWidget {
  const _CircularRingGauge({
    required this.progress,
    required this.label,
    required this.color,
    required this.trackColor,
  });

  final double progress;
  final String label;
  final Color color;
  final Color trackColor;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: progress.clamp(0.0, 1.0)),
      duration: const Duration(milliseconds: 950),
      curve: Curves.easeOutCubic,
      builder: (context, animatedVal, child) {
        return SizedBox(
          width: 44,
          height: 44,
          child: CustomPaint(
            painter: _RingPainter(
              progress: animatedVal,
              color: color,
              trackColor: trackColor,
            ),
            child: child,
          ),
        );
      },
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: _RingLabel(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: AppColors.adaptiveTextPrimary(context),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Label cincin: angka (mis. `42%`, `7`) bergulung saat berubah, teks lain
/// (mis. `ON`/`OFF`) berganti dengan gulungan teks.
class _RingLabel extends StatelessWidget {
  const _RingLabel(this.label, {required this.style});

  static final _numeric = RegExp(r'^(\d+)(\D*)$');

  final String label;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final match = _numeric.firstMatch(label);
    if (match == null) {
      return RollingText(label, style: style, alignment: Alignment.center);
    }
    return RollingNumber(
      value: int.parse(match.group(1)!),
      suffix: match.group(2)!,
      rollOnFirstBuild: true,
      style: style,
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
  });

  final double progress;
  final Color color;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - 6) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.8;

    final activePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.8
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      activePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.color != color;
  }
}

/// Recent session card with animated progress bar and bouncy tap feedback.
class SessionContinueCard extends StatelessWidget {
  const SessionContinueCard({
    super.key,
    required this.session,
    required this.onTap,
  });

  final CodingSession session;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final metaStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      fontSize: 11.5,
      color: AppColors.adaptiveTextSecondary(context),
    );
    final repoName = session.repoFullName.split('/').last;

    return BouncyTap(
      onTap: onTap,
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
        borderRadius: 22,
        blur: false,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    session.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontSize: 14.2,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    children: [
                      if (repoName.isNotEmpty)
                        _MetaItem(
                          icon: Icons.folder_outlined,
                          label: repoName,
                          style: metaStyle,
                        ),
                      _MetaItem(
                        icon: Icons.call_split_rounded,
                        label: session.branch,
                        style: metaStyle,
                      ),
                      if (session.summary.isNotEmpty)
                        _MetaItem(
                          icon: Icons.chat_bubble_outline_rounded,
                          label: session.summary,
                          style: metaStyle,
                        ),
                      _MetaItem(
                        icon: Icons.schedule_rounded,
                        label: session.updatedAtLabel,
                        style: metaStyle,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            const ChevronBadge(),
          ],
        ),
      ),
    );
  }
}

/// Lingkaran ikon 44dp yang dipakai bersama oleh kartu Quick Workspace dan
/// Continue Coding agar ukuran dan posisinya selaras dengan cincin metrik.
class MetricIconBadge extends StatelessWidget {
  const MetricIconBadge({
    super.key,
    required this.icon,
    required this.color,
    required this.bg,
  });

  static const double size = 44;

  final IconData icon;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.isDark(context) ? color.withValues(alpha: 0.18) : bg,
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: 20, color: color),
    );
  }
}

/// Tombol panah bulat kecil di kanan kartu yang bisa diketuk.
class ChevronBadge extends StatelessWidget {
  const ChevronBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: AppColors.adaptiveChipSelectedBg(context),
        shape: BoxShape.circle,
      ),
      child: const Icon(
        Icons.arrow_forward_rounded,
        size: 17,
        color: AppColors.primary,
      ),
    );
  }
}

/// Floating translucent pill navigation bar + breathing purple Sparkle FAB.
class FloatingBottomNav extends StatefulWidget {
  const FloatingBottomNav({
    super.key,
    required this.currentIndex,
    required this.onSelectTab,
    required this.onSparkleFabTap,
    this.diffBadgeCount = 0,
  });

  final int currentIndex;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onSparkleFabTap;
  final int diffBadgeCount;

  @override
  State<FloatingBottomNav> createState() => _FloatingBottomNavState();
}

class _FloatingBottomNavState extends State<FloatingBottomNav> {
  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final items = [
      (Icons.home_rounded, 'Home', 0),
      (Icons.folder_open_rounded, 'Repos', 4),
      (Icons.difference_outlined, 'Diff', 2),
      (Icons.dns_outlined, 'Host', 3),
    ];
    final activeSlot = items
        .indexWhere((item) => item.$3 == widget.currentIndex)
        .clamp(0, items.length - 1);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: Row(
          children: [
            Expanded(
              child: LiquidGlassPill(
                height: 64,
                blurSigma: 28,
                padding: const EdgeInsets.all(5),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final slotWidth = constraints.maxWidth / items.length;
                    return Stack(
                      children: [
                        // iOS 26 sliding Liquid Glass capsule lens behind active tab
                        AnimatedPositioned(
                          duration: disableAnimations
                              ? Duration.zero
                              : const Duration(milliseconds: 340),
                          curve: Curves.easeOutBack,
                          left: activeSlot * slotWidth + 2,
                          top: 2,
                          bottom: 2,
                          width: slotWidth - 4,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: AppColors.isDark(context)
                                    ? [
                                        const Color(0xFF3D346E)
                                            .withValues(alpha: 0.92),
                                        const Color(0xFF28264E)
                                            .withValues(alpha: 0.88),
                                      ]
                                    : [
                                        Colors.white.withValues(alpha: 0.92),
                                        AppColors.primarySoft.withValues(
                                          alpha: 0.65,
                                        ),
                                        Colors.white.withValues(alpha: 0.78),
                                      ],
                              ),
                              border: Border.all(
                                color: AppColors.isDark(context)
                                    ? AppColors.primaryLight.withValues(
                                        alpha: 0.55,
                                      )
                                    : Colors.white.withValues(alpha: 0.95),
                                width: 1.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.primary.withValues(
                                    alpha: AppColors.isDark(context)
                                        ? 0.34
                                        : 0.16,
                                  ),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Row(
                          children: List.generate(items.length, (index) {
                            final (icon, label, tabIdx) = items[index];
                            final selected = tabIdx == widget.currentIndex;
                            final hasDiffBadge =
                                tabIdx == 2 && widget.diffBadgeCount > 0;
                            final semanticLabel = hasDiffBadge
                                ? 'Diff, ${widget.diffBadgeCount} file berubah'
                                : label;
                            final badgeLabel = widget.diffBadgeCount > 99
                                ? '99+'
                                : '${widget.diffBadgeCount}';
                            return Expanded(
                              child: Semantics(
                                button: true,
                                selected: selected,
                                label: semanticLabel,
                                child: Tooltip(
                                  message: semanticLabel,
                                  child: GestureDetector(
                                    onTap: () => widget.onSelectTab(tabIdx),
                                    behavior: HitTestBehavior.opaque,
                                    child: Center(
                                      child: AnimatedScale(
                                        scale: (selected && !disableAnimations)
                                            ? 1.14
                                            : 1.0,
                                        duration: disableAnimations
                                            ? Duration.zero
                                            : const Duration(milliseconds: 240),
                                        curve: Curves.easeOutBack,
                                        child: Stack(
                                          clipBehavior: Clip.none,
                                          alignment: Alignment.center,
                                          children: [
                                            Icon(
                                              icon,
                                              size: 22,
                                              color: selected
                                                  ? (AppColors.isDark(context)
                                                        ? AppColors.primaryLight
                                                        : AppColors.primary)
                                                  : AppColors.adaptiveTextSecondary(
                                                      context,
                                                    ),
                                            ),
                                            if (hasDiffBadge)
                                              Positioned(
                                                top: -7,
                                                right: -11,
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 4.5,
                                                        vertical: 1,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    gradient: AppColors
                                                        .primaryGradient,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          99,
                                                        ),
                                                    border: Border.all(
                                                      color: Colors.white,
                                                      width: 1.3,
                                                    ),
                                                  ),
                                                  child: Text(
                                                    badgeLabel,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 10.5,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      height: 1.05,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
            const SizedBox(width: 14),
            BouncyTap(
              pressedScale: 0.91,
              semanticLabel: 'Buka Chat AI',
              onTap: widget.onSparkleFabTap,
              child: RepaintBoundary(
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xE8B392FF),
                        Color(0xE87A4EFF),
                        Color(0xE86338EB),
                      ],
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.92),
                      width: 1.6,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.42),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Glossy top-left Liquid Glass specular crescent
                      Positioned(
                        top: 5,
                        left: 11,
                        right: 17,
                        height: 16,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(99),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.white.withValues(alpha: 0.52),
                                Colors.white.withValues(alpha: 0.0),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.auto_awesome_rounded,
                        color: Colors.white,
                        size: 27,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
