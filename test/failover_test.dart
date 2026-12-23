import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:neonagent/core/llm.dart';
import 'package:neonagent/core/models.dart';

http.StreamedResponse sse(List<Map<String, dynamic>> chunks) {
  final body = '${chunks.map((c) => 'data: ${jsonEncode(c)}\n\n').join()}data: [DONE]\n\n';
  return http.StreamedResponse(Stream.value(utf8.encode(body)), 200, headers: {'content-type': 'text/event-stream'});
}

Map<String, dynamic> text(String t) => {
  'choices': [
    {
      'delta': {'content': t},
    },
  ],
};

void main() {
  late List<ProviderConfig> providers;
  late Map<String, http.StreamedResponse Function(http.BaseRequest)> handlers;
  late List<String> hits;
  var now = DateTime(2026, 12, 23, 10);

  ProviderPool pool() => ProviderPool(
    providers: () => providers,
    keyFor: (id) async => 'key-$id',
    now: () => now,
    clientFactory: () => MockClient.streaming((req, _) async {
      hits.add(req.url.host);
      return handlers[req.url.host]!(req);
    }),
  );

  setUp(() {
    now = DateTime(2026, 12, 23, 10);
    hits = [];
    providers = [
      ProviderConfig(id: 'a', name: 'A', baseUrl: 'https://a.test/v1', model: 'm'),
      ProviderConfig(id: 'b', name: 'B', baseUrl: 'https://b.test/v1/', model: 'm'),
      ProviderConfig(id: 'c', name: 'C', baseUrl: 'https://c.test/v1/chat/completions', model: 'm'),
    ];
    handlers = {
      for (final h in ['a.test', 'b.test', 'c.test']) h: (_) => sse([text('from $h')]),
    };
  });

  Future<TurnResult> run(ProviderPool p) => p.complete(
    messages: [
      {'role': 'user', 'content': 'hi'},
    ],
    cancel: CancelToken(),
  );

  test('first provider answers; bearer key and URL are right', () async {
    String? auth;
    Uri? url;
    handlers['a.test'] = (r) {
      auth = r.headers['Authorization'];
      url = r.url;
      return sse([text('ok')]);
    };
    final r = await run(pool());
    expect(r.content, 'ok');
    expect(r.providerName, 'A');
    expect(auth, 'Bearer key-a');
    expect(url.toString(), 'https://a.test/v1/chat/completions');
    expect(hits, ['a.test']);
  });

  test('429 fails over to the next provider and cools the first down', () async {
    handlers['a.test'] = (_) => http.StreamedResponse(Stream.value(utf8.encode('{"error":{"message":"slow down"}}')), 429);
    final p = pool();
    final r = await run(p);
    expect(r.providerName, 'B');
    expect(p.statusOf('a').health, ProviderHealth.rateLimited);
    expect(p.statusOf('a').lastError, contains('slow down'));
    expect(p.statusOf('b').health, ProviderHealth.ok);
    // While cooling down, A moves to the back of the queue.
    expect(p.attemptOrder().map((e) => e.id), ['b', 'c', 'a']);
    now = now.add(const Duration(minutes: 2));
    expect(p.attemptOrder().map((e) => e.id), ['a', 'b', 'c']);
  });

  test('Retry-After header sets the cooldown', () async {
    handlers['a.test'] = (_) => http.StreamedResponse(Stream.value(utf8.encode('rate')), 429, headers: {'retry-after': '300'});
    final p = pool();
    await run(p);
    expect(p.statusOf('a').cooldownUntil, now.add(const Duration(seconds: 300)));
  });

  test('5xx and network errors fail over', () async {
    handlers['a.test'] = (_) => http.StreamedResponse(Stream.value(utf8.encode('boom')), 503);
    handlers['b.test'] = (_) => throw http.ClientException('connection refused');
    final p = pool();
    final r = await run(p);
    expect(r.providerName, 'C');
    expect(hits, ['a.test', 'b.test', 'c.test']);
    expect(p.statusOf('a').health, ProviderHealth.error);
    expect(p.statusOf('b').lastError, contains('network'));
  });

  test('401 (bad key) fails over, 400 does not', () async {
    handlers['a.test'] = (_) => http.StreamedResponse(Stream.value(utf8.encode('{"error":"invalid key"}')), 401);
    expect((await run(pool())).providerName, 'B');

    hits.clear();
    handlers['a.test'] = (_) => http.StreamedResponse(Stream.value(utf8.encode('{"error":"bad request"}')), 400);
    await expectLater(run(pool()), throwsA(isA<ProviderError>()));
    expect(hits, ['a.test']);
  });

  test('all providers failing reports every error', () async {
    for (final h in ['a.test', 'b.test', 'c.test']) {
      handlers[h] = (_) => http.StreamedResponse(Stream.value(utf8.encode('down $h')), 500);
    }
    try {
      await run(pool());
      fail('should throw');
    } on ProviderError catch (e) {
      expect(e.message, allOf(contains('A:'), contains('B:'), contains('C:')));
    }
  });

  test('disabled providers are skipped; none enabled throws', () async {
    providers[0].enabled = false;
    expect((await run(pool())).providerName, 'B');
    for (final p in providers) {
      p.enabled = false;
    }
    await expectLater(run(pool()), throwsA(isA<ProviderError>().having((e) => e.message, 'msg', 'no-providers')));
  });

  test('a stream that breaks after output does not silently switch provider', () async {
    Stream<List<int>> broken() async* {
      yield utf8.encode('data: ${jsonEncode(text('partial'))}\n\n');
      throw http.ClientException('reset');
    }

    handlers['a.test'] = (_) => http.StreamedResponse(broken(), 200, headers: {'content-type': 'text/event-stream'});
    await expectLater(run(pool()), throwsA(isA<ProviderError>()));
    expect(hits, ['a.test']);
  });

  test('host that ignores stream=true (plain JSON) still works', () async {
    handlers['a.test'] = (_) => http.StreamedResponse(
      Stream.value(
        utf8.encode(
          jsonEncode({
            'choices': [
              {
                'message': {'content': 'whole answer'},
                'finish_reason': 'stop',
              },
            ],
          }),
        ),
      ),
      200,
      headers: {'content-type': 'application/json'},
    );
    final r = await run(pool());
    expect(r.content, 'whole answer');
    expect(r.finishReason, 'stop');
  });

  test('cancel stops before any request', () async {
    final t = CancelToken()..cancel();
    await expectLater(
      pool().complete(
        messages: [
          {'role': 'user', 'content': 'x'},
        ],
        cancel: t,
      ),
      throwsA(isA<CancelledException>()),
    );
    expect(hits, isEmpty);
  });
}
