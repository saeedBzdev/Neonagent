import 'dart:async';
import 'dart:convert';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;

import '../core/llm.dart';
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
const kBraveSearchKeyId = 'search:brave';
const kTavilyKeyId = 'search:tavily';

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
const kSearchBlockedMessage = 'search blocked by all engines; add a search API key in Settings → Web search';

class WebSearchTool extends AgentTool {
  final http.Client Function() client;

  /// Reads an optional API key from secure storage ([kBraveSearchKeyId], [kTavilyKeyId]).
  final Future<String?> Function(String id)? keyFor;
  WebSearchTool({http.Client Function()? client, this.keyFor}) : client = client ?? http.Client.new;
  @override
  String get name => 'web_search';
  @override
  String get description =>
      'Search the web. Uses the Brave Search / Tavily API when a key is set, otherwise free engines '
      '(DuckDuckGo, Mojeek, Startpage, Brave, Bing) in turn. Returns titles, URLs and snippets.';
  @override
  Map<String, dynamic> get parameters => obj({'query': str('search query'), 'max_results': int_('1-10, default 6')}, ['query']);

  /// The engines in the order they are tried: keyed APIs first (only those
  /// with a saved key), then the keyless pages.
  Future<List<SearchEngine>> engines(http.Client c, String q, int max) async {
    String? brave, tavily;
    try {
      brave = (await keyFor?.call(kBraveSearchKeyId))?.trim();
      tavily = (await keyFor?.call(kTavilyKeyId))?.trim();
    } catch (_) {}
    final form = {...kBrowserHeaders, 'Content-Type': 'application/x-www-form-urlencoded', 'Sec-Fetch-Site': 'same-origin'};
    return [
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
            notes.add('$name ${res.statusCode}');
            continue;
          }
          final hits = parse(body);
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
      final keyFailed = notes.any((n) => n.startsWith('brave-api ') || n.startsWith('tavily '));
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

class FetchUrlTool extends AgentTool {
  final http.Client Function() client;
  FetchUrlTool({http.Client Function()? client}) : client = client ?? http.Client.new;
  @override
  String get name => 'fetch_url';
  @override
  String get description => 'Fetch a web page and return its readable text (truncated).';
  @override
  Map<String, dynamic> get parameters => obj({'url': str('http(s) URL'), 'max_chars': int_('default 8000')}, ['url']);

  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    final u = Uri.tryParse(argStr(args, 'url'));
    if (u == null || !(u.scheme == 'http' || u.scheme == 'https')) throw ToolFailure('only http(s) URLs');
    final c = client();
    cancel.onCancel(c.close);
    try {
      final res = await c
          .get(u, headers: {...kBrowserHeaders, 'Accept': 'text/html,text/plain,*/*;q=0.8'})
          .timeout(const Duration(seconds: 30));
      final ct = res.headers['content-type'] ?? '';
      final body = utf8.decode(res.bodyBytes, allowMalformed: true);
      final text = ct.contains('html') || body.trimLeft().startsWith('<') ? readableText(body) : body;
      return clip('HTTP ${res.statusCode} ${u.toString()}\n\n$text', argInt(args, 'max_chars', 8000).clamp(500, 30000));
    } finally {
      c.close();
    }
  }
}
