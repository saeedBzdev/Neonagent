import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:neonagent/core/agent.dart';
import 'package:neonagent/core/llm.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/permissions.dart';
import 'package:neonagent/tools/tool.dart';

class FakeTool extends AgentTool {
  @override
  final String name;
  int runs = 0;
  FakeTool(this.name);
  @override
  String get description => 'fake';
  @override
  Map<String, dynamic> get parameters => obj({});
  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    runs++;
    return 'ran $name';
  }
}

ToolCallRec call(String n) => ToolCallRec(id: 'c', name: n, args: '{}');

void main() {
  group('PermissionGate', () {
    test('allow / deny / ask', () async {
      final policies = {'a': ToolPolicy.allow, 'd': ToolPolicy.deny};
      var asked = <String>[];
      var answer = true;
      final g = PermissionGate(
        policyOf: (t) => policies[t] ?? ToolPolicy.ask,
        ask: (c, {required chatId, cancel}) async {
          asked.add(c.name);
          return answer;
        },
      );
      expect(await g.check(call('a')), GateDecision.allowed);
      expect(await g.check(call('d')), GateDecision.deniedByPolicy);
      expect(asked, isEmpty);
      expect(await g.check(call('shell')), GateDecision.allowed);
      answer = false;
      expect(await g.check(call('shell')), GateDecision.deniedByUser);
      expect(asked, ['shell', 'shell']);
    });

    test('"ask" with no UI attached is a denial', () async {
      final g = PermissionGate(policyOf: (_) => ToolPolicy.ask);
      expect(await g.check(call('shell')), GateDecision.deniedByUser);
    });

    test('default policy: read-only tools allowed, the rest ask', () {
      final s = AppSettings();
      for (final t in ['shell', 'ssh_run', 'phone_open_app', 'clipboard_read', 'file_write', 'fetch_url', 'file_read']) {
        expect(s.policyFor(t), ToolPolicy.ask);
      }
      for (final t in ['web_search', 'datetime', 'file_list']) {
        expect(s.policyFor(t), ToolPolicy.allow);
      }
      s.policies['web_search'] = ToolPolicy.ask;
      expect(AppSettings.fromJson(s.toJson()).policyFor('web_search'), ToolPolicy.ask);
      expect(AppSettings.fromJson(s.toJson()).policyFor('shell'), ToolPolicy.ask);
    });
  });

  group('Agent loop', () {
    late List<List<Map<String, dynamic>>> turns; // scripted model replies
    late List<Map<String, dynamic>> sentBodies;

    ProviderPool pool() => ProviderPool(
      providers: () => [ProviderConfig(id: 'p', name: 'P', baseUrl: 'https://p.test/v1', model: 'm')],
      keyFor: (_) async => 'k',
      clientFactory: () => MockClient.streaming((req, body) async {
        sentBodies.add(jsonDecode(await body.bytesToString()) as Map<String, dynamic>);
        final chunks = turns.removeAt(0);
        final s = '${chunks.map((c) => 'data: ${jsonEncode(c)}\n\n').join()}data: [DONE]\n\n';
        return http.StreamedResponse(Stream.value(utf8.encode(s)), 200, headers: {'content-type': 'text/event-stream'});
      }),
    );

    Map<String, dynamic> toolTurn(String name) => {
      'choices': [
        {
          'delta': {
            'tool_calls': [
              {
                'index': 0,
                'id': 'call_$name',
                'function': {'name': name, 'arguments': '{}'},
              },
            ],
          },
        },
      ],
    };
    Map<String, dynamic> textTurn(String t) => {
      'choices': [
        {
          'delta': {'content': t},
        },
      ],
    };

    setUp(() {
      sentBodies = [];
    });

    test('denied tool is not run and the model is told', () async {
      turns = [
        [toolTurn('shell')],
        [textTurn('ok, I will not run it')],
      ];
      final shell = FakeTool('shell');
      final agent = Agent(
        pool: pool(),
        tools: () => [shell],
        gate: PermissionGate(policyOf: (_) => ToolPolicy.ask, ask: (_, {required chatId, cancel}) async => false),
      );
      final chat = Chat(
        messages: [ChatMessage(role: 'user', content: 'ls')],
      );
      await agent.run(chat: chat, systemPrompt: 'sys', maxSteps: 5, cancel: CancelToken(), onUpdate: () {});
      expect(shell.runs, 0);
      final tc = chat.messages[1].toolCalls.single;
      expect(tc.status, ToolStatus.denied);
      expect(tc.result, contains('declined'));
      final toolMsg = (sentBodies[1]['messages'] as List).firstWhere((m) => m['role'] == 'tool');
      expect(toolMsg['content'], contains('declined'));
      expect(chat.messages.last.content, 'ok, I will not run it');
    });

    test('allowed tool runs and its result goes back to the model', () async {
      turns = [
        [toolTurn('datetime')],
        [textTurn('done')],
      ];
      final dt = FakeTool('datetime');
      final agent = Agent(
        pool: pool(),
        tools: () => [dt],
        gate: PermissionGate(policyOf: (_) => ToolPolicy.allow),
      );
      final chat = Chat(
        messages: [ChatMessage(role: 'user', content: 'time')],
      );
      await agent.run(chat: chat, systemPrompt: 's', maxSteps: 5, cancel: CancelToken(), onUpdate: () {});
      expect(dt.runs, 1);
      expect(chat.messages[1].toolCalls.single.status, ToolStatus.done);
      // The agent's own plan_update tool is always offered after the given ones.
      expect([for (final t in sentBodies[0]['tools'] as List) t['function']['name']], ['datetime', 'plan_update']);
      final toolMsg = (sentBodies[1]['messages'] as List).firstWhere((m) => m['role'] == 'tool');
      expect(toolMsg['content'], wrapUntrusted('datetime', 'ran datetime'));
    });

    test('max steps stops a looping model', () async {
      turns = [
        for (var i = 0; i < 3; i++) [toolTurn('datetime')],
      ];
      final agent = Agent(
        pool: pool(),
        tools: () => [FakeTool('datetime')],
        gate: PermissionGate(policyOf: (_) => ToolPolicy.allow),
      );
      final chat = Chat(
        messages: [ChatMessage(role: 'user', content: 'loop')],
      );
      await agent.run(chat: chat, systemPrompt: 's', maxSteps: 3, cancel: CancelToken(), onUpdate: () {});
      expect(sentBodies.length, 3);
      expect(chat.messages.last.error, 'max-steps');
    });

    test('unknown tool name is reported as an error, not run', () async {
      turns = [
        [toolTurn('rm_rf')],
        [textTurn('sorry')],
      ];
      final agent = Agent(
        pool: pool(),
        tools: () => [],
        gate: PermissionGate(policyOf: (_) => ToolPolicy.allow),
      );
      final chat = Chat(
        messages: [ChatMessage(role: 'user', content: 'x')],
      );
      await agent.run(chat: chat, systemPrompt: 's', maxSteps: 5, cancel: CancelToken(), onUpdate: () {});
      expect(chat.messages[1].toolCalls.single.status, ToolStatus.error);
    });
  });
}
