import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;

import '../core/llm.dart';
import '../core/net_guard.dart';
import 'tool.dart';

const _ua = 'Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Mobile Safari/537.36';

/// Headers a current Chrome on Android sends for a page navigation. Search
/// pages that see a bare client (no Accept-Language, no client hints) answer
/// a bot check far more often.
const Map<String, String> kBrowserHeaders = {
  'User-Agent': _ua,
  'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
  'Accept-Language': 'fa,en;q=0.8',
  'Sec-CH-UA': '"Chromium";v="143", "Google Chrome";v="143", "Not.A/Brand";v="99"',
  'Sec-CH-UA-Mobile': '?1',
  'Sec-CH-UA-Platform': '"Android"',
  'Sec-Fetch-Dest': 'document',
  'Sec-Fetch-Mode': 'navigate',
  'Sec-Fetch-Site': 'none',
  'Sec-Fetch-User': '?1',
  'Upgrade-Insecure-Requests': '1',
};

/// Secure-storage ids of the optional search API keys (Settings → Web search).
const kKeenableKeyId = 'search:keenable';
const kBraveSearchKeyId = 'search:brave';
const kTavilyKeyId = 'search:tavily';

/// Neon Agent's own Keenable proxy: keyed Keenable search/fetch for every
/// user without a key inside the APK. `?ep=search` / `?ep=fetch`, POST with
/// Keenable's own JSON body; answers are Keenable's JSON passed through.
/// Settings → Web search → Advanced can point it elsewhere.
const kKeenableProxyUrl = 'https://saeedbzdev.cv/api/keenable.php';
const kKeenableApi = 'https://api.keenable.ai';
const kNeonAppHeader = {'X-Neon-App': 'neonagent'};
const kKeenableTitle = {'X-Keenable-Title': 'Neon Agent'};

/// Query / fragment keys that usually carry credentials or private ids.
final _sensitiveKey = RegExp(
  r'(^|[_\-.])(key|sig|auth|session|sess|sid|code|pass|pwd|jwt|bearer|access|otp|nonce|ticket|credential|credentials)($|[_\-.])|'
  r'token|secret|password|signature|apikey|api_key|accesskey|access_key',
  caseSensitive: false,
);

/// True when [u]'s query or fragment looks private (credential-like names,
/// or a long opaque value). Such URLs are fetched directly, never through
/// the Neon proxy or Keenable.
bool hasSensitiveParts(Uri u) {
  if (u.fragment.isNotEmpty && (u.fragment.contains('=') || u.fragment.length > 32)) return true;
  if (!u.hasQuery) return false;
  Map<String, List<String>> qp;
  try {
    qp = u.queryParametersAll;
  } catch (_) {
    return true;
  }
  for (final e in qp.entries) {
    if (_sensitiveKey.hasMatch(e.key)) return true;
    for (final v in e.value) {
      if (v.length >= 24 && RegExp(r'^[A-Za-z0-9_\-\.~%+/=]+$').hasMatch(v) && RegExp(r'\d').hasMatch(v)) return true;
    }
  }
  return false;
}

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
        _clean(r['title'] as String?),
        r['url'] as String? ?? '',
        [_clean(r['snippet'] as String?), if ((r['published_at'] ?? '').toString().isNotEmpty) '(${r['published_at']})']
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

/// True when a search engine answered with a block instead of results:
/// 403/429 (and other non-200s), DuckDuckGo's 202 anomaly page, or a 200 that
/// is really a captcha / "verifying your browser" interstitial.
bool isBlockedResponse(int status, String body) {
  if (status != 200) return true;
  final head = (body.length > 6000 ? body.substring(0, 6000) : body).toLowerCase();
  return head.contains('captcha') ||
      head.contains('anomaly-modal') ||
      head.contains('verifying your browser') ||
      head.contains('anubis_challenge') ||
      head.contains('unusual traffic') ||
      head.contains('automated queries');
}

class SearchHit {
  final String title, url, snippet;
  SearchHit(this.title, this.url, this.snippet);
}

/// Parses DuckDuckGo's HTML results page (html.duckduckgo.com/html).
List<SearchHit> parseDdg(String body, {int max = 8}) {
  final doc = html.parse(body);
  final out = <SearchHit>[];
  for (final r in doc.querySelectorAll('.result')) {
    if (r.classes.contains('result--ad')) continue;
    final a = r.querySelector('a.result__a');
    if (a == null) continue;
    var href = a.attributes['href'] ?? '';
    final u = Uri.tryParse(href.startsWith('//') ? 'https:$href' : href);
    final real = u?.queryParameters['uddg'];
    if (real != null && real.isNotEmpty) href = real;
    if (href.startsWith('//')) href = 'https:$href';
    final snip = r.querySelector('.result__snippet')?.text.trim() ?? '';
    out.add(SearchHit(a.text.trim(), href, snip));
    if (out.length >= max) break;
  }
  return out;
}

/// Readable text of an HTML page: drops scripts/styles/nav, keeps headings,
/// paragraphs and list items on their own lines.
String readableText(String body) {
  final doc = html.parse(body);
  for (final sel in ['script', 'style', 'noscript', 'svg', 'nav', 'footer', 'header', 'form', 'iframe']) {
    for (final e in doc.querySelectorAll(sel)) {
      e.remove();
    }
  }
  final title = doc.querySelector('title')?.text.trim() ?? '';
  final root = doc.querySelector('article') ?? doc.querySelector('main') ?? doc.body;
  final buf = StringBuffer();
  if (title.isNotEmpty) buf.writeln('# $title\n');
  void walk(dom.Node n) {
    if (n is dom.Text) {
      final t = n.text.replaceAll(RegExp(r'\s+'), ' ');
      if (t.trim().isNotEmpty) buf.write(t);
      return;
    }
    if (n is dom.Element) {
      final block = const {
        'p',
        'div',
        'li',
        'h1',
        'h2',
        'h3',
        'h4',
        'h5',
        'h6',
        'br',
        'tr',
        'section',
        'pre',
        'blockquote',
      }.contains(n.localName);
      if (n.localName == 'li') buf.write('\n- ');
      if (n.localName != null && n.localName!.length == 2 && n.localName!.startsWith('h') && n.localName != 'hr') {
        buf.write('\n\n${'#' * (int.tryParse(n.localName!.substring(1)) ?? 2)} ');
      }
      for (final c in n.nodes) {
        walk(c);
      }
      if (block) buf.write('\n');
    }
  }

  if (root != null) walk(root);
  return buf.toString().replaceAll(RegExp(r'[ \t]+\n'), '\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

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
    cancel.onCancel(c.close);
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
      c.close();
    }
  }
}

String _clean(String? s) => (s ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();

/// Brave Search API JSON (`web.results[]`: title, url, description).
List<SearchHit> parseBraveApi(String body, {int max = 8}) {
  final j = jsonDecode(body);
  final web = j is Map ? j['web'] : null;
  final results = (web is Map ? web['results'] : null) as List? ?? const [];
  return [
    for (final r in results.whereType<Map>().take(max))
      SearchHit(
        _clean(html.parseFragment(r['title'] as String? ?? '').text),
        r['url'] as String? ?? '',
        _clean(html.parseFragment(r['description'] as String? ?? '').text),
      ),
  ].where((h) => h.url.startsWith('http')).toList();
}

/// Tavily search JSON (`results[]`: title, url, content).
List<SearchHit> parseTavily(String body, {int max = 8}) {
  final j = jsonDecode(body);
  final results = (j is Map ? j['results'] : null) as List? ?? const [];
  return [
    for (final r in results.whereType<Map>().take(max))
      SearchHit(_clean(r['title'] as String?), r['url'] as String? ?? '', _clean(r['content'] as String?)),
  ].where((h) => h.url.startsWith('http')).toList();
}

/// Public SearXNG instances with the JSON API on; one per request, rotating.
const kSearxInstances = ['searx.be', 'search.inetol.net', 'priv.au', 'searx.tiekoetter.com'];

/// SearXNG `format=json` (`results[]`: title, url, content).
List<SearchHit> parseSearx(String body, {int max = 8}) {
  final j = jsonDecode(body);
  final results = (j is Map ? j['results'] : null) as List? ?? const [];
  return [
    for (final r in results.whereType<Map>().take(max))
      SearchHit(_clean(r['title'] as String?), r['url'] as String? ?? '', _clean(r['content'] as String?)),
  ].where((h) => h.url.startsWith('http')).toList();
}

/// Mojeek results page: `ul.results-standard > li` with `h2 a.title` and `p.s`.
List<SearchHit> parseMojeek(String body, {int max = 8}) {
  final doc = html.parse(body);
  final out = <SearchHit>[];
  for (final r in doc.querySelectorAll('ul.results-standard > li')) {
    final a = r.querySelector('a.title') ?? r.querySelector('h2 a');
    final href = a?.attributes['href'] ?? '';
    if (a == null || !href.startsWith('http')) continue;
    out.add(SearchHit(_clean(a.text), href, _clean((r.querySelector('p.s') ?? r.querySelector('p'))?.text)));
    if (out.length >= max) break;
  }
  return out;
}

/// Startpage results page (old `w-gl__result` and newer `result` markup).
List<SearchHit> parseStartpage(String body, {int max = 8}) {
  final doc = html.parse(body);
  final out = <SearchHit>[];
  final seen = <String>{};
  for (final r in doc.querySelectorAll('.w-gl__result, div.result')) {
    final a = r.querySelector('a.w-gl__result-title, a.result-title, a.result-link, h2 a, h3 a');
    final href = a?.attributes['href'] ?? '';
    if (a == null || !href.startsWith('http') || !seen.add(href)) continue;
    final title = _clean((a.querySelector('h2, h3') ?? a).text);
    final snip = _clean(r.querySelector('.w-gl__description, p.description, .description')?.text);
    out.add(SearchHit(title, href, snip));
    if (out.length >= max) break;
  }
  return out;
}

/// Brave Search HTML page: `div.snippet[data-type=web]` blocks.
List<SearchHit> parseBraveHtml(String body, {int max = 8}) {
  final doc = html.parse(body);
  final out = <SearchHit>[];
  for (final r in doc.querySelectorAll('div.snippet')) {
    final type = r.attributes['data-type'];
    if (type != null && type != 'web') continue;
    final a = r.querySelector('a[href^="http"]');
    if (a == null) continue;
    final href = a.attributes['href']!;
    if (Uri.tryParse(href)?.host.endsWith('brave.com') ?? true) continue;
    final title = _clean((r.querySelector('.title') ?? a).text);
    final snip = _clean((r.querySelector('.snippet-description') ?? r.querySelector('.description') ?? r.querySelector('.content'))?.text);
    out.add(SearchHit(title, href, snip));
    if (out.length >= max) break;
  }
  return out;
}

/// Parses DuckDuckGo's lite page (lite.duckduckgo.com/lite).
List<SearchHit> parseDdgLite(String body, {int max = 8}) {
  final doc = html.parse(body);
  final out = <SearchHit>[];
  final snippets = doc.querySelectorAll('td.result-snippet');
  final links = doc.querySelectorAll('a.result-link');
  for (var i = 0; i < links.length; i++) {
    final a = links[i];
    var href = a.attributes['href'] ?? '';
    final u = Uri.tryParse(href.startsWith('//') ? 'https:$href' : href);
    final real = u?.queryParameters['uddg'];
    if (real != null && real.isNotEmpty) href = real;
    if (href.startsWith('//')) href = 'https:$href';
    if (href.contains('duckduckgo.com/y.js')) continue; // ad
    out.add(SearchHit(a.text.trim(), href, i < snippets.length ? snippets[i].text.trim() : ''));
    if (out.length >= max) break;
  }
  return out;
}

/// Parses a Bing results page; unwraps its /ck/a redirect links.
List<SearchHit> parseBing(String body, {int max = 8}) {
  final doc = html.parse(body);
  final out = <SearchHit>[];
  for (final r in doc.querySelectorAll('li.b_algo')) {
    final a = r.querySelector('h2 a');
    if (a == null) continue;
    var href = a.attributes['href'] ?? '';
    final u = Uri.tryParse(href);
    final enc = u?.queryParameters['u'];
    if (u != null && u.path.startsWith('/ck/') && enc != null && enc.startsWith('a1')) {
      try {
        href = utf8.decode(base64Url.decode(base64Url.normalize(enc.substring(2))));
      } catch (_) {}
    }
    if (!href.startsWith('http')) continue;
    final snip = (r.querySelector('.b_caption p') ?? r.querySelector('p'))?.text.trim() ?? '';
    out.add(SearchHit(a.text.trim(), href, snip));
    if (out.length >= max) break;
  }
  return out;
}

/// Decodes a page body with the charset its headers or <meta> name
/// (UTF-8, Latin-1 / Windows-1252, ASCII); anything else as lenient UTF-8.
String decodeBody(List<int> bytes, String contentType) {
  var cs = RegExp(r'charset=([\w-]+)', caseSensitive: false).firstMatch(contentType)?.group(1)?.toLowerCase();
  if (cs == null) {
    final head = latin1.decode(bytes.take(2048).toList(), allowInvalid: true);
    cs = RegExp(r"""<meta[^>]+charset=["']?([\w-]+)""", caseSensitive: false).firstMatch(head)?.group(1)?.toLowerCase();
  }
  if (cs == 'iso-8859-1' || cs == 'latin1' || cs == 'windows-1252' || cs == 'us-ascii' || cs == 'ascii') {
    return latin1.decode(bytes, allowInvalid: true);
  }
  return utf8.decode(bytes, allowMalformed: true);
}

class FetchUrlTool extends AgentTool {
  final http.Client Function() client;
  final Future<String?> Function(String id)? keyFor;
  final String Function()? proxyUrl;

  /// Settings → Web search → "Use the Neon proxy" (default on).
  final bool Function()? useProxy;

  /// Asks the user before reading a loopback / LAN / link-local address
  /// (the first URL or any redirect hop). Null = always refuse.
  final Future<bool> Function(Uri target, CancelToken cancel)? allowLocal;

  /// DNS lookup used by the guard (tests inject one).
  final HostLookup? lookup;

  FetchUrlTool({http.Client Function()? client, this.keyFor, this.proxyUrl, this.useProxy, this.allowLocal, this.lookup})
    : client = client ?? http.Client.new;

  static const maxRedirects = 5;

  /// Refuses [u] when it is local and the user does not allow it.
  Future<void> _guard(Uri u, Set<String> approved, CancelToken cancel) async {
    if (approved.contains(u.host)) return;
    if (!await isLocalHost(u.host, lookup: lookup)) return;
    final ok = allowLocal != null && await allowLocal!(u, cancel);
    if (!ok) {
      throw ToolFailure('blocked: ${u.host} is a local network address (loopback, LAN or link-local) and the user did not allow it');
    }
    approved.add(u.host);
  }
  @override
  String get name => 'fetch_url';
  @override
  String get description => 'Read a web page and return its main text as Markdown (truncated).';
  @override
  Map<String, dynamic> get parameters => obj({'url': str('http(s) URL'), 'max_chars': int_('default 8000')}, ['url']);

  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    final u = Uri.tryParse(argStr(args, 'url').trim());
    if (u == null || !(u.scheme == 'http' || u.scheme == 'https') || u.host.isEmpty) throw ToolFailure('only http(s) URLs');
    final max = argInt(args, 'max_chars', 8000).clamp(500, 30000);
    final approved = <String>{};
    await _guard(u, approved, cancel);
    // Local addresses and URLs with private-looking query/fragment go straight to the site.
    final direct = approved.contains(u.host) || hasSensitiveParts(u);
    final proxy = useProxy?.call() ?? true;
    final c = client();
    cancel.onCancel(c.close);
    final notes = <String>[];
    try {
      // 1-3: Keenable (proxy, own key, keyless) returns clean Markdown.
      String? key;
      try {
        key = (await keyFor?.call(kKeenableKeyId))?.trim();
      } catch (_) {}
      final body = jsonEncode({
        'urls': [u.toString()],
        'content': {'max_chars': max},
      });
      // Never sent to a remote reader: local addresses and private-looking URLs (direct GET only).
      for (final route in [
        if (!direct && proxy) KeenableRoute.proxy,
        if (!direct && key != null && key.isNotEmpty) KeenableRoute.key,
        if (!direct) KeenableRoute.public,
      ]) {
        if (cancel.isCancelled) break;
        try {
          final (uri, headers) = keenableRequest(route, 'fetch', key: key, proxyUrl: proxyUrl?.call());
          final res = await c.post(uri, headers: headers, body: body).timeout(const Duration(seconds: 25));
          final text = utf8.decode(res.bodyBytes, allowMalformed: true);
          if (res.statusCode != 200) {
            notes.add(keenableFailure(route, res.statusCode, text));
            continue;
          }
          String? why;
          final page = parseKeenableFetch(text, error: (e) => why = e);
          if (page == null) {
            notes.add('${route.name}: ${why ?? 'no page'}');
            // The page itself failed (404, blocked site…): a direct GET will say why.
            if (why != null && !why!.contains('rate') && !why!.contains('requires_api_key')) break;
            continue;
          }
          final title = page.title.isEmpty ? '' : '# ${page.title}\n\n';
          return clip('${page.url.isEmpty ? u : page.url}\n\n$title${page.content}', max);
        } on FormatException {
          notes.add('${route.name}: bad answer');
        } catch (e) {
          if (cancel.isCancelled) rethrow;
          notes.add('${route.name}: ${e is TimeoutException ? 'timeout' : 'unreachable'}');
        }
      }
      // 4: the page itself. Redirects are followed by hand so every hop is checked.
      var cur = u;
      http.StreamedResponse? res;
      for (var hop = 0; ; hop++) {
        final req = http.Request('GET', cur)
          ..followRedirects = false
          ..headers.addAll({...kBrowserHeaders, 'Accept': 'text/html,application/xhtml+xml,text/plain,application/json;q=0.9,*/*;q=0.8'});
        final r = await c.send(req).timeout(const Duration(seconds: 30));
        final loc = r.headers['location'];
        if (r.statusCode >= 300 && r.statusCode < 400 && loc != null && loc.isNotEmpty) {
          unawaited(r.stream.drain<void>().catchError((_) {}));
          if (hop >= maxRedirects) throw ToolFailure('too many redirects ($u)');
          final next = cur.resolve(loc);
          if (!(next.scheme == 'http' || next.scheme == 'https') || next.host.isEmpty) throw ToolFailure('redirect to an unsupported URL ($next)');
          await _guard(next, approved, cancel);
          cur = next;
          continue;
        }
        res = r;
        break;
      }
      final ct = res.headers['content-type'] ?? '';
      if (res.statusCode >= 400) {
        final reason = switch (res.statusCode) {
          403 || 429 => 'the site blocked the request',
          404 || 410 => 'page not found',
          >= 500 => 'the site had an error',
          _ => 'request refused',
        };
        unawaited(res.stream.drain<void>().catchError((_) {}));
        throw ToolFailure('HTTP ${res.statusCode}: $reason ($cur)');
      }
      if (ct.startsWith('image/') || ct.startsWith('video/') || ct.startsWith('audio/') || ct.contains('octet-stream') || ct.contains('zip')) {
        unawaited(res.stream.drain<void>().catchError((_) {}));
        throw ToolFailure('not a text page ($ct${res.contentLength != null ? ', ${res.contentLength} bytes' : ''})');
      }
      final (bytes, cut) = await readCapped(res.stream).timeout(const Duration(seconds: 60));
      final raw = decodeBody(bytes, ct);
      final text = ct.contains('html') || raw.trimLeft().startsWith('<') ? readableText(raw) : raw;
      if (isBlockedResponse(200, raw) && text.length < 400) throw ToolFailure('the site answered with a bot check ($u)');
      return clip('HTTP ${res.statusCode} $cur${cut ? ' (body cut at ${kMaxFetchBytes ~/ (1024 * 1024)} MB)' : ''}\n\n$text', max);
    } on TimeoutException {
      throw ToolFailure('timed out reading $u${notes.isEmpty ? '' : ' (${notes.join(', ')})'}');
    } on SocketException catch (e) {
      throw ToolFailure('could not reach ${u.host} (${e.osError?.message ?? e.message})');
    } on http.ClientException catch (e) {
      if (cancel.isCancelled) rethrow;
      throw ToolFailure('could not reach ${u.host} (${e.message})');
    } on HandshakeException {
      throw ToolFailure('secure connection to ${u.host} failed');
    } finally {
      c.close();
    }
  }
}
