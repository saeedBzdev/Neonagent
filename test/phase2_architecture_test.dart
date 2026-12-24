import 'dart:convert';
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
import 'package:neonagent/tools/web_tools.dart';

/// Phase 2: the module split keeps the public surface, streaming no longer
/// rebuilds the app shell per token, and cancel listeners can be removed.
void main() {
  test('barrels still export the split modules', () {
    // llm/: cancel_token, stream_parse, provider_pool, api_errors, provider_adapt, models_api, wire_format
    expect(CancelToken().isCancelled, isFalse);
    expect(DeltaAccumulator().apply({'choices': []}), isA<bool>());
    expect(apiErrorText('{"error":{"message":"bad key"}}'), contains('bad key'));
    expect(sanitizeSchema({'type': 'object', r'$schema': 'x'}), isNot(contains(r'$schema')));
    expect(parseModelList({'data': [{'id': 'b'}, {'id': 'a'}]}), ['a', 'b']);
    expect(toWire('sys', [ChatMessage(role: 'user', content: 'hi')]).first['role'], 'system');
    // web/: common, keenable, parsers, web_search_tool, fetch_url_tool
    expect(cleanSpace('  a \n b '), 'a b');
    expect(hasSensitiveParts(Uri.parse('https://x.test/?token=abcdef')), isTrue);
    expect(parseDdg('<html></html>'), isEmpty);
    expect(WebSearchTool().name, 'web_search');
    expect(FetchUrlTool().name, 'fetch_url');
  });

  test('CancelToken.onCancel returns a remover', () {
    final t = CancelToken();
    var a = 0, b = 0;
    final offA = t.onCancel(() => a++);
    t.onCancel(() => b++);
    offA();
    t.cancel();
    t.cancel();
    expect(a, 0);
    expect(b, 1);
  });

  group('streaming', () {
    late AppState state;
    setUpAll(() async {
      final chunks = [
        for (var i = 0; i < 300; i++)
          {
            'choices': [
              {
                'index': 0,
                'delta': {'content': 'w$i '},
              },
            ],
          },
        {
          'choices': [
            {'index': 0, 'delta': <String, dynamic>{}, 'finish_reason': 'stop'},
          ],
        },
      ];
      state = AppState(
        secrets: MemorySecretStore(),
        httpClient: () => MockClient.streaming((req, body) async {
          await body.drain<void>();
          // Deliver the 300 deltas as separate network chunks, a little apart.
          final s = Stream<List<int>>.fromIterable([
            for (final c in chunks) utf8.encode('data: ${jsonEncode(c)}\n\n'),
            utf8.encode('data: [DONE]\n\n'),
          ]).asyncMap((e) async {
            await Future<void>.delayed(const Duration(milliseconds: 1));
            return e;
          });
          return http.StreamedResponse(s, 200, headers: {'content-type': 'text/event-stream'});
        }),
      );
      await state.init(Directory.systemTemp.createTempSync('na_p2').path);
      state.providers.add(ProviderConfig(name: 'P', baseUrl: 'https://p.test/v1', model: 'm'));
    });

    test('300 tokens notify far fewer than 300 times, and the final text is complete', () async {
      var notes = 0, shell = 0;
      void onNote() => notes++;
      void onShell() => shell++;
      state.addListener(onNote);
      state.appearance.addListener(onShell);
      await state.send('hi', defaultPrompt: 'sys');
      state.removeListener(onNote);
      state.appearance.removeListener(onShell);
      final last = state.current!.messages.last;
      expect(last.content, contains('w0 '));
      expect(last.content, contains('w299 '));
      expect(notes, lessThan(150), reason: 'throttled to ~20 fps, not one per token');
      expect(notes, greaterThan(1));
      expect(shell, 0, reason: 'chat streaming never touches the app shell notifier');
    });
  });

  testWidgets('the app shell (MaterialApp) rebuilds on theme/language, not on chat updates', (t) async {
    final state = AppState(secrets: MemorySecretStore());
    await t.runAsync(() => state.init(Directory.systemTemp.createTempSync('na_p2b').path));
    await t.pumpWidget(NeonAgentApp(state: state));
    await t.pumpAndSettle();
    final before = t.widget<MaterialApp>(find.byType(MaterialApp));
    state.notifyListeners(); // what a streamed token does
    await t.pump();
    expect(identical(t.widget<MaterialApp>(find.byType(MaterialApp)), before), isTrue);
    state.settings.theme = 'dark';
    state.saveSettings();
    await t.pumpAndSettle();
    expect(identical(t.widget<MaterialApp>(find.byType(MaterialApp)), before), isFalse);
    expect(t.widget<MaterialApp>(find.byType(MaterialApp)).themeMode, ThemeMode.dark);
  });
}
