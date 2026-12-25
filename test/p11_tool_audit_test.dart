import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/agent.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/file_diff.dart';
import 'package:neonagent/core/llm.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/permissions.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/core/tool_audit.dart';
import 'package:neonagent/l10n/app_localizations.dart';
import 'package:neonagent/tools/tool.dart';
import 'package:neonagent/ui/diff_view.dart';
import 'package:neonagent/ui/permission_sheet.dart';
import 'package:neonagent/ui/settings/tool_activity_page.dart';
import 'package:neonagent/ui/theme.dart';
import 'package:path/path.dart' as p;

Directory tmp(String tag) {
  final d = Directory.systemTemp.createTempSync(tag);
  addTearDown(() async {
    await Hive.close();
    try {
      d.deleteSync(recursive: true);
    } catch (_) {}
  });
  return d;
}

Widget host(Widget child, {Locale locale = const Locale('en')}) => MaterialApp(
  theme: buildTheme(Brightness.light),
  locale: locale,
  supportedLocales: L.supportedLocales,
  localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
  home: child,
);

class _Tool extends AgentTool {
  @override
  final String name;
  final bool fail;
  _Tool(this.name, {this.fail = false});
  @override
  String get description => 't';
  @override
  Map<String, dynamic> get parameters => obj({});
  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    if (fail) throw ToolFailure('boom');
    return 'full output that must never be logged';
  }
}

http.StreamedResponse _sse(List<Object> chunks) {
  final body = '${chunks.map((c) => 'data: ${jsonEncode(c)}\n\n').join()}data: [DONE]\n\n';
  return http.StreamedResponse(Stream.value(utf8.encode(body)), 200, headers: {'content-type': 'text/event-stream'});
}

Map<String, dynamic> _calls(List<(String, String)> calls) => {
  'choices': [
    {
      'delta': {
        'tool_calls': [
          for (var i = 0; i < calls.length; i++)
            {
              'index': i,
              'id': 'c$i',
              'function': {'name': calls[i].$1, 'arguments': calls[i].$2},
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

Finder rowOf(DiffOp op) => find.byWidgetPredicate((w) => w is DiffRow && w.op == op);

void main() {
  group('argument summary', () {
    test('bulk values become sizes; secrets and token shapes are masked; clipped', () {
      final s = summarizeToolArgs(
        {
          'path': 'notes/a.txt',
          'content': 'line one\nAPI sk-proj-abcdefghijklmnopqrstuvwx\n',
          'command': 'curl -H "Authorization: Bearer abcdefghijklmnop12345" https://x.test/?api_key=zzzzzzzz',
          'n': 3,
          'list': [1, 2],
          'note': 'my own key is MYPRIVATEVALUE99',
        },
        secrets: ['MYPRIVATEVALUE99'],
      );
      expect(s, contains('path: notes/a.txt'));
      expect(s, contains('content: <'));
      expect(s, isNot(contains('line one')));
      expect(s, isNot(contains('sk-proj')));
      expect(s, isNot(contains('abcdefghijklmnop12345')));
      expect(s, isNot(contains('zzzzzzzz')));
      expect(s, isNot(contains('MYPRIVATEVALUE99')));
      expect(s, contains('[REDACTED]'));
      expect(s, contains('list: [2 items]'));
      expect(s.length, lessThanOrEqualTo(kAuditSummaryMax + 1));
      final long = summarizeToolArgs({'command': 'x' * 1000});
      expect(long.length, lessThanOrEqualTo(kAuditSummaryMax + 1));
    });
  });

  group('agent reports every call', () {
    test('auto, allow, deny and error with durations; output is not passed on', () async {
      final turns = [
        [
          _calls([('datetime', '{}'), ('file_write', '{"path":"a.txt","content":"hello"}'), ('shell', '{"command":"ls"}'), ('bad', '{}'), ('nope', '{}')]),
        ],
        [_text('done')],
      ];
      final pool = ProviderPool(
        providers: () => [ProviderConfig(id: 'p', name: 'P', baseUrl: 'https://p.test/v1', model: 'm')],
        keyFor: (_) async => 'k',
        clientFactory: () => MockClient.streaming((req, body) async {
          await body.drain<void>();
          return _sse(turns.removeAt(0));
        }),
      );
      final policies = {'datetime': ToolPolicy.allow, 'bad': ToolPolicy.allow};
      final gate = PermissionGate(policyOf: (t) => policies[t] ?? ToolPolicy.ask, ask: (c, {required chatId, cancel}) async => c.name == 'file_write');
      final log = <(String, AuditDecision, AuditStatus)>[];
      final agent = Agent(
        pool: pool,
        tools: () => [_Tool('datetime'), _Tool('file_write'), _Tool('shell'), _Tool('bad', fail: true)],
        gate: gate,
        onToolAudit: (chat, call, d, s, took) => log.add((call.name, d, s)),
      );
      final chat = Chat(
        messages: [ChatMessage(role: 'user', content: 'go')],
      );
      await agent.run(chat: chat, systemPrompt: 's', maxSteps: 3, cancel: CancelToken(), onUpdate: () {});
      expect(log, [
        ('datetime', AuditDecision.auto, AuditStatus.ok),
        ('file_write', AuditDecision.allow, AuditStatus.ok),
        ('shell', AuditDecision.deny, AuditStatus.notRun),
        ('bad', AuditDecision.auto, AuditStatus.error),
        ('nope', AuditDecision.deny, AuditStatus.error),
      ]);
    });
  });

  group('audit store', () {
    test('AppState records a redacted entry, keeps temporary chats minimal, persists encrypted, clears', () async {
      final d = tmp('na_p11');
      final secrets = MemorySecretStore();
      var s = AppState(secrets: secrets);
      await s.init(d.path);
      s.providers = [ProviderConfig(id: 'p1', name: 'P', baseUrl: 'https://p.test/v1', model: 'm')];
      await secrets.write(apiKeyId('p1'), 'MYPRIVATEVALUE99');
      final chat = Chat(title: 't');
      final call = ToolCallRec(id: '1', name: 'shell', args: jsonEncode({'command': 'echo MYPRIVATEVALUE99', 'content': 'FILEBODY'}));
      await s.recordToolCall(chat, call, AuditDecision.allow, AuditStatus.ok, const Duration(milliseconds: 42));
      final temp = Chat(temporary: true);
      await s.recordToolCall(temp, call, AuditDecision.auto, AuditStatus.error, const Duration(milliseconds: 7));
      expect(s.audit.length, 2);
      final e = s.audit.entries.last;
      expect(e.chatId, chat.id);
      expect(e.durationMs, 42);
      expect(e.summary, contains('[REDACTED]'));
      expect(e.summary, isNot(contains('MYPRIVATEVALUE99')));
      expect(e.summary, isNot(contains('FILEBODY')));
      final t = s.audit.entries.first;
      expect(t.temporary, isTrue);
      expect(t.chatId, isEmpty);
      expect(t.summary, isEmpty);
      expect(t.tool, 'shell');

      // Encrypted on disk, survives a restart.
      await Hive.close();
      final raw = latin1.decode(File(p.join(d.path, 'db', 'audit_enc.hive')).readAsBytesSync(), allowInvalid: true);
      expect(raw.contains('shell'), isFalse);
      s = AppState(secrets: secrets);
      await s.init(d.path);
      expect(s.audit.length, 2);
      // Not in backups.
      final b = await s.buildBackup();
      expect(jsonEncode(b.settings).contains('shell'), isFalse);
      await s.audit.clear();
      expect(s.audit.length, 0);
      await Hive.close();
      s = AppState(secrets: secrets);
      await s.init(d.path);
      expect(s.audit.length, 0);
    });

    test('FIFO cap drops the oldest entries, also after reopening', () async {
      final d = tmp('na_p11cap');
      Hive.init(d.path);
      var box = await Hive.openBox<String>('a');
      var log = ToolAuditLog(box, cap: 5);
      final t0 = DateTime(2026, 1, 1);
      for (var i = 0; i < 8; i++) {
        await log.add(
          AuditEntry(
            at: t0.add(Duration(seconds: i)),
            tool: 't$i',
            decision: AuditDecision.auto,
            status: AuditStatus.ok,
          ),
        );
      }
      expect(log.length, 5);
      expect(box.length, 5);
      expect(log.entries.first.tool, 't7');
      expect(log.entries.last.tool, 't3');
      await box.close();
      box = await Hive.openBox<String>('a');
      log = ToolAuditLog(box, cap: 5);
      expect([for (final e in log.entries) e.tool], ['t7', 't6', 't5', 't4', 't3']);
    });

    test('Markdown export: table, escaped cells, re-masked secrets', () {
      final md = auditToMarkdown(
        [
          AuditEntry(
            at: DateTime(2026, 12, 25, 10),
            tool: 'shell',
            decision: AuditDecision.allow,
            status: AuditStatus.ok,
            durationMs: 5,
            summary: 'command: a | b LATEKEY123456',
            chatId: 'c1',
          ),
          AuditEntry(at: DateTime(2026, 12, 25, 9), tool: 'datetime', decision: AuditDecision.auto, status: AuditStatus.ok, temporary: true),
        ],
        AuditLabels(
          title: 'Tool activity',
          exportedOn: 'Exported',
          time: 'Time',
          tool: 'Tool',
          decision: 'Permission',
          status: 'Outcome',
          duration: 'Duration',
          chat: 'Chat',
          args: 'Args',
          temporary: 'Temporary chat',
          empty: 'none',
          decisionName: (d) => d.name,
          statusName: (s) => s.name,
          toolName: (t) => t,
        ),
        now: DateTime(2026, 12, 25, 11),
        secrets: ['LATEKEY123456'],
      );
      expect(md, startsWith('# Tool activity'));
      expect(md, contains('| Time | Tool |'));
      expect(md, contains(r'a \| b'));
      expect(md, isNot(contains('LATEKEY123456')));
      expect(md, contains('Temporary chat'));
      expect(md.indexOf('shell'), lessThan(md.indexOf('datetime')));
    });
  });

  group('diff', () {
    test('modify: one line changed, counts and hunk', () {
      final d = computeFileDiff('a.txt', 'a\nb\nc\n', 'a\nB\nc\nd\n');
      expect(d.added, 2);
      expect(d.removed, 1);
      expect(d.isNew, isFalse);
      final u = d.toUnified();
      expect(u, contains('--- a/a.txt'));
      expect(u, contains('-b'));
      expect(u, contains('+B'));
      expect(u, contains('+d'));
      expect(u, contains('@@ -1,3 +1,4 @@'));
    });

    test('pure add and pure remove', () {
      expect(computeFileDiff('x', 'a\nc', 'a\nb\nc').added, 1);
      final r = computeFileDiff('x', 'a\nb\nc', 'a\nc');
      expect((r.added, r.removed), (0, 1));
      expect(computeFileDiff('x', 'same', 'same').unchanged, isTrue);
    });

    test('edit script rebuilds both sides (random inputs)', () {
      var seed = 7;
      int rnd(int n) => (seed = (seed * 1103515245 + 12345) & 0x7fffffff) % n;
      for (var round = 0; round < 200; round++) {
        final a = List.generate(rnd(30), (_) => 'v${rnd(5)}');
        final b = List.generate(rnd(30), (_) => 'v${rnd(5)}');
        final script = diffLines(a, b);
        expect([
          for (final l in script)
            if (l.op != DiffOp.add) l.text,
        ], a);
        expect([
          for (final l in script)
            if (l.op != DiffOp.remove) l.text,
        ], b);
      }
    });

    test('new file is all added', () {
      final d = computeFileDiff('n.txt', null, 'one\ntwo\n');
      expect(d.isNew, isTrue);
      expect((d.added, d.removed), (2, 0));
      expect(d.toUnified(), contains('--- /dev/null'));
      expect(d.hunks.single.lines.every((l) => l.op == DiffOp.add), isTrue);
    });

    test('large change is truncated with the real counts kept', () {
      final next = List.generate(5000, (i) => 'line $i').join('\n');
      final d = computeFileDiff('big.txt', null, next);
      expect(d.added, 5000);
      expect(d.truncated, isTrue);
      expect(d.hiddenLines, 5000 - kDiffMaxShownLines);
      expect(d.hunks.fold<int>(0, (n, h) => n + h.lines.length), kDiffMaxShownLines);
      // Two far-apart edits in a large file make two hunks with context.
      final old = List.generate(3000, (i) => 'l$i');
      final mod = [...old]
        ..[10] = 'X'
        ..[2500] = 'Y';
      final two = computeFileDiff('f', old.join('\n'), mod.join('\n'));
      expect(two.hunks, hasLength(2));
      expect((two.added, two.removed), (2, 2));
    });

    test('previewFileWrite: existing, append, new, binary, outside workspace', () async {
      final d = tmp('na_p11diff');
      File(p.join(d.path, 'a.txt')).writeAsStringSync('x\ny\n');
      File(p.join(d.path, 'b.bin')).writeAsBytesSync([1, 0, 2, 3]);
      ToolCallRec w(Map<String, dynamic> a) => ToolCallRec(id: '1', name: 'file_write', args: jsonEncode(a));
      final ex = (await previewFileWrite(d.path, w({'path': 'a.txt', 'content': 'x\nz\n'})))!;
      expect((ex.added, ex.removed, ex.isNew), (1, 1, false));
      final ap = (await previewFileWrite(d.path, w({'path': 'a.txt', 'content': 'w\n', 'append': true})))!;
      expect((ap.added, ap.removed, ap.append), (1, 0, true));
      final nw = (await previewFileWrite(d.path, w({'path': 'sub/new.md', 'content': 'hi'})))!;
      expect(nw.isNew, isTrue);
      expect(nw.path, 'sub/new.md');
      final bin = (await previewFileWrite(d.path, w({'path': 'b.bin', 'content': 'text'})))!;
      expect(bin.sizeOnly, isTrue);
      expect(bin.oldBytes, 4);
      expect(await previewFileWrite(d.path, w({'path': '../escape.txt', 'content': 'x'})), isNull);
      expect(await previewFileWrite(d.path, ToolCallRec(id: '1', name: 'shell', args: '{}')), isNull);
    });
  });

  group('UI', () {
    testWidgets('permission sheet shows the diff for a file write, content only by size', (t) async {
      final call = ToolCallRec(id: '1', name: 'file_write', args: jsonEncode({'path': 'a.txt', 'content': 'NEWLINE\nkeep'}));
      final diff = computeFileDiff('a.txt', 'OLDLINE\nkeep', 'NEWLINE\nkeep');
      await t.pumpWidget(
        host(
          Scaffold(
            body: PermissionSheet(call: call, highRisk: false, diff: diff),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('perm-diff')), findsOneWidget);
      expect(rowOf(DiffOp.add), findsOneWidget);
      expect(rowOf(DiffOp.remove), findsOneWidget);
      expect(find.text('- OLDLINE'), findsOneWidget);
      expect(find.text('+ NEWLINE'), findsOneWidget);
      expect(find.text('File changes'), findsOneWidget);
      expect(describeCall(call, withDiff: true), isNot(contains('NEWLINE')));
      expect(describeCall(call), contains('NEWLINE'));
      // Collapsible.
      await t.tap(find.byKey(const ValueKey('diff-toggle')));
      await t.pumpAndSettle();
      expect(rowOf(DiffOp.add), findsNothing);
      // Without a diff the sheet is as before.
      await t.pumpWidget(host(Scaffold(body: PermissionSheet(call: call, highRisk: false))));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('perm-diff')), findsNothing);
    });

    testWidgets('sheet: binary shows sizes; truncation note; Persian RTL keeps the diff LTR', (t) async {
      final call = ToolCallRec(id: '1', name: 'file_write', args: jsonEncode({'path': 'b.bin', 'content': 'x'}));
      await t.pumpWidget(
        host(
          Scaffold(
            body: PermissionSheet(
              call: call,
              highRisk: false,
              diff: const FileDiff(path: 'b.bin', sizeOnly: true, oldBytes: 2048, newBytes: 1),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('diff-sizes')), findsOneWidget);
      expect(find.textContaining('2.0 KB'), findsOneWidget);

      final big = computeFileDiff('big.txt', null, List.generate(1000, (i) => 'r$i').join('\n'));
      await t.pumpWidget(
        host(
          Scaffold(
            body: PermissionSheet(call: call, highRisk: false, diff: big),
          ),
          locale: const Locale('fa'),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('diff-truncated'), skipOffstage: false), findsOneWidget);
      final ltr = t.widget<Directionality>(find.ancestor(of: rowOf(DiffOp.add).first, matching: find.byType(Directionality)).first);
      expect(ltr.textDirection, TextDirection.ltr);
      expect(t.takeException(), isNull);
    });

    testWidgets('Tool activity page: list, filter, detail, clear with confirm', (t) async {
      // Hive is left open here, like the other settings page tests: a write
      // begun in the fake-async zone would keep Hive.close waiting.
      final d = Directory.systemTemp.createTempSync('na_p11ui');
      addTearDown(() {
        try {
          d.deleteSync(recursive: true);
        } catch (_) {}
      });
      late AppState s;
      await t.runAsync(() async {
        s = AppState(secrets: MemorySecretStore());
        await s.init(d.path);
        await s.audit.add(
          AuditEntry(at: DateTime(2026, 12, 25, 10), tool: 'shell', decision: AuditDecision.allow, status: AuditStatus.error, summary: 'command: ls'),
        );
        await s.audit.add(AuditEntry(at: DateTime(2026, 12, 25, 11), tool: 'datetime', decision: AuditDecision.auto, status: AuditStatus.ok));
      });
      await t.pumpWidget(host(ToolActivityPage(state: s)));
      await t.pumpAndSettle();
      expect(find.text('Shell command'), findsOneWidget);
      expect(find.text('Date & time'), findsOneWidget);

      await t.tap(find.byKey(const ValueKey('audit-filter-status')));
      await t.pumpAndSettle();
      await t.tap(find.text('Error').last);
      await t.pumpAndSettle();
      expect(find.text('Shell command'), findsOneWidget);
      expect(find.text('Date & time'), findsNothing);

      await t.tap(find.text('Shell command'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('audit-detail-args')), findsOneWidget);
      await t.tapAt(const Offset(10, 10));
      await t.pumpAndSettle();

      await t.tap(find.byKey(const ValueKey('audit-clear')));
      await t.pumpAndSettle();
      expect(find.text('Clear the whole tool activity log?'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('audit-clear-ok')));
      await t.pumpAndSettle();
      expect(s.audit.length, 0);
      expect(find.text('No tool calls yet.'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  });
}
