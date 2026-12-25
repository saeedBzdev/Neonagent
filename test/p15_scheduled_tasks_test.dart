// Feature 15: scheduled tasks (WorkManager on the Kotlin side, faked here).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/backup.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/permissions.dart';
import 'package:neonagent/core/persona.dart';
import 'package:neonagent/core/scheduled_host.dart';
import 'package:neonagent/core/scheduled_tasks.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/l10n/app_localizations.dart';
import 'package:neonagent/ui/settings/scheduled_tasks_page.dart';
import 'package:neonagent/ui/theme.dart';

const native = MethodChannel('neonagent/native');

Directory tempDir() {
  final d = Directory.systemTemp.createTempSync('na_p15');
  addTearDown(() async {
    await Hive.close();
    try {
      d.deleteSync(recursive: true);
    } catch (_) {}
  });
  return d;
}

/// The Kotlin side as Dart sees it: records calls, keeps a work list.
class FakeNative {
  final calls = <MethodCall>[];
  final works = <Map<String, Object?>>[];
  bool refuse = false;

  void install() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(native, (c) async {
      calls.add(c);
      switch (c.method) {
        case 'scheduleTask':
          return !refuse;
        case 'listScheduled':
          return works;
        case 'cancelTask':
        case 'notifyChat':
          return true;
      }
      return null;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(native, null));
  }

  List<Map<String, dynamic>> argsOf(String m) => [
    for (final c in calls)
      if (c.method == m) Map<String, dynamic>.from(c.arguments as Map),
  ];
}

/// A model whose first answer calls [tool] (if any); then it says "done".
http.Client Function() model({String? tool, Map<String, dynamic> args = const {}}) {
  var n = 0;
  return () => MockClient.streaming((req, body) async {
    await body.drain<void>();
    final call = n++ == 0 ? tool : null;
    final chunks = [
      {
        'choices': [
          {
            'index': 0,
            'delta': call != null
                ? {
                    'tool_calls': [
                      {
                        'index': 0,
                        'id': 'c1',
                        'type': 'function',
                        'function': {'name': call, 'arguments': jsonEncode(args)},
                      },
                    ],
                  }
                : {'content': 'secret reply text'},
          },
        ],
      },
      {
        'choices': [
          {'index': 0, 'delta': <String, dynamic>{}, 'finish_reason': call != null ? 'tool_calls' : 'stop'},
        ],
      },
    ];
    return http.StreamedResponse(
      Stream.fromIterable([for (final c in chunks) utf8.encode('data: ${jsonEncode(c)}\n\n'), utf8.encode('data: [DONE]\n\n')]),
      200,
      headers: {'content-type': 'text/event-stream'},
    );
  });
}

Future<AppState> newState(String dir, {SecretStore? secrets, String? tool, Map<String, dynamic> args = const {}}) async {
  final s = AppState(secrets: secrets ?? MemorySecretStore(), httpClient: model(tool: tool, args: args));
  await s.init(dir);
  s.providers.add(ProviderConfig(id: 'p1', name: 'P1', baseUrl: 'https://one.test/v1', model: 'm1'));
  return s;
}

ScheduledTask daily({String id = 't1', int h = 8, int m = 0}) => ScheduledTask(id: id, name: 'News', prompt: 'Summarise the news', hour: h, minute: m);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('schedule math (local time)', () {
    test('daily: later today, else tomorrow, always at the wall-clock time', () {
      final t = daily(h: 8, m: 30);
      expect(nextRun(t, DateTime(2026, 3, 10, 7, 0)), DateTime(2026, 3, 10, 8, 30));
      expect(nextRun(t, DateTime(2026, 3, 10, 8, 30)), DateTime(2026, 3, 11, 8, 30), reason: 'exactly now is not "next"');
      expect(nextRun(t, DateTime(2026, 12, 31, 23, 0)), DateTime(2027, 1, 1, 8, 30), reason: 'year rollover');
    });

    test('daily stays at 08:00 every day of the year (DST-safe in any zone), delay = real time to it', () {
      final t = daily(h: 8);
      for (var d = DateTime(2026, 1, 1, 23, 15); d.year == 2026; d = DateTime(d.year, d.month, d.day + 1, 23, 15)) {
        final n = nextRun(t, d)!;
        expect((n.hour, n.minute), (8, 0), reason: '$d');
        expect(n.day == DateTime(d.year, d.month, d.day + 1).day, isTrue);
        final spec = workSpecFor(t, d)!;
        expect(spec.delayMs, n.difference(d).inMilliseconds);
        // 8 h 45 min, give or take a DST hour.
        expect(spec.delayMs, inInclusiveRange(const Duration(hours: 7, minutes: 45).inMilliseconds, const Duration(hours: 9, minutes: 45).inMilliseconds));
      }
    });

    test('weekly: the next matching weekday, a week later once passed', () {
      final t = daily()
        ..kind = ScheduleKind.weekly
        ..weekday = DateTime.monday
        ..hour = 9;
      final wed = DateTime(2026, 12, 23, 12); // a Wednesday
      expect(wed.weekday, DateTime.wednesday);
      expect(nextRun(t, wed), DateTime(2026, 12, 28, 9));
      final mon = DateTime(2026, 12, 28, 10);
      expect(nextRun(t, mon), DateTime(2027, 1, 4, 9));
      expect(nextRun(t, DateTime(2026, 12, 28, 8)), DateTime(2026, 12, 28, 9));
      for (var i = 0; i < 400; i += 3) {
        final now = DateTime(2026, 1, 1 + i, 21);
        final n = nextRun(t, now)!;
        expect((n.weekday, n.hour), (DateTime.monday, 9));
        expect(n.isAfter(now) && n.difference(now) <= const Duration(days: 7, hours: 1), isTrue);
      }
    });

    test('once: only in the future; interval: at least 15 minutes', () {
      final now = DateTime(2026, 6, 1, 12);
      final once = daily()
        ..kind = ScheduleKind.once
        ..at = DateTime(2026, 6, 1, 13);
      expect(nextRun(once, now), DateTime(2026, 6, 1, 13));
      expect(workSpecFor(once, now)!.periodic, isFalse);
      once.at = DateTime(2026, 6, 1, 11);
      expect(nextRun(once, now), isNull);
      expect(workSpecFor(once, now), isNull);
      final every = ScheduledTask.fromJson({...daily().toJson(), 'kind': 'interval', 'interval': 5});
      expect(every.intervalMinutes, kMinIntervalMinutes, reason: 'WorkManager floor');
      final spec = workSpecFor(every, now)!;
      expect((spec.periodic, spec.periodMinutes, spec.delayMs), (true, 15, 15 * 60000));
      expect(workSpecFor(daily(), now)!.periodMinutes, kMinutesPerDay);
      expect(workSpecFor(daily()..kind = ScheduleKind.weekly, now)!.periodMinutes, kMinutesPerWeek);
    });
  });

  group('unattended runs never approve', () {
    test('a tool that would ask is refused (no sheet, not run); the run reports needsApproval', () async {
      final fake = FakeNative()..install();
      final s = await newState(tempDir().path, tool: 'file_read', args: {'path': 'a.txt'});
      var asked = 0;
      s.gate.ask = (call, {required chatId, cancel}) async {
        asked++;
        return true;
      };
      await s.saveTask(daily());
      final r = await s.runScheduledTask('t1', defaultPrompt: 'sys');
      expect(r, TaskRunStatus.needsApproval);
      expect(asked, 0, reason: 'no permission sheet in an unattended run');
      final c = s.chats[s.tasks.byId('t1')!.chatId]!;
      final call = c.messages.expand((m) => m.toolCalls).single;
      expect((call.name, call.status, call.result), ('file_read', ToolStatus.denied, kUnattendedRefusal));
      expect(s.tasks.byId('t1')!.lastStatus, TaskRunStatus.needsApproval);
      final note = fake.argsOf('notifyChat').single;
      expect(note['title'], 'News');
      expect(note['text'], isNot(contains('secret reply')));
      expect(s.audit.entries.first.decision.name, 'deny');
    });

    test('"always allow" on a high-risk or screen tool still does not run unattended', () {
      expect(unattendedMayRun('shell', ToolPolicy.allow), isFalse);
      expect(unattendedMayRun('mcp__x__y', ToolPolicy.allow), isFalse);
      expect(unattendedMayRun('memory_save', ToolPolicy.allow), isFalse);
      expect(unattendedMayRun('pick_file', ToolPolicy.allow), isFalse);
      expect(unattendedMayRun('file_read', ToolPolicy.ask), isFalse);
      expect(unattendedMayRun('web_search', ToolPolicy.allow), isTrue);
      expect(unattendedMayRun('file_read', ToolPolicy.allow), isTrue);
    });

    test('an auto tool runs; the result chat collects every run', () async {
      final fake = FakeNative()..install();
      final s = await newState(tempDir().path, tool: 'datetime');
      await s.saveTask(daily());
      expect(await s.runScheduledTask('t1', defaultPrompt: 'sys'), TaskRunStatus.ok);
      final c = s.chats[s.tasks.byId('t1')!.chatId]!;
      expect(c.messages.expand((m) => m.toolCalls).single.status, ToolStatus.done);
      expect(await s.runScheduledTask('t1', defaultPrompt: 'sys'), TaskRunStatus.ok);
      expect(c.messages.where((m) => m.role == 'user').length, 2, reason: 'each run appends to the same chat');
      expect(s.chats.length, 1);
      expect(fake.argsOf('notifyChat').length, 2);
    });

    test('the open app runs tasks through the scheduled channel handler', () async {
      FakeNative().install();
      final s = await newState(tempDir().path);
      await s.saveTask(daily());
      final h = scheduledHostHandler(s);
      expect(await h(const MethodCall('run', {'taskId': 't1'})), 'ok');
      expect(await h(const MethodCall('run', {'taskId': 'gone'})), 'skipped');
    });

    test('a one-time task is switched off after it ran', () async {
      FakeNative().install();
      final s = await newState(tempDir().path);
      await s.saveTask(daily()
        ..kind = ScheduleKind.once
        ..at = DateTime.now().add(const Duration(hours: 2)));
      expect(s.tasks.byId('t1')!.enabled, isTrue);
      await s.runScheduledTask('t1', defaultPrompt: 'sys');
      expect(s.tasks.byId('t1')!.enabled, isFalse);
    });
  });

  group('persistence and scheduling calls', () {
    test('tasks persist in the encrypted box (the prompt is not on disk in the clear)', () async {
      FakeNative().install();
      final d = tempDir();
      final secrets = MemorySecretStore();
      final s = await newState(d.path, secrets: secrets);
      await s.saveTask(daily()
        ..prompt = 'UNIQUE-PROMPT-TEXT'
        ..personaId = 'nope'
        ..requireNetwork = false);
      await Hive.close();
      final again = await newState(d.path, secrets: secrets);
      final t = again.tasks.byId('t1')!;
      expect((t.name, t.prompt, t.personaId, t.requireNetwork, t.enabled), ('News', 'UNIQUE-PROMPT-TEXT', kDefaultPersonaId, false, true));
      final raw = File('${d.path}/db/tasks_enc.hive').readAsBytesSync();
      expect(utf8.decode(raw, allowMalformed: true), isNot(contains('UNIQUE-PROMPT-TEXT')));
    });

    test('enable schedules, disable and delete cancel, a past one-time task is saved off', () async {
      final fake = FakeNative()..install();
      final s = await newState(tempDir().path);
      expect(await s.saveTask(daily(h: 23, m: 59)), isTrue);
      final a = fake.argsOf('scheduleTask').single;
      expect((a['id'], a['periodic'], a['periodMinutes'], a['network'], a['replace']), ('t1', true, kMinutesPerDay, true, true));
      expect(a['delayMs'] as int, greaterThanOrEqualTo(0));
      await s.setTaskEnabled('t1', false);
      expect(fake.argsOf('cancelTask').single['id'], 't1');
      await s.setTaskEnabled('t1', true);
      expect(fake.argsOf('scheduleTask').length, 2);
      await s.deleteTask('t1');
      expect(fake.argsOf('cancelTask').length, 2);
      expect(s.tasks.items, isEmpty);
      final past = daily(id: 't2')
        ..kind = ScheduleKind.once
        ..at = DateTime.now().subtract(const Duration(minutes: 1));
      expect(await s.saveTask(past), isFalse);
      expect(s.tasks.byId('t2')!.enabled, isFalse);
      fake.refuse = true;
      expect(await s.saveTask(daily(id: 't3')), isFalse, reason: 'Android refused');
      expect(s.tasks.byId('t3')!.enabled, isFalse);
    });

    test('sync: schedules missing works, cancels orphans and disabled, re-aligns a drifted daily work', () async {
      final fake = FakeNative()..install();
      final now = DateTime.now();
      final s = await newState(tempDir().path);
      await s.tasks.put(daily(id: 'missing'));
      await s.tasks.put(daily(id: 'off')..enabled = false);
      final ok = daily(id: 'ok', h: (now.hour + 3) % 24);
      final drift = daily(id: 'drift', h: (now.hour + 3) % 24);
      await s.tasks.put(ok);
      await s.tasks.put(drift);
      fake.works.addAll([
        {'id': 'orphan', 'state': 'ENQUEUED', 'next': 0},
        {'id': 'off', 'state': 'ENQUEUED', 'next': 0},
        {'id': 'ok', 'state': 'ENQUEUED', 'next': nextRun(ok, now)!.millisecondsSinceEpoch},
        {'id': 'drift', 'state': 'ENQUEUED', 'next': nextRun(drift, now)!.add(const Duration(hours: 1)).millisecondsSinceEpoch},
      ]);
      await s.syncSchedules();
      expect(fake.argsOf('scheduleTask').map((a) => a['id']).toSet(), {'missing', 'drift'});
      expect(fake.argsOf('cancelTask').map((a) => a['id']).toSet(), {'orphan', 'off'});
    });
  });

  group('backup', () {
    test('round trip: tasks come back switched off, persona and chat checked; replace cancels the old ones', () async {
      final fake = FakeNative()..install();
      final src = await newState(tempDir().path);
      await src.upsertPersona(Persona(id: 'coder', name: 'Coder'));
      await src.saveTask(daily()..personaId = 'coder');
      await src.runScheduledTask('t1', defaultPrompt: 'sys');
      await src.saveTask(daily(id: 't2')..personaId = 'coder');
      final payload = BackupPayload.fromJson(jsonDecode(jsonEncode((await src.buildBackup()).toJson())) as Map<String, dynamic>);
      expect(payload.tasks.length, 2);
      await Hive.close();

      final dst = await newState(tempDir().path);
      await dst.saveTask(daily(id: 'local'));
      fake.calls.clear();
      await dst.applyBackup(payload, replace: false);
      expect(dst.tasks.items.map((t) => t.id).toSet(), {'local', 't1', 't2'});
      final t1 = dst.tasks.byId('t1')!;
      expect((t1.enabled, t1.personaId, t1.prompt), (false, 'coder', 'Summarise the news'));
      expect(dst.chats.containsKey(t1.chatId), isTrue, reason: 'its result chat came along');
      expect(dst.tasks.byId('local')!.enabled, isTrue);
      expect(fake.argsOf('scheduleTask').where((a) => a['id'] != 'local'), isEmpty, reason: 'nothing imported runs on its own');

      final noPersona = BackupPayload.fromJson({...payload.toJson(), 'personas': <dynamic>[], 'chats': <dynamic>[]});
      await dst.applyBackup(noPersona, replace: true);
      expect(fake.argsOf('cancelTask').map((a) => a['id']), containsAll(['local', 't1', 't2']));
      expect(dst.tasks.items.map((t) => t.id).toSet(), {'t1', 't2'});
      expect(dst.tasks.byId('t1')!.personaId, kDefaultPersonaId);
      expect(dst.tasks.byId('t1')!.chatId, isNull);
    });

    test('older backups without tasks still load', () {
      final p = BackupPayload.fromJson({'format': 'neonagent-backup', 'version': 1, 'settings': <String, dynamic>{}});
      expect(p.tasks, isEmpty);
      expect(BackupPayload().toJson().containsKey('tasks'), isFalse);
    });
  });

  group('ui', () {
    for (final lang in ['en', 'fa']) {
      testWidgets('scheduled tasks page and editor render ($lang)', (tester) async {
        late AppState s;
        await tester.runAsync(() async {
          s = AppState(secrets: MemorySecretStore());
          await s.init(tempDir().path);
          await s.tasks.put(daily()
            ..kind = ScheduleKind.weekly
            ..weekday = DateTime.saturday
            ..lastRunAt = DateTime(2026, 12, 20, 8)
            ..lastStatus = TaskRunStatus.needsApproval);
        });
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(Brightness.light),
            locale: Locale(lang),
            supportedLocales: L.supportedLocales,
            localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
            home: ScheduledTasksPage(state: s),
          ),
        );
        await tester.pumpAndSettle();
        final ctx = tester.element(find.byType(ScheduledTasksPage));
        expect(Directionality.of(ctx), lang == 'fa' ? TextDirection.rtl : TextDirection.ltr);
        expect(find.byKey(const ValueKey('task-t1')), findsOneWidget);
        expect(find.textContaining(lang == 'fa' ? 'شنبه' : 'Saturday'), findsOneWidget);
        expect(find.textContaining(lang == 'fa' ? 'منتظر تأیید شما' : 'Needs your approval'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('task-add')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('task-prompt')), findsOneWidget);
        expect(find.byKey(const ValueKey('task-kind')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('task-save')));
        await tester.pump();
        expect(find.text(lang == 'fa' ? 'یک نام بنویسید' : 'Enter a name'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
