// Connectors store: bundled catalog parsing + schema, search filtering,
// featured ordering, weekly refresh (fail-open) and the store page UI.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart' show Directionality, TextDirection, TextField;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/connectors_catalog.dart';
import 'package:neonagent/core/mcp.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/main.dart' show NeonAgentApp;
import 'package:neonagent/ui/connectors_page.dart';

const _sample = {
  'version': 2,
  'categories': [
    {'id': 'featured', 'name_en': 'Featured', 'name_fa': 'منتخب', 'icon': 'star_rounded'},
    {'id': 'dev', 'name_en': 'Developer Tools', 'name_fa': 'ابزارهای توسعه', 'icon': 'terminal'},
  ],
  'connectors': [
    {
      'id': 'beta', 'name': 'Beta', 'desc_en': 'Second one', 'desc_fa': 'دوم', 'category_id': 'dev',
      'url': 'https://b.example/mcp', 'header_name': 'Authorization', 'key_required': true,
      'featured_rank': 2, 'icon_key': 'code', 'docs_url': 'https://b.example',
    },
    {
      'id': 'alpha', 'name': 'Alpha', 'desc_en': 'First one', 'desc_fa': 'اول', 'category_id': 'dev',
      'url': 'https://a.example/mcp', 'header_name': 'X-API-Key', 'key_required': false,
      'featured_rank': 1, 'icon_key': 'code', 'docs_url': 'https://a.example',
    },
    {
      'id': 'gamma', 'name': 'Gamma search', 'desc_en': 'Searches the web', 'desc_fa': 'جست‌وجوی وب', 'category_id': 'media',
      'url': 'https://g.example/mcp', 'header_name': 'Authorization', 'key_required': false,
      'featured_rank': 0, 'icon_key': 'search', 'docs_url': 'https://g.example',
    },
  ],
};

const _requiredFields = ['id', 'name', 'desc_en', 'desc_fa', 'category_id', 'url', 'header_name', 'key_required', 'featured_rank', 'icon_key'];

void main() {
  group('Bundled catalog asset', () {
    late Map<String, dynamic> raw;

    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      raw = jsonDecode(await rootBundle.loadString('assets/connectors.json')) as Map<String, dynamic>;
    });

    test('bundled asset parses and matches docs/connectors.json', () async {
      final docs = jsonDecode(await File('docs/connectors.json').readAsString()) as Map<String, dynamic>;
      final cat = ConnectorsCatalog.fromJson(raw);
      expect(cat.version, isPositive);
      expect(cat.connectors, isNotEmpty);
      expect(jsonEncode(raw), jsonEncode(docs));
    });

    test('every connector entry has all required fields and a valid https URL', () {
      final ids = <String>{};
      for (final e in (raw['connectors'] as List)) {
        final c = Map<String, dynamic>.from(e as Map);
        for (final f in _requiredFields) {
          expect(c.containsKey(f), isTrue, reason: 'missing $f on ${c['id']}');
        }
        expect(c['url'], startsWith('https://'), reason: '${c['id']} url');
        expect(ids.add(c['id'] as String), isTrue, reason: 'duplicate id ${c['id']}');
        expect(c['featured_rank'], isA<int>());
        expect(c['key_required'], isA<bool>());
      }
      final catIds = {for (final c in (raw['categories'] as List)) (c as Map)['id'] as String};
      for (final e in (raw['connectors'] as List)) {
        expect(catIds.contains((e as Map)['category_id']), isTrue, reason: 'unknown category ${e['category_id']}');
      }
    });

    test('catalog covers the store schema: 9 categories and at least 50 featured entries', () {
      final cat = ConnectorsCatalog.fromJson(raw);
      expect(cat.categories.map((c) => c.id), containsAll(['featured', 'work', 'dev', 'data', 'finance', 'media', 'maps', 'comm', 'util']));
      expect(cat.connectors.where((c) => c.featuredRank > 0).length, greaterThanOrEqualTo(50));
      expect(cat.connectors.length, greaterThanOrEqualTo(100));
    });

    test('tolerant parse skips malformed entries and rejects garbage', () {
      expect(ConnectorsCatalog.tryParse('not json'), isNull);
      expect(ConnectorsCatalog.tryParse(jsonEncode({'version': 1, 'connectors': []})), isNull);
      final broken = jsonEncode({
        'version': 1,
        'connectors': [
          'garbage',
          {'id': 'ok', 'name': 'Ok'},
          (_sample['connectors'] as List)[0] as Map,
        ],
      });
      final cat = ConnectorsCatalog.tryParse(broken)!;
      // The {'id','name'} entry parses with defaulted fields; the garbage one is skipped.
      expect(cat.connectors.map((c) => c.id), ['ok', 'beta']);
    });
  });

  group('Search and ordering', () {
    final cat = ConnectorsCatalog.fromJson(_sample);

    test('featured category returns ranked order', () {
      expect(cat.filter(categoryId: 'featured').map((c) => c.id), ['alpha', 'beta']);
    });

    test('category filter, instant search over name and both descriptions', () {
      expect(cat.filter(categoryId: 'dev').map((c) => c.id), ['alpha', 'beta']);
      // Search runs across the whole catalog (category chip is ignored while typing).
      expect(cat.filter(categoryId: 'featured', query: 'gamma').map((c) => c.id), ['gamma']);
      expect(cat.filter(query: 'gamma').map((c) => c.id), ['gamma']);
      // english description
      expect(cat.filter(query: 'SEARCHES').map((c) => c.id), ['gamma']);
      // persian description (RTL text in the field)
      expect(cat.filter(query: 'جست‌وجو').map((c) => c.id), ['gamma']);
      // localized category name
      expect(cat.filter(query: 'ابزارهای توسعه').map((c) => c.id), ['alpha', 'beta']);
    });
  });

  group('Weekly refresh (fail-open)', () {
    test('fetch failure keeps the bundled catalog and never throws', () async {
      final store = ConnectorsCatalogStore(
        read: (_) async => null,
        write: (_, _) async {},
        clientFactory: () => MockClient((_) async => http.Response('oops', 500)),
      );
      final c = await store.ensureLoaded();
      expect(c, isNotNull); // bundled asset
      await store.refresh();
      expect(store.catalog, same(c));
    });

    test('a newer catalog replaces the old one and is persisted', () async {
      final saved = <String, String>{};
      final newer = utf8.encode(jsonEncode({..._sample, 'version': 3}));
      final store = ConnectorsCatalogStore(
        read: (k) async => saved[k],
        write: (k, v) async => saved[k] = v!,
        clientFactory: () => MockClient((_) async => http.Response.bytes(newer, 200)),
      );
      await store.ensureLoaded();
      await store.refresh();
      expect(store.catalog!.version, 3);
      expect(jsonDecode(saved['connectors_catalog']!)['version'], 3);
      expect(saved['connectors_catalog_at'], isNotNull);
    });

    test('an older catalog never downgrades the current one', () async {
      final newer = jsonEncode({..._sample, 'version': 9});
      final older = jsonEncode({'version': 1, 'categories': [], 'connectors': []});
      final saved = <String, String>{'connectors_catalog': newer};
      final store = ConnectorsCatalogStore(
        read: (k) async => saved[k],
        write: (k, v) async => saved[k] = v!,
        clientFactory: () => MockClient((_) async => http.Response.bytes(utf8.encode(older), 200)),
      );
      await store.ensureLoaded();
      await store.refresh();
      expect(store.catalog!.version, 9);
    });
  });

  group('Store UI data', () {
    test('catalog feeds the page: cards resolve icons and the top-ranked card', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final raw = jsonDecode(await rootBundle.loadString('assets/connectors.json')) as Map<String, dynamic>;
      final store = ConnectorsCatalogStore(
        read: (_) async => null,
        write: (_, _) async {},
        clientFactory: () => MockClient((_) async => http.Response('bad', 500)),
      );
      store.injectCatalog(ConnectorsCatalog.fromJson(raw));
      final cat = store.catalog!;
      expect(cat.filter(categoryId: 'featured').first.name, 'Microsoft Learn');
      expect(kConnectorIcons['code'], isNotNull);
      expect(kConnectorIcons['unknown-key'], isNull); // falls back per card
    });
  });

  group('Store page', () {
    // Loaded once outside testWidgets: real async I/O can't run in the fake-async zone.
    late final Map<String, dynamic> gRaw;
    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      gRaw = jsonDecode(await rootBundle.loadString('assets/connectors.json')) as Map<String, dynamic>;
    });

    Directory wsDir() => Directory.systemTemp.createTempSync('conn_ws');

    Future<AppState> makeState(WidgetTester tester, Directory ws, ConnectorsCatalog cat) async {
      final s = AppState(secrets: MemorySecretStore());
      await tester.runAsync(() => s.init(ws.path));
      s.connectors.injectCatalog(cat);
      return s;
    }

    testWidgets('renders title, chips, cards and filters instantly (en)', (tester) async {
      final s = await makeState(tester, wsDir(), ConnectorsCatalog.fromJson(gRaw));
      s.settings.language = 'en';
      await tester.pumpWidget(NeonAgentApp(state: s, home: ConnectorsPage(state: s)));
      for (var i = 0; i < 5; i++) { await tester.pump(const Duration(milliseconds: 100)); }
      expect(find.text('Connectors'), findsOneWidget);
      expect(find.text('Featured'), findsOneWidget);
      expect(find.text('Microsoft Learn'), findsOneWidget);
      // Instant search: typing narrows the list at once (onChanged → setState).
      await tester.enterText(find.byType(TextField), 'Stripe');
      await tester.pump();
      expect(find.text('Stripe'), findsNWidgets(2)); // card + the field text
      // No match → localized empty state.
      await tester.enterText(find.byType(TextField), 'zzz-no-match');
      await tester.pump();
      expect(find.text('No connectors found'), findsOneWidget);
    });

    testWidgets('renders localized (fa) and RTL', (tester) async {
      final s = await makeState(tester, wsDir(), ConnectorsCatalog.fromJson(gRaw));
      s.settings.language = 'fa';
      await tester.pumpWidget(NeonAgentApp(state: s, home: ConnectorsPage(state: s)));
      for (var i = 0; i < 5; i++) { await tester.pump(const Duration(milliseconds: 100)); }
      expect(find.text('کانکتورها'), findsOneWidget);
      expect(find.text('منتخب'), findsOneWidget);
      expect(find.text('جست‌وجوی کانکتورها'), findsOneWidget);
      final ctx = tester.element(find.text('کانکتورها'));
      expect(Directionality.of(ctx), TextDirection.rtl);
    });
  });

  group('Connector link state', () {
    // The store's green check: only a real, verified connection counts.
    test('a merely added server is never "connected"', () {
      expect(connectorLink(added: false, state: McpState.off, keyRequired: true, hasToken: false), ConnectorLink.notAdded);
      // Added but no key stored for a key-required connector → needs key.
      expect(connectorLink(added: true, state: McpState.connected, keyRequired: true, hasToken: false), ConnectorLink.needsKey);
      expect(connectorLink(added: true, state: McpState.off, keyRequired: true, hasToken: false), ConnectorLink.needsKey);
    });

    test('connected only after verification with the key in place', () {
      expect(connectorLink(added: true, state: McpState.connected, keyRequired: true, hasToken: true), ConnectorLink.connected);
      // No key required: the verified endpoint alone is enough.
      expect(connectorLink(added: true, state: McpState.connected, keyRequired: false, hasToken: false), ConnectorLink.connected);
    });

    test('verification failure and in-progress states are visible, never green', () {
      expect(connectorLink(added: true, state: McpState.error, keyRequired: false, hasToken: true), ConnectorLink.error);
      expect(connectorLink(added: true, state: McpState.connecting, keyRequired: false, hasToken: true), ConnectorLink.connecting);
      expect(connectorLink(added: true, state: McpState.off, keyRequired: false, hasToken: true), ConnectorLink.off);
    });
  });
}
