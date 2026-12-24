/// `web_search`: engine chain with failover.
library;

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/llm.dart';
import '../tool.dart';
import 'keenable.dart';
import 'search_parsers.dart';
import 'web_common.dart';

typedef SearchEngine = (String name, Future<http.Response> Function() fetch, List<SearchHit> Function(String body) parse);

/// Short message for the model and the tool card when every engine refused.
const kSearchBlockedMessage = 'search blocked by all engines; add your Keenable (or Brave/Tavily) key in Settings → Web search';

class WebSearchTool extends AgentTool {
  final http.Client Function() client;

  /// Reads an optional API key from secure storage ([kKeenableKeyId], [kBraveSearchKeyId], [kTavilyKeyId]).
  final Future<String?> Function(String id)? keyFor;

  /// Settings override of [kKeenableProxyUrl]; empty = the default.
  final String Function()? proxyUrl;

  /// Settings → Web search → "Use the Neon proxy" (default on).
  final bool Function()? useProxy;
  WebSearchTool({http.Client Function()? client, this.keyFor, this.proxyUrl, this.useProxy}) : client = client ?? http.Client.new;
  @override
  String get name => 'web_search';
  @override
  String get description =>
      'Search the web (Keenable search; falls back to other engines automatically). '
      'Returns titles, URLs, snippets and publish dates when known.';
  @override
  Map<String, dynamic> get parameters => obj({'query': str('search query'), 'max_results': int_('1-10, default 6')}, ['query']);

  /// The engines in the order they are tried: Keenable (the app's proxy,
  /// the user's own key, then keyless), other keyed APIs (only those with a
  /// saved key), then the free result pages.
  Future<List<SearchEngine>> engines(http.Client c, String q, int max) async {
    String? keen, brave, tavily;
    try {
      keen = (await keyFor?.call(kKeenableKeyId))?.trim();
      brave = (await keyFor?.call(kBraveSearchKeyId))?.trim();
      tavily = (await keyFor?.call(kTavilyKeyId))?.trim();
    } catch (_) {}
    final form = {...kBrowserHeaders, 'Content-Type': 'application/x-www-form-urlencoded', 'Sec-Fetch-Site': 'same-origin'};
    final body = jsonEncode({'query': q, 'max_results': max});
    SearchEngine keenable(KeenableRoute r) {
      final (uri, headers) = keenableRequest(r, 'search', key: keen, proxyUrl: proxyUrl?.call());
      return (
        switch (r) {
          KeenableRoute.proxy => 'keenable-proxy',
          KeenableRoute.key => 'keenable-key',
          KeenableRoute.public => 'keenable',
        },
        () => c.post(uri, headers: headers, body: body),
        (b) => parseKeenableSearch(b, max: max),
      );
    }

    final searx = kSearxInstances[DateTime.now().minute % kSearxInstances.length];
    return [
      if (useProxy?.call() ?? true) keenable(KeenableRoute.proxy),
      if (keen != null && keen.isNotEmpty) keenable(KeenableRoute.key),
      keenable(KeenableRoute.public),
      if (brave != null && brave.isNotEmpty)
        (
          'brave-api',
          () => c.get(
            Uri.https('api.search.brave.com', '/res/v1/web/search', {'q': q, 'count': '$max'}),
            headers: {'Accept': 'application/json', 'X-Subscription-Token': brave!},
          ),
          (b) => parseBraveApi(b, max: max),
        ),
      if (tavily != null && tavily.isNotEmpty)
        (
          'tavily',
          () => c.post(
            Uri.parse('https://api.tavily.com/search'),
            headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $tavily'},
            body: jsonEncode({'query': q, 'max_results': max, 'api_key': tavily}),
          ),
          (b) => parseTavily(b, max: max),
        ),
      (
        'duckduckgo',
        () => c.post(Uri.parse('https://html.duckduckgo.com/html/'), headers: form, body: 'q=${Uri.encodeQueryComponent(q)}&kl=wt-wt'),
        (b) => parseDdg(b, max: max),
      ),
      (
        'duckduckgo-lite',
        () => c.post(Uri.parse('https://lite.duckduckgo.com/lite/'), headers: form, body: 'q=${Uri.encodeQueryComponent(q)}&kl=wt-wt'),
        (b) => parseDdgLite(b, max: max),
      ),
      ('mojeek', () => c.get(Uri.https('www.mojeek.com', '/search', {'q': q}), headers: kBrowserHeaders), (b) => parseMojeek(b, max: max)),
      (
        'startpage',
        () => c.get(Uri.https('www.startpage.com', '/sp/search', {'query': q, 'cat': 'web'}), headers: kBrowserHeaders),
        (b) => parseStartpage(b, max: max),
      ),
      (
        'brave',
        () => c.get(Uri.https('search.brave.com', '/search', {'q': q, 'source': 'web'}), headers: kBrowserHeaders),
        (b) => parseBraveHtml(b, max: max),
      ),
      (
        'bing',
        () => c.get(Uri.https('www.bing.com', '/search', {'q': q, 'setlang': 'en'}), headers: kBrowserHeaders),
        (b) => parseBing(b, max: max),
      ),
      (
        'searxng',
        () => c.get(
          Uri.https(searx, '/search', {'q': q, 'format': 'json'}),
          headers: {...kBrowserHeaders, 'Accept': 'application/json'},
        ),
        (b) => parseSearx(b, max: max),
      ),
    ];
  }

  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    final q = argStr(args, 'query');
    final max = argInt(args, 'max_results', 6).clamp(1, 10);
    final c = client();
    final offCancel = cancel.onCancel(c.close);
    final notes = <String>[]; // "engine: blocked (403)" etc.
    var blocked = 0, empty = 0, failed = 0;
    try {
      for (final (name, fetch, parse) in await engines(c, q, max)) {
        if (cancel.isCancelled) break;
        try {
          final res = await fetch().timeout(const Duration(seconds: 15));
          final body = utf8.decode(res.bodyBytes, allowMalformed: true);
          if (res.statusCode != 200) {
            blocked++;
            notes.add(
              name.startsWith('keenable')
                  ? keenableFailure(
                      name == 'keenable-proxy'
                          ? KeenableRoute.proxy
                          : name == 'keenable-key'
                          ? KeenableRoute.key
                          : KeenableRoute.public,
                      res.statusCode,
                      body,
                    )
                  : '$name ${res.statusCode}',
            );
            continue;
          }
          List<SearchHit> hits;
          try {
            hits = parse(body);
          } on FormatException {
            hits = const []; // an HTML error page where JSON was expected
          }
          if (hits.isEmpty) {
            // A 200 can still be a captcha / "verifying your browser" page.
            if (isBlockedResponse(res.statusCode, body)) {
              blocked++;
              notes.add('$name captcha');
            } else {
              empty++;
              notes.add('$name no results');
            }
            continue;
          }
          return [for (var i = 0; i < hits.length; i++) '${i + 1}. ${hits[i].title}\n   ${hits[i].url}\n   ${hits[i].snippet}'].join('\n');
        } catch (e) {
          if (cancel.isCancelled) rethrow;
          failed++;
          notes.add('$name ${e is TimeoutException ? 'timeout' : 'unreachable'}');
        }
      }
      if (blocked == 0 && failed == 0 && empty > 0) return 'No results.';
      final keyFailed = notes.any((n) => n.startsWith('brave-api ') || n.startsWith('tavily ') || n.startsWith('keenable-key '));
      if (keyFailed && empty == 0) {
        throw ToolFailure(
          'search API key failed and free engines are blocked; check the key in Settings → Web search (${notes.join(', ')})',
        );
      }
      if (empty == 0) throw ToolFailure('$kSearchBlockedMessage (${notes.join(', ')})');
      throw ToolFailure('search failed (${notes.join(', ')}); add a search API key in Settings → Web search');
    } finally {
      offCancel();
      c.close();
    }
  }
}
