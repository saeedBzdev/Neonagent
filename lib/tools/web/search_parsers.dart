/// Result-page / API parsers for every search engine, plus page text extraction.
library;

import 'dart:convert';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;

import 'web_common.dart';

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

/// Brave Search API JSON (`web.results[]`: title, url, description).
List<SearchHit> parseBraveApi(String body, {int max = 8}) {
  final j = jsonDecode(body);
  final web = j is Map ? j['web'] : null;
  final results = (web is Map ? web['results'] : null) as List? ?? const [];
  return [
    for (final r in results.whereType<Map>().take(max))
      SearchHit(
        cleanSpace(html.parseFragment(r['title'] as String? ?? '').text),
        r['url'] as String? ?? '',
        cleanSpace(html.parseFragment(r['description'] as String? ?? '').text),
      ),
  ].where((h) => h.url.startsWith('http')).toList();
}

/// Tavily search JSON (`results[]`: title, url, content).
List<SearchHit> parseTavily(String body, {int max = 8}) {
  final j = jsonDecode(body);
  final results = (j is Map ? j['results'] : null) as List? ?? const [];
  return [
    for (final r in results.whereType<Map>().take(max))
      SearchHit(cleanSpace(r['title'] as String?), r['url'] as String? ?? '', cleanSpace(r['content'] as String?)),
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
      SearchHit(cleanSpace(r['title'] as String?), r['url'] as String? ?? '', cleanSpace(r['content'] as String?)),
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
    out.add(SearchHit(cleanSpace(a.text), href, cleanSpace((r.querySelector('p.s') ?? r.querySelector('p'))?.text)));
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
    final title = cleanSpace((a.querySelector('h2, h3') ?? a).text);
    final snip = cleanSpace(r.querySelector('.w-gl__description, p.description, .description')?.text);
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
    final title = cleanSpace((r.querySelector('.title') ?? a).text);
    final snip = cleanSpace((r.querySelector('.snippet-description') ?? r.querySelector('.description') ?? r.querySelector('.content'))?.text);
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
