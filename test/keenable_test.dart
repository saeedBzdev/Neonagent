// Keenable search/fetch: the app's proxy first, then the user's own key,
// then keyless /public, then the other engines. Responses are shaped like
// https://api.keenable.ai/openapi.json (SearchResponse, FetchPostResponse,
// ApiError); search_public.json / fetch_public.json are real keyless answers.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:neonagent/core/llm.dart';
import 'package:neonagent/tools/tool.dart';
import 'package:neonagent/tools/web_tools.dart';

String fx(String name) => File('test/fixtures/keenable/$name').readAsStringSync();

final searchJson = jsonEncode({
  'id': 'srh_test',
  'query': 'flutter',
  'mode': 'pro',
  'results': [
    {
      'id': 'srh_test.1',
      'title': 'Flutter – Build apps for any screen',
      'url': 'https://flutter.dev/',
      'snippet': 'Flutter is an open source framework.',
      'published_at': '2026-12-01T00:00:00Z',
    },
    {'id': 'srh_test.2', 'title': 'No url', 'url': 'ftp://x'},
  ],
});

final fetchJson = jsonEncode({
  'id': 'fch_test',
  'status': 'ok',
  'results': [
    {
      'id': 'fch_test.1',
      'url': 'https://example.com/',
      'title': 'Example Domain',
      'content': 'This domain is for use in documentation examples.',
      'description': '',
      'image': null,
      'favicon': null,
      'truncated': false,
      'total_chars': 49,
      'status': 'ok',
    },
  ],
});

http.Response json(String body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(body), status, headers: {'content-type': 'application/json'});

void main() {
  late List<http.Request> asked;
  http.Client mock(http.Response? Function(http.Request) handle) => MockClient((req) async {
    asked.add(req);
    return handle(req) ?? http.Response('forbidden', 403);
  });
  setUp(() => asked = []);

  group('parsers', () {
    test('a real keyless search answer parses into hits', () {
      final hits = parseKeenableSearch(fx('search_public.json'));
      expect(hits, isNotEmpty);
      expect(hits.first.url, startsWith('https://'));
      expect(hits.first.title, isNotEmpty);
    });

    test('search keeps only http(s) results and adds the publish date', () {
      final hits = parseKeenableSearch(searchJson);
      expect(hits, hasLength(1));
      expect(hits.single.snippet, contains('(2026-12-01T00:00:00Z)'));
    });

    test('fetch: a real keyless answer, and a per-URL error', () {
      final page = parseKeenableFetch(fx('fetch_public.json'));
      expect(page!.title, 'Example Domain');
      expect(page.content, contains('documentation examples'));

      String? why;
      final failed = parseKeenableFetch(
        jsonEncode({
          'id': 'fch_x',
          'status': 'failed',
          'results': [
            {
              'id': 'fch_x.1',
              'url': 'https://bank.example/',
              'status': 'failed',
              'error': {'error': 'x', 'message': 'needs a key', 'code': 'public_domain_requires_api_key', 'status': 429},
            },
          ],
        }),
        error: (e) => why = e,
      );
      expect(failed, isNull);
      expect(why, contains('public_domain_requires_api_key'));
    });

    test('request routes: proxy (ep + X-Neon-App), own key (X-API-Key), keyless (/public + title)', () {
      final (pu, ph) = keenableRequest(KeenableRoute.proxy, 'search');
      expect(pu.toString(), '$kKeenableProxyUrl?ep=search');
      expect(ph['X-Neon-App'], 'neonagent');
      expect(ph.containsKey('X-API-Key'), isFalse);

      final (ou, oh) = keenableRequest(KeenableRoute.proxy, 'fetch', proxyUrl: 'https://my.example/k.php?x=1');
      expect(ou.queryParameters, {'x': '1', 'ep': 'fetch'});
      expect(oh['X-Neon-App'], 'neonagent');

      final (ku, kh) = keenableRequest(KeenableRoute.key, 'fetch', key: 'keen_abc');
      expect(ku.toString(), 'https://api.keenable.ai/v1/fetch');
      expect(kh['X-API-Key'], 'keen_abc');

      final (bu, bh) = keenableRequest(KeenableRoute.public, 'search');
      expect(bu.toString(), 'https://api.keenable.ai/v1/search/public');
      expect(bh['X-Keenable-Title'], 'Neon Agent');
    });
  });

  group('web_search', () {
    test('the proxy answers first with the Keenable body', () async {
      final tool = WebSearchTool(
        client: () => mock((r) {
          if (r.url.host != 'saeedbzdev.cv') return null;
          expect(r.method, 'POST');
          expect(r.url.queryParameters['ep'], 'search');
          expect(r.headers['X-Neon-App'], 'neonagent');
          expect(jsonDecode(r.body), {'query': 'flutter', 'max_results': 6});
          return json(searchJson);
        }),
      );
      final out = await tool.run({'query': 'flutter'}, CancelToken());
      expect(out, contains('https://flutter.dev/'));
      expect(asked.map((r) => r.url.host), ['saeedbzdev.cv']);
    });

    test('proxy rate-limited (429) → own key → keyless; key wins', () async {
      final tool = WebSearchTool(
        keyFor: (id) async => id == kKeenableKeyId ? 'keen_test' : null,
        client: () => mock((r) {
          if (r.url.host == 'saeedbzdev.cv') {
            return json('{"error":"rate","message":"slow","code":"rate_limit_per_second"}', 429);
          }
          if (r.url.path == '/v1/search') {
            expect(r.headers['X-API-Key'], 'keen_test');
            return json(searchJson);
          }
          return null;
        }),
      );
      final out = await tool.run({'query': 'flutter'}, CancelToken());
      expect(out, contains('flutter.dev'));
      expect(asked.map((r) => r.url.toString()), ['$kKeenableProxyUrl?ep=search', 'https://api.keenable.ai/v1/search']);
    });

    test('proxy down (502) and no key → keyless /public with the app title', () async {
      final tool = WebSearchTool(
        client: () => mock((r) {
          if (r.url.host == 'saeedbzdev.cv') return http.Response('<html>Bad gateway</html>', 502);
          if (r.url.path == '/v1/search/public') {
            expect(r.headers['X-Keenable-Title'], 'Neon Agent');
            expect(r.headers.containsKey('X-API-Key'), isFalse);
            return json(fx('search_public.json'));
          }
          return null;
        }),
      );
      final out = await tool.run({'query': 'flutter'}, CancelToken());
      expect(out, startsWith('1. '));
      expect(asked, hasLength(2));
    });

    test('a proxy that answers 200 with HTML is skipped, not a crash', () async {
      final tool = WebSearchTool(
        client: () => mock((r) {
          if (r.url.host == 'saeedbzdev.cv') return http.Response('<html>parked domain</html>', 200);
          if (r.url.path == '/v1/search/public') return json(searchJson);
          return null;
        }),
      );
      expect(await tool.run({'query': 'flutter'}, CancelToken()), contains('flutter.dev'));
    });

    test('a Settings proxy override is used instead of the built-in URL', () async {
      final tool = WebSearchTool(
        proxyUrl: () => 'https://proxy.example/keen',
        client: () => mock((r) => r.url.host == 'proxy.example' ? json(searchJson) : null),
      );
      expect(await tool.run({'query': 'flutter'}, CancelToken()), contains('flutter.dev'));
      expect(asked.single.url.toString(), 'https://proxy.example/keen?ep=search');
    });

    test('everything blocked names the Keenable failures briefly', () async {
      final tool = WebSearchTool(
        client: () => mock((r) {
          if (r.url.host == 'saeedbzdev.cv') return http.Response('', 503);
          if (r.url.host == 'api.keenable.ai') return json('{"error":"x","message":"y","code":"public_rate_limit_hourly"}', 429);
          return null;
        }),
      );
      await expectLater(
        tool.run({'query': 'flutter'}, CancelToken()),
        throwsA(
          isA<ToolFailure>().having(
            (e) => e.message,
            'message',
            allOf(contains('keenable-proxy proxy down'), contains('keenable rate limited public_rate_limit_hourly')),
          ),
        ),
      );
    });
  });

  group('fetch_url', () {
    test('Keenable fetch through the proxy returns the page as Markdown', () async {
      final tool = FetchUrlTool(
        client: () => mock((r) {
          if (r.url.host != 'saeedbzdev.cv') return null;
          expect(r.url.queryParameters['ep'], 'fetch');
          final b = jsonDecode(r.body) as Map;
          expect(b['urls'], ['https://example.com/']);
          expect((b['content'] as Map)['max_chars'], 8000);
          return json(fetchJson);
        }),
      );
      final out = await tool.run({'url': 'https://example.com/'}, CancelToken());
      expect(out, contains('# Example Domain'));
      expect(out, contains('documentation examples'));
    });

    test('all Keenable routes fail → direct GET with browser headers and charset decoding', () async {
      final tool = FetchUrlTool(
        client: () => mock((r) {
          if (r.url.host == 'saeedbzdev.cv') return http.Response('', 500);
          if (r.url.host == 'api.keenable.ai') return json('{"error":"x","message":"y","code":"public_rate_limit_per_second"}', 429);
          if (r.url.host == 'old.example') {
            expect(r.headers['Accept-Language'], 'fa,en;q=0.8');
            return http.Response.bytes(latin1.encode('<html><head><title>Café</title></head><body><p>Crème brûlée</p></body></html>'), 200,
                headers: {'content-type': 'text/html; charset=ISO-8859-1'});
          }
          return null;
        }),
      );
      final out = await tool.run({'url': 'http://old.example/menu'}, CancelToken());
      expect(out, contains('Crème brûlée'));
      expect(out, startsWith('HTTP 200'));
    });

    test('a page error on the direct GET is short and clear', () async {
      final tool = FetchUrlTool(client: () => mock((r) => r.url.host == 'gone.example' ? http.Response('nope', 404) : http.Response('', 500)));
      await expectLater(
        tool.run({'url': 'https://gone.example/x'}, CancelToken()),
        throwsA(isA<ToolFailure>().having((e) => e.message, 'message', startsWith('HTTP 404: page not found'))),
      );
    });

    test('non-http URLs are refused', () async {
      final tool = FetchUrlTool(client: () => mock((_) => null));
      await expectLater(tool.run({'url': 'file:///etc/passwd'}, CancelToken()), throwsA(isA<ToolFailure>()));
      expect(asked, isEmpty);
    });
  });

  test('SearXNG JSON parses', () {
    final hits = parseSearx(jsonEncode({
      'results': [
        {'title': 'A', 'url': 'https://a.example/', 'content': 'aa'},
        {'title': 'B', 'url': 'mailto:x'},
      ],
    }));
    expect(hits.map((h) => h.url), ['https://a.example/']);
  });
}
