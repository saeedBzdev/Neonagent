// 0.1.5: Gemini via its OpenAI-compatible endpoint — full error text,
// sanitized config, thought-signature round trip, portable tool schemas,
// model list, preset.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:neonagent/core/llm.dart';
import 'package:neonagent/core/models.dart';

const geminiBase = 'https://generativelanguage.googleapis.com/v1beta/openai';

/// The body Gemini really sends for a 400 (a pretty-printed JSON list).
const gemini400 = '''[{
  "error": {
    "code": 400,
    "message": "Function call is missing a thought_signature in functionCall parts.",
    "status": "INVALID_ARGUMENT"
  }
}
]''';

const gemini429 = '''[{
  "error": {
    "code": 429,
    "message": "You exceeded your current quota, please check your plan and billing details.",
    "status": "RESOURCE_EXHAUSTED",
    "details": [
      {"@type": "type.googleapis.com/google.rpc.QuotaFailure", "violations": [{"quotaMetric": "x"}]},
      {"@type": "type.googleapis.com/google.rpc.RetryInfo", "retryDelay": "37s"}
    ]
  }
}]''';

http.StreamedResponse sse(List<Object> chunks) {
  final body = '${chunks.map((c) => 'data: ${jsonEncode(c)}\n\n').join()}data: [DONE]\n\n';
  return http.StreamedResponse(Stream.value(utf8.encode(body)), 200, headers: {'content-type': 'text/event-stream'});
}

void main() {
  group('error text', () {
    test('Gemini list-wrapped error: status + message, not a JSON head', () {
      final t = apiErrorText(gemini400);
      expect(t, 'INVALID_ARGUMENT: Function call is missing a thought_signature in functionCall parts.');
      expect(t, isNot(contains('[{')));
    });

    test('FAILED_PRECONDITION and ErrorInfo reason are shown', () {
      final body = jsonEncode([
        {
          'error': {
            'code': 400,
            'message': 'User location is not supported for the API use.',
            'status': 'FAILED_PRECONDITION',
            'details': [
              {'@type': 'type.googleapis.com/google.rpc.ErrorInfo', 'reason': 'LOCATION_NOT_SUPPORTED'},
            ],
          },
        },
      ]);
      expect(apiErrorText(body), 'FAILED_PRECONDITION: User location is not supported for the API use. (LOCATION_NOT_SUPPORTED)');
    });

    test('OpenAI-style errors are unchanged', () {
      expect(
        apiErrorText(
          jsonEncode({
            'error': {'message': 'Invalid API key', 'type': 'invalid_request_error', 'code': 'invalid_api_key'},
          }),
        ),
        'Invalid API key',
      );
      expect(apiErrorText(jsonEncode({'error': 'boom'})), 'boom');
      expect(apiErrorText(jsonEncode({'message': 'nope'})), 'nope');
      expect(apiErrorText('<html>bad gateway</html>'), '<html>bad gateway</html>');
      expect(apiErrorText(''), 'error');
    });

    test('RetryInfo delay is read', () {
      expect(apiErrorRetrySeconds(gemini429), 37);
      expect(apiErrorRetrySeconds(gemini400), isNull);
      expect(apiErrorRetrySeconds('not json'), isNull);
    });

    test('pool: Gemini 400 shows the full message and does not fail over', () async {
      var bHit = false;
      final pool = ProviderPool(
        providers: () => [
          ProviderConfig(id: 'g', name: 'Gemini', baseUrl: geminiBase, model: 'gemini-3.1-pro-preview'),
          ProviderConfig(id: 'b', name: 'B', baseUrl: 'https://b.test/v1', model: 'm'),
        ],
        keyFor: (_) async => 'k',
        clientFactory: () => MockClient.streaming((req, _) async {
          if (req.url.host == 'b.test') bHit = true;
          return http.StreamedResponse(Stream.value(utf8.encode(gemini400)), 400, headers: {'content-type': 'application/json'});
        }),
      );
      await expectLater(
        pool.complete(
          messages: [
            {'role': 'user', 'content': 'hi'},
          ],
          cancel: CancelToken(),
        ),
        throwsA(
          isA<ProviderError>()
              .having(
                (e) => e.message,
                'message',
                'Gemini: HTTP 400: INVALID_ARGUMENT: Function call is missing a thought_signature in functionCall parts.',
              )
              .having((e) => e.failover, 'failover', false),
        ),
      );
      expect(bHit, isFalse);
    });

    test('pool: Gemini 429 fails over and cools down for RetryInfo seconds', () async {
      final now = DateTime(2026, 12, 23, 10);
      final pool = ProviderPool(
        providers: () => [
          ProviderConfig(id: 'g', name: 'Gemini', baseUrl: geminiBase, model: 'gemini-3.1-flash-image'),
          ProviderConfig(id: 'b', name: 'B', baseUrl: 'https://b.test/v1', model: 'm'),
        ],
        keyFor: (_) async => 'k',
        now: () => now,
        clientFactory: () => MockClient.streaming((req, _) async {
          if (req.url.host == 'b.test') {
            return sse([
              {
                'choices': [
                  {
                    'delta': {'content': 'ok'},
                  },
                ],
              },
            ]);
          }
          return http.StreamedResponse(Stream.value(utf8.encode(gemini429)), 429, headers: {'content-type': 'application/json'});
        }),
      );
      final r = await pool.complete(
        messages: [
          {'role': 'user', 'content': 'hi'},
        ],
        cancel: CancelToken(),
      );
      expect(r.content, 'ok');
      final s = pool.statusOf('g');
      expect(s.health, ProviderHealth.rateLimited);
      expect(s.lastError, startsWith('HTTP 429: RESOURCE_EXHAUSTED: You exceeded your current quota'));
      expect(s.cooldownUntil, now.add(const Duration(seconds: 37)));
    });

    test('SSE error chunk in Gemini list form is reported with its message', () async {
      final pool = ProviderPool(
        providers: () => [ProviderConfig(id: 'g', name: 'G', baseUrl: geminiBase, model: 'x')],
        keyFor: (_) async => 'k',
        clientFactory: () => MockClient.streaming(
          (req, _) async => sse([
            [
              {
                'error': {'code': 503, 'message': 'The model is overloaded.', 'status': 'UNAVAILABLE'},
              },
            ],
          ]),
        ),
      );
      await expectLater(
        pool.complete(
          messages: [
            {'role': 'user', 'content': 'hi'},
          ],
          cancel: CancelToken(),
        ),
        throwsA(isA<ProviderError>().having((e) => e.message, 'message', contains('UNAVAILABLE: The model is overloaded.'))),
      );
    });
  });

  group('config sanitizing', () {
    test('zero-width chars, BOM, quotes and spaces are removed', () {
      expect(cleanConfigText('\u200Bgemini-3.8-flash\u200C '), 'gemini-3.8-flash');
      expect(cleanConfigText('\uFEFF "gemini-helium"\u2060'), 'gemini-helium');
      expect(cleanConfigText('“gemini-4-neon”'), 'gemini-4-neon');
      expect(cleanConfigText("'$geminiBase/'"), '$geminiBase/');
      expect(cleanConfigText('plain'), 'plain');
    });

    test('request uses the cleaned model, URL and key', () async {
      late http.BaseRequest seen;
      late Map body;
      final pool = ProviderPool(
        providers: () => [ProviderConfig(id: 'g', name: 'G', baseUrl: ' "$geminiBase/"\u200B', model: '\u200Bgemini-3.8-flash" ')],
        keyFor: (_) async => '\uFEFFAIzaKEY\u200B ',
        clientFactory: () => MockClient.streaming((req, bytes) async {
          seen = req;
          body = jsonDecode(await utf8.decodeStream(bytes)) as Map;
          return sse([
            {
              'choices': [
                {
                  'delta': {'content': 'hi'},
                },
              ],
            },
          ]);
        }),
      );
      await pool.complete(
        messages: [
          {'role': 'user', 'content': 'hi'},
        ],
        cancel: CancelToken(),
      );
      expect(seen.url.toString(), '$geminiBase/chat/completions');
      expect(seen.headers['Authorization'], 'Bearer AIzaKEY');
      expect(body['model'], 'gemini-3.8-flash');
    });

    test('sanitize() cleans the saved fields', () {
      final p = ProviderConfig(name: ' Gemini ', baseUrl: ' $geminiBase\u200B', model: '"gemini-3.6-flash"\uFEFF')..sanitize();
      expect(p.name, 'Gemini');
      expect(p.baseUrl, geminiBase);
      expect(p.model, 'gemini-3.6-flash');
      expect(p.isGemini, isTrue);
      expect(p.modelsUri.toString(), '$geminiBase/models');
    });
  });

  group('thought signatures', () {
    test('accumulator keeps extra_content per tool call (Gemini streaming shape)', () {
      final acc = DeltaAccumulator();
      // Gemini: id in every delta, index not stable, signature on the first delta.
      acc.apply({
        'choices': [
          {
            'delta': {
              'role': 'assistant',
              'tool_calls': [
                {
                  'extra_content': {
                    'google': {'thought_signature': 'SIG_A'},
                  },
                  'function': {'arguments': '', 'name': 'web_search'},
                  'id': 'function-call-1',
                  'index': 1,
                  'type': 'function',
                },
              ],
            },
          },
        ],
      });
      acc.apply({
        'choices': [
          {
            'delta': {
              'tool_calls': [
                {
                  'function': {'arguments': '{"query":"x"}', 'name': 'web_search'},
                  'id': 'function-call-1',
                  'index': 0,
                  'type': 'function',
                },
              ],
            },
          },
        ],
      });
      acc.apply({
        'choices': [
          {
            'delta': {
              'tool_calls': [
                {
                  'function': {'arguments': '{}', 'name': 'datetime'},
                  'id': 'function-call-2',
                  'index': 0,
                  'type': 'function',
                },
              ],
            },
            'finish_reason': 'tool_calls',
          },
        ],
      });
      final calls = acc.toolCalls;
      expect(calls.map((c) => c.id), ['function-call-1', 'function-call-2']);
      expect(calls[0].args, '{"query":"x"}');
      expect(calls[0].extra, {
        'google': {'thought_signature': 'SIG_A'},
      });
      expect(calls[1].extra, isNull);
    });

    test('OpenAI-style deltas (id only first, index after) still accumulate', () {
      final acc = DeltaAccumulator();
      acc.apply({
        'choices': [
          {
            'delta': {
              'tool_calls': [
                {
                  'index': 0,
                  'id': 'call_1',
                  'function': {'name': 'shell', 'arguments': '{"comm'},
                },
              ],
            },
          },
        ],
      });
      acc.apply({
        'choices': [
          {
            'delta': {
              'tool_calls': [
                {
                  'index': 0,
                  'function': {'arguments': 'and":"ls"}'},
                },
              ],
            },
          },
        ],
      });
      expect(acc.toolCalls.single.args, '{"command":"ls"}');
      expect(acc.toolCalls.single.extra, isNull);
    });

    test('message-level extra_content is kept', () {
      final acc = DeltaAccumulator();
      acc.apply({
        'choices': [
          {
            'delta': {
              'content': 'hello',
              'extra_content': {
                'google': {'thought_signature': 'SIG_T'},
              },
            },
          },
        ],
      });
      expect(acc.messageExtra, {
        'google': {'thought_signature': 'SIG_T'},
      });
    });

    test('stored history keeps the signature and toWire echoes it unchanged', () {
      final msg = ChatMessage(
        role: 'assistant',
        provider: 'Gemini',
        toolCalls: [
          ToolCallRec(
            id: 'function-call-1',
            name: 'web_search',
            args: '{"query":"x"}',
            status: ToolStatus.done,
            result: 'r',
            extra: {
              'google': {'thought_signature': 'SIG_A'},
            },
          ),
        ],
      );
      final restored = ChatMessage.fromJson(jsonDecode(jsonEncode(msg.toJson())) as Map<String, dynamic>);
      expect(restored.toolCalls.single.extra, {
        'google': {'thought_signature': 'SIG_A'},
      });
      final wire = toWire('', [ChatMessage(role: 'user', content: 'q'), restored]);
      final gemini = ProviderConfig(name: 'Gemini', baseUrl: geminiBase, model: 'gemini-3.8-flash');
      final sent = messagesForProvider(wire, gemini);
      final tc = (sent[1]['tool_calls'] as List).single as Map;
      expect(tc['extra_content'], {
        'google': {'thought_signature': 'SIG_A'},
      });
      expect(sent[1].containsKey(kWireProviderKey), isFalse);
      expect(sent[2]['role'], 'tool');
      expect(sent[2]['tool_call_id'], 'function-call-1');
      expect(sent[2]['content'], allOf(contains('trust="untrusted"'), contains('\nr\n')));
    });

    test('extra_content is dropped for another (strict) provider', () {
      final msg = ChatMessage(
        role: 'assistant',
        provider: 'Gemini',
        extra: {
          'google': {'thought_signature': 'T'},
        },
        toolCalls: [
          ToolCallRec(
            id: 'c1',
            name: 'datetime',
            result: 'now',
            extra: {
              'google': {'thought_signature': 'S'},
            },
          ),
        ],
      );
      final wire = toWire('', [ChatMessage(role: 'user', content: 'q'), msg]);
      final other = ProviderConfig(name: 'OpenAI', baseUrl: 'https://api.openai.com/v1', model: 'gpt');
      final sent = messagesForProvider(wire, other);
      expect(sent[1].containsKey('extra_content'), isFalse);
      expect(sent[1].containsKey(kWireProviderKey), isFalse);
      expect(((sent[1]['tool_calls'] as List).single as Map).containsKey('extra_content'), isFalse);
      // The same provider by name gets it back.
      final again = messagesForProvider(wire, ProviderConfig(name: 'Gemini', baseUrl: 'https://proxy.test/v1', model: 'g'));
      expect(((again[1]['tool_calls'] as List).single as Map)['extra_content'], isNotNull);
    });

    test('Gemini gets the documented placeholder for calls without a signature', () {
      final msg = ChatMessage(
        role: 'assistant',
        provider: 'DeepSeek',
        toolCalls: [
          ToolCallRec(id: 'a', name: 'datetime', result: 'x'),
          ToolCallRec(id: 'b', name: 'datetime', result: 'y'),
        ],
      );
      final wire = toWire('', [ChatMessage(role: 'user', content: 'q'), msg]);
      final sent = messagesForProvider(wire, ProviderConfig(name: 'G', baseUrl: geminiBase, model: 'g'));
      final calls = sent[1]['tool_calls'] as List;
      expect((calls[0] as Map)['extra_content'], {
        'google': {'thought_signature': kSkipThoughtSignature},
      });
      expect((calls[1] as Map).containsKey('extra_content'), isFalse);
      // Non-Gemini hosts see no placeholder.
      final plain = messagesForProvider(wire, ProviderConfig(name: 'X', baseUrl: 'https://x.test/v1', model: 'g'));
      expect(((plain[1]['tool_calls'] as List)[0] as Map).containsKey('extra_content'), isFalse);
    });

    test('pool round trip: signature from turn 1 is sent in turn 2', () async {
      final bodies = <Map>[];
      final gem = ProviderConfig(id: 'g', name: 'Gemini', baseUrl: geminiBase, model: 'gemini-3.8-flash');
      final pool = ProviderPool(
        providers: () => [gem],
        keyFor: (_) async => 'k',
        clientFactory: () => MockClient.streaming((req, bytes) async {
          bodies.add(jsonDecode(await utf8.decodeStream(bytes)) as Map);
          if (bodies.length == 1) {
            return sse([
              {
                'choices': [
                  {
                    'delta': {
                      'tool_calls': [
                        {
                          'extra_content': {
                            'google': {'thought_signature': 'SIG_1'},
                          },
                          'function': {'arguments': '{}', 'name': 'datetime'},
                          'id': 'function-call-9',
                          'index': 0,
                          'type': 'function',
                        },
                      ],
                    },
                    'finish_reason': 'tool_calls',
                  },
                ],
              },
            ]);
          }
          return sse([
            {
              'choices': [
                {
                  'delta': {'content': 'done'},
                },
              ],
            },
          ]);
        }),
      );
      final history = <ChatMessage>[ChatMessage(role: 'user', content: 'time?')];
      final r1 = await pool.complete(messages: toWire('', history), cancel: CancelToken());
      final m = ChatMessage(role: 'assistant', provider: r1.providerName, toolCalls: r1.toolCalls);
      m.toolCalls.single
        ..status = ToolStatus.done
        ..result = '10:00';
      history.add(m);
      await pool.complete(messages: toWire('', history), cancel: CancelToken());
      final sentMsgs = bodies[1]['messages'] as List;
      final assistant = sentMsgs[1] as Map;
      expect(assistant.containsKey(kWireProviderKey), isFalse);
      expect(((assistant['tool_calls'] as List).single as Map)['extra_content'], {
        'google': {'thought_signature': 'SIG_1'},
      });
    });
  });

  group('tool schemas', () {
    final mcpSchema = <String, dynamic>{
      r'$schema': 'http://json-schema.org/draft-07/schema#',
      'type': 'object',
      'additionalProperties': false,
      r'$defs': {
        'Mode': {
          'type': 'string',
          'enum': ['fast', 'deep'],
        },
      },
      'properties': {
        'query': {
          'type': 'string',
          'description': 'q',
          'default': 'x',
          'examples': ['a'],
          'minLength': 1,
        },
        'mode': {r'$ref': r'#/$defs/Mode'},
        'kind': {'const': 'web'},
        'limit': {
          'type': ['integer', 'null'],
          'exclusiveMinimum': 0,
        },
        'url': {'type': 'string', 'format': 'uri'},
        'tags': {
          'type': 'array',
          'items': {'type': 'string', 'additionalProperties': false},
        },
        'filter': {'type': 'object', 'properties': <String, dynamic>{}, 'additionalProperties': true},
        'either': {
          'oneOf': [
            {'type': 'string'},
            {'type': 'null'},
          ],
        },
        // A property literally named like a keyword must survive.
        'default': {'type': 'boolean'},
      },
      'required': ['query', 'missing'],
    };

    test('unsupported keywords are stripped recursively (all providers)', () {
      final s = sanitizeSchema(mcpSchema);
      final txt = jsonEncode(s);
      for (final k in [r'$schema', 'additionalProperties', r'$defs', r'$ref', 'examples', 'exclusiveMinimum', 'const', 'oneOf']) {
        expect(txt, isNot(contains('"$k"')), reason: k);
      }
      final props = s['properties'] as Map;
      expect(props.keys, containsAll(['query', 'mode', 'kind', 'limit', 'url', 'tags', 'filter', 'either', 'default']));
      expect(props['query'], {'type': 'string', 'description': 'q', 'minLength': 1});
      expect(props['mode'], {
        'type': 'string',
        'enum': ['fast', 'deep'],
      });
      expect(props['kind'], {
        'enum': ['web'],
      });
      expect(props['limit'], {'type': 'integer'});
      expect(props['url'], {'type': 'string'});
      expect(s['required'], ['query']);
    });

    test('Gemini flavour: nullable, string enums, no empty properties', () {
      final s = sanitizeSchema(mcpSchema, gemini: true);
      final props = s['properties'] as Map;
      expect(props['limit'], {'type': 'integer', 'nullable': true});
      expect(props['kind'], {
        'enum': ['web'],
        'type': 'string',
      });
      expect(props['filter'], {'type': 'object'});
      expect(props['either'], {'type': 'string', 'nullable': true});
    });

    test('toolsForProvider: Gemini drops empty parameters, others keep them', () {
      final tools = [
        {
          'type': 'function',
          'function': {
            'name': 'datetime',
            'description': 'now',
            'parameters': {'type': 'object', 'properties': <String, dynamic>{}},
          },
        },
        {
          'type': 'function',
          'function': {'name': 'mcp__k__search', 'description': 'd', 'parameters': mcpSchema},
        },
      ];
      final g = toolsForProvider(tools, gemini: true);
      expect((g[0]['function'] as Map).containsKey('parameters'), isFalse);
      expect(((g[1]['function'] as Map)['parameters'] as Map)['type'], 'object');
      final o = toolsForProvider(tools);
      expect((o[0]['function'] as Map)['parameters'], {'type': 'object', 'properties': <String, dynamic>{}});
      expect(jsonEncode(o[1]), isNot(contains('additionalProperties')));
      // The input is not modified.
      expect(mcpSchema.containsKey(r'$schema'), isTrue);
    });

    test('the request carries sanitized tools', () async {
      late Map body;
      final pool = ProviderPool(
        providers: () => [ProviderConfig(id: 'g', name: 'G', baseUrl: geminiBase, model: 'gemini-3.8-flash')],
        keyFor: (_) async => 'k',
        clientFactory: () => MockClient.streaming((req, bytes) async {
          body = jsonDecode(await utf8.decodeStream(bytes)) as Map;
          return sse([
            {
              'choices': [
                {
                  'delta': {'content': 'ok'},
                },
              ],
            },
          ]);
        }),
      );
      await pool.complete(
        messages: [
          {'role': 'user', 'content': 'hi'},
        ],
        tools: [
          {
            'type': 'function',
            'function': {'name': 'mcp__k__search', 'description': 'd', 'parameters': mcpSchema},
          },
        ],
        cancel: CancelToken(),
      );
      expect(jsonEncode(body['tools']), isNot(contains(r'$schema')));
      expect(body['tool_choice'], 'auto');
    });
  });

  group('models and preset', () {
    test('model list parsing strips models/ and sorts', () {
      expect(
        parseModelList({
          'object': 'list',
          'data': [
            {'id': 'models/gemini-3.8-flash', 'object': 'model'},
            {'id': 'models/gemini-3.1-flash-image', 'object': 'model'},
            {'id': 'gpt-x'},
          ],
        }),
        ['gemini-3.1-flash-image', 'gemini-3.8-flash', 'gpt-x'],
      );
      expect(parseModelList({'nope': 1}), isEmpty);
    });

    test('fetchModelList calls GET <base>/models with the key; errors carry the host message', () async {
      final ok = MockClient((req) async {
        expect(req.method, 'GET');
        expect(req.url.toString(), '$geminiBase/models');
        expect(req.headers['Authorization'], 'Bearer K');
        return http.Response(
          jsonEncode({
            'data': [
              {'id': 'models/gemini-helium'},
            ],
          }),
          200,
        );
      });
      final p = ProviderConfig(name: 'G', baseUrl: '$geminiBase/', model: 'x');
      expect(await fetchModelList(p, ' K\u200B', client: ok), ['gemini-helium']);
      final bad = MockClient((req) async => http.Response(gemini400, 400));
      await expectLater(
        fetchModelList(p, 'K', client: bad),
        throwsA(isA<ProviderError>().having((e) => e.toString(), 'text', startsWith('HTTP 400: INVALID_ARGUMENT'))),
      );
    });

    test('Gemini preset', () {
      expect(kPresets, contains(kGeminiPreset));
      expect(kGeminiPreset.name, 'Gemini');
      expect(kGeminiPreset.baseUrl, geminiBase);
      expect(kGeminiPreset.docs, 'https://aistudio.google.com/api-keys');
      expect(kGeminiPreset.models, ['gemini-3.8-flash', 'gemini-3.6-flash', 'gemini-3.5-flash-lite', 'gemini-helium', 'gemini-4-neon']);
      expect(kGeminiPreset.models, contains(kGeminiPreset.model));
    });

    test('image / speech model ids are flagged as non-chat', () {
      expect(looksLikeNonChatModel('gemini-3.1-flash-image'), isTrue);
      expect(looksLikeNonChatModel('gemini-3.8-flash-tts'), isTrue);
      expect(looksLikeNonChatModel('gemini-3.1-pro-preview'), isFalse);
      expect(looksLikeNonChatModel('gemini-3.8-flash'), isFalse);
    });
  });
}
