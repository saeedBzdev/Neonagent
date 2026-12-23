// 0.1.5: Add provider → Gemini preset: suggested models, non-chat warning,
// image hint, sanitized save, full error on the provider card.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/llm.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/main.dart';
import 'package:neonagent/ui/settings_page.dart';

void main() {
  Future<(AppState, MemorySecretStore)> open(WidgetTester tester, {http.Client Function()? client}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final secrets = MemorySecretStore();
    final state = AppState(secrets: secrets, httpClient: client);
    await tester.runAsync(() => state.init(Directory.systemTemp.createTempSync('na_ws').path));
    state.settings.language = 'en';
    await tester.pumpWidget(
      NeonAgentApp(
        state: state,
        home: ProvidersPage(state: state),
      ),
    );
    await tester.pumpAndSettle();
    return (state, secrets);
  }

  testWidgets('Gemini preset: chips, warning for an image model, sanitized save', (tester) async {
    final (state, secrets) = await open(tester);
    await tester.tap(find.text('Add provider'));
    await tester.pumpAndSettle();
    final presetRow = find.descendant(of: find.byType(BottomSheet), matching: find.text('Gemini'));
    await tester.scrollUntilVisible(
      presetRow,
      100,
      scrollable: find.descendant(of: find.byType(BottomSheet), matching: find.byType(Scrollable)).first,
    );
    await tester.tap(presetRow);
    await tester.pumpAndSettle();

    for (final m in kGeminiPreset.models) {
      expect(find.text(m), findsWidgets, reason: m);
    }
    expect(find.textContaining('Image models (e.g. gemini-3.1-flash-image) are not chat models'), findsOneWidget);
    expect(find.text('Fetch models'), findsOneWidget);
    expect(find.textContaining('https://aistudio.google.com/api-keys'), findsOneWidget);

    final fields = find.byType(TextField);
    // name, base URL, model, key
    await tester.enterText(fields.at(2), 'gemini-3.1-flash-image');
    await tester.pumpAndSettle();
    expect(find.textContaining('looks like an image or speech model'), findsOneWidget);

    await tester.tap(find.text('gemini-helium'));
    await tester.pumpAndSettle();
    expect(find.textContaining('looks like an image or speech model'), findsNothing);

    await tester.enterText(fields.at(2), '\u200B"gemini-3.6-flash" ');
    await tester.enterText(fields.at(3), ' AIzaTEST\uFEFF');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final p = state.providers.last;
    expect(p.name, 'Gemini');
    expect(p.model, 'gemini-3.6-flash');
    expect(p.baseUrl, kGeminiPreset.baseUrl);
    expect(await secrets.read(apiKeyId(p.id)), 'AIzaTEST');
  });

  testWidgets('provider card shows the whole error, expandable', (tester) async {
    final (state, _) = await open(tester);
    final p = ProviderConfig(id: 'g', name: 'Gemini', baseUrl: kGeminiPreset.baseUrl, model: 'gemini-3.1-pro-preview');
    state.providers.add(p);
    final msg = 'HTTP 400: FAILED_PRECONDITION: ${List.filled(12, 'Gemini API free tier is not available in your country.').join(' ')}';
    state.pool.statusOf('g')
      ..health = ProviderHealth.error
      ..lastError = msg;
    await tester.pumpWidget(
      NeonAgentApp(
        state: state,
        home: ProvidersPage(state: state),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('FAILED_PRECONDITION'), findsOneWidget);
    expect(find.text('Show more'), findsOneWidget);
    await tester.tap(find.text('Show more'));
    await tester.pumpAndSettle();
    expect(find.byWidgetPredicate((w) => w is SelectableText && w.data == msg), findsOneWidget);
  });

  testWidgets('Fetch models lists GET /models and picks one', (tester) async {
    final client = MockClient((req) async {
      if (req.url.path.endsWith('/models')) {
        return http.Response('{"data":[{"id":"models/gemini-3.8-flash"},{"id":"models/gemini-3.1-flash-image"}]}', 200);
      }
      return http.Response('nope', 404);
    });
    final (state, _) = await open(tester, client: () => client);
    await tester.tap(find.text('Add provider'));
    await tester.pumpAndSettle();
    final presetRow = find.descendant(of: find.byType(BottomSheet), matching: find.text('Gemini'));
    await tester.scrollUntilVisible(
      presetRow,
      100,
      scrollable: find.descendant(of: find.byType(BottomSheet), matching: find.byType(Scrollable)).first,
    );
    await tester.tap(presetRow);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(3), 'K');
    await tester.tap(find.text('Fetch models'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();
    expect(find.text('Filter models'), findsOneWidget);
    expect(find.text('gemini-3.1-flash-image'), findsWidgets);
    await tester.tap(find.text('gemini-3.8-flash').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(state.providers.last.model, 'gemini-3.8-flash');
  });
}
