// 0.2.2: Neon Free (keyless chat + image), model picker, autonomous browser
// task policy, address bar, floating pill.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/agent.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/browser/browser_logic.dart';
import 'package:neonagent/core/browser/browser_session.dart';
import 'package:neonagent/core/llm.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/permissions.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/l10n/app_localizations.dart';
import 'package:neonagent/tools/browser_tools.dart';
import 'package:neonagent/tools/image_tools.dart';
import 'package:neonagent/tools/tool.dart';
import 'package:neonagent/ui/browser_page.dart';
import 'package:neonagent/ui/chat/message_widgets.dart';
import 'package:neonagent/ui/chat/model_picker.dart';
import 'package:neonagent/ui/theme.dart';

Directory tempDir() {
  final d = Directory.systemTemp.createTempSync('na_p17');
  addTearDown(() async {
    await Hive.close();
    try {
      d.deleteSync(recursive: true);
    } catch (_) {}
  });
  return d;
}

Future<String> failure(Future<String> f) async {
  try {
    await f;
  } on ToolFailure catch (e) {
    return e.message;
  }
  fail('expected a ToolFailure');
}

http.StreamedResponse sse(String text) {
  final c = {
    'choices': [
      {
        'delta': {'content': text},
      },
    ],
  };
  return http.StreamedResponse(
    Stream.value(utf8.encode('data: ${jsonEncode(c)}\n\ndata: [DONE]\n\n')),
    200,
    headers: {'content-type': 'text/event-stream'},
  );
}

http.StreamedResponse jsonError(int status, Map<String, dynamic> body, {Map<String, String> headers = const {}}) =>
    http.StreamedResponse(Stream.value(utf8.encode(jsonEncode(body))), status, headers: {'content-type': 'application/json', ...headers});

final freeLimitBody = {
  'status': 402,
  'success': false,
  'error': {'code': 'FREE_LIMIT', 'message': 'Free limit reached: 1 reply every 45 seconds per network. Retry after 44s'},
};
final tooLargeBody = {
  'status': 413,
  'success': false,
  'error': {'code': 'PAYLOAD_TOO_LARGE', 'message': 'Prompt too long for the free Classic API: 16,000 characters max'},
};

class FakeBrowser implements BrowserDriver {
  final Map<String, Map<String, dynamic>> elements;
  final scripts = <String>[];
  FakeBrowser(this.elements);
  @override
  bool get userInControl => false;
  @override
  Future<({String url, String title})> open(Uri url) async => (url: url.toString(), title: 'T');
  @override
  Future<Map<String, dynamic>> evalJson(String script) async {
    scripts.add(script);
    if (script.contains('e.click();return')) return {'ok': true};
    final id = RegExp(r'\}\)\("([fbl][0-9]+)"').firstMatch(script)?.group(1);
    return elements[id] ?? {'found': false};
  }

  @override
  Future<({String url, String title})> settle() async => (url: 'https://shop.test/x', title: 'X');
}

void main() {
  group('Neon Free request', () {
    test('lean wire: fixed system prompt, no tools / tool results / images, oldest turns trimmed', () {
      final big = 'x' * 6000;
      final wire = neonFreeWire([
        {'role': 'system', 'content': 'SECRET MEMORY: the user lives at 12 Elm St'},
        {'role': 'user', 'content': 'old $big'},
        {'role': 'assistant', 'content': 'old answer $big'},
        {
          'role': 'assistant',
          'content': null,
          'tool_calls': [
            {
              'id': 'c1',
              'type': 'function',
              'function': {'name': 'file_read', 'arguments': '{}'},
            },
          ],
        },
        {'role': 'tool', 'tool_call_id': 'c1', 'content': '<tool_output>private file</tool_output>'},
        {'role': 'assistant', 'content': 'middle'},
        {
          'role': 'user',
          'content': [
            {'type': 'text', 'text': 'what is this?'},
            {
              'type': 'image_url',
              'image_url': {'url': 'data:image/png;base64,AAAA'},
            },
          ],
        },
      ]);
      expect(wire.first, {'role': 'system', 'content': kNeonFreeSystemPrompt});
      final all = jsonEncode(wire);
      expect(all, isNot(contains('SECRET MEMORY')));
      expect(all, isNot(contains('private file')));
      expect(all, isNot(contains('base64')));
      expect(wire.any((m) => m['role'] == 'tool' || m.containsKey('tool_calls')), isFalse);
      expect(wireChars(wire), lessThanOrEqualTo(kNeonFreeBudgetChars));
      expect(wire.last['role'], 'user');
      expect(wire.last['content'], contains('what is this?'));
      expect(wire[1]['role'], 'user', reason: 'the conversation starts with the user');
    });

    test('lean wire keeps the latest user message whole even when it alone is too long', () {
      final huge = 'y' * 20000;
      final wire = neonFreeWire([
        {'role': 'user', 'content': 'earlier'},
        {'role': 'assistant', 'content': 'reply'},
        {'role': 'user', 'content': huge},
      ]);
      expect(wire, hasLength(2));
      expect(wire.last['content'], huge);
    });

    test('errors: 402/429 = free limit with its wait, 413 = too long, others untouched', () {
      expect(neonFreeErrorKind(402, ''), kFreeLimitError);
      expect(neonFreeErrorKind(429, ''), kFreeLimitError);
      expect(neonFreeErrorKind(413, ''), kFreeTooLongError);
      expect(neonFreeErrorKind(400, 'PAYLOAD_TOO_LARGE'), kFreeTooLongError);
      expect(neonFreeErrorKind(500, ''), isNull);
      expect(neonFreeRetrySeconds('44', ''), 44);
      expect(neonFreeRetrySeconds(null, 'Retry after 37s, or'), 37);
      expect(neonFreeRetrySeconds(null, ''), 45);
      final now = DateTime(2026, 12, 27, 9);
      final e = freeLimitErrorText(now, 44, 'detail');
      expect(freeLimitRetryAt(e), now.add(const Duration(seconds: 44)));
      expect(secondsLeft(freeLimitRetryAt(e)!, now.add(const Duration(milliseconds: 43100))), 1);
      expect(secondsLeft(freeLimitRetryAt(e)!, now.add(const Duration(seconds: 50))), 0);
    });

    test('pool: exact endpoint, no key, no tools, no stream_options; 402 → countdown kind; 413 → too long', () async {
      final free = neonFreeProvider();
      final bodies = <Map<String, dynamic>>[];
      final headers = <Map<String, String>>[];
      final urls = <Uri>[];
      late http.StreamedResponse Function() reply;
      final pool = ProviderPool(
        providers: () => [free],
        keyFor: (_) async => 'MUST-NOT-BE-SENT',
        clientFactory: () => MockClient.streaming((req, body) async {
          urls.add(req.url);
          headers.add(req.headers);
          bodies.add(jsonDecode(await body.bytesToString()) as Map<String, dynamic>);
          return reply();
        }),
      );
      reply = () => sse('hello');
      final r = await pool.complete(
        messages: [
          {'role': 'system', 'content': 'memory: secret'},
          {'role': 'user', 'content': 'hi'},
        ],
        tools: [
          {
            'type': 'function',
            'function': {'name': 'shell', 'description': 'd', 'parameters': <String, dynamic>{}},
          },
        ],
        cancel: CancelToken(),
      );
      expect(r.content, 'hello');
      expect(r.lean, isTrue);
      expect(urls.single.toString(), 'https://text.pollinations.ai/openai');
      expect(headers.single.keys.map((k) => k.toLowerCase()), isNot(contains('authorization')));
      expect(bodies.single.containsKey('tools'), isFalse);
      expect(bodies.single.containsKey('stream_options'), isFalse);
      expect(bodies.single['model'], kNeonFreeChatModel);
      expect(jsonEncode(bodies.single), isNot(contains('memory: secret')));

      reply = () => jsonError(402, freeLimitBody, headers: {'retry-after': '44'});
      try {
        await pool.complete(
          messages: [
            {'role': 'user', 'content': 'again'},
          ],
          cancel: CancelToken(),
        );
        fail('expected a ProviderError');
      } on ProviderError catch (e) {
        expect(e.kind, kFreeLimitError);
        expect(e.retryAfter, const Duration(seconds: 44));
      }

      reply = () => jsonError(413, tooLargeBody);
      try {
        await pool.complete(
          messages: [
            {'role': 'user', 'content': 'long'},
          ],
          cancel: CancelToken(),
        );
        fail('expected a ProviderError');
      } on ProviderError catch (e) {
        expect(e.kind, kFreeTooLongError);
        expect(e.failover, isFalse);
      }
    });

    test('a Neon Free limit fails over to the user\'s own provider when there is one', () async {
      final pool = ProviderPool(
        providers: () => [neonFreeProvider(), ProviderConfig(id: 'own', name: 'Own', baseUrl: 'https://own.test/v1', model: 'm')],
        keyFor: (_) async => 'k',
        clientFactory: () => MockClient.streaming((req, _) async {
          if (req.url.host == kNeonFreeChatHost) return jsonError(402, freeLimitBody, headers: {'retry-after': '40'});
          return sse('from own');
        }),
      );
      final r = await pool.complete(
        messages: [
          {'role': 'user', 'content': 'hi'},
        ],
        cancel: CancelToken(),
      );
      expect(r.content, 'from own');
      expect(r.lean, isFalse);
    });

    test('agent: a free limit becomes a countdown error; [[image: …]] runs generate_image once', () async {
      var reply = jsonError(402, freeLimitBody, headers: {'retry-after': '30'});
      final pool = ProviderPool(
        providers: () => [neonFreeProvider()],
        keyFor: (_) async => null,
        clientFactory: () => MockClient.streaming((req, _) async => reply),
      );
      final img = _FakeImageTool();
      final agent = Agent(
        pool: pool,
        tools: () => [img],
        gate: PermissionGate(policyOf: (_) => ToolPolicy.allow),
      );
      final chat = Chat(title: 't')..messages.add(ChatMessage(role: 'user', content: 'hi'));
      await agent.run(chat: chat, systemPrompt: 's', maxSteps: 4, cancel: CancelToken(), onUpdate: () {});
      final err = chat.messages.last.error!;
      expect(err, startsWith(kFreeLimitError));
      expect(secondsLeft(freeLimitRetryAt(err)!, DateTime.now()), inInclusiveRange(28, 30));

      reply = sse('Here you go [[image: a red fox in snow, watercolor]]');
      chat.messages
        ..removeLast()
        ..add(ChatMessage(role: 'user', content: 'draw a fox'));
      await agent.run(chat: chat, systemPrompt: 's', maxSteps: 4, cancel: CancelToken(), onUpdate: () {});
      final last = chat.messages.last;
      expect(last.content, 'Here you go');
      expect(last.toolCalls.single.name, kGenerateImageTool);
      expect(img.prompts, ['a red fox in snow, watercolor']);
      expect(last.error, isNull);
    });

    test('agent-task hint words (EN / FA) and the image marker parser', () {
      expect(looksLikeAgentTask('open https://example.com and fill the form'), isTrue);
      expect(looksLikeAgentTask('سایت دیجی‌کالا را باز کن'), isTrue);
      expect(looksLikeAgentTask('write me a short poem about rain'), isFalse);
      expect(looksLikeAgentTask('یک شعر کوتاه دربارهٔ باران بنویس'), isFalse);
      expect(parseImageMarker('no image here'), isNull);
      expect(parseImageMarker('[[image: a cat]]')!.prompt, 'a cat');
    });
  });

  group('Neon Free image', () {
    test('size is capped at 768 keeping the ratio; URL uses sana', () {
      expect(neonFreeImageSize('1024x1024'), (768, 768));
      expect(neonFreeImageSize('1536x1024'), (768, 512));
      expect(neonFreeImageSize('512x512'), (512, 512));
      final u = neonFreeImageUri('a cat / dog?', '1024x1536', seed: 7);
      expect(u.host, kNeonFreeImageHost);
      expect(u.pathSegments, ['prompt', 'a cat / dog?']);
      expect(u.queryParameters, containsPair('model', 'sana'));
      expect(u.queryParameters, containsPair('width', '512'));
      expect(u.queryParameters, containsPair('height', '768'));
    });

    test('generate_image with Neon Free: keyless GET, saved; 402 says when to retry', () async {
      final root = tempDir().path;
      final jpeg = [0xFF, 0xD8, 0xFF, 0xE0, 0, 0, 0, 0];
      var status = 200;
      Uri? hit;
      Map<String, String>? sentHeaders;
      final tool = GenerateImageTool(
        config: () => (provider: AppState.neonFreeImageProvider, model: kNeonFreeImageModel),
        keyFor: (_) async => 'MUST-NOT-BE-SENT',
        root: () => root,
        seed: () => 1,
        client: () => MockClient((req) async {
          hit = req.url;
          sentHeaders = req.headers;
          if (status != 200) return http.Response(jsonEncode(freeLimitBody), status, headers: {'retry-after': '41'});
          return http.Response.bytes(jpeg, 200, headers: {'content-type': 'image/jpeg'});
        }),
      );
      expect(tool.description, contains('cached publicly'));
      final out = await tool.run({'prompt': 'a lighthouse'}, CancelToken());
      expect(hit!.host, kNeonFreeImageHost);
      expect(sentHeaders!.keys.map((k) => k.toLowerCase()), isNot(contains('authorization')));
      final path = imagePathsIn(out).single;
      expect(File('$root/$path').existsSync(), isTrue);
      status = 402;
      expect(await failure(tool.run({'prompt': 'again'}, CancelToken())), contains('41 s'));
    });
  });

  group('autonomous browser policy', () {
    test('submit toggle: ordinary submits run; payments, orders, money and deleting always ask', () {
      final submit = {'tag': 'button', 'text': 'Send message', 'submit': true, 'inForm': true};
      final pay = {'tag': 'button', 'text': 'Pay now', 'submit': true, 'inForm': true};
      final order = {'tag': 'button', 'text': 'ثبت سفارش', 'submit': true, 'inForm': true};
      final card = {'tag': 'button', 'text': 'Continue', 'submit': true, 'inForm': true, 'cardForm': true};
      final del = {'tag': 'button', 'text': 'Delete account', 'inForm': true};
      final link = {'tag': 'a', 'text': 'Next page'};
      expect(browserClickGate(link, submitWithoutAsking: false), BrowserClickGate.run);
      expect(browserClickGate(submit, submitWithoutAsking: false), BrowserClickGate.ask);
      expect(browserClickGate(submit, submitWithoutAsking: true), BrowserClickGate.runSubmit);
      for (final m in [pay, order, card, del]) {
        expect(browserClickGate(m, submitWithoutAsking: true), BrowserClickGate.ask, reason: '$m');
      }
    });

    test('click tool follows the toggle; a payment still asks', () async {
      final b = FakeBrowser({
        'b1': {'found': true, 'tag': 'button', 'text': 'Send', 'submit': true, 'inForm': true},
        'b2': {'found': true, 'tag': 'button', 'text': 'Pay now', 'submit': true, 'inForm': true},
      });
      var asked = 0;
      var toggle = true;
      var used = 0;
      final t = BrowserClickTool(
        b,
        confirm: (_, _, _) async {
          asked++;
          return true;
        },
        onUse: (_) => used++,
        submitWithoutAsking: (_) => toggle,
      );
      expect(await t.run({'element_id': 'b1'}, CancelToken()), contains('clicked b1'));
      expect(asked, 0);
      expect(await t.run({'element_id': 'b2'}, CancelToken()), contains('clicked b2'));
      expect(asked, 1);
      toggle = false;
      await t.run({'element_id': 'b1'}, CancelToken());
      expect(asked, 2);
      expect(used, 3);
    });

    test('fill of a password field marks the task as needing the user', () async {
      final b = FakeBrowser({
        'f1': {'found': true, 'tag': 'input', 'type': 'password', 'name': 'pw', 'editable': true},
      });
      var needs = 0;
      final t = BrowserFillTool(b, onNeedsUser: (_) => needs++);
      expect(await failure(t.run({'field_id': 'f1', 'value': 'x'}, CancelToken())), startsWith('refused'));
      expect(needs, 1);
    });

    test('gate: browser steps of a started task run without asking; deny still wins', () async {
      var asked = 0;
      final policies = <String, ToolPolicy>{};
      final gate = PermissionGate(
        policyOf: (t) => policies[t] ?? ToolPolicy.ask,
        ask: (_, {required chatId, cancel}) async {
          asked++;
          return true;
        },
        autoAllow: (tool, chatId) => kBrowserTools.contains(tool) && chatId == 'c1',
      );
      ToolCallRec c(String n) => ToolCallRec(id: 'x', name: n, args: '{}');
      expect(await gate.check(c(kBrowserReadTool), chatId: 'c1'), GateDecision.allowed);
      expect(asked, 0);
      expect(await gate.check(c(kBrowserReadTool), chatId: 'c2'), GateDecision.allowed);
      expect(asked, 1);
      expect(await gate.check(c('shell'), chatId: 'c1'), GateDecision.allowed);
      expect(asked, 2);
      policies[kBrowserClickTool] = ToolPolicy.deny;
      expect(await gate.check(c(kBrowserClickTool), chatId: 'c1'), GateDecision.deniedByPolicy);
    });

    test('session task lifecycle', () {
      final s = BrowserSession();
      expect(s.agentUsed('c1', 'Chat'), isTrue);
      expect(s.agentUsed('c1', 'Chat'), isFalse);
      expect(s.task!.submitWithoutAsking, isFalse);
      s.needsUser('c1');
      expect(s.task!.status, BrowserTaskStatus.needsYou);
      s.agentUsed('c1', 'Chat');
      expect(s.task!.status, BrowserTaskStatus.working);
      expect(s.endTask('c2', BrowserTaskStatus.done), isNull);
      expect(s.endTask('c1', BrowserTaskStatus.done)!.status, BrowserTaskStatus.done);
      expect(s.task!.running, isFalse);
      expect(s.agentUsed('c1', 'Chat'), isTrue, reason: 'a new instruction is a new task (toggle off again)');
    });

    test('address bar: urls, bare hosts, searches; blocked schemes stay blocked', () {
      expect(browserAddressToUri('https://example.com/a').toString(), 'https://example.com/a');
      expect(browserAddressToUri('example.com/x?y=1').toString(), 'https://example.com/x?y=1');
      expect(browserAddressToUri('  ')?.toString(), isNull);
      final s = browserAddressToUri('best tea in Tehran')!;
      expect(s.host, 'duckduckgo.com');
      expect(s.queryParameters['q'], 'best tea in Tehran');
      for (final bad in ['javascript:alert(1)', 'file:///sdcard/x', 'intent://x#Intent;end', 'http://127.0.0.1:8080', 'http://192.168.1.1']) {
        final u = browserAddressToUri(bad);
        expect(u == null || browserUrlProblem(u) != null, isTrue, reason: bad);
      }
    });
  });

  group('app state', () {
    test('Neon Free is added on a fresh install only, once; the picker moves a provider to the top', () async {
      late AppState s;
      s = AppState(secrets: MemorySecretStore());
      await s.init(tempDir().path);
      expect(await s.seedNeonFreeIfFresh(), isTrue);
      expect(s.providers.single.isNeonFree, isTrue);
      expect(s.activeChatProvider!.isNeonFree, isTrue);
      await s.deleteProvider(s.providers.single);
      expect(await s.seedNeonFreeIfFresh(), isFalse, reason: 'never re-added after the user removed it');

      final own = ProviderConfig(name: 'Own', baseUrl: 'https://own.test/v1', model: 'm');
      s.providers.add(own);
      await s.selectChatProvider(kNeonFreePresetId);
      expect(s.providers.first.isNeonFree, isTrue);
      expect(s.providers, hasLength(2));
      await s.selectChatProvider(own.id);
      expect(s.activeChatProvider, own);
      expect(s.imageGenConfig()!.provider.presetId, kNeonFreeImageId, reason: 'default image backend');
      s.settings.imageNeonFree = false;
      expect(s.imageGenConfig(), isNull);
    });

    test('an install that already has a provider never gets Neon Free on its own', () async {
      final dir = tempDir().path;
      var s = AppState(secrets: MemorySecretStore());
      await s.init(dir);
      s.providers.add(ProviderConfig(name: 'Mine', baseUrl: 'https://mine.test/v1', model: 'm'));
      await s.saveProviders();
      expect(await s.seedNeonFreeIfFresh(), isFalse);
      expect(s.providers.single.name, 'Mine');
    });
  });

  group('ui', () {
    Widget app(String lang, Widget home) => MaterialApp(
      theme: buildTheme(Brightness.light),
      locale: Locale(lang),
      supportedLocales: L.supportedLocales,
      localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
      home: home,
    );

    for (final lang in ['en', 'fa']) {
      testWidgets('free-limit countdown ($lang)', (tester) async {
        var now = DateTime(2026, 12, 27, 9);
        var retried = 0;
        final err = freeLimitErrorText(now, 3, 'limit');
        await tester.pumpWidget(
          app(
            lang,
            Scaffold(
              body: FreeLimitBox(error: err, now: () => now, onRetry: () => retried++, onOwnApi: () {}),
            ),
          ),
        );
        expect(find.byKey(const ValueKey('free-limit-own-api')), findsOneWidget);
        expect(tester.widget<FilledButton>(find.byKey(const ValueKey('free-limit-retry'))).onPressed, isNull);
        await tester.tap(find.byKey(const ValueKey('free-limit-auto')));
        await tester.pump();
        now = now.add(const Duration(seconds: 4));
        await tester.pump(const Duration(seconds: 1));
        expect(retried, 1, reason: 'auto retry fires once at zero');
        expect(tester.widget<FilledButton>(find.byKey(const ValueKey('free-limit-retry'))).onPressed, isNotNull);
        expect(tester.takeException(), isNull);
      });

      testWidgets('model sheet ($lang)', (tester) async {
        late AppState s;
        await tester.runAsync(() async {
          s = AppState(secrets: MemorySecretStore());
          await s.init(tempDir().path);
          s.providers.add(ProviderConfig(name: 'Mine', baseUrl: 'https://mine.test/v1', model: 'm'));
        });
        await tester.pumpWidget(app(lang, Scaffold(appBar: AppBar(actions: [ModelButton(state: s)]))));
        await tester.tap(find.byKey(const ValueKey('model-button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('model-neon-auto')), findsOneWidget);
        expect(find.byKey(const ValueKey('model-neon-free')), findsNothing, reason: 'Neon Free only shows for users who have it');
        expect(find.byKey(const ValueKey('model-custom')), findsOneWidget);
        expect(find.byKey(ValueKey('model-${s.providers.single.id}')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('browser pill ($lang)', (tester) async {
        final session = BrowserSession()..agentUsed('c1', 'Chat');
        var stopped = 0;
        await tester.pumpWidget(
          app(
            lang,
            Stack(
              children: [
                BrowserPill(session: session, onOpen: () {}, onStop: () => stopped++),
              ],
            ),
          ),
        );
        expect(find.byKey(const ValueKey('browser-pill')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('browser-pill-stop')));
        expect(stopped, 1);
        expect(tester.takeException(), isNull);
      });
    }
  });
}

class _FakeImageTool extends AgentTool {
  final prompts = <String>[];
  @override
  String get name => kGenerateImageTool;
  @override
  String get description => 'image';
  @override
  Map<String, dynamic> get parameters => obj({'prompt': str('p')}, ['prompt']);
  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    prompts.add(argStr(args, 'prompt'));
    return 'image: images/x.png';
  }
}
