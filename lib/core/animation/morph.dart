import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'animated_presence.dart';
import 'motion.dart';
import 'spring.dart';

enum MorphButtonStatus { idle, loading, success, failure }

/// Tombol yang ber-*morph*: pill berlabel ⇄ lingkaran berisi indikator
/// status (loading, sukses, gagal).
///
/// Lebar dianimasikan dengan kurva pegas (sedikit "squash" saat menjadi
/// lingkaran), warna di-lerp, dan isi berganti dengan fade + skala. Saat
/// gagal tombol bergetar singkat. Hanya bisa diketuk saat [status] idle dan
/// [onPressed] tidak `null`.
class MorphButton extends StatelessWidget {
  const MorphButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.status = MorphButtonStatus.idle,
    this.icon,
    this.expand = false,
    this.height = 44,
    this.background = AppColors.primary,
    this.foreground = Colors.white,
    this.textStyle,
    this.horizontalPadding = 16,
  });

  final String label;
  final VoidCallback? onPressed;
  final MorphButtonStatus status;

  /// Ikon opsional di kiri label saat idle.
  final IconData? icon;

  /// Saat idle, isi seluruh lebar yang tersedia (mis. di dalam [Expanded]).
  final bool expand;
  final double height;

  /// Warna saat idle & aktif. Status lain memakai warna semantik aplikasi.
  final Color background;
  final Color foreground;
  final TextStyle? textStyle;
  final double horizontalPadding;

  static final SpringCurve _morphCurve = SpringCurve(MotionSprings.bouncy);
  static final AnimatedSwitcherLayoutBuilder _layout =
      SwitcherLayouts.sizeToCurrent();

  @override
  Widget build(BuildContext context) {
    final isIdle = status == MorphButtonStatus.idle;
    final enabled = isIdle && onPressed != null;
    final reduced = Motion.isReduced(context);
    final (Color fill, Color ink) = switch (status) {
      MorphButtonStatus.idle when onPressed == null => (
        AppColors.borderDivider,
        AppColors.textMuted,
      ),
      MorphButtonStatus.idle => (background, foreground),
      MorphButtonStatus.loading => (AppColors.primaryDark, Colors.white),
      MorphButtonStatus.success => (AppColors.tintGreenFg, Colors.white),
      MorphButtonStatus.failure => (AppColors.diffDelText, Colors.white),
    };
    final semanticLabel = switch (status) {
      MorphButtonStatus.idle => label,
      MorphButtonStatus.loading => '$label, sedang diproses',
      MorphButtonStatus.success => '$label berhasil',
      MorphButtonStatus.failure => '$label gagal',
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final idleWidth = expand && constraints.hasBoundedWidth
            ? constraints.maxWidth
            : null;
        final labelStyle =
            (textStyle ??
                    Theme.of(context).textTheme.labelLarge ??
                    const TextStyle())
                .copyWith(color: ink, fontWeight: FontWeight.w700);

        final Widget content = isIdle
            ? SizedBox(
                // Kunci ikut label agar pergantian "Simpan" ⇄ "Tersimpan"
                // juga ber-morph lebar.
                key: ValueKey('idle-$label'),
                width: idleWidth,
                height: height,
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: horizontalPadding,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon != null) ...[
                          Icon(icon, size: 18, color: ink),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: labelStyle,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : SizedBox.square(
                key: ValueKey(status),
                dimension: height,
                child: Center(child: _statusIcon(ink)),
              );

        return Align(
          heightFactor: 1,
          widthFactor: 1,
          child: _FailureShake(
            active: status == MorphButtonStatus.failure,
            child: Semantics(
              button: true,
              enabled: enabled,
              liveRegion: !isIdle,
              label: semanticLabel,
              excludeSemantics: true,
              child: AnimatedContainer(
                duration: Motion.fadeDuration(context, MotionDurations.medium),
                curve: MotionCurves.inOut,
                height: height,
                clipBehavior: Clip.antiAlias,
                decoration: ShapeDecoration(
                  color: fill,
                  shape: const StadiumBorder(),
                  shadows: [
                    if (enabled || !isIdle)
                      BoxShadow(
                        color: fill.withValues(alpha: 0.32),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                  ],
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: enabled ? onPressed : null,
                    child: AnimatedSize(
                      duration: Motion.sizeDuration(
                        context,
                        _morphCurve.settleDuration,
                      ),
                      curve: _morphCurve,
                      child: AnimatedSwitcher(
                        duration: Motion.fadeDuration(
                          context,
                          MotionDurations.short,
                        ),
                        switchInCurve: MotionCurves.enter,
                        switchOutCurve: MotionCurves.exitReversed,
                        layoutBuilder: _layout,
                        transitionBuilder: (child, animation) {
                          if (reduced) {
                            return FadeTransition(
                              opacity: animation,
                              child: child,
                            );
                          }
                          return FadeTransition(
                            opacity: animation,
                            child: ScaleTransition(
                              scale: Tween<double>(
                                begin: 0.6,
                                end: 1,
                              ).animate(animation),
                              child: child,
                            ),
                          );
                        },
                        child: content,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _statusIcon(Color color) {
    return switch (status) {
      MorphButtonStatus.loading => SizedBox.square(
        dimension: 18,
        child: CircularProgressIndicator(strokeWidth: 2.2, color: color),
      ),
      MorphButtonStatus.success => Icon(
        Icons.check_rounded,
        size: 22,
        color: color,
      ),
      MorphButtonStatus.failure => Icon(
        Icons.close_rounded,
        size: 22,
        color: color,
      ),
      MorphButtonStatus.idle => const SizedBox.shrink(),
    };
  }
}

/// Tombol bulat yang bentuknya ber-*morph* ke kotak membulat (squircle)
/// saat [squared] `true`, mis. tombol kirim (lingkaran) ⇄ stop (kotak).
///
/// Radius sudut digerakkan pegas sehingga ada sedikit pantulan, ikon lama
/// berputar keluar sementara ikon baru berputar masuk, dan isi dekorasi
/// (gradient/warna) di-cross-fade oleh [AnimatedContainer].
class ShapeMorphButton extends StatelessWidget {
  const ShapeMorphButton({
    super.key,
    required this.squared,
    required this.icon,
    required this.decoration,
    this.iconColor = Colors.white,
    this.iconSize = 20,
    this.size = 42,
    this.squareRadius = 13,
  });

  final bool squared;
  final IconData icon;

  /// Dekorasi tanpa `shape`/`borderRadius`; bentuknya diatur widget ini.
  final BoxDecoration decoration;
  final Color iconColor;
  final double iconSize;
  final double size;
  final double squareRadius;

  @override
  Widget build(BuildContext context) {
    final reduced = Motion.isReduced(context);
    return SpringBuilder(
      value: squared ? 1 : 0,
      spring: MotionSprings.bouncy,
      builder: (context, t, child) {
        final circle = size / 2;
        // Pantulan pegas boleh melewati 0..1 sedikit, tapi radius dijaga
        // tetap valid.
        final radius = (circle + (squareRadius - circle) * t).clamp(
          4.0,
          circle,
        );
        // Sedikit "squash" saat berubah bentuk agar morph terasa hidup.
        final squash = 1 - 0.06 * math.sin(t.clamp(0.0, 1.0) * math.pi);
        return Transform.scale(
          scale: squash,
          child: AnimatedContainer(
            duration: Motion.fadeDuration(context, MotionDurations.medium),
            curve: MotionCurves.inOut,
            width: size,
            height: size,
            decoration: decoration.copyWith(
              borderRadius: BorderRadius.circular(radius),
            ),
            child: child,
          ),
        );
      },
      child: Center(
        child: AnimatedSwitcher(
          duration: Motion.fadeDuration(context, MotionDurations.medium),
          switchInCurve: MotionCurves.enter,
          switchOutCurve: MotionCurves.exitReversed,
          transitionBuilder: (child, animation) {
            if (reduced) {
              return FadeTransition(opacity: animation, child: child);
            }
            return FadeTransition(
              opacity: animation,
              child: RotationTransition(
                turns: Tween<double>(begin: -0.25, end: 0).animate(animation),
                child: ScaleTransition(scale: animation, child: child),
              ),
            );
          },
          child: Icon(
            icon,
            key: ValueKey(icon),
            color: iconColor,
            size: iconSize,
          ),
        ),
      ),
    );
  }
}

/// Getaran horizontal singkat yang meredam, diputar sekali saat [active]
/// berubah menjadi `true`.
class _FailureShake extends StatefulWidget {
  const _FailureShake({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  State<_FailureShake> createState() => _FailureShakeState();
}

class _FailureShakeState extends State<_FailureShake>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: MotionDurations.long,
  );

  @override
  void didUpdateWidget(covariant _FailureShake oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active && !Motion.isReduced(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = _controller.value;
        final dx = math.sin(t * math.pi * 6) * 6 * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
    );
  }
}
