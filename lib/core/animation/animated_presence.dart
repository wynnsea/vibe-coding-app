import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'spring.dart';

/// Membangun transisi satu item. [animation] bernilai 0 (tidak ada) sampai
/// 1 (hadir penuh); saat [isExiting] nilainya berjalan mundur 1 → 0.
typedef PresenceTransitionBuilder = Widget Function(
  BuildContext context,
  Animation<double> animation,
  Widget child,
  bool isExiting,
);

/// Kolom deklaratif yang menganimasikan item masuk dan **keluar**.
///
/// Cukup berikan daftar [children] terbaru (masing-masing wajib punya [Key]
/// unik). Item baru dianimasikan masuk; item yang hilang dari daftar tetap
/// ditampilkan di posisi lamanya sampai animasi keluarnya selesai, lalu
/// dibuang. Tingginya ikut menyusut sehingga item di sekitarnya bergeser
/// mulus ke posisi baru (layout animation). Cocok untuk state Riverpod karena
/// tidak perlu memanggil `insertItem/removeItem` secara imperatif.
class AnimatedPresenceList extends StatefulWidget {
  const AnimatedPresenceList({
    super.key,
    required this.children,
    this.itemSpacing = 0,
    this.enterDuration = MotionDurations.long,
    this.exitDuration = const Duration(milliseconds: 480),
    this.transitionBuilder = defaultTransition,
  });

  final List<Widget> children;

  /// Jarak di bawah setiap item; ikut menyusut bersama item yang keluar.
  final double itemSpacing;
  final Duration enterDuration;
  final Duration exitDuration;
  final PresenceTransitionBuilder transitionBuilder;

  /// Masuk: ruang terbuka dulu, lalu konten memudar masuk sambil turun
  /// sedikit. Keluar: konten bergeser ke kiri sambil memudar, lalu ruangnya
  /// menutup sehingga tetangganya merapat.
  static Widget defaultTransition(
    BuildContext context,
    Animation<double> animation,
    Widget child,
    bool isExiting,
  ) {
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final value = animation.value;
        final double size;
        final double opacity;
        final Offset slide;
        if (isExiting) {
          final progress = 1 - value;
          opacity =
              1 -
              MotionCurves.exit.transform(
                const Interval(0, 0.5).transform(progress),
              );
          slide = Offset(
            -0.2 *
                MotionCurves.exit.transform(
                  const Interval(0, 0.55).transform(progress),
                ),
            0,
          );
          size =
              1 -
              MotionCurves.inOut.transform(
                const Interval(0.4, 1).transform(progress),
              );
        } else {
          size = MotionCurves.enter.transform(
            const Interval(0, 0.6).transform(value),
          );
          opacity = MotionCurves.enter.transform(
            const Interval(0.4, 1).transform(value),
          );
          slide = Offset(
            0,
            -0.15 *
                (1 -
                    MotionCurves.enter.transform(
                      const Interval(0.3, 1).transform(value),
                    )),
          );
        }
        // Tanpa ClipRect agar bayangan kartu tidak terpotong; koreografi
        // opacity memastikan konten sudah transparan saat ruangnya menyempit.
        return Align(
          alignment: Alignment.topCenter,
          heightFactor: size,
          child: Opacity(
            opacity: opacity,
            child: FractionalTranslation(translation: slide, child: child),
          ),
        );
      },
    );
  }

  @override
  State<AnimatedPresenceList> createState() => _AnimatedPresenceListState();
}

class _PresenceEntry {
  _PresenceEntry({required this.widget, required this.controller});

  Widget widget;
  final AnimationController controller;
  bool isExiting = false;
}

class _AnimatedPresenceListState extends State<AnimatedPresenceList>
    with TickerProviderStateMixin {
  final Map<Key, _PresenceEntry> _entries = {};
  List<Key> _order = [];

  @override
  void initState() {
    super.initState();
    for (final child in widget.children) {
      final key = _keyOf(child);
      // Item awal tidak dianimasikan di sini; animasi masuk halaman
      // ditangani StaggerScope.
      _entries[key] = _PresenceEntry(
        widget: child,
        controller: _createController(key, initialValue: 1),
      );
      _order.add(key);
    }
  }

  Key _keyOf(Widget child) {
    final key = child.key;
    assert(key != null, 'Setiap anak AnimatedPresenceList wajib punya Key.');
    return key!;
  }

  AnimationController _createController(Key key, {double initialValue = 0}) {
    final controller = AnimationController(
      vsync: this,
      value: initialValue,
      duration: widget.enterDuration,
      reverseDuration: widget.exitDuration,
    );
    controller.addStatusListener((status) {
      final entry = _entries[key];
      if (status == AnimationStatus.dismissed &&
          entry != null &&
          entry.isExiting &&
          mounted) {
        setState(() => _removeEntry(key));
      }
    });
    return controller;
  }

  void _removeEntry(Key key) {
    _entries.remove(key)?.controller.dispose();
    _order.remove(key);
  }

  @override
  void didUpdateWidget(covariant AnimatedPresenceList oldWidget) {
    super.didUpdateWidget(oldWidget);
    final reduced = Motion.isReduced(context);
    final nextKeys = <Key>[];

    for (final child in widget.children) {
      final key = _keyOf(child);
      nextKeys.add(key);
      final entry = _entries[key];
      if (entry == null) {
        final controller = _createController(key);
        _entries[key] = _PresenceEntry(widget: child, controller: controller);
        if (reduced) {
          controller.value = 1;
        } else {
          controller.forward();
        }
      } else {
        entry.widget = child;
        if (entry.isExiting) {
          // Item kembali sebelum animasi keluarnya selesai: balikkan arah.
          entry.isExiting = false;
          entry.controller.forward();
        }
      }
    }

    final nextKeySet = nextKeys.toSet();
    for (final key in List<Key>.of(_order)) {
      if (nextKeySet.contains(key)) continue;
      final entry = _entries[key]!;
      if (reduced) {
        _removeEntry(key);
      } else if (!entry.isExiting) {
        entry.isExiting = true;
        entry.controller.reverse();
      }
    }

    _order = _mergeOrder(_order, nextKeys);
  }

  /// Menggabungkan urutan lama (termasuk item yang sedang keluar) dengan
  /// urutan baru: item yang keluar tetap berada tepat sebelum tetangga yang
  /// dulu mengikutinya, sehingga ia menghilang di tempatnya sendiri.
  List<Key> _mergeOrder(List<Key> previous, List<Key> next) {
    final nextKeySet = next.toSet();
    final exitingBefore = <Key, List<Key>>{};
    var pending = <Key>[];
    for (final key in previous) {
      if (!_entries.containsKey(key)) continue;
      if (nextKeySet.contains(key)) {
        if (pending.isNotEmpty) {
          exitingBefore[key] = pending;
          pending = <Key>[];
        }
      } else {
        pending.add(key);
      }
    }
    return [
      for (final key in next) ...[...?exitingBefore[key], key],
      ...pending,
    ];
  }

  @override
  void dispose() {
    for (final entry in _entries.values) {
      entry.controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final key in _order)
          KeyedSubtree(
            key: key,
            child: IgnorePointer(
              ignoring: _entries[key]!.isExiting,
              child: widget.transitionBuilder(
                context,
                _entries[key]!.controller,
                Padding(
                  padding: EdgeInsets.only(bottom: widget.itemSpacing),
                  child: _entries[key]!.widget,
                ),
                _entries[key]!.isExiting,
              ),
            ),
          ),
      ],
    );
  }
}

/// Menampilkan/menyembunyikan satu widget dengan animasi masuk dan keluar:
/// masuk dengan skala pegas (sedikit memantul), keluar menyusut sambil
/// memudar. Opsional, ukuran pada [axis] ikut menyusut/membesar sehingga
/// tata letak di sekitarnya bergeser mulus.
///
/// Berbeda dengan `if (visible) child`, widget tetap ada selama animasi
/// keluar berjalan sehingga hilangnya tidak tiba-tiba. Tanpa [axis],
/// ruangnya baru dilepas setelah animasi keluar selesai; cocok untuk elemen
/// yang melayang (mis. badge di dalam `Positioned`).
class AnimatedVisibility extends StatefulWidget {
  const AnimatedVisibility({
    super.key,
    required this.visible,
    required this.child,
    this.axis,
    this.alignment = Alignment.center,
    this.exitDuration = MotionDurations.short,
    this.minScale = 0.4,
  });

  final bool visible;
  final Widget child;
  final Axis? axis;
  final AlignmentGeometry alignment;
  final Duration exitDuration;
  final double minScale;

  @override
  State<AnimatedVisibility> createState() => _AnimatedVisibilityState();
}

class _AnimatedVisibilityState extends State<AnimatedVisibility>
    with SingleTickerProviderStateMixin {
  static final SpringCurve _popCurve = SpringCurve(MotionSprings.bouncy);

  late final AnimationController _controller = AnimationController(
    vsync: this,
    value: widget.visible ? 1 : 0,
    duration: _popCurve.settleDuration,
    reverseDuration: widget.exitDuration,
  );

  @override
  void didUpdateWidget(covariant AnimatedVisibility oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible == oldWidget.visible) return;
    if (Motion.isReduced(context)) {
      _controller.value = widget.visible ? 1 : 0;
    } else if (widget.visible) {
      _controller.forward();
    } else {
      _controller.reverse();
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
        if (_controller.isDismissed) return const SizedBox.shrink();
        final value = _controller.value;
        final entering = _controller.status.isForwardOrCompleted;

        // Masuk: pegas memantul untuk skala; opacity & ukuran selesai lebih
        // awal. Keluar: semuanya menyusut bersama dengan ease-in.
        final scale = entering
            ? _popCurve.transform(value)
            : MotionCurves.exitReversed.transform(value);
        final opacity = entering
            ? const Interval(0, 0.35).transform(value)
            : value;
        final extent = entering
            ? MotionCurves.enter.transform(
                const Interval(0, 0.5).transform(value),
              )
            : MotionCurves.exitReversed.transform(value);

        Widget result = Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Transform.scale(
            scale: widget.minScale + (1 - widget.minScale) * scale,
            child: child,
          ),
        );
        final axis = widget.axis;
        if (axis != null) {
          // Sumbu lain dibuat pas dengan anak (faktor 1) agar tidak ikut
          // melebar memenuhi constraint induk, mis. tinggi sebuah Row.
          result = Align(
            alignment: widget.alignment,
            widthFactor: axis == Axis.horizontal ? extent : 1,
            heightFactor: axis == Axis.vertical ? extent : 1,
            child: result,
          );
        }
        return IgnorePointer(ignoring: !widget.visible, child: result);
      },
    );
  }
}

/// `layoutBuilder` siap pakai untuk [AnimatedSwitcher].
abstract final class SwitcherLayouts {
  /// Ukuran switcher langsung mengikuti anak **terbaru**, sehingga
  /// `AnimatedSize` di luarnya bisa mulai ber-morph seketika. Anak lama tetap
  /// digambar di tempatnya (boleh meluap keluar) sampai animasi keluarnya
  /// selesai, dan state-nya tetap terjaga karena struktur widget setiap anak
  /// sama, baik saat masih terbaru maupun saat sedang keluar.
  ///
  /// [constrainWidth]: anak lama tetap memakai lebar switcher (mis. grid
  /// yang menghitung kolom dari lebar), bukan lebar alaminya.
  static AnimatedSwitcherLayoutBuilder sizeToCurrent({
    AlignmentGeometry alignment = Alignment.center,
    bool constrainWidth = false,
  }) {
    return (current, previous) {
      return Stack(
        alignment: alignment,
        clipBehavior: Clip.none,
        children: [
          for (final child in previous)
            Positioned.fill(
              key: child.key,
              child: OverflowBox(
                alignment: alignment,
                minWidth: constrainWidth ? null : 0,
                maxWidth: constrainWidth ? null : double.infinity,
                minHeight: 0,
                maxHeight: double.infinity,
                child: child,
              ),
            ),
          if (current != null)
            // Positioned tanpa offset = anak biasa yang menentukan ukuran
            // Stack; dipakai agar tipenya sama dengan anak lama di atas.
            Positioned(
              key: current.key,
              child: OverflowBox(
                alignment: alignment,
                fit: OverflowBoxFit.deferToChild,
                child: current,
              ),
            ),
        ],
      );
    };
  }
}
