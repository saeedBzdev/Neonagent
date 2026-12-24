import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/main.dart';
import 'package:neonagent/ui/chat_page.dart';

/// Default-language regression suite: first run (no saved settings), the
/// phone's language, live system-language changes and a restart.
void main() {
  late AppState state;

  setUpAll(() async {
    state = AppState(secrets: MemorySecretStore());
    await state.init(Directory.systemTemp.createTempSync('na_lang').path);
    state.providers.add(ProviderConfig(name: 'Test', baseUrl: 'https://x.test/v1', model: 'm'));
  });

  TextDirection dir(WidgetTester t) => Directionality.of(t.element(find.byType(ChatPage)));

  Future<void> boot(WidgetTester t, List<Locale> device) async {
    t.platformDispatcher.localesTestValue = device;
    addTearDown(t.platformDispatcher.clearLocalesTestValue);
    await t.pumpWidget(NeonAgentApp(state: state));
    await t.pumpAndSettle();
  }

  test('first run: no saved setting means "system"', () {
    expect(AppSettings().language, 'system');
    expect(AppSettings.fromJson(const {}).language, 'system');
    expect(state.settings.language, 'system');
  });

  testWidgets('system + Persian phone → Persian, right-to-left', (t) async {
    state.settings.language = 'system';
    await boot(t, const [Locale('fa', 'IR')]);
    expect(find.text('نئون ایجنت'), findsOneWidget);
    expect(dir(t), TextDirection.rtl);
  });

  testWidgets('system + English phone → English, left-to-right', (t) async {
    state.settings.language = 'system';
    await boot(t, const [Locale('en', 'US')]);
    expect(find.text('Neon Agent'), findsOneWidget);
    expect(dir(t), TextDirection.ltr);
  });

  testWidgets('system + any other phone language (de, ar) → English, not Persian', (t) async {
    state.settings.language = 'system';
    await boot(t, const [Locale('de', 'DE')]);
    expect(find.text('Neon Agent'), findsOneWidget);
    expect(dir(t), TextDirection.ltr);
    t.platformDispatcher.localesTestValue = const [Locale('ar')];
    await t.pumpAndSettle();
    expect(dir(t), TextDirection.ltr);
  });

  testWidgets('system language change applies live, both ways', (t) async {
    state.settings.language = 'system';
    await boot(t, const [Locale('en')]);
    expect(dir(t), TextDirection.ltr);
    t.platformDispatcher.localesTestValue = const [Locale('fa')];
    await t.pumpAndSettle();
    expect(find.text('نئون ایجنت'), findsOneWidget);
    expect(dir(t), TextDirection.rtl);
    t.platformDispatcher.localesTestValue = const [Locale('en', 'GB')];
    await t.pumpAndSettle();
    expect(find.text('Neon Agent'), findsOneWidget);
    expect(dir(t), TextDirection.ltr);
  });

  testWidgets('an explicit choice ignores the phone language', (t) async {
    state.settings.language = 'fa';
    await boot(t, const [Locale('en')]);
    expect(dir(t), TextDirection.rtl);
    t.platformDispatcher.localesTestValue = const [Locale('de')];
    await t.pumpAndSettle();
    expect(dir(t), TextDirection.rtl);
    state.settings.language = 'system';
  });

  testWidgets('after a restart the same language and direction come back', (t) async {
    state.settings.language = 'system';
    await boot(t, const [Locale('fa')]);
    expect(dir(t), TextDirection.rtl);
    // Simulated restart: settings round-trip through JSON and the app is rebuilt from scratch.
    state.settings = AppSettings.fromJson(state.settings.toJson());
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(NeonAgentApp(state: state));
    await t.pumpAndSettle();
    expect(find.text('نئون ایجنت'), findsOneWidget);
    expect(dir(t), TextDirection.rtl);
  });
}
