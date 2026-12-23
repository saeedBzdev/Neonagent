import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/main.dart';
import 'package:neonagent/tools/web_tools.dart';
import 'package:neonagent/ui/settings_page.dart';

void main() {
  Future<(AppState, MemorySecretStore)> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final secrets = MemorySecretStore();
    final state = AppState(secrets: secrets);
    await tester.runAsync(() => state.init(Directory.systemTemp.createTempSync('na_ws').path));
    state.settings.language = 'en';
    await tester.pumpWidget(NeonAgentApp(state: state, home: SettingsPage(state: state)));
    await tester.pumpAndSettle();
    return (state, secrets);
  }

  testWidgets('Settings → Web search: Keenable key (recommended) and a Brave key in secure storage', (tester) async {
    final (_, secrets) = await open(tester);
    expect(find.text('Keenable (built in)'), findsOneWidget);

    await tester.tap(find.text('Web search'));
    await tester.pumpAndSettle();
    expect(find.text('Recommended'), findsOneWidget);

    await tester.tap(find.text('Keenable API key'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  keen_abc123  ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await secrets.read(kKeenableKeyId), 'keen_abc123');

    await tester.tap(find.text('Brave Search API key'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'BSA-123');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await secrets.read(kBraveSearchKeyId), 'BSA-123');
    expect(find.text('Saved'), findsNWidgets(2));

    await tester.tap(find.text('Brave Search API key'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove key'));
    await tester.pumpAndSettle();
    expect(await secrets.read(kBraveSearchKeyId), isNull);
    expect(find.text('Saved'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Keenable with your key'), findsOneWidget);
  });

  testWidgets('Advanced: the search proxy URL can be overridden and reset', (tester) async {
    final (state, _) = await open(tester);
    await tester.tap(find.text('Web search'));
    await tester.pumpAndSettle();
    expect(find.text("Default: Neon Agent's proxy"), findsOneWidget);
    await tester.tap(find.text('Search proxy URL'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'https://proxy.example/k.php');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(state.settings.searchProxyUrl, 'https://proxy.example/k.php');
    expect(find.text('https://proxy.example/k.php'), findsOneWidget);

    await tester.tap(find.text('Search proxy URL'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset to default'));
    await tester.pumpAndSettle();
    expect(state.settings.searchProxyUrl, '');
  });
}
