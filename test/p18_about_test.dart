// 1.0.0: Settings → About (version + build, Telegram, GitHub, licenses), FA and EN.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/version.dart';
import 'package:neonagent/l10n/app_localizations.dart';
import 'package:neonagent/ui/settings/about_page.dart';
import 'package:neonagent/ui/theme.dart';

void main() {
  test('version constants match pubspec and the public links', () {
    expect(kAppVersion, '1.0.0');
    expect(kAppBuild, 16);
    expect(kTelegramUrl, 'https://t.me/neonappsupdate');
    expect(kGithubUrl, 'https://github.com/saeedBzdev/Neonagent');
  });

  for (final lang in ['en', 'fa']) {
    testWidgets('About screen ($lang)', (tester) async {
      final opened = <String>[];
      var ok = true;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          locale: Locale(lang),
          supportedLocales: L.supportedLocales,
          localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
          home: AboutPage(
            openUrl: (u) async {
              opened.add(u);
              return ok;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Neon Agent'), findsOneWidget);
      final v = tester.widget<Text>(find.byKey(const ValueKey('about-version'))).data!;
      expect(v, contains('1.0.0'));
      expect(v, contains('16'));
      expect(find.textContaining('@neonappsupdate'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('about-telegram')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('about-github')));
      await tester.pump();
      expect(opened, ['https://t.me/neonappsupdate', 'https://github.com/saeedBzdev/Neonagent']);
      ok = false; // nothing can open it: the link is copied, a toast says so
      await tester.tap(find.byKey(const ValueKey('about-github')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      await tester.tap(find.byKey(const ValueKey('about-licenses')));
      await tester.pumpAndSettle();
      expect(find.byType(LicensePage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
