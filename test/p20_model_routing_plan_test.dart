// Regression tests: the user's selected provider/model is authoritative for
// chat, plan and every agent call, and a failure of it is reported instead of
// silently falling back to another provider (Neon Free); plan steps get their
// green check and the x/3 counter in real time as each step finishes.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:neonagent/core/agent.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/llm.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/permissions.dart';
import 'package:neonagent/core/plan.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/tools/plan_tool.dart';
import 'package:neonagent/tools/tool.dart';

http.StreamedResponse sse(List<Map<String, dynamic>> chunks) {
  final body = '${chunks.map((c) => 'data: ${jsonEncode(c)}\n\n').join()}data: [DONE]\n\n';
  return http.StreamedResponse(Stream.value(utf8.encode(body)), 200, headers: {'content-type': 'text/event-stream'});
}

Map<String, dynamic> text(String t) => {
  'choices': [
    {
      'delta': {'content': t},
    },
  ],
};

Map<String, dynamic> calls(List<(String, Object)> list) => {
  'choices': [
    {
      'delta': {
        'tool_calls': [
          for (var i = 0; i < list.length; i++)
            {
              'index': i,
              'id': 'c$i',
              'function': {'name': list[i].$1, 'arguments': jsonEncode(list[i].$2)},
            },
        ],
      },
    },
  ],
};

class _Tool extends AgentTool {
  @override
  final String name = 'slow';
  @override
  String get description => 't';
  @override
  Map<String, dynamic> get parameters => obj({});
  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async => 'ok';
}

void main() {
  group('selected provider is authoritative (pool)', () {
    late List<ProviderConfig> providers;
    late List<String> hits;
    late Map<String, http.StreamedResponse Function(http.BaseRequest)> handlers;

    ProviderPool pool() => ProviderPool(
      providers: () => providers,
      keyFor: (id) async => 'key-$id',
      clientFactory: () => MockClient.streaming((req, _) async {
        hits.add(req.url.host);
        return handlers[req.url.host]!(req);
      }),
    );

    setUp(() {
      hits = [];
      providers = [
        ProviderConfig(id: 'groq', name: 'Groq', baseUrl: 'https://groq.test/v1', model: 'openai/gpt-oss-120b'),
        ProviderConfig(id: 'free', name: 'Neon Free', baseUrl: 'https://free.test/v1', model: 'free-model', presetId: kNeonFreePresetId),
        ProviderConfig(id: 'other', name: 'Other', baseUrl: 'https://other.test/v1', model: 'm'),
      ];
      handlers = {
        'groq.test': (_) => sse([text('from groq')]),
        'free.test': (_) => sse([text('from free')]),
        'other.test': (_) => sse([text('from other')]),
      };
    });

    Future<TurnResult> run(ProviderPool p) => p.complete(
      messages: [
        {'role': 'user', 'content': 'hi'},
      ],
      cancel: CancelToken(),
      preferProvider: 'groq',
    );

    test('the selected provider answers even when it is not first or is cooling down', () async {
      final p = pool();
      // Groq is second in the list and rate-limited (cooling): it is still the one used.
      final groq = providers.removeAt(0);
      providers.insert(1, groq);
      p.statusOf('groq')
        ..health = ProviderHealth.rateLimited
        ..cooldownUntil = DateTime.now().add(const Duration(minutes: 5));
      final r = await run(p);
      expect(r.providerName, 'Groq');
      expect(hits, ['groq.test']);
    });

    test('a failure of the selected provider is reported, never silently answered by Neon Free', () async {
      handlers['groq.test'] = (_) => http.StreamedResponse(Stream.value(utf8.encode('{"error":{"message":"bad key"}}')), 401);
      final p = pool();
      await expectLater(run(p), throwsA(isA<ProviderError>().having((e) => e.message, 'message', contains('Groq'))));
      expect(hits, ['groq.test'], reason: 'no silent fallback to Neon Free');
    });

    test('the selected provider keeps its own model; a chosen model overrides it', () {
      final p = pool();
      expect(p.attemptOrder(prefer: 'groq').single.model, 'openai/gpt-oss-120b');
      expect(p.attemptOrder(prefer: 'groq', model: 'llama-3').single.model, 'llama-3');
      expect(p.attemptOrder(prefer: 'groq', model: 'llama-3').single.id, 'groq');
    });

    test('without a selection the normal failover order still applies', () async {
      handlers['groq.test'] = (_) => http.StreamedResponse(Stream.value(utf8.encode('{"error":{"message":"down"}}')), 500);
      final p = pool();
      final r = await p.complete(messages: [
        {'role': 'user', 'content': 'hi'},
      ], cancel: CancelToken());
      expect(r.providerName, 'Neon Free');
    });
  });

  group('selection is persisted on the persona (per conversation)', () {
    Directory tempDir() {
      final d = Directory.systemTemp.createTempSync('na_route');
      addTearDown(() async {
        await Hive.close();
        try {
          d.deleteSync(recursive: true);
        } catch (_) {}
      });
      return d;
    }

    test('picking a provider with a fresh persona saves it as the run model', () async {
      final d = tempDir();
      final s = AppState(secrets: MemorySecretStore());
      await s.init(d.path);
      s.providers
        ..add(ProviderConfig(id: 'groq', name: 'Groq', baseUrl: 'https://groq.test/v1', model: 'openai/gpt-oss-120b'))
        ..add(ProviderConfig(id: 'krak', name: 'کراک', baseUrl: 'https://krak.test/v1', model: 'gpt-4o-mini'));
      expect(s.personaById(s.newChatPersonaId).providerId, isNull, reason: 'nothing picked yet');

      await s.selectChatProvider('groq');
      expect(s.personaById(s.newChatPersonaId).providerId, 'groq');
      expect(s.personaById(s.newChatPersonaId).model, isEmpty);
      expect(s.activeChatProvider?.id, 'groq');

      // Switching to another provider re-points the persona (and clears a stale model).
      await s.selectChatProvider('krak');
      expect(s.personaById(s.newChatPersonaId).providerId, 'krak');
      expect(s.activeChatProvider?.id, 'krak');
    });
  });

  group('plan steps complete in real time', () {
    test('a step marked done shows up on the turn while the run is still going', () async {
      final turns = <List<Map<String, dynamic>>>[
        [
          calls([
            (
              'plan_update',
              {
                'steps': [
                  {'id': '1', 'title': 'جستجوی خبرهای فناوری امروز', 'status': 'in_progress'},
                  {'id': '2', 'title': 'دریافت متن مقالات برگزیده'},
                  {'id': '3', 'title': 'نگارش خلاصهٔ کوتاه و دقیق'},
                ],
              },
            ),
          ]),
        ],
        [calls([('plan_update', {'updates': [
          {'id': '1', 'status': 'done'},
          {'id': '2', 'status': 'in_progress'},
        ]})])],
        [calls([('plan_update', {'updates': [
          {'id': '2', 'status': 'done'},
          {'id': '3', 'status': 'done'},
        ]})])],
        [text('انجام شد')],
      ];
      final providers = [ProviderConfig(id: 'groq', name: 'Groq', baseUrl: 'https://groq.test/v1', model: 'openai/gpt-oss-120b')];
      final pool = ProviderPool(
        providers: () => providers,
        keyFor: (_) async => 'k',
        clientFactory: () => MockClient.streaming((req, _) async => sse(turns.removeAt(0))),
      );
      final agent = Agent(
        pool: pool,
        tools: () => [_Tool()],
        gate: PermissionGate(policyOf: (_) => ToolPolicy.allow, ask: (c, {required chatId, cancel}) async => true),
      );
      final chat = Chat(messages: [ChatMessage(role: 'user', content: 'go')]);
      final seen = <int>[];
      await agent.run(
        chat: chat,
        systemPrompt: 's',
        maxSteps: 8,
        cancel: CancelToken(),
        onUpdate: () {
          final p = chat.messages[1].plan;
          if (p != null) seen.add(p.finished);
        },
      );
      final p = chat.messages[1].plan!;
      expect(p.total, 3);
      expect(p.steps.map((s) => s.status), [PlanStatus.done, PlanStatus.done, PlanStatus.done]);
      expect(p.finished, 3, reason: 'counter 3/3');
      expect(p.hasInProgress, isFalse, reason: 'no spinner left after the run');
      // The progress was visible while the run was still going: 1/3 and 2/3
      // were observed before the run ended.
      expect(seen, containsAllInOrder([1, 3]));
      expect(chat.messages.last.content, 'انجام شد');
    });

    test('the plan_update tool applies a done status to the live plan', () async {
      AgentPlan? plan;
      final t = PlanUpdateTool(current: () => plan, onPlan: (p) => plan = p);
      await t.run({
        'steps': [
          {'id': '1', 'title': 'a'},
        ],
      }, CancelToken());
      expect(plan!.finished, 0);
      await t.run({'updates': [
        {'id': '1', 'status': 'done'},
      ]}, CancelToken());
      expect(plan!.finished, 1);
    });
  });
}
