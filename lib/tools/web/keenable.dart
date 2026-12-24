/// Keenable search/fetch (Neon proxy, own key or keyless).
library;

import 'dart:convert';

import 'web_common.dart';

/// The three ways to reach Keenable, in the order they are tried.
enum KeenableRoute { proxy, key, public }

/// Request for one Keenable endpoint ([ep] `search` or `fetch`) on [route].
(Uri, Map<String, String>) keenableRequest(KeenableRoute route, String ep, {String? key, String? proxyUrl}) {
  const json = {'Content-Type': 'application/json', 'Accept': 'application/json'};
  switch (route) {
    case KeenableRoute.proxy:
      final base = Uri.parse((proxyUrl == null || proxyUrl.trim().isEmpty) ? kKeenableProxyUrl : proxyUrl.trim());
      return (base.replace(queryParameters: {...base.queryParameters, 'ep': ep}), {...json, ...kNeonAppHeader});
    case KeenableRoute.key:
      return (Uri.parse('$kKeenableApi/v1/$ep'), {...json, 'X-API-Key': key ?? ''});
    case KeenableRoute.public:
      return (Uri.parse('$kKeenableApi/v1/$ep/public'), {...json, ...kKeenableTitle});
  }
}

/// Keenable SearchResponse (`results[]`: title, url, snippet, published_at).
List<SearchHit> parseKeenableSearch(String body, {int max = 8}) {
  final j = jsonDecode(body);
  final results = (j is Map ? j['results'] : null) as List? ?? const [];
  return [
    for (final r in results.whereType<Map>().take(max))
      SearchHit(
        cleanSpace(r['title'] as String?),
        r['url'] as String? ?? '',
        [cleanSpace(r['snippet'] as String?), if ((r['published_at'] ?? '').toString().isNotEmpty) '(${r['published_at']})']
            .where((x) => x.isNotEmpty)
            .join(' '),
      ),
  ].where((h) => h.url.startsWith('http')).toList();
}

/// The first page of a Keenable FetchPostResponse (or a GET FetchResponse):
/// (title, url, content, truncated), or null with [error] set.
({String title, String url, String content, bool truncated})? parseKeenableFetch(String body, {void Function(String)? error}) {
  final j = jsonDecode(body);
  if (j is! Map) return null;
  final page = j['results'] is List && (j['results'] as List).isNotEmpty ? (j['results'] as List).first : j;
  if (page is! Map) return null;
  final status = page['status']?.toString() ?? 'ok';
  if (status != 'ok' || page['error'] != null) {
    final e = page['error'];
    error?.call(e is Map ? '${e['code'] ?? status}: ${e['message'] ?? ''}'.trim() : status);
    return null;
  }
  final content = page['content']?.toString() ?? '';
  if (content.trim().isEmpty) {
    error?.call('no content');
    return null;
  }
  return (
    title: page['title']?.toString() ?? '',
    url: page['url']?.toString() ?? '',
    content: content,
    truncated: page['truncated'] == true,
  );
}

/// Short reason for a Keenable / proxy answer that is not a 200.
String keenableFailure(KeenableRoute route, int status, String body) {
  var code = '';
  try {
    final j = jsonDecode(body);
    if (j is Map && j['code'] != null) code = ' ${j['code']}';
  } catch (_) {}
  final who = switch (route) {
    KeenableRoute.proxy => 'keenable-proxy',
    KeenableRoute.key => 'keenable-key',
    KeenableRoute.public => 'keenable',
  };
  final what = switch (status) {
    429 => 'rate limited',
    401 => 'bad key',
    402 => 'out of credits',
    403 when route == KeenableRoute.proxy => 'proxy refused',
    >= 500 when route == KeenableRoute.proxy => 'proxy down',
    _ => '$status',
  };
  return '$who $what$code';
}
