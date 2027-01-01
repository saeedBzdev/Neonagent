import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/agent.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/export/chat_export.dart';
import 'package:neonagent/core/export/pdf_export.dart';
import 'package:neonagent/core/llm.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/permissions.dart';
import 'package:neonagent/core/plan.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/core/tool_audit.dart';
import 'package:neonagent/l10n/app_localizations.dart';
import 'package:neonagent/tools/plan_tool.dart';
import 'package:neonagent/tools/tool.dart';
import 'package:neonagent/ui/chat/message_widgets.dart';
import 'package:neonagent/ui/chat/plan_card.dart';
import 'package:neonagent/ui/theme.dart';

Widget host(Widget child, {Locale locale = const Locale('en')}) => MaterialApp(
  theme: buildTheme(Brightness.light),
  locale: locale,
  supportedLocales: L.supportedLocales,
  localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

http.StreamedResponse _sse(List<Object> chunks) {
  final body = '${chunks.map((c) => 'data: ${jsonEncode(c)}\n\n').join()}data: [DONE]\n\n';
  return http.StreamedResponse(Stream.value(utf8.encode(body)), 200, headers: {'content-type': 'text/event-stream'});
}

Map<String, dynamic> _calls(List<(String, Object)> calls) => {
  'choices': [
    {
      'delta': {
        'tool_calls': [
          for (var i = 0; i < calls.length; i++)
            {
              'index': i,
              'id': 'c$i',
              'function': {'name': calls[i].$1, 'arguments': jsonEncode(calls[i].$2)},
            },
        ],
      },
    },
  ],
};

Map<String, dynamic> _text(String t) => {
  'choices': [
    {
      'delta': {'content': t},
    },
  ],
};

final _three = {
  'steps': [
    {'id': '1', 'title': 'Search the web', 'status': 'in_progress'},
    {'id': '2', 'title': 'Read two pages'},
    {'id': '3', 'title': 'Write the summary'},
  ],
};

class _Tool extends AgentTool {
  @override
  final String name;
  final void Function()? onRun;
  _Tool(this.name, {this.onRun});
  @override
  String get description => 't';
  @override
  Map<String, dynamic> get parameters => obj({});
  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    onRun?.call();
    return 'ok';
  }
}

ProviderPool _pool(List<List<Object>> turns, {List<String>? bodies, int failAt = -1}) {
  var n = 0;
  return ProviderPool(
    providers: () => [ProviderConfig(id: 'p', name: 'P', baseUrl: 'https://p.test/v1', model: 'm')],
    keyFor: (_) async => 'k',
    clientFactory: () => MockClient.streaming((req, body) async {
      final b = await utf8.decodeStream(body);
      bodies?.add(b);
      if (n++ == failAt) return http.StreamedResponse(Stream.value(utf8.encode('{"error":"bad"}')), 400);
      return _sse(turns.removeAt(0));
    }),
  );
}

ExportFonts _fonts() {
  ByteData f(String p) => ByteData.sublistView(File(p).readAsBytesSync());
  return ExportFonts(regular: f('assets/fonts/Vazirmatn-Regular.ttf'), bold: f('assets/fonts/Vazirmatn-Bold.ttf'), mono: f('assets/fonts/FiraMono-Regular.ttf'));
}

void main() {
  group('validation', () {
    test('a full plan is accepted; status defaults to pending', () {
      final p = applyPlanUpdate(null, _three);
      expect(p.total, 3);
      expect(p.steps.map((s) => s.status), [PlanStatus.inProgress, PlanStatus.pending, PlanStatus.pending]);
      expect(planSummary(p), 'plan saved: 0/3 finished; in progress: 1');
    });

    test('limits: 1-20 steps, title ≤ 120, note ≤ 200, id ≤ 40, unique ids', () {
      Map<String, dynamic> steps(List<Map<String, Object?>> s) => {'steps': s};
      expect(() => applyPlanUpdate(null, steps([])), throwsA(isA<PlanError>()));
      final twenty = [for (var i = 0; i < 20; i++) {'id': '$i', 'title': 'step $i'}];
      expect(applyPlanUpdate(null, steps(twenty)).total, 20);
      expect(() => applyPlanUpdate(null, steps([...twenty, {'id': 'x', 'title': 'x'}])), throwsA(isA<PlanError>()));
      expect(applyPlanUpdate(null, steps([{'id': '1', 'title': 'ی' * 120}])).steps.single.title.runes.length, 120);
      expect(() => applyPlanUpdate(null, steps([{'id': '1', 'title': 'a' * 121}])), throwsA(isA<PlanError>()));
      expect(() => applyPlanUpdate(null, steps([{'id': '1', 'title': '   '}])), throwsA(isA<PlanError>()));
      expect(() => applyPlanUpdate(null, steps([{'id': '1'}])), throwsA(isA<PlanError>()));
      expect(() => applyPlanUpdate(null, steps([{'id': '1', 'title': 'a', 'note': 'n' * 201}])), throwsA(isA<PlanError>()));
      expect(() => applyPlanUpdate(null, steps([{'id': 'i' * 41, 'title': 'a'}])), throwsA(isA<PlanError>()));
      expect(() => applyPlanUpdate(null, steps([{'id': '1', 'title': 'a'}, {'id': '1', 'title': 'b'}])), throwsA(isA<PlanError>()));
      expect(() => applyPlanUpdate(null, steps([{'id': '1', 'title': 'a', 'status': 'stopped'}])), throwsA(isA<PlanError>()), reason: 'only the app sets stopped');
      expect(() => applyPlanUpdate(null, steps([{'id': '1', 'title': 'a', 'status': 'running'}])), throwsA(isA<PlanError>()));
      expect(() => applyPlanUpdate(null, {'steps': 'nope'}), throwsA(isA<PlanError>()));
      expect(() => applyPlanUpdate(null, {}), throwsA(isA<PlanError>()));
      expect(() => applyPlanUpdate(null, {'updates': [{'id': '1', 'status': 'done'}]}), throwsA(isA<PlanError>()), reason: 'no plan yet');
      // A JSON-string array (some models) is read.
      expect(applyPlanUpdate(null, {'steps': jsonEncode(_three['steps'])}).total, 3);
    });

    test('control and bidi-override characters are removed; ZWNJ stays', () {
      final p = applyPlanUpdate(null, {
        'steps': [
          {'id': ' 1\u202E', 'title': 'a\u202Eevil\u202C\nline\ttab\u0000\u2066x\u2069', 'note': '\u200Fnote\u0007'},
          {'id': '2', 'title': 'می‌خواهم'},
        ],
      });
      expect(p.steps.first.id, '1');
      expect(p.steps.first.title, 'aevil line tab x');
      expect(p.steps.first.note, 'note');
      expect(p.steps.last.title, 'می\u200Cخواهم');
    });

    test('tool returns an error to the model for bad input and keeps the old plan', () async {
      AgentPlan? plan;
      final t = PlanUpdateTool(current: () => plan, onPlan: (p) => plan = p);
      expect(await t.run(_three, CancelToken()), startsWith('plan saved'));
      expect(() => t.run({'updates': [{'id': '9', 'status': 'done'}]}, CancelToken()), throwsA(isA<ToolFailure>()));
      expect(plan!.total, 3);
      expect(t.schema['function']['name'], kPlanUpdateTool);
    });
  });

  group('status transitions', () {
    test('pending → in_progress → done; done and skipped are final; failed can retry', () {
      var p = applyPlanUpdate(null, _three);
      p = applyPlanUpdate(p, {
        'updates': [
          {'id': '1', 'status': 'done'},
          {'id': '2', 'status': 'in_progress', 'note': 'page 1 of 2'},
        ],
      });
      expect(p.finished, 1);
      expect(p.steps[1].note, 'page 1 of 2');
      expect(() => applyPlanUpdate(p, {'updates': [{'id': '1', 'status': 'pending'}]}), throwsA(isA<PlanError>()));
      p = applyPlanUpdate(p, {'updates': [{'id': '2', 'status': 'failed'}]});
      p = applyPlanUpdate(p, {'updates': [{'id': '2', 'status': 'in_progress'}]});
      expect(p.steps[1].status, PlanStatus.inProgress);
      p = applyPlanUpdate(p, {'updates': [{'id': '3', 'status': 'skipped'}]});
      expect(() => applyPlanUpdate(p, {'updates': [{'id': '3', 'status': 'done'}]}), throwsA(isA<PlanError>()));
      // A full replace also respects finished steps: re-sending the whole
      // plan never resets a done step (the duplicate "plan runs again" fix).
      final p2 = applyPlanUpdate(p, {'steps': [{'id': '1', 'title': 'again', 'status': 'pending'}]});
      expect(p2.steps.single.status, PlanStatus.done);
      expect(planTransitionAllowed(PlanStatus.pending, PlanStatus.done), isTrue);
      expect(planTransitionAllowed(PlanStatus.inProgress, PlanStatus.stopped), isFalse);
      expect(planTransitionAllowed(PlanStatus.stopped, PlanStatus.inProgress), isTrue);
      expect(p.finished, 2, reason: 'done + skipped count as finished');
    });
  });

  group('agent loop', () {
    test('plan_update runs without a permission sheet, is logged auto, lives on the first message of the turn', () async {
      final bodies = <String>[];
      final turns = <List<Object>>[
        [_calls([('plan_update', _three)])],
        [_calls([('plan_update', {'updates': [{'id': '1', 'status': 'done'}, {'id': '2', 'status': 'done'}, {'id': '3', 'status': 'done'}]})])],
        [_text('All done')],
      ];
      var asked = 0;
      final gate = PermissionGate(policyOf: (_) => ToolPolicy.ask, ask: (c, {required chatId, cancel}) async {
        asked++;
        return false;
      });
      final log = <(String, AuditDecision, AuditStatus)>[];
      final agent = Agent(
        pool: _pool(turns, bodies: bodies),
        // A same-named tool from elsewhere (an MCP server) never replaces the built-in one.
        tools: () => [_Tool('plan_update')],
        gate: gate,
        onToolAudit: (chat, call, d, s, took) => log.add((call.name, d, s)),
      );
      final chat = Chat(messages: [ChatMessage(role: 'user', content: 'go')]);
      await agent.run(chat: chat, systemPrompt: 's', maxSteps: 5, cancel: CancelToken(), onUpdate: () {});
      expect(asked, 0);
      expect(log, [('plan_update', AuditDecision.auto, AuditStatus.ok), ('plan_update', AuditDecision.auto, AuditStatus.ok)]);
      final first = chat.messages[1];
      expect(first.plan!.finished, 3);
      expect(chat.messages.skip(2).every((m) => m.plan == null), isTrue);
      expect(chat.messages.last.content, 'All done');
      final tools = (jsonDecode(bodies.first)['tools'] as List).map((t) => t['function']['name']).toList();
      expect(tools.where((n) => n == 'plan_update').length, 1);
    });

    test('stop marks in-progress steps stopped', () async {
      final cancel = CancelToken();
      final turns = <List<Object>>[
        [_calls([('plan_update', _three), ('slow', <String, Object>{})])],
      ];
      final agent = Agent(
        pool: _pool(turns),
        tools: () => [_Tool('slow', onRun: cancel.cancel)],
        gate: PermissionGate(policyOf: (_) => ToolPolicy.allow, ask: (c, {required chatId, cancel}) async => true),
      );
      final chat = Chat(messages: [ChatMessage(role: 'user', content: 'go')]);
      await agent.run(chat: chat, systemPrompt: 's', maxSteps: 5, cancel: cancel, onUpdate: () {});
      final p = chat.messages[1].plan!;
      expect(p.steps.map((s) => s.status), [PlanStatus.stopped, PlanStatus.pending, PlanStatus.pending]);
    });

    test('a failed model call marks in-progress steps stopped; a finished run leaves the plan as is', () async {
      final turns = <List<Object>>[
        [_calls([('plan_update', _three)])],
      ];
      final agent = Agent(
        pool: _pool(turns, failAt: 1),
        tools: () => [],
        gate: PermissionGate(policyOf: (_) => ToolPolicy.allow, ask: (c, {required chatId, cancel}) async => true),
      );
      final chat = Chat(messages: [ChatMessage(role: 'user', content: 'go')]);
      await agent.run(chat: chat, systemPrompt: 's', maxSteps: 5, cancel: CancelToken(), onUpdate: () {});
      expect(chat.messages.last.error, isNotNull);
      expect(chat.messages[1].plan!.steps.first.status, PlanStatus.stopped);

      final ok = Agent(
        pool: _pool([
          [_calls([('plan_update', _three)])],
          [_text('ok')],
        ]),
        tools: () => [],
        gate: PermissionGate(policyOf: (_) => ToolPolicy.allow, ask: (c, {required chatId, cancel}) async => true),
      );
      final c2 = Chat(messages: [ChatMessage(role: 'user', content: 'go')]);
      await ok.run(chat: c2, systemPrompt: 's', maxSteps: 5, cancel: CancelToken(), onUpdate: () {});
      expect(c2.messages[1].plan!.steps.first.status, PlanStatus.inProgress);
    });

    test('the system prompt asks for a plan on 3+ step tasks', () async {
      final d = Directory.systemTemp.createTempSync('na_p12sp');
      addTearDown(() async {
        await Hive.close();
        d.deleteSync(recursive: true);
      });
      final s = AppState(secrets: MemorySecretStore());
      await s.init(d.path);
      final sp = s.effectiveSystemPrompt('base', withMemory: false);
      expect(sp, contains(kPlanRule));
      expect(kPlanRule, contains('3 or more steps'));
      expect(kPlanRule, contains("user's language"));
    });
  });

  group('persistence', () {
    test('saved with the message, read back; old messages without a plan still load', () {
      final m = ChatMessage(role: 'assistant', content: 'a', plan: applyPlanUpdate(null, _three));
      final back = ChatMessage.fromJson(jsonDecode(jsonEncode(m.toJson())) as Map<String, dynamic>);
      expect(back.plan!.steps.map((s) => (s.id, s.title, s.status)), m.plan!.steps.map((s) => (s.id, s.title, s.status)));
      final old = ChatMessage.fromJson({'id': 'x', 'role': 'assistant', 'content': 'hi', 'at': 1});
      expect(old.plan, isNull);
      expect(ChatMessage(role: 'assistant').toJson().containsKey('plan'), isFalse);
      // Malformed or tampered saved data is cleaned, never fatal.
      final bad = ChatMessage.fromJson({
        'role': 'assistant',
        'plan': {
          'steps': [
            {'id': '1', 'title': 'x\u202Ey', 'status': 'weird'},
            'junk',
            {'id': '1', 'title': 'dup'},
            {'title': 'no id'},
          ],
        },
      });
      expect(bad.plan!.steps.single.title, 'xy');
      expect(bad.plan!.steps.single.status, PlanStatus.pending);
      expect(ChatMessage.fromJson({'role': 'assistant', 'plan': 'nonsense'}).plan, isNull);
    });

    test('encrypted chats box keeps the plan across a restart; a temporary chat keeps it in RAM only', () async {
      final d = Directory.systemTemp.createTempSync('na_p12');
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
          ChatMessage(role: 'assistant', content: 'a', plan: applyPlanUpdate(null, _three)),
        ],
      );
      s.chats[c.id] = c;
      await s.restoreChat(c);
      s.startTemporaryChat();
      final temp = s.current!;
      temp.messages.add(ChatMessage(role: 'assistant', plan: applyPlanUpdate(null, {'steps': [{'id': '1', 'title': 'TEMPSECRETSTEP'}]})));
      expect(s.current!.messages.last.plan!.steps.single.title, 'TEMPSECRETSTEP');
      await Hive.close();
      final raw = latin1.decode(File('${d.path}/db/chats_enc.hive').readAsBytesSync(), allowInvalid: true);
      expect(raw.contains('Search the web'), isFalse, reason: 'encrypted at rest');
      expect(raw.contains('TEMPSECRETSTEP'), isFalse);
      final s2 = AppState(secrets: secrets);
      await s2.init(d.path);
      expect(s2.chats[c.id]!.messages.last.plan!.steps.first.title, 'Search the web');
      expect(s2.chats.values.any((x) => x.messages.any((m) => m.plan?.steps.any((st) => st.title == 'TEMPSECRETSTEP') ?? false)), isFalse);
    });
  });

  group('plan card', () {
    AgentPlan plan() => applyPlanUpdate(null, {
      'steps': [
        {'id': '1', 'title': 'جستجو در وب', 'status': 'done'},
        {'id': '2', 'title': 'Read pages', 'status': 'in_progress'},
        {'id': '3', 'title': 'Write summary'},
      ],
    });

    testWidgets('en: progress, spinner while live, labels, collapse', (t) async {
      await t.pumpWidget(host(PlanCard(plan: plan(), live: true)));
      await t.pump();
      expect(find.text('Plan'), findsOneWidget);
      expect(find.text('1/3'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.bySemanticsLabel('Read pages, In progress'), findsOneWidget);
      expect(find.bySemanticsLabel('Plan: 1 of 3 steps finished'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('plan-toggle')));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Write summary'), findsNothing);
    });

    testWidgets('fa: RTL, Persian labels, no spinner when read-only; stopped shown', (t) async {
      final p = plan()..markStopped();
      await t.pumpWidget(host(PlanCard(plan: p), locale: const Locale('fa')));
      await t.pump();
      expect(find.text('برنامه'), findsOneWidget);
      expect(find.text('1/3'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byIcon(Icons.stop_circle_outlined), findsOneWidget);
      expect(find.bySemanticsLabel('Read pages, متوقف شد'), findsOneWidget);
      expect(find.bySemanticsLabel('برنامه: 1 از 3 مرحله تمام شده'), findsOneWidget);
      expect(Directionality.of(t.element(find.byType(PlanCard))), TextDirection.rtl);
      final fa = t.widget<Text>(find.text('جستجو در وب'));
      expect(fa.textDirection, TextDirection.rtl);
      final en = t.widget<Text>(find.text('Read pages'));
      expect(en.textDirection, TextDirection.ltr);
    });

    testWidgets('assistant block shows the card and hides plan_update tool cards', (t) async {
      final m = ChatMessage(
        role: 'assistant',
        plan: plan(),
        toolCalls: [ToolCallRec(id: '1', name: 'plan_update', args: '{}', status: ToolStatus.done, result: 'plan saved')],
      );
      await t.pumpWidget(host(AssistantBlock(msg: m, workspace: '/tmp', streaming: false, canRegenerate: false, onRegenerate: () {})));
      await t.pump();
      expect(find.byType(PlanCard), findsOneWidget);
      expect(find.text('plan_update'), findsNothing);
      expect(find.text('Plan'), findsOneWidget, reason: 'no tool card titled "Plan"');
    });
  });

  group('export', () {
    ExportLabels labels() => ExportLabels(
      you: 'You',
      assistant: 'Assistant',
      exportedOn: 'Exported',
      tools: 'Tools',
      attachments: 'Attachments',
      files: 'Files',
      error: 'Error',
      mathNote: 'm',
      pageTemplate: 'Page $kPageMark of $kTotalMark',
      status: (s) => s,
      plan: 'Plan',
      planStatus: (s) => s == 'failed' ? 'Failed' : s,
    );

    Chat chat() {
      var p = applyPlanUpdate(null, {
        'steps': [
          {'id': '1', 'title': 'Open [link](https://evil.test) now', 'status': 'done'},
          {'id': '2', 'title': 'گام دوم', 'status': 'failed'},
          {'id': '3', 'title': 'Third'},
        ],
      });
      p = p.copy();
      return Chat(
        title: 't',
        messages: [
          ChatMessage(role: 'user', content: 'q'),
          ChatMessage(
            role: 'assistant',
            content: 'answer',
            plan: p,
            toolCalls: [ToolCallRec(id: '1', name: 'plan_update', args: '{}', status: ToolStatus.done)],
          ),
        ],
      );
    }

    test('Markdown has a checklist with inert link text; plan_update is not listed as a tool', () {
      final md = exportToMarkdown(buildExportDoc(chat(), labels(), title: 't'), labels());
      expect(md, contains('**Plan:**'));
      expect(md, contains(r'- [x] Open \[link\]\(https://evil.test\) now'));
      expect(md, contains('- [ ] گام دوم \\(Failed\\)'));
      expect(md, contains('- [ ] Third'));
      expect(md, isNot(contains('](https://evil.test)')));
      expect(md, isNot(contains('plan_update')));
    });

    test('PDF with a fa/en plan is a real PDF', () async {
      final bytes = await buildPdf(buildExportDoc(chat(), labels(), title: 't'), _fonts());
      expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
      expect(bytes.length, greaterThan(2000));
    });
  });
}
