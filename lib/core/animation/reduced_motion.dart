import 'package:material_ui/material_ui.dart';

import 'motion.dart';

/// Informasi asal preferensi reduced motion, untuk UI Pengaturan.
class MotionPreferences extends InheritedWidget {
  const MotionPreferences({
    super.key,
    required this.systemReduced,
    required this.userReduced,
    required super.child,
  });

  /// Pengaturan aksesibilitas OS (mis. Android "Hapus animasi",
  /// iOS "Kurangi Gerakan").
  final bool systemReduced;

  /// Pilihan "Kurangi animasi" di dalam aplikasi.
  final bool userReduced;

  bool get reduced => systemReduced || userReduced;

  static MotionPreferences? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<MotionPreferences>();
  }

  @override
  bool updateShouldNotify(MotionPreferences oldWidget) {
    return systemReduced != oldWidget.systemReduced ||
        userReduced != oldWidget.userReduced;
  }
}

/// Menggabungkan pengaturan sistem dengan pilihan di aplikasi lalu
/// menerbitkannya ulang lewat [MediaQueryData.disableAnimations].
///
/// Dipasang di `MaterialApp.builder` sehingga berlaku untuk semua route,
/// dan setiap widget yang sudah memeriksa `MediaQuery.disableAnimationsOf`
/// (atau [Motion.isReduced]) otomatis ikut patuh, termasuk widget lama di
/// `motion_widgets.dart`.
class ReducedMotionScope extends StatelessWidget {
  const ReducedMotionScope({
    super.key,
    required this.userReduced,
    required this.child,
  });

  final bool userReduced;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final systemReduced = mediaQuery.disableAnimations;

    return MotionPreferences(
      systemReduced: systemReduced,
      userReduced: userReduced,
      child: MediaQuery(
        data: mediaQuery.copyWith(
          disableAnimations: systemReduced || userReduced,
        ),
        child: child,
      ),
    );
  }
}

/// Membungkus transisi halaman bawaan platform: perilaku normal tidak
/// berubah, tetapi saat gerak dikurangi transisinya menjadi fade saja.
///
/// iOS/macOS tetap memakai transisi Cupertino karena transisi itu membawa
/// gestur usap-kembali, dan iOS sendiri tetap menggeser halaman navigasi
/// walau "Kurangi Gerakan" aktif.
class MotionAwarePageTransitionsBuilder extends PageTransitionsBuilder {
  const MotionAwarePageTransitionsBuilder(
    this.base, {
    this.keepWhenReduced = false,
  });

  final PageTransitionsBuilder base;
  final bool keepWhenReduced;

  /// Tema transisi yang membungkus semua builder default platform.
  static PageTransitionsTheme theme() {
    final defaults = const PageTransitionsTheme().builders;
    return PageTransitionsTheme(
      builders: <TargetPlatform, PageTransitionsBuilder>{
        for (final MapEntry(:key, :value) in defaults.entries)
          key: MotionAwarePageTransitionsBuilder(
            value,
            keepWhenReduced:
                key == TargetPlatform.iOS || key == TargetPlatform.macOS,
          ),
      },
    );
  }

  @override
  Duration get transitionDuration => base.transitionDuration;

  @override
  Duration get reverseTransitionDuration => base.reverseTransitionDuration;

  @override
  DelegatedTransitionBuilder? get delegatedTransition {
    final delegated = base.delegatedTransition;
    if (delegated == null || keepWhenReduced) return delegated;
    return (context, animation, secondaryAnimation, allowSnapshotting, child) {
      if (Motion.isReduced(context)) return child;
      return delegated(
        context,
        animation,
        secondaryAnimation,
        allowSnapshotting,
        child,
      );
    };
  }

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (!keepWhenReduced && Motion.isReduced(context)) {
      return FadeTransition(opacity: animation, child: child);
    }
    return base.buildTransitions(
      route,
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }
}
