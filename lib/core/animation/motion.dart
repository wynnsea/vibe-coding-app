import 'package:material_ui/material_ui.dart';

/// Token durasi gerak aplikasi (rentang 200–600 ms sesuai panduan desain).
abstract final class MotionDurations {
  /// Hanya untuk cross-fade singkat saat gerak dikurangi.
  static const Duration fade = Duration(milliseconds: 150);
  static const Duration short = Duration(milliseconds: 200);
  static const Duration medium = Duration(milliseconds: 300);
  static const Duration long = Duration(milliseconds: 450);
  static const Duration extraLong = Duration(milliseconds: 600);
}

/// Kurva standar. Gerak masuk memakai `easeOutCubic` (cepat lalu melambat),
/// gerak keluar memakai `easeInCubic` (diam lalu berakselerasi pergi).
abstract final class MotionCurves {
  static const Curve enter = Curves.easeOutCubic;
  static const Curve exit = Curves.easeInCubic;
  static const Curve inOut = Curves.easeInOutCubic;

  /// [exit] untuk animasi yang diputar mundur (1 → 0), mis.
  /// `AnimatedSwitcher.switchOutCurve`: kurva dibalik agar dalam arah waktu
  /// gerak keluarnya tetap pelan di awal lalu berakselerasi.
  static const Curve exitReversed = FlippedCurve(exit);
}

/// Preset pegas. Durasi di sini adalah durasi *perseptual*
/// ([SpringDescription.withDurationAndBounce]); `bounce` 0 berarti tanpa
/// pantulan, makin besar makin memantul.
abstract final class MotionSprings {
  /// Saat jari menekan: cepat dan tanpa pantulan.
  static final SpringDescription press =
      SpringDescription.withDurationAndBounce(
        duration: const Duration(milliseconds: 200),
      );

  /// Saat jari dilepas: kembali dengan sedikit pantulan.
  static final SpringDescription release =
      SpringDescription.withDurationAndBounce(
        duration: const Duration(milliseconds: 450),
        bounce: 0.35,
      );

  /// Umpan balik kecil yang harus terasa responsif (knob switch, ikon tab).
  static final SpringDescription snappy =
      SpringDescription.withDurationAndBounce(
        duration: const Duration(milliseconds: 320),
        bounce: 0.25,
      );

  /// Morph dan elemen yang "muncul" (badge, tombol).
  static final SpringDescription bouncy =
      SpringDescription.withDurationAndBounce(
        duration: const Duration(milliseconds: 450),
        bounce: 0.3,
      );

  /// Perubahan ukuran/posisi besar: tanpa pantulan agar tidak mengganggu.
  static final SpringDescription smooth =
      SpringDescription.withDurationAndBounce(
        duration: const Duration(milliseconds: 450),
      );

  /// Gulungan digit angka.
  static final SpringDescription digit =
      SpringDescription.withDurationAndBounce(
        duration: const Duration(milliseconds: 550),
        bounce: 0.15,
      );

  /// Tepi depan indikator tab: bergerak lebih dulu…
  static final SpringDescription indicatorLead =
      SpringDescription.withDurationAndBounce(
        duration: const Duration(milliseconds: 300),
        bounce: 0.2,
      );

  /// …tepi belakang menyusul lebih lambat sehingga pill meregang seperti cairan.
  static final SpringDescription indicatorTrail =
      SpringDescription.withDurationAndBounce(
        duration: const Duration(milliseconds: 550),
        bounce: 0.1,
      );
}

/// Kebijakan reduced motion yang dipakai seluruh komponen animasi.
///
/// Sumber kebenarannya adalah [MediaQueryData.disableAnimations], yang di
/// aplikasi ini bernilai `true` bila pengaturan aksesibilitas sistem aktif
/// **atau** pengguna menyalakan "Kurangi animasi" di tab Host
/// (lihat `ReducedMotionScope`).
///
/// Saat gerak dikurangi:
/// * gerak spasial (geser, skala, putar, pegas, gulung angka, stagger,
///   hero, perubahan ukuran) langsung lompat ke kondisi akhir;
/// * cross-fade opacity/warna tetap ada tetapi dipersingkat, agar perubahan
///   konten tidak terasa seperti kedipan.
abstract final class Motion {
  static bool isReduced(BuildContext context) {
    return MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  }

  /// Durasi untuk gerak spasial: nol saat gerak dikurangi.
  static Duration duration(BuildContext context, Duration normal) {
    return isReduced(context) ? Duration.zero : normal;
  }

  /// Durasi untuk `AnimatedSize`. `AnimatedSize` ber-durasi nol melempar
  /// error saat ukurannya berubah, jadi saat gerak dikurangi dipakai durasi
  /// sangat singkat yang selesai di frame berikutnya.
  static Duration sizeDuration(BuildContext context, Duration normal) {
    return isReduced(context) ? const Duration(milliseconds: 1) : normal;
  }

  /// Durasi untuk cross-fade: dipersingkat (bukan dihapus) saat gerak dikurangi.
  static Duration fadeDuration(BuildContext context, Duration normal) {
    if (!isReduced(context)) return normal;
    return normal < MotionDurations.fade ? normal : MotionDurations.fade;
  }
}
