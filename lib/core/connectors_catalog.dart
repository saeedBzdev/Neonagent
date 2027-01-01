import 'dart:async';

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;

import 'mcp.dart';

/// Versioned connectors catalog: the curated store of public MCP servers
/// shown in Settings → Connectors. A bundled copy (`assets/connectors.json`)
/// always works offline; on start the app fetches a newer one from this
/// repo's raw GitHub URL (at most weekly) and persists it locally. Any
/// failure keeps the last good catalog — the store never blocks on network.
const kConnectorsCatalogAsset = 'assets/connectors.json';
const kConnectorsCatalogUrl =
    'https://raw.githubusercontent.com/saeedBzdev/Neonagent/main/docs/connectors.json';

/// Whether a catalog connector is really usable — the store shows its green
/// check only for [ConnectorLink.connected]: the server is added, its MCP
/// endpoint was verified by a real connect, and a required key is stored.
/// A merely added server (no key, never verified) is never "connected".
enum ConnectorLink { notAdded, needsKey, connecting, off, connected, error }

ConnectorLink connectorLink({required bool added, required McpState state, required bool keyRequired, required bool hasToken}) {
  if (!added) return ConnectorLink.notAdded;
  if (keyRequired && !hasToken) return ConnectorLink.needsKey;
  return switch (state) {
    McpState.connected => ConnectorLink.connected,
    McpState.connecting => ConnectorLink.connecting,
    McpState.error => ConnectorLink.error,
    McpState.off => ConnectorLink.off,
  };
}

class CatalogCategory {
  final String id;
  final String nameEn;
  final String nameFa;
  final String icon;

  /// Icon key of the featured pseudo-category is unused; chips only.
  const CatalogCategory({required this.id, required this.nameEn, required this.nameFa, required this.icon});

  factory CatalogCategory.fromJson(Map<String, dynamic> j) => CatalogCategory(
    id: j['id'] as String? ?? '',
    nameEn: j['name_en'] as String? ?? '',
    nameFa: j['name_fa'] as String? ?? '',
    icon: j['icon'] as String? ?? '',
  );
}

class CatalogConnector {
  final String id;
  final String name;
  final String descEn;
  final String descFa;
  final String categoryId;
  final String url;
  final String headerName;
  final bool keyRequired;
  final int featuredRank; // 0 = not featured
  final String iconKey;
  final String docsUrl;

  const CatalogConnector({
    required this.id,
    required this.name,
    required this.descEn,
    required this.descFa,
    required this.categoryId,
    required this.url,
    required this.headerName,
    required this.keyRequired,
    required this.featuredRank,
    required this.iconKey,
    required this.docsUrl,
  });

  factory CatalogConnector.fromJson(Map<String, dynamic> j) => CatalogConnector(
    id: j['id'] as String? ?? '',
    name: j['name'] as String? ?? '',
    descEn: j['desc_en'] as String? ?? '',
    descFa: j['desc_fa'] as String? ?? '',
    categoryId: j['category_id'] as String? ?? '',
    url: j['url'] as String? ?? '',
    headerName: j['header_name'] as String? ?? 'Authorization',
    keyRequired: j['key_required'] as bool? ?? false,
    featuredRank: (j['featured_rank'] as num?)?.toInt() ?? 0,
    iconKey: j['icon_key'] as String? ?? '',
    docsUrl: j['docs_url'] as String? ?? '',
  );
}

class ConnectorsCatalog {
  final int version;
  final List<CatalogCategory> categories;
  final List<CatalogConnector> connectors;

  const ConnectorsCatalog({required this.version, required this.categories, required this.connectors});

  /// Tolerant parse: a malformed entry is skipped, never thrown at the UI.
  factory ConnectorsCatalog.fromJson(Map<String, dynamic> j) => ConnectorsCatalog(
    version: (j['version'] as num?)?.toInt() ?? 1,
    categories: [for (final c in (j['categories'] as List? ?? const [])) if (c is Map) CatalogCategory.fromJson(Map<String, dynamic>.from(c))],
    connectors: [for (final c in (j['connectors'] as List? ?? const [])) if (c is Map) CatalogConnector.fromJson(Map<String, dynamic>.from(c))],
  );

  static ConnectorsCatalog? tryParse(String raw) {
    try {
      final j = jsonDecode(raw);
      if (j is! Map) return null;
      final c = ConnectorsCatalog.fromJson(Map<String, dynamic>.from(j));
      return c.connectors.isEmpty ? null : c;
    } catch (_) {
      return null;
    }
  }

  static Future<ConnectorsCatalog?> loadBundled() async {
    try {
      return tryParse(await rootBundle.loadString(kConnectorsCatalogAsset));
    } catch (_) {
      return null;
    }
  }

  /// Localized name of a category id ('featured' shows as 'Featured' chip).
  String categoryName(String id, bool fa) {
    for (final c in categories) {
      if (c.id == id) return fa ? c.nameFa : c.nameEn;
    }
    return id;
  }

  /// Connectors for the catalog list, newest-matching first. [categoryId]
  /// 'featured' (or null with no query) returns the featured-ranked subset in
  /// rank order; any other id filters that category. [query] matches name,
  /// both descriptions and the localized category name, case-insensitive.
  List<CatalogConnector> filter({String? categoryId, String query = ''}) {
    final q = query.trim().toLowerCase();
    var out = connectors;
    if (q.isEmpty && (categoryId == null || categoryId == 'featured')) {
      return [...out.where((c) => c.featuredRank > 0)]..sort((a, b) => a.featuredRank.compareTo(b.featuredRank));
    }
    if (categoryId != null && categoryId != 'featured') {
      out = out.where((c) => c.categoryId == categoryId).toList();
    }
    if (q.isNotEmpty) {
      out = out.where((c) {
        final hay = [
          c.name,
          c.descEn,
          c.descFa,
          categoryName(c.categoryId, false),
          categoryName(c.categoryId, true),
        ].join('\n').toLowerCase();
        return hay.contains(q);
      }).toList();
    }
    return [...out]..sort((a, b) {
      final r = a.featuredRank.compareTo(b.featuredRank);
      return r != 0 ? r : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  }
}

/// Keeps the current catalog in memory, refreshes it from the network at most
/// weekly, and persists successful refreshes via [read]/[write] (raw JSON).
class ConnectorsCatalogStore {
  final Future<String?> Function(String key) read;
  final Future<void> Function(String key, String? value) write;
  final http.Client Function()? clientFactory;
  final Duration fetchTimeout;
  final Uri? url;

  ConnectorsCatalogStore({
    required this.read,
    required this.write,
    this.clientFactory,
    this.fetchTimeout = const Duration(seconds: 6),
    Uri? url,
  }) : url = url ?? Uri.parse(kConnectorsCatalogUrl);

  static const _refreshInterval = Duration(days: 7);
  static const _catalogKey = 'connectors_catalog';
  static const _catalogAtKey = 'connectors_catalog_at';

  ConnectorsCatalog? _catalog;
  ConnectorsCatalog? get catalog => _catalog;

  /// Replaces the in-memory catalog (used by tests and warm starts).
  void injectCatalog(ConnectorsCatalog c) => _catalog = c;

  /// Bundled catalog as the last-resort fallback.
  Future<ConnectorsCatalog> ensureLoaded() async {
    if (_catalog != null) return _catalog!;
    String? saved;
    try {
      saved = await read(_catalogKey);
    } catch (_) {
      saved = null;
    }
    _catalog = (saved != null ? ConnectorsCatalog.tryParse(saved) : null) ?? await ConnectorsCatalog.loadBundled();
    return _catalog!;
  }

  /// Called on app start. Fails open: on any error the current catalog is
  /// kept and the UI never waits for this.
  Future<void> refresh() async {
    try {
      await ensureLoaded();
      final lastMs = int.tryParse(await _readSafe(_catalogAtKey)) ?? 0;
      final now = DateTime.now();
      if (lastMs > 0 && now.difference(DateTime.fromMillisecondsSinceEpoch(lastMs)) < _refreshInterval) return;
      final newer = await _fetch();
      if (newer != null && (_catalog == null || newer.version >= _catalog!.version)) {
        _catalog = newer;
        await write(_catalogKey, jsonEncode(_catalogJson(newer)));
      }
      await write(_catalogAtKey, now.millisecondsSinceEpoch.toString());
    } catch (_) {
      // Fail open: the bundled or last saved catalog keeps working offline.
    }
  }

  Future<String> _readSafe(String key) async {
    try {
      return await read(key) ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<ConnectorsCatalog?> _fetch() async {
    final c = clientFactory?.call() ?? http.Client();
    try {
      final r = await c.get(url ?? Uri.parse(kConnectorsCatalogUrl)).timeout(fetchTimeout);
      if (r.statusCode != 200) return null;
      return ConnectorsCatalog.tryParse(r.body);
    } catch (_) {
      return null;
    } finally {
      c.close();
    }
  }

  static Map<String, dynamic> _catalogJson(ConnectorsCatalog c) => {
    'version': c.version,
    'categories': [for (final cat in c.categories) {'id': cat.id, 'name_en': cat.nameEn, 'name_fa': cat.nameFa, 'icon': cat.icon}],
    'connectors': [for (final x in c.connectors) _connectorJson(x)],
  };

  static Map<String, dynamic> _connectorJson(CatalogConnector c) => {
    'id': c.id,
    'name': c.name,
    'desc_en': c.descEn,
    'desc_fa': c.descFa,
    'category_id': c.categoryId,
    'url': c.url,
    'header_name': c.headerName,
    'key_required': c.keyRequired,
    'featured_rank': c.featuredRank,
    'icon_key': c.iconKey,
    'docs_url': c.docsUrl,
  };
}
