import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:neonagent/core/agent.dart';
import 'package:neonagent/core/llm.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/native.dart';
import 'package:neonagent/core/permissions.dart';
import 'package:neonagent/tools/phone_tools.dart';
import 'package:neonagent/tools/tool.dart';

/// Records every native call; the foreground app is scripted.
class FakeNative extends NativeBridge {
  FakeNative({this.fg = 'com.android.settings', this.last = 'com.android.settings', this.dump = const {}});
  String fg;
  String last;
  Map<String, dynamic> dump;
  bool a11y = true;

  /// Foreground app after a launch / moveToBack (null: stays as it is).
  String? afterRestore;
  final calls = <String>[];

  @override
  Future<bool> a11yEnabled() async => a11y;
  @override
  Future<String> currentPackage() async => fg;
  @override
  Future<String> lastTargetPackage() async => last;
  @override
  Future<bool> moveToBack() async {
    calls.add('moveToBack');
    if (afterRestore != null) fg = afterRestore!;
    return true;
  }

  @override
  Future<bool> launch(String pkg) async {
    calls.add('launch:$pkg');
    if (afterRestore != null) fg = afterRestore!;
    return true;
  }

  @override
  Future<Map<String, dynamic>> dumpScreen() async {
    calls.add('dump');
    return dump;
  }

  @override
  Future<String> tap(int x, int y, {List<String> deny = const []}) async {
    calls.add('tap');
    return 'ok';
  }

  @override
  Future<String> swipe(int x1, int y1, int x2, int y2, int ms, {List<String> deny = const []}) async {
    calls.add('swipe');
    return 'ok';
  }

  @override
  Future<String> typeText(int node, String text, {List<String> deny = const []}) async {
    calls.add('type');
    return 'ok';
  }

  @override
  Future<String> globalAction(String action) async {
    calls.add('global:$action');
    return 'ok';
  }

  @override
  Future<List<Map<String, String>>> findApps(String name) async => [
    {'label': 'Neon Agent', 'pkg': kSelfPackage},
  ];
}

Future<String> failure(Future<String> f) async {
  try {
    await f;
  } on ToolFailure catch (e) {
    return e.message;
  }
  fail('expected a ToolFailure');
}

void main() {
  final cancel = CancelToken();
  List<String> deny() => ['org.telegram'];

  group('targetRefusal', () {
    test('own package, unknown, deny list, allowed', () {
      expect(targetRefusal(kSelfPackage, deny()), kRefusedSelf);
      expect(targetRefusal('COM.SAEEDBZ.NEONAGENT', deny()), kRefusedSelf);
      expect(targetRefusal('', deny()), kRefusedUnknown);
      expect(targetRefusal(null, deny()), kRefusedUnknown);
      expect(targetRefusal('org.telegram.messenger', deny()), contains('deny list'));
      expect(targetRefusal('com.android.settings', deny()), isNull);
    });
  });

  group('phone_* actions never target NeonAgent itself', () {
    final actions = <String, Future<String> Function(FakeNative n)>{
      'phone_tap': (n) => PhoneTapTool(n, deny).run({'x': 785, 'y': 2100}, cancel),
      'phone_swipe': (n) => PhoneSwipeTool(n, deny).run({'x1': 1, 'y1': 2, 'x2': 3, 'y2': 4}, cancel),
      'phone_type': (n) => PhoneTypeTool(n, deny).run({'node': 1, 'text': 'x'}, cancel),
      'phone_key': (n) => PhoneKeyTool(n, deny).run({'key': 'back'}, cancel),
    };
    for (final e in actions.entries) {
      test('${e.key}: own package is refused, nothing sent', () async {
        final n = FakeNative(fg: kSelfPackage);
        expect(await failure(e.value(n)), kRefusedSelf);
        expect(n.calls, isEmpty);
      });
      test('${e.key}: unknown foreground app is refused', () async {
        final n = FakeNative(fg: '');
        expect(await failure(e.value(n)), kRefusedUnknown);
        expect(n.calls, isEmpty);
      });
      test('${e.key}: refused while a permission sheet is open', () async {
        final n = FakeNative();
        final r = switch (e.key) {
          'phone_tap' => PhoneTapTool(n, deny, sheetOpen: () => true).run({'x': 1, 'y': 1}, cancel),
          'phone_swipe' => PhoneSwipeTool(n, deny, sheetOpen: () => true).run({'x1': 1, 'y1': 2, 'x2': 3, 'y2': 4}, cancel),
          'phone_type' => PhoneTypeTool(n, deny, sheetOpen: () => true).run({'node': 1, 'text': 'x'}, cancel),
          _ => PhoneKeyTool(n, deny, sheetOpen: () => true).run({'key': 'back'}, cancel),
        };
        expect(await failure(r), kRefusedSheetOpen);
        expect(n.calls, isEmpty);
      });
    }

    test('other apps still work; Telegram deny list still refuses', () async {
      final n = FakeNative();
      expect(await PhoneTapTool(n, deny).run({'x': 5, 'y': 5}, cancel), 'ok');
      expect(n.calls, ['tap']);
      final t = FakeNative(fg: 'org.telegram.messenger');
      expect(await failure(PhoneTapTool(t, deny).run({'x': 5, 'y': 5}, cancel)), contains('deny list'));
      expect(t.calls, isEmpty);
    });

    test('native refusal (window under the point is NeonAgent) reaches the model', () async {
      final n = _NativeRefuses();
      expect(await failure(PhoneTapTool(n, deny).run({'x': 785, 'y': 2100}, cancel)), kRefusedSelf);
    });

    test('phone_open_app cannot open NeonAgent', () async {
      final n = FakeNative();
      expect(await failure(PhoneOpenAppTool(n, deny).run({'name': 'Neon'}, cancel)), kRefusedSelf);
      expect(n.calls, isEmpty);
    });

    test('phone_read_screen with NeonAgent in front: clear message, no dump', () async {
      final n = FakeNative(fg: kSelfPackage);
      expect(await failure(PhoneReadScreenTool(n, deny).run({}, cancel)), kSelfForeground);
      expect(n.calls, isEmpty);
    });
  });

  group('snapshot filtering', () {
    final permissionSheet = [
      {'p': kSelfPackage, 't': '[3] Button "Allow once" (785,2100) {click}'},
      {'p': kSelfPackage, 't': '[4] Button "Deny" (300,2100) {click}'},
    ];

    test('own-package nodes (incl. "Allow once") are dropped', () async {
      final n = FakeNative(
        dump: {
          'pkg': 'com.android.settings',
          'text': 'ignored',
          'items': [
            {'p': 'com.android.settings', 't': '[0] TextView "Wi-Fi" (100,200)'},
            ...permissionSheet,
            {'p': '', 't': '[5] Button "Allow" (1,1)'},
          ],
        },
      );
      final out = await PhoneReadScreenTool(n, deny).run({}, cancel);
      expect(out, contains('app: com.android.settings'));
      expect(out, contains('Wi-Fi'));
      expect(out, isNot(contains('Allow once')));
      expect(out, isNot(contains('Deny')));
      expect(out, isNot(contains('"Allow"')));
    });

    test('nothing left after filtering: clear message instead of Neon content', () {
      expect(
        () => buildSnapshot({'pkg': 'com.android.settings', 'items': permissionSheet}, deny()),
        throwsA(isA<ToolFailure>().having((e) => e.message, 'message', kSelfForeground)),
      );
    });

    test('dump of NeonAgent itself or of an unknown app is refused', () {
      expect(
        () => buildSnapshot({'pkg': kSelfPackage, 'items': permissionSheet}, deny()),
        throwsA(isA<ToolFailure>().having((e) => e.message, 'message', kSelfForeground)),
      );
      expect(() => buildSnapshot({'pkg': '', 'text': 'x'}, deny()), throwsA(isA<ToolFailure>().having((e) => e.message, 'message', kRefusedUnknown)));
      expect(
        () => buildSnapshot({'error': kSelfForeground}, deny()),
        throwsA(isA<ToolFailure>().having((e) => e.message, 'message', kSelfForeground)),
      );
    });
  });

  group('bring the target app back after Allow', () {
    test('relaunches the last target and waits until it is in front', () async {
      final n = FakeNative(fg: kSelfPackage, last: 'com.android.settings')..afterRestore = 'com.android.settings';
      expect(await bringTargetForward(n, deny(), poll: const Duration(milliseconds: 5)), isNull);
      expect(n.calls, ['launch:com.android.settings']);
    });

    test('target already in front: nothing to do', () async {
      final n = FakeNative();
      expect(await bringTargetForward(n, deny()), isNull);
      expect(n.calls, isEmpty);
    });

    test('no known / denied target: moves NeonAgent to the back', () async {
      final n = FakeNative(fg: kSelfPackage, last: 'org.telegram.messenger')..afterRestore = 'com.miui.home';
      expect(await bringTargetForward(n, deny(), poll: const Duration(milliseconds: 5)), isNull);
      expect(n.calls, ['moveToBack']);
    });

    test('NeonAgent stays in front: fails closed after the timeout', () async {
      final n = FakeNative(fg: kSelfPackage);
      final r = await bringTargetForward(n, deny(), timeout: const Duration(milliseconds: 60), poll: const Duration(milliseconds: 10));
      expect(r, startsWith('refused: NeonAgent is still in the foreground'));
    });

    test('phone tools need it, phone_open_app does not', () {
      expect(needsTargetInFront('phone_tap'), isTrue);
      expect(needsTargetInFront('phone_read_screen'), isTrue);
      expect(needsTargetInFront('phone_key'), isTrue);
      expect(needsTargetInFront('phone_open_app'), isFalse);
      expect(needsTargetInFront('shell'), isFalse);
    });
  });

  group('agent loop pauses while a permission sheet is open', () {
    test('gate reports the open sheet and whenIdle waits for the answer', () async {
      final answer = Completer<bool>();
      final g = PermissionGate(policyOf: (_) => ToolPolicy.ask, ask: (_, {required chatId, cancel}) => answer.future);
      final decision = g.check(ToolCallRec(id: 'a', name: 'phone_tap', args: '{}'));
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

    test('no screen read runs until the sheet is answered, then the target is restored first', () async {
      final turns = [
        [_toolTurn('phone_read_screen')],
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
      final n = FakeNative(
        fg: kSelfPackage,
        dump: {
          'pkg': 'com.android.settings',
          'items': [
            {'p': 'com.android.settings', 't': '[0] TextView "Wi-Fi" (1,1)'},
          ],
        },
      )..afterRestore = 'com.android.settings';
      final answer = Completer<bool>();
      late PermissionGate gate;
      gate = PermissionGate(
        policyOf: (_) => ToolPolicy.ask,
        ask: (_, {required chatId, cancel}) => answer.future,
        beforeRun: (call, c) async =>
            needsTargetInFront(call.name) ? bringTargetForward(n, deny(), poll: const Duration(milliseconds: 5), cancel: c) : null,
      );
      final agent = Agent(
        pool: pool,
        tools: () => [PhoneReadScreenTool(n, deny, sheetOpen: () => gate.sheetPending)],
        gate: gate,
      );
      final chat = Chat(
        messages: [ChatMessage(role: 'user', content: 'read')],
      );
      final run = agent.run(chat: chat, systemPrompt: 's', maxSteps: 5, cancel: CancelToken(), onUpdate: () {});
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(gate.sheetPending, isTrue);
      expect(n.calls, isEmpty, reason: 'nothing may run while the sheet is open');
      answer.complete(true);
      await run;
      expect(n.calls, ['launch:com.android.settings', 'dump']);
      final tc = chat.messages[1].toolCalls.single;
      expect(tc.status, ToolStatus.done);
      expect(tc.result, contains('Wi-Fi'));
      expect(tc.result, isNot(contains(kSelfPackage)));
    });

    test('restore that times out: the tool does not run', () async {
      final turns = [
        [_toolTurn('phone_tap', '{"x":785,"y":2100}')],
        [_textTurn('ok')],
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
      final n = FakeNative(fg: kSelfPackage);
      final gate = PermissionGate(
        policyOf: (_) => ToolPolicy.ask,
        ask: (_, {required chatId, cancel}) async => true,
        beforeRun: (call, c) async =>
            bringTargetForward(n, deny(), timeout: const Duration(milliseconds: 40), poll: const Duration(milliseconds: 10)),
      );
      final agent = Agent(pool: pool, tools: () => [PhoneTapTool(n, deny)], gate: gate);
      final chat = Chat(
        messages: [ChatMessage(role: 'user', content: 'tap')],
      );
      await agent.run(chat: chat, systemPrompt: 's', maxSteps: 5, cancel: CancelToken(), onUpdate: () {});
      final tc = chat.messages[1].toolCalls.single;
      expect(tc.status, ToolStatus.error);
      expect(tc.result, contains('still in the foreground'));
      expect(n.calls.where((c) => c == 'tap'), isEmpty);
    });
  });
}

class _NativeRefuses extends FakeNative {
  @override
  Future<String> tap(int x, int y, {List<String> deny = const []}) async => 'error: $kRefusedSelf';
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
