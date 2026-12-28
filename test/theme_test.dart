import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/main.dart';
import 'package:neonagent/ui/chat_page.dart';
import 'package:neonagent/ui/theme.dart';

void main() {
  test('new installs follow the system theme', () {
    expect(AppSettings().theme, 'system');
    expect(AppSettings.fromJson({}).theme, 'system');
  });

  test('saved themes from 0.1.0–0.1.3 migrate: neon → system, amoled → black, light stays', () {
    expect(AppSettings.fromJson({'theme': 'neon'}).theme, 'system');
    expect(AppSettings.fromJson({'theme': 'amoled'}).theme, 'black');
    expect(AppSettings.fromJson({'theme': 'black'}).theme, 'black');
    expect(AppSettings.fromJson({'theme': 'light'}).theme, 'light');
    expect(AppSettings.fromJson({'theme': 'dark'}).theme, 'dark');
    expect(AppSettings.fromJson({'theme': 'system'}).theme, 'system');
    expect(AppSettings.fromJson({'theme': 'something-else'}).theme, 'system');
  });

  test('theme setting maps to ThemeMode', () {
    expect(themeModeOf('system'), ThemeMode.system);
    expect(themeModeOf('light'), ThemeMode.light);
    expect(themeModeOf('dark'), ThemeMode.dark);
    expect(themeModeOf('black'), ThemeMode.dark);
  });

  test('light canvas is near-white, dark is graphite, black is true #000', () {
    expect(buildTheme(Brightness.light).scaffoldBackgroundColor, const Color(0xFFFAFAFC));
    expect(buildTheme(Brightness.dark).scaffoldBackgroundColor, const Color(0xFF121316));
    expect(buildTheme(Brightness.dark, black: true).scaffoldBackgroundColor, const Color(0xFF000000));
    expect(buildTheme(Brightness.light).extension<Palette>()!.dark, isFalse);
    expect(buildTheme(Brightness.dark).extension<Palette>()!.dark, isTrue);
  });

  group('app', () {
    late AppState state;
    setUpAll(() async {
      state = AppState(secrets: MemorySecretStore());
      await state.init(Directory.systemTemp.createTempSync('na_theme').path);
      state.settings.language = 'en';
    });

    Color canvas(WidgetTester tester) => Theme.of(tester.element(find.byType(ChatPage))).scaffoldBackgroundColor;

    testWidgets('System follows the phone: light in light mode, graphite in dark mode', (tester) async {
      state.settings.theme = 'system';
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpWidget(NeonAgentApp(state: state));
      await tester.pumpAndSettle();
      expect(canvas(tester), const Color(0xFFFAFAFC));

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      expect(canvas(tester), const Color(0xFF121316));
    });

    testWidgets('manual Light / Dark / Black override the phone', (tester) async {
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      state.settings.theme = 'light';
      await tester.pumpWidget(NeonAgentApp(state: state));
      await tester.pumpAndSettle();
      expect(canvas(tester), const Color(0xFFFAFAFC));

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      state.settings.theme = 'dark';
      state.saveSettings();
      await tester.pumpAndSettle();
      expect(canvas(tester), const Color(0xFF121316));

      state.settings.theme = 'black';
      state.saveSettings();
      await tester.pumpAndSettle();
      expect(canvas(tester), const Color(0xFF000000));
      state.settings.theme = 'system';
    });

    testWidgets('empty chat shows the greeting and suggestion chips', (tester) async {
      state.providers.add(ProviderConfig(name: 'Test', baseUrl: 'https://x.test/v1', model: 'm'));
      await tester.pumpWidget(NeonAgentApp(state: state));
      await tester.pumpAndSettle();
      expect(find.text('Hi! What can I do for you?'), findsOneWidget);
      expect(find.text('What is the date and time right now?'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
