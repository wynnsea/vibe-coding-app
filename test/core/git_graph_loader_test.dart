import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wynndiff/core/theme/app_theme.dart';
import 'package:wynndiff/core/widgets/git_graph_loader.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('GitGraphLoader renders cleanly in Light and Dark themes', (
    tester,
  ) async {
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GitGraphLoader(
                    caption: 'Memuat daftar project...',
                  ),
                  SizedBox(height: 16),
                  SizedBox(
                    width: 240,
                    child: GitGraphLoader(
                      height: 52,
                      compact: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Memuat daftar project...'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('GitGraphLoader pauses animation and disposes cleanly with Reduce Motion', (
    tester,
  ) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: const Scaffold(
            body: Center(
              child: GitGraphLoader(caption: 'Reduced motion mode'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Reduced motion mode'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Replace widget tree to verify clean ticker disposal
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
    'GitGraphRefreshView triggers onRefresh on downward pull and completes merge',
    (tester) async {
      var refreshCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: GitGraphRefreshView(
              mainBranch: 'main',
              topBranch: 'feat/agent',
              bottomBranch: 'feat/diff',
              onRefresh: () async {
                refreshCount++;
                await Future<void>.delayed(const Duration(milliseconds: 40));
              },
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: 8,
                itemBuilder: (context, index) => ListTile(
                  title: Text('Item $index'),
                ),
              ),
            ),
          ),
        ),
      );

      // Drag downward enough to cross triggerDistance (74)
      await tester.drag(find.byType(ListView), const Offset(0, 220));
      await tester.pump();
      expect(refreshCount, 1);

      // Pump through refresh + minSpin + merge + collapse
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
    },
  );
}
