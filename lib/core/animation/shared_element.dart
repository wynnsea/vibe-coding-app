import 'package:material_ui/material_ui.dart';

import 'motion.dart';

/// Elemen yang "terbang" dari satu halaman ke halaman lain (shared element
/// transition), dibangun di atas [Hero]:
///
/// * lintasannya melengkung ([MaterialRectArcTween]) seperti gerak benda
///   nyata, kecuali [arc] dimatikan;
/// * ikut bergerak saat gestur usap-kembali iOS;
/// * dimatikan saat gerak dikurangi, sehingga elemen tidak terbang dan
///   halaman cukup berganti dengan fade.
///
/// [tag] wajib unik di dalam satu halaman. Elemen di tab `IndexedStack` yang
/// sedang tersembunyi harus dibungkus `HeroMode(enabled: false)` (lihat
/// `AppShellPage`).
class SharedElement extends StatelessWidget {
  const SharedElement({
    super.key,
    required this.tag,
    required this.child,
    this.flightShuttleBuilder,
    this.arc = true,
  });

  final Object tag;
  final Widget child;

  /// Tampilan elemen selama terbang. Default: tampilan halaman tujuan.
  /// Lihat [SharedElementShuttles].
  final HeroFlightShuttleBuilder? flightShuttleBuilder;
  final bool arc;

  @override
  Widget build(BuildContext context) {
    return HeroMode(
      enabled: !Motion.isReduced(context),
      child: Hero(
        tag: tag,
        createRectTween: arc ? _arcTween : null,
        flightShuttleBuilder: flightShuttleBuilder,
        transitionOnUserGestures: true,
        child: child,
      ),
    );
  }

  static RectTween _arcTween(Rect? begin, Rect? end) {
    return MaterialRectArcTween(begin: begin, end: end);
  }
}

/// Kumpulan [HeroFlightShuttleBuilder] siap pakai.
abstract final class SharedElementShuttles {
  /// Melarutkan tampilan asal ke tampilan tujuan selama terbang.
  ///
  /// Kedua sisi digambar pada ukuran aslinya lalu diskalakan agar muat di
  /// kotak yang sedang terbang, sehingga perbedaan ukuran font, warna, atau
  /// bentuk berubah mulus (mis. judul kecil di kartu → judul besar di halaman
  /// detail). Selalu ada satu sisi yang tampil penuh, jadi elemen tidak
  /// pernah tampak transparan di tengah jalan.
  static Widget crossFade(
    BuildContext flightContext,
    Animation<double> animation,
    HeroFlightDirection flightDirection,
    BuildContext fromHeroContext,
    BuildContext toHeroContext,
  ) {
    // `animation` milik route yang di-push: 0 → 1 saat push, 1 → 0 saat pop.
    // Jadi pada nilai 0 yang tampil adalah hero milik halaman bawah.
    final pushed = flightDirection == HeroFlightDirection.push;
    final lower = _fitted(pushed ? fromHeroContext : toHeroContext);
    final upper = _fitted(pushed ? toHeroContext : fromHeroContext);

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        fit: StackFit.expand,
        children: [
          FadeTransition(
            opacity: animation.drive(
              Tween<double>(
                begin: 1,
                end: 0,
              ).chain(CurveTween(curve: const Interval(0.4, 1))),
            ),
            child: lower,
          ),
          FadeTransition(
            opacity: animation.drive(CurveTween(curve: const Interval(0, 0.6))),
            child: upper,
          ),
        ],
      ),
    );
  }

  static Widget _fitted(BuildContext heroContext) {
    final hero = heroContext.widget as Hero;
    // Ukuran asli hero dibaca sekali saat penerbangan dimulai (di luar fase
    // layout), ketika kedua halaman sudah selesai di-layout.
    final renderObject = heroContext.findRenderObject();
    final size = renderObject is RenderBox && renderObject.hasSize
        ? renderObject.size
        : null;
    return FittedBox(
      fit: BoxFit.contain,
      alignment: AlignmentDirectional.topStart,
      child: size == null
          ? hero.child
          : SizedBox.fromSize(size: size, child: hero.child),
    );
  }
}

/// Mematikan [SharedElement] di dalam [child] selama [animation] berjalan
/// mundur, mis. konten lama yang sedang keluar dari `AnimatedSwitcher`.
///
/// Tanpa ini, berpindah A → B → A dengan cepat membuat konten A lama (masih
/// memudar) dan A baru sama-sama memuat tag yang sama, sehingga navigasi
/// berikutnya menemukan Hero ganda.
class ExitingHeroGuard extends AnimatedWidget {
  const ExitingHeroGuard({
    super.key,
    required Animation<double> animation,
    required this.child,
  }) : super(listenable: animation);

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final animation = listenable as Animation<double>;
    return HeroMode(
      enabled: animation.status.isForwardOrCompleted,
      child: child,
    );
  }
}
