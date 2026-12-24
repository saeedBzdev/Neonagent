import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:neonagent/core/agent.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/llm.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/native.dart';
import 'package:neonagent/core/permissions.dart';
import 'package:neonagent/tools/phone_tools.dart';
import 'package:neonagent/tools/tool.dart';

/// Records native calls; findApps returns a fixed list.
class FakeNative extends NativeBridge {
  final calls = <String>[];
  @override
  Future<List<Map<String, String>>> findApps(String name) async => [
    {'label': 'Neon Agent', 'pkg': kSelfPackage},
    {'label': 'Settings', 'pkg': 'com.android.settings'},
  ].where((a) => a['label']!.toLowerCase().contains(name.toLowerCase())).toList();
  @override
  Future<bool> launch(String pkg) async {
    calls.add('launch:$pkg');
    return true;
  }
}

Future<String> _failure(Future<String> f) async {
  try {
    await f;
  } on ToolFailure catch (e) {
    return e.message;
  }
  fail('expected a ToolFailure');
}

void main() {
  final cancel = CancelToken();

  group('no screen access', () {
    test('screen tools are gone; phone_open_app is the only phone tool', () {
      expect(kToolNames.where((t) => t.startsWith('phone_')), ['phone_open_app']);
      expect(kToolNames.toSet().intersection(kRemovedTools), isEmpty);
      expect(isHighRisk('phone_open_app'), isTrue);
      expect(needsFreshConsent('phone_open_app'), isTrue);
    });

    test('old settings naming removed tools and a deny list still load', () {
      final s = AppSettings.fromJson({
        'policies': {'phone_tap': 'allow', 'phone_read_screen': 'deny', 'phone_key': 'bogus', 'shell': 'deny', 'mcp__x__y': 'ask'},
        'denyList': ['com.bank'],
        'denyListVersion': 1,
      });
      expect(s.policies.keys, unorderedEquals(['shell', 'mcp__x__y']));
      expect(s.policyFor('shell'), ToolPolicy.deny);
      expect(s.toJson().containsKey('denyList'), isFalse);
      expect(jsonEncode(s.toJson()), isNot(contains('phone_tap')));
    });

    test('phone_open_app launches other apps and refuses NeonAgent itself', () async {
      final n = FakeNative();
      expect(await PhoneOpenAppTool(n).run({'name': 'Settings'}, cancel), contains('com.android.settings'));
      expect(await _failure(PhoneOpenAppTool(n).run({'name': 'Neon'}, cancel)), kRefusedSelf);
      expect(await _failure(PhoneOpenAppTool(n).run({'name': 'Nothing'}, cancel)), contains('no installed app'));
      expect(n.calls, ['launch:com.android.settings']);
    });
  });

  group('agent loop pauses while a permission sheet is open', () {
    test('gate reports the open sheet and whenIdle waits for the answer', () async {
      final answer = Completer<bool>();
      final g = PermissionGate(policyOf: (_) => ToolPolicy.ask, ask: (_, {required chatId, cancel}) => answer.future);
      final decision = g.check(ToolCallRec(id: 'a', name: 'shell', args: '{}'));
      expect(g.sheetPending, isTrue);
      var idle = false;
      unawaited(g.whenIdle().then((_) => idle = true));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(idle, isFalse);
      answer.complete(true);
      expect(await decision, GateDecision.allowed);
      await Future<void>.delayed(Duration.zero);
      expect(idle, isTrue);
      expect(g.sheetPending, isFalse);
    });

    test('no tool runs until the sheet is answered; a removed tool id is refused', () async {
      final turns = [
        [_toolTurn('phone_open_app', '{"name":"Settings"}')],
        [_toolTurn('phone_tap', '{"x":1,"y":2}')],
        [_textTurn('done')],
      ];
      final pool = ProviderPool(
        providers: () => [ProviderConfig(id: 'p', name: 'P', baseUrl: 'https://p.test/v1', model: 'm')],
        keyFor: (_) async => 'k',
        clientFactory: () => MockClient.streaming((req, body) async {
          await body.drain<void>();
          final chunks = turns.removeAt(0);
          final s = '${chunks.map((c) => 'data: ${jsonEncode(c)}\n\n').join()}data: [DONE]\n\n';
          return http.StreamedResponse(Stream.value(utf8.encode(s)), 200, headers: {'content-type': 'text/event-stream'});
        }),
      );
      final n = FakeNative();
      final answer = Completer<bool>();
      final gate = PermissionGate(policyOf: (_) => ToolPolicy.ask, ask: (_, {required chatId, cancel}) => answer.future);
      final agent = Agent(pool: pool, tools: () => [PhoneOpenAppTool(n)], gate: gate);
      final chat = Chat(messages: [ChatMessage(role: 'user', content: 'open settings')]);
      final run = agent.run(chat: chat, systemPrompt: 's', maxSteps: 5, cancel: CancelToken(), onUpdate: () {});
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(gate.sheetPending, isTrue);
      expect(n.calls, isEmpty, reason: 'nothing may run while the sheet is open');
      answer.complete(true);
      await run;
      expect(n.calls, ['launch:com.android.settings']);
      final calls = [for (final m in chat.messages) ...m.toolCalls];
      expect(calls.first.status, ToolStatus.done);
      final tap = calls.firstWhere((c) => c.name == 'phone_tap');
      expect(tap.status, isNot(ToolStatus.done));
    });
  });
}

Map<String, dynamic> _toolTurn(String name, [String args = '{}']) => {
  'choices': [
    {
      'delta': {
        'tool_calls': [
          {
            'index': 0,
            'id': 'call_$name',
            'function': {'name': name, 'arguments': args},
          },
        ],
      },
    },
  ],
};

Map<String, dynamic> _textTurn(String t) => {
  'choices': [
    {
      'delta': {'content': t},
    },
  ],
};
