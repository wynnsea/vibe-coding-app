import 'dart:math' as math;

import 'package:flutter/physics.dart' show SpringSimulation;
import 'package:material_ui/material_ui.dart';

import 'motion.dart';

/// [Curve] yang mengikuti simulasi pegas dari 0 ke 1.
///
/// Memungkinkan animasi implisit (`AnimatedSize`, `AnimatedContainer`, …)
/// bergerak dengan fisika pegas. Pakai [settleDuration] sebagai durasinya
/// agar simulasi sudah diam ketika kurva mencapai 1.
///
/// Untuk gerak yang bisa disela di tengah jalan (target berubah saat masih
/// bergerak), pakai [SpringBuilder] karena ia mempertahankan kecepatan.
class SpringCurve extends Curve {
  SpringCurve(SpringDescription spring)
    : _simulation = SpringSimulation(spring, 0, 1, 0),
      settleDuration = _settleDurationOf(spring);

  final SpringSimulation _simulation;

  /// Waktu sampai simulasi berada dalam toleransi target.
  final Duration settleDuration;

  static Duration _settleDurationOf(SpringDescription spring) {
    final simulation = SpringSimulation(spring, 0, 1, 0);
    const step = 1 / 240;
    var seconds = 0.0;
    while (!simulation.isDone(seconds) && seconds < 3) {
      seconds += step;
    }
    return Duration(microseconds: (seconds * 1e6).round());
  }

  @override
  double transformInternal(double t) {
    final seconds = t * settleDuration.inMicroseconds / 1e6;
    return _simulation.x(seconds);
  }
}

/// Animasi implisit berbasis pegas untuk satu nilai `double`.
///
/// Setiap kali [value] berubah, nilai yang ditampilkan bergerak ke target
/// baru dengan [spring], **melanjutkan kecepatan saat ini** sehingga
/// interupsi (mis. ketukan cepat berulang) tetap mulus tanpa patah.
/// Saat gerak dikurangi nilainya langsung lompat ke target.
class SpringBuilder extends StatefulWidget {
  const SpringBuilder({
    super.key,
    required this.value,
    required this.spring,
    required this.builder,
    this.from,
    this.child,
  });

  final double value;
  final SpringDescription spring;
  final ValueWidgetBuilder<double> builder;

  /// Bila diisi, nilai awal dianimasikan dari [from] ke [value] saat pertama
  /// kali tampil.
  final double? from;
  final Widget? child;

  @override
  State<SpringBuilder> createState() => _SpringBuilderState();
}

class _SpringBuilderState extends State<SpringBuilder>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController.unbounded(
    vsync: this,
    value: widget.from ?? widget.value,
  );
  bool _didRunInitial = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didRunInitial) {
      _didRunInitial = true;
      if (widget.from != null) _animateTo(widget.value);
    }
  }

  @override
  void didUpdateWidget(covariant SpringBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value) _animateTo(widget.value);
  }

  void _animateTo(double target) {
    if (Motion.isReduced(context)) {
      _controller.value = target;
      return;
    }
    _controller.animateWith(
      SpringSimulation(
        widget.spring,
        _controller.value,
        target,
        _controller.velocity,
        snapToEnd: true,
      ),
    );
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
      builder: (context, child) =>
          widget.builder(context, _controller.value, child),
    );
  }
}

/// Indikator pill yang berpindah posisi dengan dua pegas: tepi depan
/// bergerak lebih dulu dan tepi belakang menyusul, sehingga pill meregang
/// lalu menyusut seperti cairan (gaya tab bar Liquid Glass).
///
/// Harus menjadi anak langsung sebuah [Stack] (ia membangun [Positioned]).
class LiquidIndicator extends StatefulWidget {
  const LiquidIndicator({
    super.key,
    required this.left,
    required this.width,
    required this.child,
    this.top = 0,
    this.bottom = 0,
  });

  final double left;
  final double width;
  final double top;
  final double bottom;
  final Widget child;

  @override
  State<LiquidIndicator> createState() => _LiquidIndicatorState();
}

class _LiquidIndicatorState extends State<LiquidIndicator>
    with TickerProviderStateMixin {
  late final AnimationController _start = AnimationController.unbounded(
    vsync: this,
    value: widget.left,
  );
  late final AnimationController _end = AnimationController.unbounded(
    vsync: this,
    value: widget.left + widget.width,
  );
  late final Listenable _edges = Listenable.merge([_start, _end]);

  @override
  void didUpdateWidget(covariant LiquidIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.left == oldWidget.left && widget.width == oldWidget.width) {
      return;
    }
    final targetStart = widget.left;
    final targetEnd = widget.left + widget.width;

    if (Motion.isReduced(context)) {
      _start.value = targetStart;
      _end.value = targetEnd;
      return;
    }

    final movingForward = targetStart >= _start.value;
    _drive(
      _end,
      targetEnd,
      movingForward
          ? MotionSprings.indicatorLead
          : MotionSprings.indicatorTrail,
    );
    _drive(
      _start,
      targetStart,
      movingForward
          ? MotionSprings.indicatorTrail
          : MotionSprings.indicatorLead,
    );
  }

  void _drive(
    AnimationController controller,
    double target,
    SpringDescription spring,
  ) {
    controller.animateWith(
      SpringSimulation(
        spring,
        controller.value,
        target,
        controller.velocity,
        snapToEnd: true,
      ),
    );
  }

  @override
  void dispose() {
    _start.dispose();
    _end.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _edges,
      child: widget.child,
      builder: (context, child) {
        final left = _start.value;
        final width = math.max(0.0, _end.value - left);
        return Positioned(
          left: left,
          width: width,
          top: widget.top,
          bottom: widget.bottom,
          child: child!,
        );
      },
    );
  }
}
