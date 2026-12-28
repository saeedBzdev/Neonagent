import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/main.dart';
import 'package:neonagent/ui/chat_page.dart';

void main() {
  late AppState state;
  late String dir;

  setUpAll(() async {
    dir = Directory.systemTemp.createTempSync('na_rtl').path;
    state = AppState(secrets: MemorySecretStore());
    await state.init(dir);
    state.providers.add(ProviderConfig(name: 'Test', baseUrl: 'https://x.test/v1', model: 'm'));
  });

  testWidgets('Persian UI is right-to-left and English is left-to-right', (tester) async {
    state.settings.language = 'fa';
    await tester.pumpWidget(NeonAgentApp(state: state));
    await tester.pumpAndSettle();

    expect(find.text('نئون ایجنت'), findsOneWidget);
    expect(find.text('سلام! چه کاری انجام بدهم؟'), findsOneWidget);
    final faDir = Directionality.of(tester.element(find.byType(ChatPage)));
    expect(faDir, TextDirection.rtl);
    // The drawer button sits on the right in RTL.
    final menu = tester.getCenter(
      find.byTooltip('Open navigation menu').evaluate().isNotEmpty ? find.byTooltip('Open navigation menu') : find.byIcon(Icons.menu),
    );
    expect(menu.dx, greaterThan(400));
    expect(tester.takeException(), isNull);

    state.settings.language = 'en';
    state.saveSettings(); // notifies synchronously; the disk write finishes outside fake time
    await tester.pumpAndSettle();
    expect(find.text('Neon Agent'), findsOneWidget);
    expect(find.text('Hi! What can I do for you?'), findsOneWidget);
    expect(Directionality.of(tester.element(find.byType(ChatPage))), TextDirection.ltr);
  });

  testWidgets('language switch in Settings applies instantly and is persisted', (tester) async {
    state.settings.language = 'fa';
    await tester.pumpWidget(NeonAgentApp(state: state));
    await tester.pumpAndSettle();
    // Settings live at the bottom of the chats drawer.
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تنظیمات'));
    await tester.pumpAndSettle();
    // The large title bar holds the title twice (expanded + collapsed).
    expect(find.text('تنظیمات'), findsWidgets);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsWidgets);
    expect(state.settings.language, 'en');

    // Let the real disk write finish, then check the stored settings record.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
    await tester.pump();
    // The box on disk is encrypted: read the record back through Hive, and the raw file holds no plaintext.
    expect(Hive.box<String>('config_enc').get('settings'), contains('"language":"en"'));
    final stored = File('$dir/db/config_enc.hive').readAsBytesSync();
    expect(String.fromCharCodes(stored), isNot(contains('"language":"en"')));
  });
}
