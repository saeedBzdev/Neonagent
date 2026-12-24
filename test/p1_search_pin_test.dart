// Priority 1 / item 2: search in chats and pinned chats.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/chat_search.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/l10n/app_localizations.dart';
import 'package:neonagent/ui/chat/chat_drawer.dart';
import 'package:neonagent/ui/theme.dart';

Directory tempDir() {
  final d = Directory.systemTemp.createTempSync('na_search');
  addTearDown(() async {
    await Hive.close();
    try {
      d.deleteSync(recursive: true);
    } catch (_) {}
  });
  return d;
}

Chat chat(String title, List<String> msgs, {int ageMin = 0}) => Chat(
  title: title,
  updatedAt: DateTime.now().subtract(Duration(minutes: ageMin)),
  messages: [for (final m in msgs) ChatMessage(role: 'user', content: m)],
);

/// Real storage for setup; the pin tapped in the UI stays in memory, because
/// a Hive write started inside the widget test's fake clock never completes
/// (the persistence itself is covered by the setPinned test above).
class _UiState extends AppState {
  _UiState() : super(secrets: MemorySecretStore());
  bool live = false;
  @override
  Future<void> setPinned(String id, bool pinned) async {
    if (!live) return super.setPinned(id, pinned);
    chats[id]!
      ..pinned = pinned
      ..pinnedAt = DateTime.now();
    notifyListeners();
  }
}

void main() {
  group('searchChats', () {
    test('matches titles and message text, case-insensitive, with ranges', () {
      final a = chat('Flutter tips', ['how do I use Riverpod?']);
      final b = chat('Dinner', ['A recipe with FLUTTERING herbs'], ageMin: 5);
      final c = chat('Other', ['nothing here'], ageMin: 9);
      final hits = searchChats([a, b, c], 'flutter');
      expect(hits.map((h) => h.chat), [a, b]);
      expect(hits.first.titleRanges, [(0, 7)]);
      expect(hits.first.snippet, isNull);
      final s = hits[1].snippet!;
      final (st, en) = hits[1].snippetRanges.single;
      expect(s.substring(st, en), 'FLUTTER');
    });

    test('Persian: Arabic ي/ك and Persian digits match their Persian/ASCII forms', () {
      final a = chat('کتاب‌ها', ['سال ۱۴۰۵ را یادداشت کن']);
      expect(searchChats([a], 'كتاب').single.titleRanges, isNotEmpty);
      expect(searchChats([a], 'يادداشت').single.snippet, contains('یادداشت'));
      expect(searchChats([a], '1405'), hasLength(1));
    });

    test('long messages give a short excerpt around the match', () {
      final long = '${'x' * 500} needle ${'y' * 500}';
      final h = searchChats([chat('t', [long])], 'needle').single;
      expect(h.snippet!.length, lessThan(120));
      expect(h.snippet, startsWith('…'));
      expect(h.snippet, endsWith('…'));
    });

    test('empty query finds nothing; pinned hits come first', () {
      final a = chat('alpha one', []);
      final b = chat('alpha two', [], ageMin: 30)..pinned = true;
      expect(searchChats([a, b], '  '), isEmpty);
      expect(searchChats([a, b], 'alpha').map((h) => h.chat), [b, a]);
    });
  });

  test('pin state round-trips through JSON and old chats load unpinned', () {
    final c = Chat(title: 'x', pinned: true, pinnedAt: DateTime.fromMillisecondsSinceEpoch(1000));
    final back = Chat.fromJson(c.toJson());
    expect(back.pinned, isTrue);
    expect(back.pinnedAt!.millisecondsSinceEpoch, 1000);
    final old = Chat.fromJson({'id': 'a', 'title': 't', 'createdAt': 0, 'updatedAt': 0, 'messages': []});
    expect(old.pinned, isFalse);
    expect(Chat(title: 'y').toJson().containsKey('pinned'), isFalse);
  });

  test('setPinned persists in the encrypted chats box and keeps updatedAt', () async {
    final d = tempDir();
    final secrets = MemorySecretStore();
    final s = AppState(secrets: secrets);
    await s.init(d.path);
    final old = chat('old', ['m'], ageMin: 60);
    final fresh = chat('fresh', ['m']);
    await s.restoreChat(old);
    await s.restoreChat(fresh);
    expect(s.chatList.first.id, fresh.id);
    final before = old.updatedAt;
    await s.setPinned(old.id, true);
    expect(s.chatList.first.id, old.id);
    expect(old.updatedAt, before);
    await Hive.close();
    final s2 = AppState(secrets: secrets);
    await s2.init(d.path);
    expect(s2.chats[old.id]!.pinned, isTrue);
    expect(s2.chatList.first.id, old.id);
    await s2.setPinned(old.id, false);
    expect(s2.chatList.first.id, fresh.id);
  });

  group('drawer', () {
    Future<AppState> setup(WidgetTester tester) async {
      late AppState s;
      await tester.runAsync(() async {
        final d = tempDir();
        s = _UiState();
        await s.init(d.path);
        await s.restoreChat(chat('Shopping list', ['milk and eggs']));
        await s.restoreChat(chat('Trip plan', ['book the Shiraz train'], ageMin: 3));
        final p = chat('Pinned notes', ['keep this'], ageMin: 60 * 48);
        await s.restoreChat(p);
        await s.setPinned(p.id, true);
        (s as _UiState).live = true;
      });
      return s;
    }

    Future<void> open(WidgetTester tester, AppState s, {String lang = 'en'}) async {
      final key = GlobalKey<ScaffoldState>();
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.light),
        locale: Locale(lang),
        supportedLocales: L.supportedLocales,
        localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
        // Like ChatPage: the page rebuilds on every AppState change.
        home: ListenableBuilder(
          listenable: s,
          builder: (_, _) => Scaffold(key: key, drawer: ChatDrawer(state: s, onOpenSettings: () {}), body: const SizedBox()),
        ),
      ));
      key.currentState!.openDrawer();
      await tester.pumpAndSettle();
    }

    testWidgets('pinned section sits on top', (tester) async {
      final s = await setup(tester);
      await open(tester, s);
      expect(find.text('Pinned'), findsOneWidget);
      final pinnedY = tester.getCenter(find.text('Pinned notes')).dy;
      expect(pinnedY, lessThan(tester.getCenter(find.text('Shopping list')).dy));
      expect(pinnedY, lessThan(tester.getCenter(find.text('Today')).dy));
    });

    testWidgets('search is debounced, highlights matches and clears', (tester) async {
      final s = await setup(tester);
      await open(tester, s);
      await tester.enterText(find.byKey(const ValueKey('chat-search')), 'shiraz');
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(HighlightText), findsNothing, reason: 'not before the debounce');
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Shopping list'), findsNothing);
      final hit = tester.widgetList<HighlightText>(find.byType(HighlightText)).firstWhere((h) => h.text.contains('Shiraz'));
      final (a, b) = hit.ranges.single;
      expect(hit.text.substring(a, b), 'Shiraz');
      await tester.enterText(find.byKey(const ValueKey('chat-search')), 'zzzz');
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('No matches'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(find.text('Shopping list'), findsOneWidget);
    });

    testWidgets('pin from the chat sheet (Persian)', (tester) async {
      final s = await setup(tester);
      await open(tester, s, lang: 'fa');
      await tester.longPress(find.text('Shopping list'));
      await tester.pumpAndSettle();
      expect(find.text('سنجاق کردن'), findsOneWidget);
      await tester.tap(find.text('سنجاق کردن'));
      await tester.pumpAndSettle();
      expect(s.chatList.first.title, 'Shopping list');
      expect(find.byIcon(Icons.push_pin_rounded), findsNWidgets(2));

    });
  });
}
