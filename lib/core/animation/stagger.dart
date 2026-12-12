import 'package:material_ui/material_ui.dart';

import 'motion.dart';

/// Mengatur animasi masuk bertahap (stagger) untuk sekelompok item.
///
/// Semua [StaggerItem]/[StaggerBuilder] di bawahnya berbagi **satu**
/// [AnimationController]; item ke-`i` beranimasi pada jendela waktu
/// `initialDelay + interval × i` selama [itemDuration]. Item setelah
/// [maxStaggeredItems] berbagi jendela terakhir sehingga daftar panjang tidak
/// membuat item bawah menunggu terlalu lama.
///
/// Animasi baru diputar ketika halaman benar-benar terlihat (tab
/// `IndexedStack` yang tersembunyi menunggu sampai dibuka), dan langsung
/// selesai saat gerak dikurangi.
class StaggerScope extends StatefulWidget {
  const StaggerScope({
    super.key,
    required this.child,
    this.initialDelay = Duration.zero,
    this.interval = const Duration(milliseconds: 60),
    this.itemDuration = const Duration(milliseconds: 420),
    this.maxStaggeredItems = 8,
  }) : assert(maxStaggeredItems > 0);

  final Widget child;
  final Duration initialDelay;
  final Duration interval;
  final Duration itemDuration;
  final int maxStaggeredItems;

  @override
  State<StaggerScope> createState() => _StaggerScopeState();
}

class _StaggerScopeState extends State<StaggerScope>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _totalDuration,
  );
  bool _started = false;

  Duration get _totalDuration =>
      widget.initialDelay +
      widget.interval * (widget.maxStaggeredItems - 1) +
      widget.itemDuration;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.isReduced(context)) {
      _started = true;
      _controller.value = 1;
      return;
    }
    if (_started || !Visibility.of(context)) return;
    _started = true;
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _progressFor(int index) {
    final total = _controller.duration!.inMicroseconds;
    final slot = index.clamp(0, widget.maxStaggeredItems - 1);
    final begin = (widget.initialDelay + widget.interval * slot).inMicroseconds;
    final end = begin + widget.itemDuration.inMicroseconds;
    return Interval(
      begin / total,
      (end / total).clamp(0.0, 1.0),
      curve: MotionCurves.enter,
    ).transform(_controller.value);
  }

  @override
  Widget build(BuildContext context) {
    return _StaggerData(state: this, child: widget.child);
  }
}

class _StaggerData extends InheritedWidget {
  const _StaggerData({required this.state, required super.child});

  final _StaggerScopeState state;

  static _StaggerScopeState? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<_StaggerData>()?.state;
  }

  @override
  bool updateShouldNotify(_StaggerData oldWidget) => state != oldWidget.state;
}

/// Item yang masuk dengan fade + geser sesuai urutannya di [StaggerScope].
///
/// Tanpa [StaggerScope] di atasnya, [child] tampil apa adanya.
class StaggerItem extends StatelessWidget {
  const StaggerItem({
    super.key,
    required this.index,
    required this.child,
    this.offset = const Offset(0, 20),
  });

  final int index;
  final Widget child;

  /// Jarak awal (dalam piksel) sebelum item bergeser ke posisinya.
  final Offset offset;

  @override
  Widget build(BuildContext context) {
    return StaggerBuilder(
      index: index,
      child: child,
      builder: (context, progress, child) {
        // Struktur widget dibuat tetap agar state anak tidak hilang saat
        // animasi selesai. Konten yang sedang masuk tetap terbaca pembaca
        // layar walau masih transparan.
        return Opacity(
          opacity: progress.clamp(0.0, 1.0),
          alwaysIncludeSemantics: true,
          child: Transform.translate(
            offset: offset * (1 - progress),
            child: child,
          ),
        );
      },
    );
  }
}

/// Versi builder dari [StaggerItem]: memberi `progress` 0→1 milik item ke
/// [index] sehingga properti apa pun (mis. tinggi batang grafik) bisa
/// di-stagger.
class StaggerBuilder extends StatelessWidget {
  const StaggerBuilder({
    super.key,
    required this.index,
    required this.builder,
    this.child,
  });

  final int index;
  final ValueWidgetBuilder<double> builder;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final scope = _StaggerData.maybeOf(context);
    if (scope == null) return builder(context, 1, child);
    return AnimatedBuilder(
      animation: scope._controller,
      child: child,
      builder: (context, child) =>
          builder(context, scope._progressFor(index), child),
    );
  }
}
