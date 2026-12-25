// Feature 6: temporary (incognito) chats and the memory page.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/chat_search.dart';
import 'package:neonagent/core/memory_store.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/l10n/app_localizations.dart';
import 'package:neonagent/tools/memory_tools.dart';
import 'package:neonagent/ui/chat/chat_drawer.dart';
import 'package:neonagent/ui/settings/memory_page.dart';
import 'package:neonagent/ui/theme.dart';

Directory tempDir() {
  final d = Directory.systemTemp.createTempSync('na_p6');
  addTearDown(() async {
    await Hive.close();
    try {
      d.deleteSync(recursive: true);
    } catch (_) {}
  });
  return d;
}

/// A model that answers "ok" and records every request body.
http.Client Function() recordingModel(List<Map<String, dynamic>> bodies, {List<Map<String, dynamic>>? firstToolCall}) {
  var n = 0;
  return () => MockClient.streaming((req, body) async {
    final raw = await body.bytesToString();
    bodies.add(jsonDecode(raw) as Map<String, dynamic>);
    final call = n++ == 0 ? firstToolCall : null;
    final chunks = [
      if (call != null)
        {
          'choices': [
            {
              'index': 0,
              'delta': {'tool_calls': call},
            },
          ],
        }
      else
        {
          'choices': [
            {
              'index': 0,
              'delta': {'content': 'ok'},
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

String systemOf(Map<String, dynamic> body) => (body['messages'] as List).first['content'].toString();
List<String> toolNamesOf(Map<String, dynamic> body) => [for (final t in (body['tools'] as List? ?? [])) t['function']['name'] as String];

Future<AppState> newState(String dir, SecretStore secrets, List<Map<String, dynamic>> bodies, {List<Map<String, dynamic>>? toolCall}) async {
  final s = AppState(secrets: secrets, httpClient: recordingModel(bodies, firstToolCall: toolCall));
  await s.init(dir);
  s.providers.add(ProviderConfig(name: 'P', baseUrl: 'https://p.test/v1', model: 'm'));
  return s;
}

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 30));

final memoryCall = [
  {
    'index': 0,
    'id': 'c1',
    'type': 'function',
    'function': {'name': 'memory_save', 'arguments': jsonEncode({'text': 'secret plan'})},
  },
];

void main() {
  group('temporary chat', () {
    test('is never written to Hive, listed, searched or pinned, and is gone after a restart', () async {
      final d = tempDir();
      final secrets = MemorySecretStore();
      final bodies = <Map<String, dynamic>>[];
      final s = await newState(d.path, secrets, bodies);
      s.startTemporaryChat();
      expect(s.inTemporaryChat, isTrue);
      await s.send('incognito question about zebras', defaultPrompt: 'sys');
      await settle();
      final t = s.current!;
      expect(t.temporary, isTrue);
      expect(t.messages.last.content, 'ok');
      expect(s.chats, isEmpty);
      expect(s.chatList, isEmpty);
      expect(searchChats(s.chats.values, 'zebras'), isEmpty);
      await s.setPinned(t.id, true);
      await s.renameChat(t.id, 'x');
      expect(t.pinned, isFalse);
      expect(s.chats, isEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 700)); // past the save timer
      await Hive.close();

      final again = await newState(d.path, secrets, bodies);
      expect(again.chats, isEmpty);
      expect(again.tempChat, isNull);
      expect(again.current, isNull);
    });

    test('is discarded when the user leaves it; a normal chat still saves', () async {
      final d = tempDir();
      final s = await newState(d.path, MemorySecretStore(), []);
      s.startTemporaryChat();
      await s.send('hi', defaultPrompt: 'sys');
      await settle();
      s.openChat(null);
      expect(s.tempChat, isNull);
      expect(s.current, isNull);
      await s.send('saved one', defaultPrompt: 'sys');
      await settle();
      expect(s.chats.length, 1);
      expect(s.current!.temporary, isFalse);
      s.startTemporaryChat();
      s.closeTemporaryChat();
      expect(s.tempChat, isNull);
      expect(s.currentId, isNull);
    });

    test('does not read memory, is not offered memory_save, and never writes memory', () async {
      final d = tempDir();
      final bodies = <Map<String, dynamic>>[];
      final s = await newState(d.path, MemorySecretStore(), bodies, toolCall: memoryCall);
      s.settings.policies[kMemorySaveTool] = ToolPolicy.allow; // stored allow is ignored (fresh consent) but harmless
      s.gate.ask = (call, {required chatId, cancel}) async => true;
      await s.addMemory('likes green tea');
      s.startTemporaryChat();
      await s.send('remember my secret plan', defaultPrompt: 'sys');
      await settle();
      expect(bodies, isNotEmpty);
      for (final b in bodies) {
        expect(systemOf(b), isNot(contains('likes green tea')));
        expect(toolNamesOf(b), isNot(contains(kMemorySaveTool)));
      }
      expect(s.memory.items.map((m) => m.text), ['likes green tea']);
    });

    test('a normal chat reads memory and may save to it (with consent)', () async {
      final d = tempDir();
      final bodies = <Map<String, dynamic>>[];
      final s = await newState(d.path, MemorySecretStore(), bodies, toolCall: memoryCall);
      final asked = <String>[];
      s.gate.ask = (call, {required chatId, cancel}) async {
        asked.add(call.name);
        return true;
      };
      await s.addMemory('likes green tea');
      await s.send('remember my secret plan', defaultPrompt: 'sys');
      await settle();
      expect(systemOf(bodies.first), contains('likes green tea'));
      expect(toolNamesOf(bodies.first), contains(kMemorySaveTool));
      expect(asked, [kMemorySaveTool]);
      expect(needsFreshConsent(kMemorySaveTool), isTrue);
      expect(s.memory.items.map((m) => m.text), ['likes green tea', 'secret plan']);
    });
  });

  group('memory store', () {
    test('add, dedupe, edit, delete one, delete all; encrypted box survives a restart', () async {
      final d = tempDir();
      final secrets = MemorySecretStore();
      final s = await newState(d.path, secrets, []);
      final a = await s.addMemory('  I live   in Tehran ');
      expect(a!.text, 'I live in Tehran');
      expect(await s.addMemory('i live in tehran'), isNull, reason: 'duplicate');
      expect(await s.addMemory('   '), isNull);
      final b = await s.addMemory('Prefers short answers');
      await s.updateMemory(a.id, 'I live in Shiraz');
      expect(s.memory.items.map((m) => m.text), ['I live in Shiraz', 'Prefers short answers']);
      expect(await s.addMemory('x' * 900).then((m) => m!.text.length), kMaxMemoryChars);
      await s.deleteMemory(b!.id);
      expect(s.memory.items.length, 2);
      expect(s.effectiveSystemPrompt('sys'), contains('I live in Shiraz'));
      expect(s.effectiveSystemPrompt('sys', withMemory: false), isNot(contains('Shiraz')));
      await Hive.close();
      expect(await Hive.boxExists('memory', path: '${d.path}/db'), isFalse, reason: 'only the encrypted box');

      final again = await newState(d.path, secrets, []);
      expect(again.memory.items.first.text, 'I live in Shiraz');
      await again.updateMemory(again.memory.items.first.id, '');
      expect(again.memory.items.length, 1, reason: 'empty edit deletes');
      await again.clearMemory();
      expect(again.memory.items, isEmpty);
      expect(again.effectiveSystemPrompt('sys'), isNot(contains('Saved memory')));
      await Hive.close();
      final third = await newState(d.path, secrets, []);
      expect(third.memory.items, isEmpty);
    });
  });

  group('per-chat memory toggle', () {
    test('off: no memory in the prompt, no memory_save; saved with the chat', () async {
      final d = tempDir();
      final secrets = MemorySecretStore();
      final bodies = <Map<String, dynamic>>[];
      final s = await newState(d.path, secrets, bodies);
      await s.addMemory('likes green tea');
      await s.send('first', defaultPrompt: 'sys');
      await settle();
      expect(systemOf(bodies.last), contains('likes green tea'));
      final id = s.currentId!;
      await s.setChatMemory(id, false);
      bodies.clear();
      await s.send('second', defaultPrompt: 'sys');
      await settle();
      expect(systemOf(bodies.single), isNot(contains('likes green tea')));
      expect(toolNamesOf(bodies.single), isNot(contains(kMemorySaveTool)));
      await Future<void>.delayed(const Duration(milliseconds: 700));
      await Hive.close();
      final again = await newState(d.path, secrets, []);
      expect(again.chats[id]!.useMemory, isFalse);
      expect(again.chats[id]!.memoryOn, isFalse);
    });

    test('json: on by default, off round-trips, temporary is never serialized', () {
      expect(Chat.fromJson(Chat().toJson()).useMemory, isTrue);
      expect(Chat().toJson().containsKey('useMemory'), isFalse);
      expect(Chat.fromJson(Chat(useMemory: false).toJson()).useMemory, isFalse);
      final t = Chat(temporary: true);
      expect(t.memoryOn, isFalse);
      expect(t.toJson().toString(), isNot(contains('temporary')));
      expect(Chat.fromJson(t.toJson()).temporary, isFalse);
    });
  });

  group('ui', () {
    Future<void> pump(WidgetTester tester, AppState s, Widget Function() body, {String lang = 'en', GlobalKey<ScaffoldState>? key}) async {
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

    testWidgets('drawer starts a temporary chat; leaving one with messages asks first (fa + en)', (tester) async {
      late AppState s;
      await tester.runAsync(() async {
        s = AppState(secrets: MemorySecretStore());
        await s.init(tempDir().path);
        await s.restoreChat(Chat(title: 'Saved chat', messages: [ChatMessage(role: 'user', content: 'x')]));
      });
      final key = GlobalKey<ScaffoldState>();
      await pump(tester, s, () => Scaffold(key: key, drawer: ChatDrawer(state: s, onOpenSettings: () {}), body: const SizedBox()));
      key.currentState!.openDrawer();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('drawer-temp-chat')));
      await tester.pumpAndSettle();
      expect(s.inTemporaryChat, isTrue);
      s.tempChat!.messages.add(ChatMessage(role: 'user', content: 'private'));

      key.currentState!.openDrawer();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Saved chat'));
      await tester.pumpAndSettle();
      expect(find.text('Discard this temporary chat?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(s.inTemporaryChat, isTrue, reason: 'cancel keeps it');
      await tester.tap(find.text('Saved chat'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('temp-discard')));
      await tester.pumpAndSettle();
      expect(s.tempChat, isNull);
      expect(s.current!.title, 'Saved chat');

      final fa = await L.delegate.load(const Locale('fa'));
      expect(fa.tempChat, isNot(L.of(tester.element(find.byType(Scaffold).first)).tempChat));
      expect(fa.tempChatBanner, isNotEmpty);
    });

    testWidgets('memory page lists items and asks before deleting all', (tester) async {
      late _UiState s;
      await tester.runAsync(() async {
        s = _UiState();
        await s.init(tempDir().path);
        await s.addMemory('Prefers short answers');
        await s.addMemory('Lives in Tehran');
        s.live = true;
      });
      await pump(tester, s, () => MemoryPage(state: s));
      expect(find.text('Prefers short answers'), findsOneWidget);
      expect(find.text('Lives in Tehran'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('memory-delete-all')));
      await tester.pumpAndSettle();
      expect(find.text('All 2 memory items will be deleted for good.'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(s.cleared, isFalse);
      await tester.tap(find.byKey(const ValueKey('memory-delete-all')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete all memory'));
      await tester.pumpAndSettle();
      expect(s.cleared, isTrue);
    });
  });
}

/// The Hive write started inside the widget test's fake clock never
/// completes, so the UI test records the tap (CRUD itself is tested above).
class _UiState extends AppState {
  _UiState() : super(secrets: MemorySecretStore());
  bool live = false;
  bool cleared = false;
  @override
  Future<void> clearMemory({String? personaId}) async {
    if (!live) return super.clearMemory(personaId: personaId);
    cleared = true;
    notifyListeners();
  }
}
