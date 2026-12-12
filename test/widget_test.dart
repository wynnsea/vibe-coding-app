import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wynndiff/app.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
    'WynnDiff renders Home, Chat, Diff Sheet, Mode Picker, Sessions & Agent Hub on 412dp',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(child: WynnDiffApp(showSplash: false)),
      );
      await tester.pump(const Duration(milliseconds: 250));

      // Home Dashboard (dynamic greeting for Wayan)
      expect(find.textContaining('Selamat '), findsOneWidget);
      expect(find.text('Wayan'), findsOneWidget);
      expect(find.text('SESI HOST AKTIF'), findsOneWidget);
      expect(find.text('Quick Workspace'), findsOneWidget);

      await tester.drag(find.byType(ListView).first, const Offset(0, -240));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Continue Coding'), findsOneWidget);

      // Open Chat via unified purple Sparkle FAB (no duplicate Chat tab in pill, no bottom nav inside Chat!)
      await tester.tap(find.byIcon(Icons.auto_awesome_rounded).last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('Mulai sesi baru'), findsOneWidget);
      expect(find.byIcon(Icons.difference_outlined), findsNothing);

      // Open Mode & Model picker inside Chat
      await tester.tap(find.byIcon(Icons.auto_fix_high_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.text('Agent Mode & Model'), findsOneWidget);

      await tester.tap(find.text('Nemotron 3 Ultra 550B'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      // Open Session List Sheet
      await tester.tap(find.text('Sesi baru').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.text('Daftar Sesi'), findsOneWidget);

      await tester.tap(find.text('Sesi baru').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.text('Mulai sesi baru'), findsOneWidget);

      // Return to Home via Chat top-left back button -> bottom nav reappears
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // Open Repos tab via bottom nav
      await tester.tap(find.byIcon(Icons.folder_open_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Repositories'), findsOneWidget);

      // Open Diff tab via bottom nav
      await tester.tap(find.byIcon(Icons.difference_outlined));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Hubungkan repo dulu'), findsOneWidget);

      // Open Host tab -> open Terminal Logs inside Host
      await tester.tap(find.byIcon(Icons.dns_outlined));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      // Scroll lewat posisi scrollable, bukan drag: titik tengah layar bisa
      // jatuh di TextField multi-baris yang ikut menyerap gestur vertikal.
      final hostList = tester.state<ScrollableState>(
        find.byType(Scrollable).first,
      );
      while (find.text('Terminal Logs').evaluate().isEmpty &&
          hostList.position.pixels < hostList.position.maxScrollExtent) {
        hostList.position.jumpTo(
          (hostList.position.pixels + 300).clamp(
            0.0,
            hostList.position.maxScrollExtent,
          ),
        );
        await tester.pump();
      }
      await tester.ensureVisible(find.text('Terminal Logs'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('Terminal Logs'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.text('Belum ada log eksekusi'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // Back to Home and open Agent Hub via Active Host Session hero card
      await tester.tap(find.byIcon(Icons.home_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.text('SESI HOST AKTIF'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      expect(find.text('WynnDiff Agent'), findsOneWidget);
      expect(find.text('Halo, Wayan'), findsOneWidget);
      expect(find.text('How Can I help you?'), findsOneWidget);
    },
  );

  testWidgets(
    'Host disconnect shows banner in Chat, /fail triggers error bubble, and 360dp + textScale 1.3 + Reduce Motion has no overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(
          child: MediaQuery(
            data: MediaQueryData(
              size: Size(360, 780),
              textScaler: TextScaler.linear(1.3),
              disableAnimations: true,
            ),
            child: WynnDiffApp(showSplash: false),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('SESI HOST AKTIF'), findsOneWidget);

      // Switch to Host tab and disconnect
      await tester.tap(find.byIcon(Icons.dns_outlined));
      await tester.pump(const Duration(milliseconds: 100));
      // Scroll until the connection buttons sit in the upper half of the
      // screen, clear of the floating bottom nav bar.
      final listView = find.byType(ListView).first;
      final screenHeight = tester.view.physicalSize.height /
          tester.view.devicePixelRatio;
      for (var i = 0;
          i < 10 &&
              (find.text('Putuskan').evaluate().isEmpty ||
                  tester.getCenter(find.text('Putuskan')).dy >
                      screenHeight * 0.55);
          i++) {
        await tester.drag(listView, const Offset(0, -120));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Tes koneksi'), findsOneWidget);

      await tester.tap(find.text('Putuskan'));
      await tester.pump(const Duration(milliseconds: 100));

      // Open Chat via unified purple Sparkle FAB → disconnected banner & locked composer
      await tester.tap(find.byIcon(Icons.auto_awesome_rounded).last);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Host terputus · Sambungkan ulang'), findsOneWidget);

      // Reconnect from banner
      await tester.tap(find.text('Sambungkan'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1300));
      await tester.pump();
      expect(find.text('Host terputus · Sambungkan ulang'), findsNothing);

      // Chat already starts clean with empty state
      expect(find.text('Mulai sesi baru'), findsOneWidget);

      // Trigger /fail prompt error handling
      await tester.enterText(find.byType(TextField), '/fail test stream');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byIcon(Icons.stop_rounded), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 450));
      await tester.pump();

      expect(find.text('Gagal — ketuk untuk coba lagi'), findsOneWidget);
      expect(find.byIcon(Icons.send_rounded), findsOneWidget);
    },
  );

  testWidgets('SplashPage shows WynnDiff branding and transitions cleanly to Home', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: WynnDiffApp()));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('WynnDiff'), findsOneWidget);
    expect(find.text('AI Remote Coding Agent'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('SESI HOST AKTIF'), findsOneWidget);
  });
}
