import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:neonagent/core/llm.dart';
import 'package:neonagent/tools/tool.dart';
import 'package:neonagent/tools/web_tools.dart';

String fixture(String name) => File('test/fixtures/search/$name').readAsStringSync();

/// UTF-8 response (http.Response(String) would only take Latin-1).
http.Response page(String body, [int status = 200]) => http.Response.bytes(utf8.encode(body), status);

void main() {
  group('parsers (saved sample pages)', () {
    test('Mojeek', () {
      final hits = parseMojeek(fixture('mojeek.html'));
      expect(hits.length, 2, reason: 'relative links are skipped');
      expect(hits[0].title, 'Flutter - Build apps for any screen');
      expect(hits[0].url, 'https://flutter.dev/');
      expect(hits[0].snippet, startsWith('Flutter transforms'));
      expect(hits[1].url, 'https://en.wikipedia.org/wiki/Flutter_(software)');
    });

    test('Startpage (old and new markup)', () {
      final hits = parseStartpage(fixture('startpage.html'));
      expect(hits.map((h) => h.url), ['https://docs.flutter.dev/', 'https://pub.dev/']);
      expect(hits[0].title, 'Flutter documentation');
      expect(hits[1].snippet, contains('package manager'));
    });

    test('Brave HTML skips ads', () {
      final hits = parseBraveHtml(fixture('brave.html'));
      expect(hits.map((h) => h.url), ['https://flutter.dev/', 'https://github.com/flutter/flutter']);
      expect(hits[0].title, 'Flutter - Build apps for any screen');
      expect(hits[1].snippet, contains('beautiful apps'));
    });

    test('Brave Search API and Tavily JSON', () {
      final brave = parseBraveApi(
        jsonEncode({
          'web': {
            'results': [
              {
                'title': '<strong>Flutter</strong> docs',
                'url': 'https://docs.flutter.dev/',
                'description': 'All the <strong>docs</strong>.',
              },
            ],
          },
        }),
      );
      expect(brave.single.title, 'Flutter docs');
      expect(brave.single.snippet, 'All the docs.');
      final tav = parseTavily(
        jsonEncode({
          'results': [
            {'title': 'Pub', 'url': 'https://pub.dev/', 'content': 'Dart packages'},
          ],
        }),
      );
      expect(tav.single.url, 'https://pub.dev/');
    });

    test('block pages are recognised', () {
      expect(isBlockedResponse(403, fixture('mojeek_403.html')), isTrue);
      expect(isBlockedResponse(202, fixture('ddg_202_anomaly.html')), isTrue);
      expect(isBlockedResponse(200, fixture('ddg_202_anomaly.html')), isTrue, reason: 'anomaly page even with 200');
      expect(isBlockedResponse(200, fixture('startpage_anubis.html')), isTrue);
      expect(isBlockedResponse(200, fixture('mojeek.html')), isFalse);
    });
  });

  group('engine chain', () {
    late List<String> asked;
    http.Client mock(Map<String, http.Response Function(http.Request)> byHost) => MockClient((req) async {
      asked.add(req.url.host);
      final h = byHost[req.url.host];
      return h == null ? http.Response('forbidden', 403) : h(req);
    });

    setUp(() => asked = []);

    test('blocked engines (403, 202 anomaly, 429) are skipped until one answers', () async {
      final tool = WebSearchTool(
        client: () => mock({
          'html.duckduckgo.com': (_) => page(fixture('ddg_202_anomaly.html'), 202),
          'lite.duckduckgo.com': (_) => http.Response('slow down', 429),
          'www.mojeek.com': (r) {
            expect(r.headers['Accept-Language'], 'fa,en;q=0.8');
            expect(r.headers['User-Agent'], contains('Android'));
            expect(r.headers['User-Agent'], contains('Chrome/'));
            return page(fixture('mojeek.html'));
          },
        }),
      );
      final out = await tool.run({'query': 'flutter'}, CancelToken());
      expect(out, contains('https://flutter.dev/'));
      expect(asked, ['saeedbzdev.cv', 'api.keenable.ai', 'html.duckduckgo.com', 'lite.duckduckgo.com', 'www.mojeek.com']);
    });

    test('a 200 captcha page counts as blocked and the chain moves on', () async {
      final tool = WebSearchTool(
        client: () => mock({
          'www.startpage.com': (_) => page(fixture('startpage_anubis.html'), 200),
          'search.brave.com': (_) => page(fixture('brave.html'), 200),
        }),
      );
      final out = await tool.run({'query': 'flutter'}, CancelToken());
      expect(out, contains('github.com/flutter/flutter'));
      expect(asked, containsAllInOrder(['www.startpage.com', 'search.brave.com']));
    });

    test('a saved Brave API key is used right after Keenable, with its token header', () async {
      final tool = WebSearchTool(
        keyFor: (id) async => id == kBraveSearchKeyId ? 'BSA-test' : null,
        client: () => mock({
          'api.search.brave.com': (r) {
            expect(r.headers['X-Subscription-Token'], 'BSA-test');
            expect(r.url.queryParameters['q'], 'flutter');
            return http.Response(
              jsonEncode({
                'web': {
                  'results': [
                    {'title': 'Flutter', 'url': 'https://flutter.dev/', 'description': 'd'},
                  ],
                },
              }),
              200,
            );
          },
        }),
      );
      final out = await tool.run({'query': 'flutter'}, CancelToken());
      expect(out, contains('https://flutter.dev/'));
      expect(asked, ['saeedbzdev.cv', 'api.keenable.ai', 'api.search.brave.com']);
    });

    test('a Tavily key is used when Brave is not set; a failing key falls back to free engines', () async {
      final tool = WebSearchTool(
        keyFor: (id) async => id == kTavilyKeyId ? 'tvly-x' : null,
        client: () => mock({
          'api.tavily.com': (r) {
            expect(r.headers['Authorization'], 'Bearer tvly-x');
            return http.Response('{"detail":"bad key"}', 401);
          },
          'www.mojeek.com': (_) => page(fixture('mojeek.html'), 200),
        }),
      );
      final out = await tool.run({'query': 'flutter'}, CancelToken());
      expect(asked.where((h) => h != 'saeedbzdev.cv' && h != 'api.keenable.ai').first, 'api.tavily.com');
      expect(out, contains('flutter.dev'));
    });

    test('everything blocked → one short, actionable error', () async {
      final tool = WebSearchTool(client: () => mock({}));
      await expectLater(
        tool.run({'query': 'flutter'}, CancelToken()),
        throwsA(isA<ToolFailure>().having((e) => e.message, 'message', startsWith(kSearchBlockedMessage))),
      );
      expect(asked.length, 9, reason: 'Keenable proxy + keyless Keenable + 7 free engines, each once');

      final keyed = WebSearchTool(keyFor: (id) async => id == kBraveSearchKeyId ? 'bad' : null, client: () => mock({}));
      await expectLater(
        keyed.run({'query': 'flutter'}, CancelToken()),
        throwsA(isA<ToolFailure>().having((e) => e.message, 'message', startsWith('search API key failed'))),
      );
    });
  });
}
