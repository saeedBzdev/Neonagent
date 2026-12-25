import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/agent.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/llm.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/permissions.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/core/usage.dart';
import 'package:neonagent/l10n/app_localizations.dart';
import 'package:neonagent/tools/tool.dart';
import 'package:neonagent/ui/chat/message_widgets.dart';
import 'package:neonagent/ui/chat/usage_view.dart';
import 'package:neonagent/ui/settings/usage_page.dart';

http.StreamedResponse _sse(List<Object> chunks) {
  final body = '${chunks.map((c) => 'data: ${jsonEncode(c)}\n\n').join()}data: [DONE]\n\n';
  return http.StreamedResponse(Stream.value(utf8.encode(body)), 200, headers: {'content-type': 'text/event-stream'});
}

Map<String, dynamic> _text(String t) => {
  'choices': [
    {
      'delta': {'content': t},
    },
  ],
};

Map<String, dynamic> _openAiUsage(int p, int c, {int cached = 0, int reasoning = 0}) => {
  'choices': <Object>[],
  'usage': {
    'prompt_tokens': p,
    'completion_tokens': c,
    'total_tokens': p + c,
    'prompt_tokens_details': {'cached_tokens': cached},
    'completion_tokens_details': {'reasoning_tokens': reasoning},
  },
};

TokenUsage? _parse(List<Map<String, dynamic>> chunks, {String? model}) {
  final acc = DeltaAccumulator();
  for (final c in chunks) {
    acc.apply(c);
  }
  return acc.usage.result(model: model);
}

class _EchoTool extends AgentTool {
  @override
  String get name => 'datetime';
  @override
  String get description => 'now';
  @override
  Map<String, dynamic> get parameters => obj({});
  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async => '2026-12-25';
}

void main() {
  group('parsing each provider shape', () {
    test('OpenAI streaming: final usage chunk with no choices, cached and reasoning details', () {
      final u = _parse([_text('Hi'), _text(' there'), _openAiUsage(1200, 340, cached: 1000, reasoning: 100)], model: 'gpt-x')!;
      expect(u, const TokenUsage(input: 1200, output: 340, cached: 1000, reasoning: 100, total: 1540, model: 'gpt-x'));
    });

    test('intermediate chunks with usage: null are ignored', () {
      final u = _parse([
        {..._text('a'), 'usage': null},
        _openAiUsage(10, 5),
      ])!;
      expect(u.input, 10);
      expect(u.output, 5);
      expect(u.total, 15);
    });

    test('no usage at all → null (tokens unknown, nothing shown)', () {
      expect(_parse([_text('Hi')]), isNull);
    });

    test('DeepSeek prompt_cache_hit_tokens counts as cached', () {
      final u = _parse([
        {
          'choices': <Object>[],
          'usage': {'prompt_tokens': 900, 'completion_tokens': 50, 'total_tokens': 950, 'prompt_cache_hit_tokens': 800},
        },
      ])!;
      expect(u.cached, 800);
      expect(u.input, 900);
    });

    test('Anthropic message_start + cumulative message_delta (cache reads/writes added to input)', () {
      final u = _parse([
        {
          'type': 'message_start',
          'message': {
            'id': 'msg_1',
            'usage': {'input_tokens': 25, 'cache_read_input_tokens': 1000, 'cache_creation_input_tokens': 200, 'output_tokens': 1},
          },
        },
        {'type': 'content_block_delta', 'delta': {'type': 'text_delta', 'text': 'Hi'}},
        {
          'type': 'message_delta',
          'delta': {'stop_reason': 'end_turn'},
          'usage': {'output_tokens': 15},
        },
        {
          'type': 'message_delta',
          'delta': {'stop_reason': 'end_turn'},
          'usage': {'output_tokens': 42},
        },
      ])!;
      expect(u.input, 25 + 1000 + 200);
      expect(u.output, 42, reason: 'message_delta output_tokens is cumulative, not added');
      expect(u.cached, 1000);
      expect(u.total, 1225 + 42);
    });

    test('Gemini usageMetadata (camelCase and snake_case): thoughts are part of output', () {
      final u = _parse([
        {
          'candidates': <Object>[],
          'usageMetadata': {'promptTokenCount': 100, 'candidatesTokenCount': 20, 'totalTokenCount': 120},
        },
        {
          'candidates': <Object>[],
          'usageMetadata': {
            'promptTokenCount': 100,
            'candidatesTokenCount': 40,
            'thoughtsTokenCount': 60,
            'cachedContentTokenCount': 30,
            'totalTokenCount': 200,
          },
        },
      ])!;
      expect(u, const TokenUsage(input: 100, output: 100, cached: 30, reasoning: 60, total: 200));
      final s = _parse([
        {
          'usage_metadata': {'prompt_token_count': 7, 'candidates_token_count': 3, 'total_token_count': 10},
        },
      ])!;
      expect(s.input, 7);
      expect(s.output, 3);
    });

    test('Groq x_groq.usage and Responses-style input/output_tokens', () {
      final g = _parse([
        {
          'choices': <Object>[],
          'x_groq': {
            'usage': {'prompt_tokens': 11, 'completion_tokens': 4, 'total_tokens': 15},
          },
        },
      ])!;
      expect(g.total, 15);
      final r = _parse([
        {
          'usage': {
            'input_tokens': 300,
            'output_tokens': 80,
            'input_tokens_details': {'cached_tokens': 200},
            'output_tokens_details': {'reasoning_tokens': 30},
          },
        },
      ])!;
      expect(r, const TokenUsage(input: 300, output: 80, cached: 200, reasoning: 30, total: 380));
    });

    test('garbage values are ignored, not thrown', () {
      final u = _parse([
        {
          'usage': {'prompt_tokens': 'lots', 'completion_tokens': -3, 'total_tokens': double.nan},
        },
      ]);
      expect(u, isNull);
    });
  });

  group('ProviderPool', () {
    late List<http.BaseRequest> reqs;
    late List<String> bodies;
    ProviderConfig cfg() => ProviderConfig(id: 'p', name: 'P', baseUrl: 'https://p.test/v1', model: 'model-a');

    ProviderPool pool(ProviderConfig p, http.StreamedResponse Function(Map body) handle, {void Function(ProviderConfig)? rejected}) =>
        ProviderPool(
          providers: () => [p],
          keyFor: (_) async => 'k',
          onStreamUsageRejected: rejected,
          clientFactory: () => MockClient.streaming((req, body) async {
            final b = await body.bytesToString();
            reqs.add(req);
            bodies.add(b);
            return handle(jsonDecode(b) as Map);
          }),
        );

    Future<TurnResult> run(ProviderPool p) => p.complete(
      messages: [
        {'role': 'user', 'content': 'hi'},
      ],
      cancel: CancelToken(),
    );

    setUp(() {
      reqs = [];
      bodies = [];
    });

    test('asks for usage in the stream and returns it with the configured model', () async {
      final r = await run(pool(cfg(), (_) => _sse([_text('ok'), _openAiUsage(50, 7)])));
      expect(jsonDecode(bodies.single)['stream_options'], {'include_usage': true});
      expect(r.content, 'ok');
      expect(r.usage, const TokenUsage(input: 50, output: 7, total: 57, model: 'model-a'));
    });

    test('a non-stream JSON body: its usage is read', () async {
      final r = await run(
        pool(
          cfg(),
          (_) => http.StreamedResponse(
            Stream.value(
              utf8.encode(
                jsonEncode({
                  'choices': [
                    {
                      'message': {'role': 'assistant', 'content': 'whole'},
                    },
                  ],
                  'usage': {'prompt_tokens': 9, 'completion_tokens': 2, 'total_tokens': 11},
                }),
              ),
            ),
            200,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );
      expect(r.content, 'whole');
      expect(r.usage?.total, 11);
    });

    test('stream_options rejected: retried once without it, remembered for the provider', () async {
      final p = cfg();
      final remembered = <String>[];
      final pl = pool(
        p,
        (b) => b.containsKey('stream_options')
            ? http.StreamedResponse(
                Stream.value(utf8.encode('{"error":{"message":"Unrecognized request argument supplied: stream_options"}}')),
                400,
              )
            : _sse([_text('fine')]),
        rejected: (x) => remembered.add(x.id),
      );
      final r = await run(pl);
      expect(r.content, 'fine');
      expect(r.usage, isNull, reason: 'no usage reported → tokens unknown');
      expect(bodies, hasLength(2));
      expect(jsonDecode(bodies.last).containsKey('stream_options'), isFalse);
      expect(remembered, ['p']);
      expect(pl.sendsStreamUsage(p), isFalse);

      // Next call goes straight without it; the callback is not repeated.
      bodies.clear();
      await run(pl);
      expect(bodies, hasLength(1));
      expect(jsonDecode(bodies.single).containsKey('stream_options'), isFalse);
      expect(remembered, ['p']);
    });

    test('a saved noStreamUsage flag survives JSON and skips stream_options; an edit clears it', () async {
      final p = ProviderConfig.fromJson((cfg()..noStreamUsage = true).toJson());
      expect(p.noStreamUsage, isTrue);
      await run(pool(p, (_) => _sse([_text('x')])));
      expect(jsonDecode(bodies.single).containsKey('stream_options'), isFalse);
      p.sanitize();
      expect(p.noStreamUsage, isFalse);
      expect(ProviderConfig.fromJson({'id': 'old', 'name': 'n', 'baseUrl': 'https://x', 'model': 'm'}).noStreamUsage, isFalse);
    });

    test('a generic 400 is not retried; a 422 about stream_options that fails again reports the second error', () async {
      await expectLater(
        run(pool(cfg(), (_) => http.StreamedResponse(Stream.value(utf8.encode('{"error":"bad request"}')), 400))),
        throwsA(isA<ProviderError>()),
      );
      expect(bodies, hasLength(1));

      bodies.clear();
      var rejected = 0;
      await expectLater(
        run(
          pool(
            cfg(),
            (b) => b.containsKey('stream_options')
                ? http.StreamedResponse(Stream.value(utf8.encode('{"error":"extra fields not permitted"}')), 422)
                : http.StreamedResponse(Stream.value(utf8.encode('{"error":"model not found"}')), 400),
            rejected: (_) => rejected++,
          ),
        ),
        throwsA(isA<ProviderError>().having((e) => e.message, 'message', contains('model not found'))),
      );
      expect(bodies, hasLength(2));
      expect(rejected, 0, reason: 'nothing is remembered when the retry fails too');
    });
  });

  group('agent loop', () {
    test('every step keeps its own usage; the turn sums them', () async {
      final turns = [
        [
          {
            'choices': [
              {
                'delta': {
                  'tool_calls': [
                    {
                      'index': 0,
                      'id': 'c1',
                      'function': {'name': 'datetime', 'arguments': '{}'},
                    },
                  ],
                },
              },
            ],
          },
          _openAiUsage(1000, 20),
        ],
        [_text('It is Friday.'), _openAiUsage(1100, 30, cached: 1000)],
      ];
      final pool = ProviderPool(
        providers: () => [ProviderConfig(id: 'p', name: 'P', baseUrl: 'https://p.test/v1', model: 'model-a')],
        keyFor: (_) async => 'k',
        clientFactory: () => MockClient.streaming((req, body) async {
          await body.drain<void>();
          return _sse(turns.removeAt(0));
        }),
      );
      final agent = Agent(pool: pool, tools: () => [_EchoTool()], gate: PermissionGate(policyOf: (_) => ToolPolicy.allow));
      final chat = Chat(messages: [ChatMessage(role: 'user', content: 'what day?')]);
      await agent.run(chat: chat, systemPrompt: 's', maxSteps: 5, cancel: CancelToken(), onUpdate: () {});
      expect(chat.messages, hasLength(3));
      expect(chat.messages[1].usage?.input, 1000);
      expect(chat.messages[2].usage?.cached, 1000);

      expect(turnMessagesEndingAt(chat.messages, 1), isEmpty, reason: 'not the last step of the turn');
      final turn = turnMessagesEndingAt(chat.messages, 2);
      expect(turn, hasLength(2));
      final sum = sumUsage(turn)!;
      expect(sum, const TokenUsage(input: 2100, output: 50, cached: 1000, total: 2150, model: 'model-a'));
    });

    test('turn boundaries: a later user message starts a new turn', () {
      ChatMessage a(int i) => ChatMessage(role: 'assistant', usage: TokenUsage(input: i, output: 1));
      final msgs = [ChatMessage(role: 'user'), a(1), a(2), ChatMessage(role: 'user'), a(10)];
      expect(sumUsage(turnMessagesEndingAt(msgs, 2))!.input, 3);
      expect(sumUsage(turnMessagesEndingAt(msgs, 4))!.input, 10);
      expect(turnMessagesEndingAt(msgs, 0), isEmpty);
      expect(sumUsage(msgs)!.input, 13);
    });

    test('sums across models drop the model name', () {
      const x = TokenUsage(input: 1, output: 1, model: 'a');
      expect((x + x).model, 'a');
      expect((x + const TokenUsage(input: 1, output: 1, model: 'b')).model, isNull);
      expect((TokenUsage.zero + x).model, 'a');
    });
  });

  group('persistence', () {
    test('usage round-trips; old messages without it load with null', () {
      final m = ChatMessage(role: 'assistant', content: 'x', usage: const TokenUsage(input: 5, output: 6, cached: 2, reasoning: 1, model: 'm'));
      final back = ChatMessage.fromJson(jsonDecode(jsonEncode(m.toJson())) as Map<String, dynamic>);
      expect(back.usage, m.usage);
      final old = ChatMessage.fromJson({'id': '1', 'role': 'assistant', 'content': 'old', 'at': 0});
      expect(old.usage, isNull);
      expect(old.toJson().containsKey('usage'), isFalse);
      expect(ChatMessage.fromJson({'role': 'assistant', 'usage': 'weird'}).usage, isNull);
      expect(ChatMessage.fromJson({'role': 'assistant', 'usage': {'in': 3}}).usage?.total, 3);
    });

    test('settings: showUsage on by default, prices empty by default, both round-trip, bad entries dropped', () {
      final d = AppSettings();
      expect(d.showUsage, isTrue);
      expect(d.prices, isEmpty);
      expect(d.toJson().containsKey('prices'), isFalse);
      final old = AppSettings.fromJson({'language': 'fa'});
      expect(old.showUsage, isTrue);
      expect(old.prices, isEmpty);
      final s = AppSettings(showUsage: false, prices: [const ModelPrice(model: 'm', input: 0.3, output: 1.2)]);
      final back = AppSettings.fromJson(jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>);
      expect(back.showUsage, isFalse);
      expect(back.prices.single.output, 1.2);
      final bad = AppSettings.fromJson({
        'prices': [
          {'model': '', 'in': 1, 'out': 1},
          {'model': 'x', 'in': -1, 'out': 1},
          {'model': 'y', 'in': 'a', 'out': 1},
          'junk',
          {'model': ' z ', 'in': 0, 'out': 0},
        ],
      });
      expect(bad.prices.map((p) => p.model), ['z']);
    });

    test('stored in the encrypted chats box and read back on the next launch', () async {
      final d = Directory.systemTemp.createTempSync('na_p10');
      addTearDown(() async {
        await Hive.close();
        d.deleteSync(recursive: true);
      });
      final secrets = MemorySecretStore();
      final s = AppState(secrets: secrets);
      await s.init(d.path);
      final c = Chat(
        title: 't',
        messages: [
          ChatMessage(role: 'user', content: 'q'),
          ChatMessage(role: 'assistant', content: 'a', usage: const TokenUsage(input: 1234, output: 56, model: 'model-a')),
        ],
      );
      s.chats[c.id] = c;
      await s.restoreChat(c);
      await Hive.close();
      final s2 = AppState(secrets: secrets);
      await s2.init(d.path);
      expect(s2.chats[c.id]!.messages.last.usage, const TokenUsage(input: 1234, output: 56, model: 'model-a'));
    });
  });

  group('cost', () {
    const prices = [ModelPrice(model: 'Model-A', input: 0.30, output: 1.20)];

    test('price × tokens per 1M; matched by exact id, case-insensitive', () {
      expect(costOf(const TokenUsage(input: 1000000, output: 500000, model: 'model-a'), prices), closeTo(0.30 + 0.60, 1e-12));
      expect(costOf(const TokenUsage(input: 1200, output: 340, model: 'model-a'), prices), closeTo((1200 * 0.3 + 340 * 1.2) / 1e6, 1e-15));
    });

    test('unknown price → no cost at all (never guessed)', () {
      expect(costOf(const TokenUsage(input: 10, output: 10, model: 'model-b'), prices), isNull);
      expect(costOf(const TokenUsage(input: 10, output: 10, model: 'model-a-mini'), prices), isNull, reason: 'no prefix matching');
      expect(costOf(const TokenUsage(input: 10, output: 10), prices), isNull);
      expect(costOf(const TokenUsage(input: 10, output: 10, model: 'model-a'), const []), isNull);
    });

    test('a chat with one unpriced model shows tokens only and names that model', () {
      final msgs = [
        ChatMessage(role: 'assistant', usage: const TokenUsage(input: 100, output: 10, model: 'model-a')),
        ChatMessage(role: 'assistant', usage: const TokenUsage(input: 100, output: 10, model: 'other')),
        ChatMessage(role: 'assistant'),
      ];
      final r = costOfMessages(msgs, prices);
      expect(r.usage!.input, 200);
      expect(r.cost, isNull);
      expect(r.unpricedModels, {'other'});
      final ok = costOfMessages(msgs.take(1), prices);
      expect(ok.cost, closeTo((100 * 0.3 + 10 * 1.2) / 1e6, 1e-15));
      expect(costOfMessages([ChatMessage(role: 'assistant')], prices).usage, isNull);
    });

    test('a free price (0) is a known cost of 0', () {
      expect(costOf(const TokenUsage(input: 5, output: 5, model: 'free'), const [ModelPrice(model: 'free', input: 0, output: 0)]), 0);
    });

    test('formatting: compact tokens, USD, Persian digits', () {
      expect(compactTokens(340, fa: false, k: 'k', m: 'M'), '340');
      expect(compactTokens(1234, fa: false, k: 'k', m: 'M'), '1.2k');
      expect(compactTokens(1000, fa: false, k: 'k', m: 'M'), '1k');
      expect(compactTokens(2500000, fa: false, k: 'k', m: 'M'), '2.5M');
      expect(compactTokens(1234, fa: true, k: ' هزار', m: ' میلیون'), '۱٫۲ هزار');
      expect(formatUsd(0.000768, fa: false), '0.00077');
      expect(formatUsd(0.004, fa: false), '0.004');
      expect(formatUsd(0.25, fa: false), '0.25');
      expect(formatUsd(12.345, fa: false), '12.35');
      expect(formatUsd(0, fa: false), '0');
      expect(formatUsd(0.004, fa: true), '۰٫۰۰۴');
      expect(groupedTokens(1234567, fa: false), '1,234,567');
      expect(groupedTokens(1234567, fa: true), '۱٬۲۳۴٬۵۶۷');
      expect(parsePrice('۰٫۳'), 0.3);
      expect(parsePrice(r'$1.20'), 1.2);
      expect(parsePrice('-1'), isNull);
      expect(parsePrice('abc'), isNull);
    });
  });

  group('ui', () {
    Widget app(Widget child, {String locale = 'en'}) => MaterialApp(
      locale: Locale(locale),
      supportedLocales: L.supportedLocales,
      localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
      home: Scaffold(body: child),
    );

    testWidgets('the usage line under a finished reply (en and fa)', (tester) async {
      final l = await L.delegate.load(const Locale('en'));
      final line = usageLineText(l, const TokenUsage(input: 1234, output: 340), 0.004, fa: false);
      expect(line, r'1.2k in · 340 out · $0.004');
      expect(usageLineText(l, const TokenUsage(input: 10, output: 2), null, fa: false), '10 in · 2 out');
      final lfa = await L.delegate.load(const Locale('fa'));
      expect(usageLineText(lfa, const TokenUsage(input: 1234, output: 340), 0.004, fa: true), '۱٫۲ هزار ورودی · ۳۴۰ خروجی · ۰٫۰۰۴ دلار');

      Widget block({required bool streaming}) => AssistantBlock(
        msg: ChatMessage(role: 'assistant', content: 'Hi'),
        workspace: '/tmp',
        streaming: streaming,
        canRegenerate: false,
        onRegenerate: () {},
        usageText: line,
      );
      await tester.pumpWidget(app(block(streaming: false)));
      expect(find.text(line), findsOneWidget);
      await tester.pumpWidget(app(block(streaming: true)));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey('usage-line')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('chat Usage sheet: totals, unknown cost names the unpriced model (fa digits)', (tester) async {
      late AppState s;
      final d = Directory.systemTemp.createTempSync('na_p10ui');
      addTearDown(() async {
        await tester.runAsync(Hive.close);
        try {
          d.deleteSync(recursive: true);
        } catch (_) {}
      });
      await tester.runAsync(() async {
        s = AppState(secrets: MemorySecretStore());
        await s.init(d.path);
      });
      s.settings.prices = [const ModelPrice(model: 'model-a', input: 1, output: 2)];
      final chat = Chat(
        messages: [
          ChatMessage(role: 'user', content: 'q'),
          ChatMessage(role: 'assistant', content: 'a', usage: const TokenUsage(input: 1000, output: 500, model: 'model-a')),
          ChatMessage(role: 'assistant', content: 'b', usage: const TokenUsage(input: 2000, output: 100, model: 'model-z')),
        ],
      );
      await tester.pumpWidget(app(UsageSheet(state: s, chat: chat)));
      expect(find.text('3,000'), findsOneWidget);
      expect(find.text('600'), findsOneWidget);
      expect(find.byKey(const ValueKey('usage-total-cost')), findsOneWidget);
      expect(find.text('Unknown'), findsOneWidget);
      expect(find.text('No price set for model-z, so only tokens are shown.'), findsOneWidget);

      chat.messages.removeLast();
      await tester.pumpWidget(app(UsageSheet(state: s, chat: chat), locale: 'fa'));
      expect(find.text('۱٬۰۰۰'), findsOneWidget);
      expect(find.text('۰٫۰۰۲ دلار'), findsOneWidget); // 1000×1 + 500×2 per 1M
      expect(find.byKey(const ValueKey('usage-no-price')), findsNothing);

      await tester.pumpWidget(app(UsageSheet(state: s, chat: Chat())));
      expect(find.textContaining('No token usage recorded'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Settings → Usage & cost: toggle, add a price, add a preset', (tester) async {
      late AppState s;
      final d = Directory.systemTemp.createTempSync('na_p10set');
      // Like the other settings page tests, Hive is left open here: a write
      // begun in the fake-async zone would keep Hive.close waiting.
      addTearDown(() async {
        try {
          d.deleteSync(recursive: true);
        } catch (_) {}
      });
      await tester.runAsync(() async {
        s = AppState(secrets: MemorySecretStore());
        await s.init(d.path);
      });
      await tester.pumpWidget(app(UsagePage(state: s)));
      expect(find.byKey(const ValueKey('prices-empty')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('show-usage')));
      await tester.pumpAndSettle();
      expect(s.settings.showUsage, isFalse);

      await tester.tap(find.byKey(const ValueKey('add-price')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('price-save')));
      await tester.pumpAndSettle();
      expect(find.text('Enter the model id'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('price-model')), 'my-model');
      await tester.enterText(find.byKey(const ValueKey('price-in')), '0.5');
      await tester.enterText(find.byKey(const ValueKey('price-out')), '2');
      await tester.tap(find.byKey(const ValueKey('price-save')));
      await tester.pumpAndSettle();
      expect(s.settings.prices.single.model, 'my-model');
      expect(s.settings.prices.single.input, 0.5);
      expect(find.byKey(const ValueKey('price-my-model')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('add-price-preset')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('preset-deepseek-flash')));
      await tester.pumpAndSettle();
      expect(s.settings.prices.map((p) => p.model), ['my-model', 'deepseek-flash']);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
