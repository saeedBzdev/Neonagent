import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/main.dart';
import 'package:neonagent/tools/web_tools.dart';
import 'package:neonagent/ui/settings_page.dart';

void main() {
  testWidgets('Settings → Web search saves and removes a Brave key in secure storage', (tester) async {
    final secrets = MemorySecretStore();
    final state = AppState(secrets: secrets);
    await tester.runAsync(() => state.init(Directory.systemTemp.createTempSync('na_ws').path));
    state.settings.language = 'en';
    await tester.pumpWidget(
      NeonAgentApp(
        state: state,
        home: SettingsPage(state: state),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Free engines, no key'), findsOneWidget);

    await tester.tap(find.text('Web search'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Brave Search API key'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  BSA-123  ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await secrets.read(kBraveSearchKeyId), 'BSA-123');
    expect(find.text('Saved'), findsOneWidget);

    await tester.tap(find.text('Brave Search API key'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove key'));
    await tester.pumpAndSettle();
    expect(await secrets.read(kBraveSearchKeyId), isNull);
    expect(find.text('Saved'), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Free engines, no key'), findsOneWidget);
  });
}
