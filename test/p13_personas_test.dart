// Feature 13: personas (model, prompt, tools and memory per persona).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/backup.dart';
import 'package:neonagent/core/memory_store.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/persona.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/l10n/app_localizations.dart';
import 'package:neonagent/tools/memory_tools.dart';
import 'package:neonagent/ui/chat/persona_picker.dart';
import 'package:neonagent/ui/settings/personas_page.dart';
import 'package:neonagent/ui/theme.dart';

Directory tempDir() {
  final d = Directory.systemTemp.createTempSync('na_p13');
  addTearDown(() async {
    await Hive.close();
    try {
      d.deleteSync(recursive: true);
    } catch (_) {}
  });
  return d;
}

typedef Req = ({Uri url, Map<String, dynamic> body});

/// A model that records each request; the first answer is [firstToolCall]
/// (when given), every other one is "ok".
http.Client Function() recordingModel(List<Req> reqs, {List<Map<String, dynamic>>? firstToolCall}) {
  var n = 0;
  return () => MockClient.streaming((req, body) async {
    reqs.add((url: req.url, body: jsonDecode(await body.bytesToString()) as Map<String, dynamic>));
    final call = n++ == 0 ? firstToolCall : null;
    final chunks = [
      {
        'choices': [
          {
            'index': 0,
            'delta': call != null ? {'tool_calls': call} : {'content': 'ok'},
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

List<Map<String, dynamic>> toolCall(String name, Map<String, dynamic> args) => [
  {
    'index': 0,
    'id': 'c1',
    'type': 'function',
    'function': {'name': name, 'arguments': jsonEncode(args)},
  },
];

String systemOf(Req r) => (r.body['messages'] as List).first['content'].toString();
List<String> toolNamesOf(Req r) => [for (final t in (r.body['tools'] as List? ?? [])) t['function']['name'] as String];

Future<AppState> newState(String dir, SecretStore secrets, List<Req> reqs, {List<Map<String, dynamic>>? call}) async {
  final s = AppState(secrets: secrets, httpClient: recordingModel(reqs, firstToolCall: call));
  await s.init(dir);
  s.providers
    ..add(ProviderConfig(id: 'p1', name: 'P1', baseUrl: 'https://one.test/v1', model: 'm1'))
    ..add(ProviderConfig(id: 'p2', name: 'P2', baseUrl: 'https://two.test/v1', model: 'm2'));
  return s;
}

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 30));

Persona coder() => Persona(id: 'coder', name: 'Coder', emoji: '💻', systemPrompt: 'You are a terse coder.');

void main() {
  group('migration to Default', () {
    test('fresh install / upgrade: one Default persona owns the settings prompt and existing memory', () async {
      final d = tempDir();
      final secrets = MemorySecretStore();
      final reqs = <Req>[];
      final s = await newState(d.path, secrets, reqs);
      expect(s.personas.map((p) => p.id), [kDefaultPersonaId]);
      s.settings.systemPrompt = 'My own prompt';
      await s.addMemory('likes tea');
      await s.send('hi', defaultPrompt: 'sys');
      await settle();
      expect(systemOf(reqs.single), startsWith('My own prompt'));
      expect(systemOf(reqs.single), contains('likes tea'));
      expect(s.current!.personaId, kDefaultPersonaId);
      expect(s.memory.items.single.personaId, kDefaultPersonaId);
      await Future<void>.delayed(const Duration(milliseconds: 700));
      await Hive.close();
      final again = await newState(d.path, secrets, []);
      expect(again.personas.single.isDefault, isTrue);
    });

    test('memory items and chats saved before personas belong to Default', () {
      final m = MemoryItem.fromJson({'id': 'x', 'text': 'old', 'createdAt': 1, 'updatedAt': 1});
      expect(m.personaId, kDefaultPersonaId);
      expect(m.toJson().containsKey('personaId'), isFalse);
      final c = Chat.fromJson({'id': 'c', 'title': 't', 'messages': <dynamic>[]});
      expect(c.personaId, kDefaultPersonaId);
      expect(Chat().toJson().containsKey('personaId'), isFalse);
      expect(Chat.fromJson(Chat(personaId: 'coder').toJson()).personaId, 'coder');
    });

    test('normalizePersonas keeps exactly one Default, first, and drops duplicate ids', () {
      final out = normalizePersonas([coder(), coder(), Persona(id: kDefaultPersonaId, name: 'Mine')]);
      expect(out.map((p) => p.id), [kDefaultPersonaId, 'coder']);
      expect(out.first.name, 'Mine');
      expect(normalizePersonas([]).single.isDefault, isTrue);
    });
  });

  group('CRUD', () {
    test('add, edit, persist; Default cannot be deleted; deleting one drops its memory and moves its chats', () async {
      final d = tempDir();
      final secrets = MemorySecretStore();
      final s = await newState(d.path, secrets, []);
      await s.upsertPersona(coder());
      final edited = s.personaById('coder').copy()
        ..name = '  Coder 2 '
        ..temperature = 5;
      await s.upsertPersona(edited, prompt: 'Short answers.');
      expect(s.personaById('coder').name, 'Coder 2');
      expect(s.personaById('coder').temperature, 2.0, reason: 'clamped');
      expect(s.personaById('coder').systemPrompt, 'Short answers.');
      await s.upsertPersona(s.defaultPersona.copy(), prompt: 'Default prompt');
      expect(s.settings.systemPrompt, 'Default prompt', reason: "Default's prompt lives in settings");
      expect(s.defaultPersona.systemPrompt, isEmpty);
      await Hive.close();

      final b = await newState(d.path, secrets, []);
      expect(b.personas.map((p) => p.id), [kDefaultPersonaId, 'coder']);
      expect(b.settings.systemPrompt, 'Default prompt');
      expect(await b.deletePersona(kDefaultPersonaId), isFalse);
      await b.addMemory('coder fact', personaId: 'coder');
      await b.addMemory('default fact');
      await b.restoreChat(Chat(id: 'c1', title: 't', personaId: 'coder'));
      b.newChatPersonaId = 'coder';
      expect(await b.deletePersona('coder'), isTrue);
      expect(b.personas.single.isDefault, isTrue);
      expect(b.memory.items.map((m) => m.text), ['default fact']);
      expect(b.chats['c1']!.personaId, kDefaultPersonaId);
      expect(b.newChatPersonaId, kDefaultPersonaId);
      await Hive.close();
      final c = await newState(d.path, secrets, []);
      expect(c.personas.length, 1);
      expect(c.chats['c1']!.personaId, kDefaultPersonaId);
    });

    test('an unknown persona id resolves to Default', () async {
      final s = await newState(tempDir().path, MemorySecretStore(), []);
      expect(s.personaById('gone').isDefault, isTrue);
      expect(s.personaById(null).isDefault, isTrue);
    });
  });

  group('agent run', () {
    test('new chat uses the picked persona: its prompt, provider, model and temperature', () async {
      final reqs = <Req>[];
      final s = await newState(tempDir().path, MemorySecretStore(), reqs);
      s.settings.customInstructions = 'Call me Sam.';
      await s.upsertPersona(coder()
        ..providerId = 'p2'
        ..model = 'big-model'
        ..temperature = 0.3);
      await s.setChatPersona(null, 'coder');
      await s.send('hi', defaultPrompt: 'sys');
      await settle();
      final r = reqs.single;
      expect(s.current!.personaId, 'coder');
      expect(r.url.host, 'two.test');
      expect(r.body['model'], 'big-model');
      expect(r.body['temperature'], 0.3);
      expect(systemOf(r), startsWith('You are a terse coder.'));
      expect(systemOf(r), contains('Call me Sam.'));
      reqs.clear();
      // Default: normal provider order, own model, no temperature.
      s.openChat(null);
      await s.setChatPersona(null, kDefaultPersonaId);
      await s.send('hello', defaultPrompt: 'sys');
      await settle();
      expect(reqs.single.url.host, 'one.test');
      expect(reqs.single.body['model'], 'm1');
      expect(reqs.single.body.containsKey('temperature'), isFalse);
      expect(systemOf(reqs.single), startsWith('sys'));
    });

    test('a disallowed tool is not offered', () async {
      final reqs = <Req>[];
      final s = await newState(tempDir().path, MemorySecretStore(), reqs);
      await s.upsertPersona(coder()..allowedTools = {'web_search', 'shell'});
      await s.setChatPersona(null, 'coder');
      await s.send('hi', defaultPrompt: 'sys');
      await settle();
      expect(toolNamesOf(reqs.single).toSet(), {'web_search', 'shell', 'plan_update'});
      expect(toolNamesOf(reqs.single), isNot(contains('file_write')));
    });

    test('a disallowed tool the model calls anyway is not run', () async {
      final reqs = <Req>[];
      final s = await newState(tempDir().path, MemorySecretStore(), reqs, call: toolCall('clipboard_write', {'text': 'x'}));
      await s.upsertPersona(coder()..allowedTools = {'web_search'});
      await s.setChatPersona(null, 'coder');
      var asked = 0;
      s.gate.ask = (call, {required chatId, cancel}) async {
        asked++;
        return true;
      };
      await s.send('hi', defaultPrompt: 'sys');
      await settle();
      final call = s.current!.messages.expand((m) => m.toolCalls).single;
      expect(call.status, ToolStatus.error);
      expect(call.result, contains('unknown tool'));
      expect(asked, 0);
    });

    test('an allowed dangerous tool still asks for permission (and a refusal stops it)', () async {
      final reqs = <Req>[];
      final s = await newState(tempDir().path, MemorySecretStore(), reqs, call: toolCall('shell', {'command': 'rm -rf /'}));
      // Even a stored "always allow" does not skip the sheet for shell.
      s.settings.policies['shell'] = ToolPolicy.allow;
      await s.upsertPersona(coder()..allowedTools = {'shell'});
      await s.setChatPersona(null, 'coder');
      final asked = <String>[];
      s.gate.ask = (call, {required chatId, cancel}) async {
        asked.add(call.name);
        return false;
      };
      await s.send('hi', defaultPrompt: 'sys');
      await settle();
      expect(asked, ['shell']);
      final call = s.current!.messages.expand((m) => m.toolCalls).single;
      expect(call.status, ToolStatus.denied);
    });

    test('switching mid-chat applies from the next message', () async {
      final reqs = <Req>[];
      final s = await newState(tempDir().path, MemorySecretStore(), reqs);
      await s.upsertPersona(coder());
      await s.send('first', defaultPrompt: 'sys');
      await settle();
      expect(systemOf(reqs.last), startsWith('sys'));
      await s.setChatPersona(s.currentId, 'coder');
      expect(s.chats[s.currentId]!.personaId, 'coder');
      await s.send('second', defaultPrompt: 'sys');
      await settle();
      expect(systemOf(reqs.last), startsWith('You are a terse coder.'));
    });
  });

  group('memory scoping', () {
    test("each persona reads only its own memory, and memory_save writes to the run's persona", () async {
      final reqs = <Req>[];
      final s = await newState(tempDir().path, MemorySecretStore(), reqs, call: toolCall(kMemorySaveTool, {'text': 'prefers Rust'}));
      await s.upsertPersona(coder());
      await s.addMemory('default only');
      await s.addMemory('coder only', personaId: 'coder');
      expect(await s.addMemory('coder only', personaId: kDefaultPersonaId), isNotNull, reason: 'duplicates are per persona');
      s.gate.ask = (call, {required chatId, cancel}) async => true;
      await s.setChatPersona(null, 'coder');
      await s.send('remember I like Rust', defaultPrompt: 'sys');
      await settle();
      final sys = systemOf(reqs.first);
      expect(sys, contains('coder only'));
      expect(sys, isNot(contains('default only')));
      expect(s.memory.itemsFor('coder').map((m) => m.text), ['coder only', 'prefers Rust']);
      expect(s.memory.itemsFor(kDefaultPersonaId).map((m) => m.text), ['default only', 'coder only']);
      await s.clearMemory(personaId: 'coder');
      expect(s.memory.itemsFor('coder'), isEmpty);
      expect(s.memory.itemsFor(kDefaultPersonaId).length, 2);
    });

    test('a temporary chat uses the persona but no memory', () async {
      final reqs = <Req>[];
      final s = await newState(tempDir().path, MemorySecretStore(), reqs);
      await s.upsertPersona(coder());
      await s.addMemory('coder only', personaId: 'coder');
      await s.setChatPersona(null, 'coder');
      s.startTemporaryChat();
      expect(s.current!.personaId, 'coder');
      await s.send('hi', defaultPrompt: 'sys');
      await settle();
      expect(systemOf(reqs.single), startsWith('You are a terse coder.'));
      expect(systemOf(reqs.single), isNot(contains('coder only')));
      expect(toolNamesOf(reqs.single), isNot(contains(kMemorySaveTool)));
    });
  });

  group('backup', () {
    test('round-trip with personas: replace and merge', () async {
      final src = await newState(tempDir().path, MemorySecretStore(), []);
      await src.upsertPersona(coder()..allowedTools = {'web_search'});
      await src.addMemory('coder fact', personaId: 'coder');
      await src.addMemory('default fact');
      await src.restoreChat(Chat(id: 'c1', title: 'code chat', personaId: 'coder'));
      final payload = BackupPayload.fromJson(jsonDecode(jsonEncode((await src.buildBackup()).toJson())) as Map<String, dynamic>);
      expect(payload.personas.length, 2);
      await Hive.close();

      final dst = await newState(tempDir().path, MemorySecretStore(), []);
      await dst.upsertPersona(Persona(id: 'writer', name: 'Writer'));
      await dst.addMemory('writer fact', personaId: 'writer');
      await dst.applyBackup(payload, replace: false);
      expect(dst.personas.map((p) => p.id), [kDefaultPersonaId, 'writer', 'coder']);
      expect(dst.personaById('coder').allowedTools, {'web_search'});
      expect(dst.memory.itemsFor('coder').single.text, 'coder fact');
      expect(dst.memory.itemsFor('writer').single.text, 'writer fact');
      expect(dst.chats['c1']!.personaId, 'coder');

      await dst.applyBackup(payload, replace: true);
      expect(dst.personas.map((p) => p.id), [kDefaultPersonaId, 'coder']);
      expect(dst.memory.itemsFor('writer'), isEmpty);
      expect(dst.memory.itemsFor('coder').single.text, 'coder fact');
      expect(dst.memory.itemsFor(kDefaultPersonaId).single.text, 'default fact');
    });

    test('an old backup (no personas) imports into Default', () async {
      final dst = await newState(tempDir().path, MemorySecretStore(), []);
      await dst.upsertPersona(coder());
      final old = BackupPayload(
        chats: [
          {'id': 'old', 'title': 'old chat', 'messages': <dynamic>[]},
          {'id': 'odd', 'title': 'odd chat', 'personaId': 'missing', 'messages': <dynamic>[]},
        ],
        memory: [
          {'id': 'm1', 'text': 'old fact', 'createdAt': 1, 'updatedAt': 1},
          {'id': 'm2', 'text': 'stray fact', 'personaId': 'missing', 'createdAt': 2, 'updatedAt': 2},
        ],
      );
      await dst.applyBackup(old, replace: false);
      expect(dst.personas.map((p) => p.id), [kDefaultPersonaId, 'coder'], reason: 'merge keeps personas');
      expect(dst.chats['old']!.personaId, kDefaultPersonaId);
      expect(dst.chats['odd']!.personaId, kDefaultPersonaId);
      expect(dst.memory.itemsFor(kDefaultPersonaId).map((m) => m.text), ['old fact', 'stray fact']);
      await dst.applyBackup(old, replace: true);
      expect(dst.personas.single.isDefault, isTrue, reason: 'replace with an old backup leaves only Default');
    });
  });

  group('ui', () {
    Future<void> pump(WidgetTester tester, AppState s, Widget Function() body, {String lang = 'en'}) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          locale: Locale(lang),
          supportedLocales: L.supportedLocales,
          localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
          home: ListenableBuilder(listenable: s, builder: (_, _) => body()),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final lang in ['en', 'fa']) {
      testWidgets('personas list and editor render ($lang)', (tester) async {
        late AppState s;
        await tester.runAsync(() async {
          s = AppState(secrets: MemorySecretStore());
          await s.init(tempDir().path);
          await s.upsertPersona(coder()..allowedTools = {'web_search'});
        });
        await pump(tester, s, () => PersonasPage(state: s), lang: lang);
        expect(find.byKey(const ValueKey('persona-default')), findsOneWidget);
        expect(find.byKey(const ValueKey('persona-delete-default')), findsNothing, reason: 'Default is not deletable');
        expect(find.byKey(const ValueKey('persona-delete-coder')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('persona-coder')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('persona-prompt')), findsOneWidget);
        await tester.scrollUntilVisible(find.byKey(const ValueKey('persona-tool-web_search')), 200, scrollable: find.byType(Scrollable).first);
        expect(find.byKey(const ValueKey('persona-tool-web_search')), findsOneWidget);
        await tester.scrollUntilVisible(find.byKey(const ValueKey('persona-tool-shell')), 200, scrollable: find.byType(Scrollable).first);
        expect(find.byKey(const ValueKey('persona-tool-shell')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('switching the persona of a chat with messages asks first', (tester) async {
      late _UiState s;
      await tester.runAsync(() async {
        s = _UiState();
        await s.init(tempDir().path);
        await s.upsertPersona(coder());
        await s.restoreChat(Chat(id: 'c1', title: 't', messages: [ChatMessage(role: 'user', content: 'x')]));
      });
      s.openChat('c1');
      await pump(tester, s, () => Scaffold(appBar: AppBar(actions: [PersonaButton(state: s)])));
      await tester.tap(find.byKey(const ValueKey('persona-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('persona-pick-coder')));
      await tester.pumpAndSettle();
      expect(find.text('Switch persona?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(s.chats['c1']!.personaId, kDefaultPersonaId);
      await tester.tap(find.byKey(const ValueKey('persona-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('persona-pick-coder')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('persona-switch-ok')));
      await tester.pump();
      expect(s.chats['c1']!.personaId, 'coder');
    });
  });
}

/// The Hive write started inside the widget test's fake clock never
/// completes, so the UI test sets the persona in memory only.
class _UiState extends AppState {
  _UiState() : super(secrets: MemorySecretStore());
  @override
  Future<void> setChatPersona(String? chatId, String personaId) async {
    chats[chatId]?.personaId = personaId;
    notifyListeners();
  }
}
