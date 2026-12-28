// 1.0.0 design pass: one token system rendered Light / Dark / Black, theme
// choice and its persistence, contrast (WCAG AA), script-aware tracking,
// spring motion, and the main surfaces drawing in the Black theme.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/l10n/app_localizations.dart';
import 'package:neonagent/main.dart';
import 'package:neonagent/ui/chat_page.dart';
import 'package:neonagent/ui/composer.dart';
import 'package:neonagent/ui/motion.dart';
import 'package:neonagent/ui/permission_sheet.dart';
import 'package:neonagent/ui/settings/neon_auto_page.dart';
import 'package:neonagent/ui/settings_page.dart';
import 'package:neonagent/ui/theme.dart';

double _lum(Color c) {
  double f(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
}

double contrast(Color a, Color b) {
  final la = _lum(a), lb = _lum(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  const palettes = {'light': Palette.light, 'dark': Palette.darkGraphite, 'black': Palette.amoled};

  group('tokens', () {
    for (final MapEntry(key: name, value: p) in palettes.entries) {
      test('$name: every text / background pair meets WCAG AA (4.5:1)', () {
        final pairs = <String, (Color, Color)>{
          'text/bg': (p.text, p.bg),
          'text/surface': (p.text, p.surface),
          'text/surfaceHigh': (p.text, p.surfaceHigh),
          'muted/bg': (p.muted, p.bg),
          'muted/surface': (p.muted, p.surface),
          'muted/surfaceHigh': (p.muted, p.surfaceHigh),
          'accent/bg': (p.accent, p.bg),
          'accent/surface': (p.accent, p.surface),
          'accent/accentSoft': (p.accent, p.accentSoft),
          'onAccent/accent': (p.onAccent, p.accent),
          'onUserBubble/userBubble': (p.onUserBubble, p.userBubble),
          'text/accentSoft': (p.text, p.accentSoft),
          'error/bg': (p.error, p.bg),
          'error/surface': (p.error, p.surface),
          'warning/bg': (p.warning, p.bg),
          'warning/surface': (p.warning, p.surface),
          'success/bg': (p.success, p.bg),
          'success/surface': (p.success, p.surface),
          'onInverse/inverse': (p.onInverse, p.inverse),
        };
        for (final e in pairs.entries) {
          expect(contrast(e.value.$1, e.value.$2), greaterThanOrEqualTo(4.5), reason: '$name ${e.key}');
        }
      });
    }

    test('Black is true #000 with near-black surfaces and still-legible glass', () {
      const p = Palette.amoled;
      expect(p.bg, const Color(0xFF000000));
      expect(p.black, isTrue);
      expect(p.dark, isTrue);
      // Surfaces step up from black but stay near-black (OLED pixels mostly off).
      for (final c in [p.surface, p.surfaceHigh, p.line]) {
        expect(_lum(c), greaterThan(0));
        expect(_lum(c), lessThan(0.03));
      }
      expect(_lum(p.surface), lessThan(_lum(p.surfaceHigh)));
      // Chrome is translucent but thick: text drawn on it reads over any content.
      expect(p.chrome.a, inInclusiveRange(.75, .95));
      expect(contrast(p.text, Color.alphaBlend(p.chrome, Colors.white)), greaterThanOrEqualTo(4.5));
      // The dark (graphite) and light renderings are not black.
      expect(Palette.darkGraphite.black, isFalse);
      expect(Palette.darkGraphite.bg, isNot(const Color(0xFF000000)));
      expect(Palette.light.black, isFalse);
    });

    test('one accent: the user bubble, focus and primary are the same blue family', () {
      for (final p in palettes.values) {
        expect(HSLColor.fromColor(p.accent).hue, closeTo(HSLColor.fromColor(p.userBubble).hue, 8));
      }
      final t = buildTheme(Brightness.light);
      expect(t.colorScheme.primary, Palette.light.accent);
      expect(t.colorScheme.secondary, Palette.light.accent);
    });

    test('theme settings map to the right rendering', () {
      expect(themeFor('light', Brightness.dark).extension<Palette>()!.bg, Palette.light.bg);
      expect(themeFor('dark', Brightness.light).extension<Palette>()!.bg, Palette.darkGraphite.bg);
      expect(themeFor('black', Brightness.light).extension<Palette>()!.bg, const Color(0xFF000000));
      expect(themeFor('system', Brightness.dark).extension<Palette>()!.bg, Palette.darkGraphite.bg);
      expect(themeFor('system', Brightness.light).extension<Palette>()!.bg, Palette.light.bg);
      expect(darkThemeFor('black').extension<Palette>()!.black, isTrue);
      expect(darkThemeFor('dark').extension<Palette>()!.black, isFalse);
      expect(kThemeChoices, ['system', 'light', 'dark', 'black']);
      expect(normalizeThemeSetting('black'), 'black');
      expect(normalizeThemeSetting('amoled'), 'black');
      expect(normalizeThemeSetting(null), 'system');
    });

    test('type scale: tracking tightens as size grows; Persian (RTL) has none', () {
      final t = buildTheme(Brightness.light).textTheme;
      expect(t.headlineMedium!.letterSpacing!, lessThan(0));
      expect(t.titleLarge!.letterSpacing!, lessThan(0));
      expect(t.bodyLarge!.letterSpacing, 0);
      expect(t.bodySmall!.letterSpacing!, greaterThan(0));
      // Leading tracks size inversely.
      expect(t.headlineMedium!.height!, lessThan(t.bodyLarge!.height!));
      final fa = scriptTextTheme(t, TextDirection.rtl);
      for (final s in [fa.displaySmall, fa.headlineMedium, fa.titleLarge, fa.bodyLarge, fa.bodySmall, fa.labelSmall]) {
        expect(s!.letterSpacing, 0);
      }
      expect(scriptTextTheme(t, TextDirection.ltr), same(t));
      // Only the three bundled Vazirmatn weights.
      for (final s in [t.displaySmall, t.titleLarge, t.titleMedium, t.bodyLarge, t.labelLarge, t.bodySmall]) {
        expect([FontWeight.w400, FontWeight.w500, FontWeight.w700], contains(s!.fontWeight));
        expect(s.fontFamily, 'Vazirmatn');
      }
    });

    test('spring curves: critically damped settles without overshoot; momentum overshoots', () {
      const c = SpringCurve.critical;
      expect(c.transform(0), 0);
      expect(c.transform(1), 1);
      var prev = 0.0;
      for (var i = 1; i < 100; i++) {
        final v = c.transform(i / 100);
        expect(v, greaterThanOrEqualTo(prev));
        expect(v, lessThanOrEqualTo(1.0001));
        prev = v;
      }
      expect(c.transform(.99), closeTo(1, .01));
      final bounce = [for (var i = 1; i < 100; i++) SpringCurve.momentum.transform(i / 100)];
      expect(bounce.reduce(math.max), greaterThan(1));
    });
  });

  group('app', () {
    late AppState state;
    late String dir;
    setUpAll(() async {
      dir = Directory.systemTemp.createTempSync('na_p19').path;
      state = AppState(secrets: MemorySecretStore());
      await state.init(dir);
      state.settings.language = 'en';
      state.providers.add(ProviderConfig(name: 'Test', baseUrl: 'https://x.test/v1', model: 'm'));
    });

    Color canvas(WidgetTester tester, Type page) => Theme.of(tester.element(find.byType(page))).scaffoldBackgroundColor;

    testWidgets('Settings → Appearance offers Black; picking it applies at once and is saved', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      state.settings.theme = 'light';
      await tester.pumpWidget(NeonAgentApp(state: state, home: SettingsPage(state: state)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('settings-theme')), findsOneWidget);
      expect(find.text('Black'), findsOneWidget);
      expect(find.byKey(const ValueKey('settings-choice-note')), findsNothing);
      await tester.tap(find.text('Black'));
      await tester.pumpAndSettle();
      expect(state.settings.theme, 'black');
      expect(canvas(tester, SettingsPage), const Color(0xFF000000));
      expect(find.byKey(const ValueKey('settings-choice-note')), findsOneWidget);
      expect(find.textContaining('OLED'), findsOneWidget);

      // Saved: the stored settings record holds it, and it reloads as Black.
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
      await tester.pump();
      final stored = Hive.box<String>('config_enc').get('settings')!;
      expect(stored, contains('"theme":"black"'));
      expect(AppSettings.fromJson(state.settings.toJson()).theme, 'black');

      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(state.settings.theme, 'dark');
      expect(canvas(tester, SettingsPage), Palette.darkGraphite.bg);
      expect(tester.takeException(), isNull);
    });

    for (final theme in ['light', 'dark', 'black']) {
      for (final lang in ['en', 'fa']) {
        testWidgets('chat draws in $theme ($lang): floating glass bar, model pill, large title, glass composer', (tester) async {
          state.settings
            ..theme = theme
            ..language = lang;
          state.openChat(null);
          await tester.pumpWidget(NeonAgentApp(state: state));
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('model-button')), findsOneWidget);
          expect(find.byType(Composer), findsOneWidget);
          expect(find.byType(BackdropFilter), findsWidgets); // the composer's glass
          final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
          expect(scaffold.extendBodyBehindAppBar, isTrue);
          if (theme == 'black') expect(canvas(tester, ChatPage), const Color(0xFF000000));
          // Persian draws its titles without letter-spacing.
          if (lang == 'fa') {
            final t = Theme.of(tester.element(find.byType(ChatPage))).textTheme;
            expect(t.headlineMedium!.letterSpacing, 0);
          }
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('a chat with messages shows its title large at the top of the scroll', (tester) async {
      state.settings
        ..theme = 'black'
        ..language = 'en';
      await tester.runAsync(
        () => state.restoreChat(Chat(id: 'p19', title: 'Trip plan', messages: [ChatMessage(role: 'user', content: 'hello there')])),
      );
      state.openChat('p19');
      await tester.pumpWidget(NeonAgentApp(state: state));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chat-large-title')), findsOneWidget);
      expect(find.text('Trip plan'), findsOneWidget);
      expect(find.text('hello there'), findsOneWidget);
      state.openChat(null);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Neon Auto settings draw in Black with grouped rows and usage meters', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      final s = state;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark, black: true),
          locale: const Locale('fa'),
          supportedLocales: L.supportedLocales,
          localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
          home: NeonAutoPage(state: s),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('neon-auto-list')), findsOneWidget);
      // flm has a daily cap: its row shows today's use against it.
      await tester.scrollUntilVisible(find.byKey(const ValueKey('auto-meter-flm')), 200);
      expect(find.byKey(const ValueKey('auto-meter-flm')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('approval sheet: title, summary rows with the site, risk callout, two pill buttons', (tester) async {
    final call = ToolCallRec(id: 'b', name: 'browser_submit', args: '{"url":"https://raja.ir/pay","ref":"7"}');
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark, black: true),
        locale: const Locale('en'),
        supportedLocales: L.supportedLocales,
        localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
        home: Scaffold(body: PermissionSheet(call: call, highRisk: true)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('perm-risk-callout')), findsOneWidget);
    expect(find.text('Site'), findsOneWidget);
    expect(find.text('raja.ir'), findsOneWidget);
    expect(find.byKey(const ValueKey('perm-deny')), findsOneWidget);
    expect(find.byKey(const ValueKey('perm-args')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
