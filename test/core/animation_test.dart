import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wynndiff/app.dart';
import 'package:wynndiff/core/animation/animation.dart';
import 'package:wynndiff/core/theme/theme_mode_provider.dart';
import 'package:wynndiff/features/agent_chat/presentation/widgets/rolling_token_count.dart';

/// Lingkungan minimal untuk widget animasi: arah teks + preferensi gerak.
Widget _host(Widget child, {bool reduced = false}) {
  return MediaQuery(
    data: MediaQueryData(disableAnimations: reduced),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: child),
    ),
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('RollingNumber', () {
    testWidgets('digit bergulung, kolom yang hilang keluar setelah animasi', (
      tester,
    ) async {
      Widget number(num value, {bool reduced = false}) => _host(
        RollingNumber(value: value, groupSeparator: '.'),
        reduced: reduced,
      );

      await tester.pumpWidget(number(1200));
      expect(find.bySemanticsLabel('1.200'), findsOneWidget);
      expect(find.text('9'), findsNothing);

      await tester.pumpWidget(number(950));
      expect(find.bySemanticsLabel('950'), findsOneWidget);
      // Sedang bergulung: strip digit 9 0 1 … 9 0 ikut digambar.
      expect(find.text('9'), findsWidgets);
      // Pemisah ribuan masih ada selama animasi keluarnya.
      expect(find.text('.'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      expect(find.text('.'), findsNothing);
      expect(find.text('9'), findsOneWidget);
    });

    testWidgets('reduced motion: angka langsung berganti tanpa gulungan', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const RollingNumber(value: 1200, groupSeparator: '.'),
          reduced: true,
        ),
      );
      await tester.pumpWidget(
        _host(
          const RollingNumber(value: 950, groupSeparator: '.'),
          reduced: true,
        ),
      );
      await tester.pump();
      expect(find.text('9'), findsOneWidget);
      expect(find.text('.'), findsNothing);
    });

    test('format memakai pemisah ribuan dan desimal', () {
      expect(RollingNumber.format(258750, groupSeparator: '.'), '258.750');
      expect(RollingNumber.format(172.5, fractionDigits: 1), '172.5');
      expect(
        const RollingNumber(value: 3, prefix: 'Level ').displayText,
        'Level 3',
      );
    });
  });

  group('SpringBuilder', () {
    testWidgets('bergerak bertahap ke target, langsung saat reduced', (
      tester,
    ) async {
      late double seen;
      Widget spring(double value, {bool reduced = false}) => _host(
        SpringBuilder(
          value: value,
          spring: MotionSprings.snappy,
          builder: (context, v, _) {
            seen = v;
            return const SizedBox();
          },
        ),
        reduced: reduced,
      );

      await tester.pumpWidget(spring(0));
      await tester.pumpWidget(spring(100));
      await tester.pump(const Duration(milliseconds: 60));
      expect(seen, greaterThan(0));
      expect(seen, lessThan(100));
      await tester.pump(const Duration(seconds: 2));
      expect(seen, 100);

      await tester.pumpWidget(spring(20, reduced: true));
      expect(seen, 20);
    });
  });

  group('StaggerScope', () {
    testWidgets('item masuk berurutan sesuai indeks', (tester) async {
      final progress = <int, double>{};
      Widget scope({bool reduced = false}) => _host(
        StaggerScope(
          interval: const Duration(milliseconds: 100),
          itemDuration: const Duration(milliseconds: 200),
          child: Column(
            children: [
              for (var i = 0; i < 4; i++)
                StaggerBuilder(
                  index: i,
                  builder: (context, p, _) {
                    progress[i] = p;
                    return const SizedBox(height: 10);
                  },
                ),
            ],
          ),
        ),
        reduced: reduced,
      );

      await tester.pumpWidget(scope());
      await tester.pump(const Duration(milliseconds: 150));
      expect(progress[0], greaterThan(progress[1]!));
      expect(progress[1], greaterThan(0));
      expect(progress[3], 0);

      await tester.pump(const Duration(seconds: 1));
      expect(progress.values, everyElement(1.0));
    });

    testWidgets('reduced motion: semua item langsung tampil', (tester) async {
      double? first;
      await tester.pumpWidget(
        _host(
          StaggerScope(
            child: StaggerBuilder(
              index: 5,
              builder: (context, p, _) {
                first = p;
                return const SizedBox();
              },
            ),
          ),
          reduced: true,
        ),
      );
      expect(first, 1);
    });
  });

  group('AnimatedPresenceList', () {
    Widget list(List<String> ids, {bool reduced = false}) => _host(
      AnimatedPresenceList(
        children: [for (final id in ids) Text(id, key: ValueKey(id))],
      ),
      reduced: reduced,
    );

    testWidgets('item yang dihapus keluar di tempatnya, lalu dibuang', (
      tester,
    ) async {
      await tester.pumpWidget(list(['a', 'b', 'c']));
      await tester.pumpWidget(list(['a', 'c']));

      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('b'), findsOneWidget);
      final aY = tester.getTopLeft(find.text('a')).dy;
      final bY = tester.getTopLeft(find.text('b')).dy;
      final cY = tester.getTopLeft(find.text('c')).dy;
      expect(bY, greaterThan(aY));
      expect(cY, greaterThan(bY));

      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('b'), findsNothing);
    });

    testWidgets('item yang kembali sebelum selesai keluar dipulihkan', (
      tester,
    ) async {
      await tester.pumpWidget(list(['a', 'b']));
      await tester.pumpWidget(list(['a']));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(list(['a', 'b']));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('b'), findsOneWidget);
    });

    testWidgets('reduced motion: item langsung hilang', (tester) async {
      await tester.pumpWidget(list(['a', 'b'], reduced: true));
      await tester.pumpWidget(list(['a'], reduced: true));
      expect(find.text('b'), findsNothing);
    });
  });

  group('MorphButton', () {
    testWidgets('pill ber-morph menjadi lingkaran dan hanya aktif saat idle', (
      tester,
    ) async {
      var taps = 0;
      Widget button(MorphButtonStatus status) => MaterialApp(
        home: Scaffold(
          body: Center(
            child: MorphButton(
              label: 'Tes Koneksi',
              status: status,
              onPressed: () => taps++,
            ),
          ),
        ),
      );
      Size buttonSize() => tester.getSize(
        find.descendant(
          of: find.byType(MorphButton),
          matching: find.byType(AnimatedSize),
        ),
      );

      await tester.pumpWidget(button(MorphButtonStatus.idle));
      final idleSize = buttonSize();
      expect(idleSize.width, greaterThan(idleSize.height));
      await tester.tap(find.text('Tes Koneksi'));
      expect(taps, 1);

      await tester.pumpWidget(button(MorphButtonStatus.loading));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      // Lebar sedang menyusut menuju lingkaran.
      expect(buttonSize().width, lessThan(idleSize.width));

      await tester.pump(const Duration(seconds: 1));
      expect(buttonSize().width, buttonSize().height);
      await tester.tap(find.byType(MorphButton), warnIfMissed: false);
      expect(taps, 1);

      await tester.pumpWidget(button(MorphButtonStatus.success));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      expect(find.bySemanticsLabel('Tes Koneksi berhasil'), findsOneWidget);
    });
  });

  group('SharedElement', () {
    Widget app({required bool reduced}) {
      return MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: GestureDetector(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const Scaffold(
                        body: Align(
                          alignment: Alignment.bottomRight,
                          child: SharedElement(
                            tag: 'kotak',
                            child: SizedBox(
                              key: Key('tujuan'),
                              width: 200,
                              height: 200,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  child: const SharedElement(
                    tag: 'kotak',
                    child: SizedBox(
                      key: Key('asal'),
                      width: 50,
                      height: 50,
                      child: ColoredBox(color: Color(0xFF1C1C1E)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('elemen terbang dan berubah ukuran di antara halaman', (
      tester,
    ) async {
      await tester.pumpWidget(app(reduced: false));
      await tester.tap(find.byKey(const Key('asal')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final size = tester.getSize(find.byKey(const Key('tujuan')));
      expect(size.width, greaterThan(50));
      expect(size.width, lessThan(200));
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('reduced motion: tidak ada elemen yang terbang', (
      tester,
    ) async {
      await tester.pumpWidget(app(reduced: true));
      await tester.tap(find.byKey(const Key('asal')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.getSize(find.byKey(const Key('tujuan'))).width, 200);
      await tester.pump(const Duration(seconds: 1));
    });
  });

  group('ShapeMorphButton', () {
    Widget button({required bool squared, bool reduced = false}) => _host(
      ShapeMorphButton(
        squared: squared,
        icon: squared ? Icons.stop_rounded : Icons.send_rounded,
        decoration: const BoxDecoration(color: Color(0xFF7E52FF)),
      ),
      reduced: reduced,
    );

    double radius(WidgetTester tester) {
      final container = tester.widget<AnimatedContainer>(
        find.descendant(
          of: find.byType(ShapeMorphButton),
          matching: find.byType(AnimatedContainer),
        ),
      );
      final decoration = container.decoration! as BoxDecoration;
      return (decoration.borderRadius! as BorderRadius).topLeft.x;
    }

    testWidgets('lingkaran ber-morph ke kotak membulat dengan pegas', (
      tester,
    ) async {
      await tester.pumpWidget(button(squared: false));
      expect(radius(tester), 21);
      expect(find.byIcon(Icons.send_rounded), findsOneWidget);

      await tester.pumpWidget(button(squared: true));
      await tester.pump(const Duration(milliseconds: 60));
      expect(radius(tester), lessThan(21));
      expect(radius(tester), greaterThan(13));
      // Ikon lama masih berputar keluar saat ikon baru masuk.
      expect(find.byIcon(Icons.send_rounded), findsOneWidget);
      expect(find.byIcon(Icons.stop_rounded), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      expect(radius(tester), 13);
      expect(find.byIcon(Icons.send_rounded), findsNothing);
    });

    testWidgets('reduced motion: bentuk langsung berganti', (tester) async {
      await tester.pumpWidget(button(squared: false, reduced: true));
      await tester.pumpWidget(button(squared: true, reduced: true));
      expect(radius(tester), 13);
      await tester.pump(const Duration(seconds: 1));
    });
  });

  group('AnimatedVisibility', () {
    Widget visibility(bool visible, {bool reduced = false}) => _host(
      AnimatedVisibility(
        visible: visible,
        axis: Axis.vertical,
        child: const SizedBox(width: 40, height: 40, child: Text('banner')),
      ),
      reduced: reduced,
    );

    testWidgets('keluar dengan animasi, lalu ruangnya dilepas', (tester) async {
      await tester.pumpWidget(visibility(true));
      expect(tester.getSize(find.byType(AnimatedVisibility)).height, 40);

      await tester.pumpWidget(visibility(false));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('banner'), findsOneWidget);
      final mid = tester.getSize(find.byType(AnimatedVisibility)).height;
      expect(mid, inExclusiveRange(0, 40));

      await tester.pump(const Duration(seconds: 1));
      expect(find.text('banner'), findsNothing);
    });

    testWidgets('reduced motion: langsung hilang', (tester) async {
      await tester.pumpWidget(visibility(true, reduced: true));
      await tester.pumpWidget(visibility(false, reduced: true));
      await tester.pump();
      expect(find.text('banner'), findsNothing);
    });
  });

  group('RollingTokenCount', () {
    testWidgets('format sama dengan formatTokenCount dan ikut bergulung', (
      tester,
    ) async {
      await tester.pumpWidget(_host(const RollingTokenCount(count: 840)));
      expect(find.bySemanticsLabel('840'), findsOneWidget);

      await tester.pumpWidget(
        _host(const RollingTokenCount(count: 12400, suffix: ' token')),
      );
      expect(find.bySemanticsLabel('12.4K token'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));

      await tester.pumpWidget(_host(const RollingTokenCount(count: 1250000)));
      expect(find.bySemanticsLabel('1.3M'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
    });
  });

  group('Reduced motion', () {
    testWidgets('ReducedMotionScope menggabungkan setelan OS & pilihan app', (
      tester,
    ) async {
      late bool disabled;
      late MotionPreferences prefs;
      Widget scope({required bool system, required bool user}) => MediaQuery(
        data: MediaQueryData(disableAnimations: system),
        child: ReducedMotionScope(
          userReduced: user,
          child: Builder(
            builder: (context) {
              disabled = MediaQuery.disableAnimationsOf(context);
              prefs = MotionPreferences.maybeOf(context)!;
              return const SizedBox();
            },
          ),
        ),
      );

      await tester.pumpWidget(scope(system: false, user: false));
      expect(disabled, isFalse);

      await tester.pumpWidget(scope(system: false, user: true));
      expect(disabled, isTrue);
      expect(prefs.userReduced, isTrue);

      await tester.pumpWidget(scope(system: true, user: false));
      expect(disabled, isTrue);
      expect(prefs.systemReduced, isTrue);
    });

    testWidgets('toggle "Kurangi animasi" mematikan animasi di seluruh app', (
      tester,
    ) async {
      await tester.pumpWidget(
        const ProviderScope(child: WynnDiffApp(showSplash: false)),
      );
      await tester.pump(const Duration(milliseconds: 250));

      final context = tester.element(find.byType(Scaffold).first);
      expect(MediaQuery.disableAnimationsOf(context), isFalse);

      ProviderScope.containerOf(context)
          .read(reduceMotionProvider.notifier)
          .setReduceMotion(true);
      await tester.pump();
      expect(
        MediaQuery.disableAnimationsOf(
          tester.element(find.byType(Scaffold).first),
        ),
        isTrue,
      );
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
