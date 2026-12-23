// MCP client against mock HTTP servers: Streamable HTTP (JSON and SSE
// answers, Mcp-Session-Id), legacy HTTP+SSE, tool naming, results, and the
// Keenable de-duplication with the built-in web tools.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:neonagent/core/llm.dart';
import 'package:neonagent/core/mcp.dart';
import 'package:neonagent/tools/tool.dart';

Map<String, dynamic> rpc(http.BaseRequest r, String body) => jsonDecode(body) as Map<String, dynamic>;

const _tools = [
  {
    'name': 'get_weather',
    'description': 'Weather for a city',
    'inputSchema': {
      r'$schema': 'http://json-schema.org/draft-07/schema#',
      'type': 'object',
      'properties': {
        'city': {'type': 'string'},
      },
      'required': ['city'],
    },
  },
];

void main() {
  group('Streamable HTTP', () {
    test('initialize → initialized → tools/list, session id echoed, JSON and SSE answers', () async {
      final methods = <String>[];
      final sessions = <String?>[];
      final client = MockClient.streaming((req, bodyStream) async {
        final body = await bodyStream.bytesToString();
        final m = rpc(req, body);
        methods.add(m['method'] as String);
        sessions.add(req.headers['Mcp-Session-Id']);
        expect(req.headers['Accept'], contains('text/event-stream'));
        expect(req.headers['Authorization'], 'Bearer tok123');
        switch (m['method']) {
          case 'initialize':
            return http.StreamedResponse(
              Stream.value(utf8.encode(jsonEncode({
                'jsonrpc': '2.0',
                'id': m['id'],
                'result': {
                  'protocolVersion': kMcpProtocolVersion,
                  'capabilities': {'tools': {}},
                  'serverInfo': {'name': 'weather-srv'},
                },
              }))),
              200,
              headers: {'content-type': 'application/json', 'mcp-session-id': 'sess-1'},
            );
          case 'notifications/initialized':
            return http.StreamedResponse(const Stream.empty(), 202);
          case 'tools/list':
            // An SSE answer, split mid-line, with a notification first.
            final sse =
                'event: message\ndata: {"jsonrpc":"2.0","method":"notifications/progress","params":{}}\n\n'
                'event: message\ndata: ${jsonEncode({'jsonrpc': '2.0', 'id': m['id'], 'result': {'tools': _tools}})}\n\n';
            final bytes = utf8.encode(sse);
            return http.StreamedResponse(
              Stream.fromIterable([bytes.sublist(0, 40), bytes.sublist(40)]),
              200,
              headers: {'content-type': 'text/event-stream'},
            );
          case 'tools/call':
            expect(m['params'], {
              'name': 'get_weather',
              'arguments': {'city': 'Tehran'},
            });
            return http.StreamedResponse(
              Stream.value(utf8.encode(jsonEncode({
                'jsonrpc': '2.0',
                'id': m['id'],
                'result': {
                  'content': [
                    {'type': 'text', 'text': 'Sunny, 12°C'},
                    {'type': 'image', 'data': base64Encode([0x89, 0x50, 0x4E, 0x47]), 'mimeType': 'image/png'},
                  ],
                },
              }))),
              200,
              headers: {'content-type': 'application/json'},
            );
        }
        return http.StreamedResponse(const Stream.empty(), 400);
      });
      final cfg = McpServerConfig(name: 'Weather', url: 'https://mcp.example/mcp');
      final c = McpClient(config: cfg, clientFactory: () => client, token: () async => 'tok123');
      final tools = await c.connect();
      expect(methods, ['initialize', 'notifications/initialized', 'tools/list']);
      expect(sessions, [null, 'sess-1', 'sess-1']);
      expect(tools.single.name, 'get_weather');
      expect(c.serverName, 'weather-srv');

      final ws = Directory.systemTemp.createTempSync('mcp_ws').path;
      final tool = McpAgentTool(server: cfg, info: tools.single, client: c, workspace: () => ws);
      expect(tool.name, 'mcp__weather__get_weather');
      expect(tool.parameters.containsKey(r'$schema'), isFalse);
      expect(tool.schema['function']['parameters']['required'], ['city']);
      final out = await tool.run({'city': 'Tehran'}, CancelToken());
      expect(out, contains('Sunny, 12°C'));
      final img = RegExp(r'^image: (\S+)$', multiLine: true).firstMatch(out)!.group(1)!;
      expect(File('$ws/$img').existsSync(), isTrue);
    });

    test('a JSON-RPC error and an isError result become short tool errors', () async {
      final client = MockClient((req) async {
        final m = jsonDecode(req.body) as Map;
        if (m['method'] == 'initialize') {
          return http.Response(jsonEncode({'jsonrpc': '2.0', 'id': m['id'], 'result': {'serverInfo': {'name': 's'}}}), 200,
              headers: {'content-type': 'application/json'});
        }
        if (m['method'] == 'tools/list') {
          return http.Response(jsonEncode({'jsonrpc': '2.0', 'id': m['id'], 'result': {'tools': _tools}}), 200,
              headers: {'content-type': 'application/json'});
        }
        if (m['method'] == 'tools/call') {
          return http.Response(
            jsonEncode({
              'jsonrpc': '2.0',
              'id': m['id'],
              'result': {
                'isError': true,
                'content': [
                  {'type': 'text', 'text': 'city not found'},
                ],
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('', 202);
      });
      final cfg = McpServerConfig(name: 'S', url: 'https://s.example/mcp');
      final c = McpClient(config: cfg, clientFactory: () => client, token: () async => null);
      final tools = await c.connect();
      final tool = McpAgentTool(server: cfg, info: tools.single, client: c, workspace: () => null);
      await expectLater(
        tool.run({'city': 'x'}, CancelToken()),
        throwsA(isA<ToolFailure>().having((e) => e.message, 'm', 'city not found')),
      );
    });

    test('401 says to check the token', () async {
      final client = MockClient((req) async => http.Response('{"error":"unauthorized"}', 401));
      final c = McpClient(config: McpServerConfig(name: 'S', url: 'https://s.example/mcp'), clientFactory: () => client, token: () async => 'x');
      await expectLater(c.connect(), throwsA(isA<McpError>().having((e) => e.message, 'm', contains('check the token'))));
    });
  });

  test('legacy HTTP+SSE: endpoint event, answers on the stream', () async {
    final stream = StreamController<List<int>>();
    void send(String event, String data) => stream.add(utf8.encode('event: $event\ndata: $data\n\n'));
    final client = MockClient.streaming((req, bodyStream) async {
      final body = await bodyStream.bytesToString();
      if (req.method == 'POST' && req.url.path == '/sse') return http.StreamedResponse(const Stream.empty(), 405);
      if (req.method == 'GET') {
        scheduleMicrotask(() => send('endpoint', '/messages?sid=7'));
        return http.StreamedResponse(stream.stream, 200, headers: {'content-type': 'text/event-stream'});
      }
      expect(req.url.toString(), 'https://old.example/messages?sid=7');
      final m = jsonDecode(body) as Map;
      if (m['id'] != null) {
        final result = m['method'] == 'initialize'
            ? {'serverInfo': {'name': 'old'}}
            : {'tools': _tools};
        Timer(const Duration(milliseconds: 5), () => send('message', jsonEncode({'jsonrpc': '2.0', 'id': m['id'], 'result': result})));
      }
      return http.StreamedResponse(Stream.value(utf8.encode('Accepted')), 202);
    });
    final c = McpClient(config: McpServerConfig(name: 'Old', url: 'https://old.example/sse'), clientFactory: () => client, token: () async => null);
    final tools = await c.connect();
    expect(c.transport, 'sse');
    expect(tools.single.name, 'get_weather');
    c.close();
    await stream.close();
  });

  test('SSE parser handles CRLF, comments, multi-line data and split chunks', () {
    final p = SseParser();
    expect(p.add(': ping\r\nevent: message\r\ndata: {"a":'), isEmpty);
    final ev = p.add('1}\r\ndata: x\r\n\r\n');
    expect(ev.single.event, 'message');
    expect(ev.single.data, '{"a":1}\nx');
  });

  test('tool names are sanitized and capped at 64 characters', () {
    expect(mcpToolName('My Server!', 'do.thing'), 'mcp__my_server__do_thing');
    final long = mcpToolName('a' * 40, 'b' * 80);
    expect(long.length, lessThanOrEqualTo(64));
    expect(RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(long), isTrue);
    expect(splitMcpName('mcp__keenable__search_web_pages'), ('keenable', 'search_web_pages'));
  });

  test('auth headers: bearer prefix, custom header, Keenable title', () {
    final k = McpServerConfig(name: 'Keenable', url: 'https://api.keenable.ai/mcp', headerName: 'X-API-Key');
    expect(mcpAuthHeaders(k, 'keen_1'), {'X-API-Key': 'keen_1', 'X-Keenable-Title': 'Neon Agent'});
    expect(mcpAuthHeaders(k, null), {'X-Keenable-Title': 'Neon Agent'});
    final g = McpServerConfig(name: 'G', url: 'https://g.example/mcp');
    expect(mcpAuthHeaders(g, 'abc'), {'Authorization': 'Bearer abc'});
    expect(mcpAuthHeaders(g, 'Bearer abc'), {'Authorization': 'Bearer abc'});
  });

  test('Keenable MCP does not repeat the built-in search/fetch tools', () async {
    final list = jsonDecode(File('test/fixtures/keenable/mcp_tools_list.json').readAsStringSync()) as Map;
    final client = MockClient((req) async {
      final m = jsonDecode(req.body) as Map;
      final result = switch (m['method']) {
        'initialize' => {'serverInfo': {'name': 'keenable-mcp-server'}},
        'tools/list' => list['result'],
        _ => null,
      };
      if (result == null) return http.Response('', 202);
      return http.Response(jsonEncode({'jsonrpc': '2.0', 'id': m['id'], 'result': result}), 200, headers: {'content-type': 'application/json'});
    });
    final s = McpServerConfig(name: 'Keenable', url: kMcpPresets.first.url, headerName: 'X-API-Key', presetId: 'keenable');
    final mgr = McpManager(servers: () => [s], secretFor: (_) async => null, clientFactory: () => client, workspace: () => null);
    expect(await mgr.connect(s), isNull);
    final withBuiltIns = mgr.tools(builtIn: {'web_search', 'fetch_url'}).map((t) => t.name).toList();
    expect(withBuiltIns, ['mcp__keenable__get_billing']);
    expect(mgr.offeredCount(s, builtIn: {'web_search', 'fetch_url'}), 1);
    final withoutBuiltIns = mgr.tools().map((t) => t.name).toList();
    expect(withoutBuiltIns, containsAll(['mcp__keenable__search_web_pages', 'mcp__keenable__fetch_page_content']));
  });

  test('a failing server reports its error and offers no tools', () async {
    final s = McpServerConfig(name: 'Down', url: 'https://down.example/mcp');
    final mgr = McpManager(
      servers: () => [s],
      secretFor: (_) async => null,
      clientFactory: () => MockClient((_) async => throw const SocketException('no route')),
      workspace: () => null,
    );
    await mgr.ensureConnected(timeout: const Duration(seconds: 5));
    expect(mgr.statusOf(s.id).state, McpState.error);
    expect(mgr.statusOf(s.id).error, contains('network unreachable'));
    expect(mgr.tools(), isEmpty);
  });
}
