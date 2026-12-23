import 'dart:convert';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;

import '../core/llm.dart';
import 'tool.dart';

const _ua = 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Mobile Safari/537.36';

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

class WebSearchTool extends AgentTool {
  final http.Client Function() client;
  WebSearchTool({http.Client Function()? client}) : client = client ?? http.Client.new;
  @override
  String get name => 'web_search';
  @override
  String get description => 'Search the web (DuckDuckGo, falls back to Bing). Returns titles, URLs and snippets.';
  @override
  Map<String, dynamic> get parameters => obj({'query': str('search query'), 'max_results': int_('1-10, default 6')}, ['query']);

  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    final q = argStr(args, 'query');
    final max = argInt(args, 'max_results', 6).clamp(1, 10);
    final c = client();
    cancel.onCancel(c.close);
    final errors = <String>[];
    // Several engines in turn: DuckDuckGo often answers a bot check or is
    // unreachable on some networks, so fall back to its lite page, then Bing.
    final engines = <(String, Future<http.Response> Function(), List<SearchHit> Function(String))>[
      (
        'duckduckgo',
        () => c.post(
          Uri.parse('https://html.duckduckgo.com/html/'),
          headers: {'User-Agent': _ua, 'Content-Type': 'application/x-www-form-urlencoded'},
          body: 'q=${Uri.encodeQueryComponent(q)}&kl=wt-wt',
        ),
        (b) => parseDdg(b, max: max),
      ),
      (
        'duckduckgo-lite',
        () => c.post(
          Uri.parse('https://lite.duckduckgo.com/lite/'),
          headers: {'User-Agent': _ua, 'Content-Type': 'application/x-www-form-urlencoded'},
          body: 'q=${Uri.encodeQueryComponent(q)}&kl=wt-wt',
        ),
        (b) => parseDdgLite(b, max: max),
      ),
      (
        'bing',
        () => c.get(
          Uri.https('www.bing.com', '/search', {'q': q, 'setlang': 'en'}),
          headers: {'User-Agent': _ua, 'Accept': 'text/html'},
        ),
        (b) => parseBing(b, max: max),
      ),
    ];
    try {
      for (final (name, fetch, parse) in engines) {
        if (cancel.isCancelled) break;
        try {
          final res = await fetch().timeout(const Duration(seconds: 20));
          if (res.statusCode != 200) {
            errors.add('$name: HTTP ${res.statusCode}');
            continue;
          }
          final hits = parse(utf8.decode(res.bodyBytes, allowMalformed: true));
          if (hits.isEmpty) {
            errors.add('$name: no results');
            continue;
          }
          return [for (var i = 0; i < hits.length; i++) '${i + 1}. ${hits[i].title}\n   ${hits[i].url}\n   ${hits[i].snippet}'].join('\n');
        } catch (e) {
          if (cancel.isCancelled) rethrow;
          errors.add('$name: $e');
        }
      }
      if (errors.every((e) => e.endsWith('no results'))) return 'No results.';
      throw ToolFailure('search failed (${errors.join('; ')})');
    } finally {
      c.close();
    }
  }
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
      final res = await c.get(u, headers: {'User-Agent': _ua, 'Accept': 'text/html,text/plain,*/*'}).timeout(const Duration(seconds: 30));
      final ct = res.headers['content-type'] ?? '';
      final body = utf8.decode(res.bodyBytes, allowMalformed: true);
      final text = ct.contains('html') || body.trimLeft().startsWith('<') ? readableText(body) : body;
      return clip('HTTP ${res.statusCode} ${u.toString()}\n\n$text', argInt(args, 'max_chars', 8000).clamp(500, 30000));
    } finally {
      c.close();
    }
  }
}
