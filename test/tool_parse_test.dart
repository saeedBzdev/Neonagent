import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:neonagent/core/llm.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/tools/file_tools.dart';
import 'package:neonagent/tools/system_tools.dart';
import 'package:neonagent/tools/tool.dart';
import 'package:neonagent/tools/web_tools.dart';

Map<String, dynamic> delta(Map<String, dynamic> d, [String? finish]) => {
  'choices': [
    {'delta': d, 'finish_reason': finish},
  ],
};

void main() {
  group('DeltaAccumulator', () {
    test('joins tool-call argument fragments per index', () {
      final a = DeltaAccumulator();
      a.apply(delta({'content': 'Let me check. '}));
      a.apply(
        delta({
          'tool_calls': [
            {
              'index': 0,
              'id': 'call_1',
              'type': 'function',
              'function': {'name': 'web_search', 'arguments': '{"que'},
            },
          ],
        }),
      );
      a.apply(
        delta({
          'tool_calls': [
            {
              'index': 0,
              'function': {'arguments': 'ry": "هوای تهران"'},
            },
            {
              'index': 1,
              'id': 'call_2',
              'function': {'name': 'datetime', 'arguments': ''},
            },
          ],
        }),
      );
      a.apply(
        delta({
          'tool_calls': [
            {
              'index': 0,
              'function': {'arguments': '}'},
            },
          ],
        }, 'tool_calls'),
      );
      final calls = a.toolCalls;
      expect(a.content.toString(), 'Let me check. ');
      expect(a.finishReason, 'tool_calls');
      expect(calls.length, 2);
      expect(calls[0].id, 'call_1');
      expect(calls[0].name, 'web_search');
      expect(calls[0].argMap, {'query': 'هوای تهران'});
      expect(calls[1].name, 'datetime');
      expect(calls[1].argMap, isEmpty);
    });

    test('collects reasoning_content separately', () {
      final a = DeltaAccumulator();
      a.apply(delta({'reasoning_content': 'thinking…'}));
      a.apply(delta({'content': 'answer'}));
      expect(a.reasoning.toString(), 'thinking…');
      expect(a.content.toString(), 'answer');
    });

    test('a call without an id gets a generated one; object args are encoded', () {
      final a = DeltaAccumulator();
      a.apply(
        delta({
          'tool_calls': [
            {
              'function': {
                'name': 'file_read',
                'arguments': {'path': 'a.txt'},
              },
            },
          ],
        }),
      );
      final c = a.toolCalls.single;
      expect(c.id, startsWith('call_0_'));
      expect(c.argMap, {'path': 'a.txt'});
    });

    test('invalid JSON arguments parse to an empty map', () {
      expect(ToolCallRec(id: 'x', name: 'shell', args: '{"command": "ls').argMap, isEmpty);
      expect(ToolCallRec(id: 'x', name: 'shell', args: '[1,2]').argMap, isEmpty);
    });
  });

  test('sseData skips comments and joins multi-line data', () async {
    const raw = ': keep-alive\n\ndata: {"a":1}\n\ndata: line1\ndata: line2\n\ndata:[DONE]\n\n';
    final out = await sseData(Stream.value(utf8.encode(raw))).toList();
    expect(out, ['{"a":1}', 'line1\nline2', '[DONE]']);
  });

  test('toWire expands tool calls into assistant + tool messages', () {
    final history = [
      ChatMessage(role: 'user', content: 'time?'),
      ChatMessage(
        role: 'assistant',
        toolCalls: [
          ToolCallRec(id: 'c1', name: 'datetime', args: '', status: ToolStatus.done, result: '2026-12-23T10:00'),
          ToolCallRec(id: 'c2', name: 'shell', args: '{"command":"ls"}', status: ToolStatus.denied),
        ],
      ),
      ChatMessage(role: 'assistant', content: 'It is 10:00.'),
      ChatMessage(role: 'assistant', error: 'HTTP 500'),
    ];
    final w = toWire('sys', history);
    expect(w.map((m) => m['role']), ['system', 'user', 'assistant', 'tool', 'tool', 'assistant']);
    expect(w[2]['content'], isNull);
    expect((w[2]['tool_calls'] as List).first['function'], {'name': 'datetime', 'arguments': '{}'});
    expect(w[3], {'role': 'tool', 'tool_call_id': 'c1', 'content': wrapUntrusted('datetime', '2026-12-23T10:00')});
    expect(w[4]['content'], wrapUntrusted('shell', 'cancelled'));
  });

  test('ProviderConfig.chatUri tolerates slashes and full paths', () {
    ProviderConfig pc(String b) => ProviderConfig(name: 'x', baseUrl: b, model: 'm');
    expect(pc('https://h/v1').chatUri.toString(), 'https://h/v1/chat/completions');
    expect(pc('https://h/v1//').chatUri.toString(), 'https://h/v1/chat/completions');
    expect(pc(' https://h/v1/chat/completions ').chatUri.toString(), 'https://h/v1/chat/completions');
  });

  test('every tool schema is a valid OpenAI function definition', () {
    final tools = <AgentTool>[WebSearchTool(), FetchUrlTool(), FileListTool(() => '/tmp'), ShellTool(() => '/tmp'), DateTimeTool()];
    for (final t in tools) {
      final s = t.schema;
      expect(s['type'], 'function');
      expect((s['function'] as Map)['name'], t.name);
      expect(((s['function'] as Map)['parameters'] as Map)['type'], 'object');
      expect(() => jsonEncode(s), returnsNormally);
    }
  });

  test('parseDdg extracts real URLs and skips ads', () {
    const html = '''
<div class="result results_links result--ad"><a class="result__a" href="https://ads.example">Ad</a></div>
<div class="result results_links"><h2><a class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Ffa.wikipedia.org%2Fwiki%2F%D8%AA%D9%87%D8%B1%D8%A7%D9%86&rut=x">تهران - ویکی‌پدیا</a></h2>
<a class="result__snippet">تهران پایتخت ایران است.</a></div>
<div class="result"><a class="result__a" href="https://example.com/b">B</a><div class="result__snippet">snippet b</div></div>''';
    final hits = parseDdg(html);
    expect(hits.length, 2);
    expect(hits[0].url, 'https://fa.wikipedia.org/wiki/تهران');
    expect(hits[0].title, 'تهران - ویکی‌پدیا');
    expect(hits[0].snippet, 'تهران پایتخت ایران است.');
    expect(hits[1].url, 'https://example.com/b');
  });

  test('parseDdgLite pairs links with snippets', () {
    const html = '''
<table><tr><td><a class="result-link" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Fexample.com%2Fa">A</a></td></tr>
<tr><td class="result-snippet">snippet a</td></tr>
<tr><td><a class="result-link" href="https://example.com/b">B</a></td></tr>
<tr><td class="result-snippet">snippet b</td></tr></table>''';
    final hits = parseDdgLite(html);
    expect(hits.length, 2);
    expect(hits[0].url, 'https://example.com/a');
    expect(hits[0].snippet, 'snippet a');
    expect(hits[1].title, 'B');
  });

  test('parseBing unwraps redirect links', () {
    const html = '''
<ol><li class="b_algo"><h2><a href="https://www.bing.com/ck/a?!&&p=x&u=a1aHR0cHM6Ly9leGFtcGxlLmNvbS9j&ntb=1">C</a></h2><div class="b_caption"><p>snippet c</p></div></li>
<li class="b_algo"><h2><a href="https://example.com/d">D</a></h2><p>snippet d</p></li></ol>''';
    final hits = parseBing(html);
    expect(hits.length, 2);
    expect(hits[0].url, 'https://example.com/c');
    expect(hits[0].snippet, 'snippet c');
    expect(hits[1].url, 'https://example.com/d');
  });

  test('readableText drops scripts and keeps structure', () {
    const html =
        '<html><head><title>T</title><script>evil()</script></head><body><nav>menu</nav>'
        '<article><h2>Head</h2><p>Para one.</p><ul><li>x</li><li>y</li></ul></article></body></html>';
    final t = readableText(html);
    expect(t, contains('# T'));
    expect(t, contains('## Head'));
    expect(t, contains('Para one.'));
    expect(t, contains('- x'));
    expect(t, isNot(contains('evil')));
    expect(t, isNot(contains('menu')));
  });

  test('safeJoin refuses paths outside the workspace', () {
    expect(safeJoin('/data/ws', 'a/b.txt'), '/data/ws/a/b.txt');
    expect(safeJoin('/data/ws', '/a.txt'), '/data/ws/a.txt');
    expect(() => safeJoin('/data/ws', '../etc/passwd'), throwsA(isA<ToolFailure>()));
    expect(() => safeJoin('/data/ws', 'a/../../x'), throwsA(isA<ToolFailure>()));
  });

  test('file tools round-trip inside the workspace', () async {
    final dir = Directory.systemTemp.createTempSync('ws').path;
    final c = CancelToken();
    await FileWriteTool(() => dir).run({'path': 'notes/a.md', 'content': 'سلام'}, c);
    expect(await FileReadTool(() => dir).run({'path': 'notes/a.md'}, c), 'سلام');
    expect(await FileListTool(() => dir).run({'path': 'notes'}, c), contains('a.md'));
  });

  test('shell tool runs a command and enforces the timeout', () async {
    final dir = Directory.systemTemp.createTempSync('sh').path;
    final c = CancelToken();
    final out = await ShellTool(() => dir).run({'command': 'echo hi'}, c);
    expect(out, contains('exit: 0'));
    expect(out, contains('hi'));
    final slow = await ShellTool(() => dir).run({'command': 'sleep 5', 'timeout_sec': 1}, c);
    expect(slow, contains('timeout'));
  });

  test('deny list matches package substrings, case-insensitive', () {
    expect(isDenied('com.google.android.gm', kDefaultDenyList), isTrue);
    expect(isDenied('ir.mellat.MobileBank', kDefaultDenyList), isTrue);
    expect(isDenied('com.google.android.apps.authenticator2', kDefaultDenyList), isTrue);
    expect(isDenied('io.metamask', kDefaultDenyList), isTrue);
    expect(isDenied('com.android.chrome', kDefaultDenyList), isFalse);
    expect(isDenied('org.telegram.messenger', kDefaultDenyList), isTrue); // messaging apps: one-time codes
    expect(isDenied('com.google.android.apps.messaging', kDefaultDenyList), isTrue);
    expect(isDenied('com.whatsapp', kDefaultDenyList), isTrue);
    expect(isDenied('', kDefaultDenyList), isFalse);
  });
}
