import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../tools/tool.dart';
import 'llm.dart';
import 'models.dart';
import 'version.dart';
import 'net_guard.dart';

/// MCP (Model Context Protocol) client: remote servers over Streamable HTTP
/// (JSON-RPC POST, JSON or SSE answers, Mcp-Session-Id) with a fallback to
/// the legacy HTTP+SSE transport. Each server's tools become agent tools
/// named `mcp__<server>__<tool>`.

const kMcpProtocolVersion = '2025-06-18';
const kAppTitle = 'Neon Agent';

/// Secure-storage id of a server's token / API key.
String mcpSecretId(String serverId) => 'mcp:$serverId';

class McpServerConfig {
  final String id;
  String name;
  String url;
  bool enabled;

  /// Header that carries the token: `Authorization` (sent as `Bearer <token>`)
  /// or a custom one such as `X-API-Key`.
  String headerName;
  String? presetId;

  McpServerConfig({
    String? id,
    required this.name,
    required this.url,
    this.enabled = true,
    this.headerName = 'Authorization',
    this.presetId,
  }) : id = id ?? newId();

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'url': url,
    'enabled': enabled,
    'headerName': headerName,
    if (presetId != null) 'presetId': presetId,
  };

  factory McpServerConfig.fromJson(Map<String, dynamic> j) => McpServerConfig(
    id: j['id'] as String,
    name: j['name'] as String? ?? '',
    url: j['url'] as String? ?? '',
    enabled: j['enabled'] as bool? ?? true,
    headerName: j['headerName'] as String? ?? 'Authorization',
    presetId: j['presetId'] as String?,
  );

  bool get isKeenable => Uri.tryParse(url.trim())?.host == 'api.keenable.ai';
}

class McpPreset {
  final String id, name, url, headerName, docs;
  final bool keyOptional;
  const McpPreset(this.id, this.name, this.url, this.headerName, this.docs, {this.keyOptional = false});
}

/// One-tap servers in Settings → MCP servers.
const kMcpPresets = <McpPreset>[
  McpPreset('keenable', 'Keenable', 'https://api.keenable.ai/mcp', 'X-API-Key', 'https://keenable.ai', keyOptional: true),
];

/// Request headers for a server: auth (if a token is saved), and the app
/// title Keenable wants on keyless calls.
Map<String, String> mcpAuthHeaders(McpServerConfig s, String? token) {
  final h = <String, String>{};
  final t = token?.trim() ?? '';
  if (t.isNotEmpty) {
    final name = s.headerName.trim().isEmpty ? 'Authorization' : s.headerName.trim();
    h[name] = name.toLowerCase() == 'authorization' && !t.toLowerCase().startsWith('bearer ') && !t.toLowerCase().startsWith('basic ')
        ? 'Bearer $t'
        : t;
  }
  if (s.isKeenable) h['X-Keenable-Title'] = kAppTitle;
  return h;
}

class McpToolInfo {
  final String name;
  final String description;
  final Map<String, dynamic> inputSchema;
  const McpToolInfo(this.name, this.description, this.inputSchema);
}

/// SHA-256 over what the model is told about a tool (name, description,
/// input schema). A change after the user first saw it means the server
/// changed the tool ("rug pull"), so it is withheld until re-approved.
String toolFingerprint(McpToolInfo t) => sha256.convert(utf8.encode(jsonEncode([t.name, t.description, t.inputSchema]))).toString();

/// Base64 payload cap for MCP images (about 10 MB decoded).
const kMaxMcpBase64Chars = 14000000;

class McpError implements Exception {
  final String message;
  final int? status;
  McpError(this.message, {this.status});
  @override
  String toString() => message;
}

// ---------------------------------------------------------------- SSE

class SseEvent {
  final String event;
  final String data;
  const SseEvent(this.event, this.data);
}

/// Incremental `text/event-stream` parser: feed it decoded text chunks.
class SseParser {
  final _buf = StringBuffer();
  String _event = '';
  final _data = <String>[];

  List<SseEvent> add(String chunk) {
    _buf.write(chunk);
    final text = _buf.toString().replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lastNl = text.lastIndexOf('\n');
    if (lastNl < 0) return const [];
    final complete = text.substring(0, lastNl);
    _buf
      ..clear()
      ..write(text.substring(lastNl + 1));
    final out = <SseEvent>[];
    for (final line in complete.split('\n')) {
      if (line.isEmpty) {
        if (_data.isNotEmpty) out.add(SseEvent(_event.isEmpty ? 'message' : _event, _data.join('\n')));
        _event = '';
        _data.clear();
        continue;
      }
      if (line.startsWith(':')) continue;
      final i = line.indexOf(':');
      final field = i < 0 ? line : line.substring(0, i);
      var value = i < 0 ? '' : line.substring(i + 1);
      if (value.startsWith(' ')) value = value.substring(1);
      if (field == 'event') _event = value;
      if (field == 'data') _data.add(value);
    }
    return out;
  }

  /// Whatever is left when the stream ends.
  List<SseEvent> close() {
    final out = add('\n\n');
    return out;
  }
}

// ---------------------------------------------------------------- client

/// A connection to one MCP server.
class McpClient {
  final McpServerConfig config;
  final http.Client Function() clientFactory;
  final Future<String?> Function() token;
  final Duration timeout;

  McpClient({required this.config, http.Client Function()? clientFactory, required this.token, this.timeout = const Duration(seconds: 30)})
    : clientFactory = clientFactory ?? http.Client.new;

  String? sessionId;
  String transport = 'streamable'; // streamable | sse
  String serverName = '';
  int _nextId = 1;

  // Legacy SSE transport.
  http.Client? _sseClient;
  StreamSubscription<String>? _sseSub;
  Uri? _ssePost;
  final Map<int, Completer<Map<String, dynamic>>> _pending = {};

  Uri get _url => Uri.parse(config.url.trim());

  Future<Map<String, String>> _headers() async => {
    'Content-Type': 'application/json',
    'Accept': 'application/json, text/event-stream',
    'User-Agent': 'NeonAgent/$kAppVersion',
    'Mcp-Session-Id': ?sessionId,
    if (serverName.isNotEmpty) 'MCP-Protocol-Version': kMcpProtocolVersion,
    ...mcpAuthHeaders(config, await token()),
  };

  /// initialize → notifications/initialized → tools/list (all pages).
  Future<List<McpToolInfo>> connect() async {
    close();
    final why = insecureEndpointReason(_url);
    if (why != null) throw McpError(why);
    sessionId = null;
    serverName = '';
    transport = 'streamable';
    Map<String, dynamic> init;
    try {
      init = await _request('initialize', _initParams);
    } on McpError catch (e) {
      // 4xx other than auth: probably an old HTTP+SSE server.
      if (e.status != null && const {400, 404, 405, 406}.contains(e.status)) {
        await _openSse();
        init = await _request('initialize', _initParams);
      } else {
        rethrow;
      }
    }
    final info = init['serverInfo'];
    serverName = info is Map ? (info['title'] ?? info['name'] ?? '').toString() : '';
    if (serverName.isEmpty) serverName = config.name;
    await _notify('notifications/initialized');
    return listTools();
  }

  static const _initParams = {
    'protocolVersion': kMcpProtocolVersion,
    'capabilities': <String, dynamic>{},
    'clientInfo': {'name': 'neon-agent', 'title': kAppTitle, 'version': kAppVersion},
  };

  Future<List<McpToolInfo>> listTools() async {
    final out = <McpToolInfo>[];
    String? cursor;
    for (var page = 0; page < 20; page++) {
      final r = await _request('tools/list', {'cursor': ?cursor});
      for (final t in (r['tools'] as List? ?? const [])) {
        if (t is! Map) continue;
        final schema = t['inputSchema'];
        out.add(
          McpToolInfo(
            t['name']?.toString() ?? '',
            (t['description'] ?? t['title'] ?? '').toString(),
            schema is Map ? Map<String, dynamic>.from(schema) : <String, dynamic>{'type': 'object', 'properties': {}},
          ),
        );
      }
      cursor = r['nextCursor']?.toString();
      if (cursor == null || cursor.isEmpty) break;
    }
    return out.where((t) => t.name.isNotEmpty).toList();
  }

  /// tools/call; returns the raw result object.
  Future<Map<String, dynamic>> callTool(String name, Map<String, dynamic> args, {CancelToken? cancel}) =>
      _request('tools/call', {'name': name, 'arguments': args}, cancel: cancel, retrySession: true);

  Future<void> _notify(String method) async {
    final body = jsonEncode({'jsonrpc': '2.0', 'method': method});
    if (transport == 'sse') {
      final c = clientFactory();
      try {
        await c.post(_ssePost!, headers: await _headers(), body: body).timeout(timeout);
      } catch (_) {
      } finally {
        c.close();
      }
      return;
    }
    final c = clientFactory();
    try {
      await c.post(_url, headers: await _headers(), body: body).timeout(timeout);
    } catch (_) {
      // A notification has no answer worth failing over.
    } finally {
      c.close();
    }
  }

  Future<Map<String, dynamic>> _request(
    String method,
    Map<String, dynamic> params, {
    CancelToken? cancel,
    bool retrySession = false,
  }) async {
    final id = _nextId++;
    final body = jsonEncode({'jsonrpc': '2.0', 'id': id, 'method': method, 'params': params});
    if (transport == 'sse') return _requestSse(id, body, cancel);
    final c = clientFactory();
    cancel?.onCancel(c.close);
    try {
      final req = http.Request('POST', _url)
        ..headers.addAll(await _headers())
        ..body = body;
      final res = await c.send(req).timeout(timeout);
      final sid = res.headers['mcp-session-id'];
      if (sid != null && sid.isNotEmpty) sessionId = sid;
      if (res.statusCode == 404 && sessionId != null && retrySession) {
        // Session expired on the server: start a new one once.
        await res.stream.drain<void>();
        c.close();
        await connect();
        return await _request(method, params, cancel: cancel);
      }
      final ct = res.headers['content-type'] ?? '';
      if (res.statusCode < 200 || res.statusCode >= 300) {
        final text = await res.stream.bytesToString().timeout(timeout);
        throw McpError(_httpError(res.statusCode, text), status: res.statusCode);
      }
      if (ct.contains('text/event-stream')) {
        final parser = SseParser();
        await for (final chunk in res.stream.transform(utf8.decoder).timeout(timeout)) {
          for (final e in parser.add(chunk)) {
            final m = _matching(e.data, id);
            if (m != null) return _resultOf(m);
          }
        }
        for (final e in parser.close()) {
          final m = _matching(e.data, id);
          if (m != null) return _resultOf(m);
        }
        throw McpError('the server closed the stream without an answer');
      }
      final text = await res.stream.bytesToString().timeout(timeout);
      final m = _matching(text, id);
      if (m == null) throw McpError('unexpected answer from the server');
      return _resultOf(m);
    } on TimeoutException {
      throw McpError('timed out');
    } on SocketException catch (e) {
      throw McpError('network unreachable (${e.osError?.message ?? e.message})');
    } on http.ClientException catch (e) {
      if (cancel?.isCancelled ?? false) throw CancelledException();
      throw McpError('network error: ${e.message}');
    } finally {
      c.close();
    }
  }

  static String _httpError(int status, String body) {
    final msg = apiErrorText(body);
    return switch (status) {
      401 || 403 => 'HTTP $status: not authorized — check the token ($msg)',
      _ => 'HTTP $status: $msg',
    };
  }

  /// The JSON-RPC response with [id] in [text] (an object or a batch), or null.
  static Map<String, dynamic>? _matching(String text, int id) {
    dynamic j;
    try {
      j = jsonDecode(text);
    } catch (_) {
      return null;
    }
    final list = j is List ? j : [j];
    for (final e in list) {
      if (e is Map && e['id'] == id && (e.containsKey('result') || e.containsKey('error'))) return Map<String, dynamic>.from(e);
    }
    return null;
  }

  static Map<String, dynamic> _resultOf(Map<String, dynamic> m) {
    final err = m['error'];
    if (err is Map) throw McpError('${err['message'] ?? 'error'}${err['code'] != null ? ' (${err['code']})' : ''}');
    final r = m['result'];
    return r is Map ? Map<String, dynamic>.from(r) : <String, dynamic>{};
  }

  // Legacy HTTP+SSE: GET opens the stream, its first `endpoint` event names
  // the URL to POST to, and answers arrive as `message` events. The
  // transport flag is flipped only once the endpoint is known, so a request
  // that races the reconnect cannot hit a null POST URL.
  Future<void> _openSse() async {
    final c = clientFactory();
    _sseClient = c;
    final req = http.Request('GET', _url)..headers.addAll({'Accept': 'text/event-stream', ...mcpAuthHeaders(config, await token())});
    late final http.StreamedResponse res;
    try {
      res = await c.send(req).timeout(timeout);
    } on TimeoutException {
      c.close();
      _sseClient = null;
      throw McpError('timed out');
    } catch (_) {
      c.close();
      _sseClient = null;
      rethrow;
    }
    if (res.statusCode != 200) {
      c.close();
      _sseClient = null;
      throw McpError('HTTP ${res.statusCode}: not an MCP server', status: res.statusCode);
    }
    final endpoint = Completer<Uri>();
    final parser = SseParser();
    _sseSub = res.stream
        .transform(utf8.decoder)
        .listen(
          (chunk) {
            for (final e in parser.add(chunk)) {
              if (e.event == 'endpoint' && !endpoint.isCompleted) {
                final ep = sseEndpointFor(_url, e.data);
                if (ep == null) {
                  endpoint.completeError(McpError('the server named a POST endpoint on another origin; refused'));
                } else {
                  endpoint.complete(ep);
                }
              } else if (e.event == 'message') {
                try {
                  final j = jsonDecode(e.data);
                  final id = j is Map ? j['id'] : null;
                  if (id is int) _pending.remove(id)?.complete(Map<String, dynamic>.from(j as Map));
                } catch (_) {}
              }
            }
          },
          onError: (Object e) {
            if (!endpoint.isCompleted) endpoint.completeError(McpError('stream error: $e'));
            _failPending('stream error: $e');
          },
          onDone: () {
            if (!endpoint.isCompleted) endpoint.completeError(McpError('the server closed the stream'));
            _failPending('the server closed the stream');
          },
        );
    try {
      _ssePost = await endpoint.future.timeout(timeout, onTimeout: () => throw McpError('no endpoint from the SSE server'));
    } catch (e) {
      // The stream is of no use without the endpoint: release it.
      close();
      rethrow;
    }
    transport = 'sse';
  }

  /// The legacy-SSE POST endpoint named by the server, or null when it is on
  /// another origin (scheme, host or port), which would leak the token.
  static Uri? sseEndpointFor(Uri base, String data) {
    final Uri ep;
    try {
      ep = base.resolve(data.trim());
    } catch (_) {
      return null;
    }
    if (ep.scheme != base.scheme || ep.host.toLowerCase() != base.host.toLowerCase() || ep.port != base.port) return null;
    return ep;
  }

  void _failPending(String why) {
    for (final c in _pending.values) {
      if (!c.isCompleted) c.completeError(McpError(why));
    }
    _pending.clear();
  }

  Future<Map<String, dynamic>> _requestSse(int id, String body, CancelToken? cancel) async {
    final post = _ssePost;
    if (post == null) throw McpError('the SSE stream is not open');
    final done = Completer<Map<String, dynamic>>();
    _pending[id] = done;
    final c = clientFactory();
    try {
      final res = await c.post(post, headers: await _headers(), body: body).timeout(timeout);
      if (res.statusCode >= 300) throw McpError(_httpError(res.statusCode, res.body), status: res.statusCode);
      // Some servers answer inline instead of on the stream.
      final inline = _matching(res.body, id);
      if (inline != null) {
        _pending.remove(id);
        return _resultOf(inline);
      }
    } on TimeoutException {
      _pending.remove(id);
      throw McpError('timed out');
    } finally {
      c.close();
    }
    cancel?.onCancel(() {
      if (!done.isCompleted) done.completeError(CancelledException());
    });
    try {
      final m = await done.future.timeout(timeout);
      return _resultOf(m);
    } on TimeoutException {
      // Drop the pending entry so a later stream event cannot revive it.
      _pending.remove(id);
      throw McpError('timed out');
    }
  }

  void close() {
    _sseSub?.cancel();
    _sseSub = null;
    _sseClient?.close();
    _sseClient = null;
    _failPending('closed');
  }
}

// ---------------------------------------------------------------- tools

/// `mcp__<server>__<tool>` with only [a-zA-Z0-9_-] and at most 64 characters
/// (the OpenAI function-name limit).
String mcpToolName(String server, String tool) {
  String clean(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_').replaceAll(RegExp(r'_+'), '_').replaceAll(RegExp(r'^_|_$'), '');
  var sv = clean(server.toLowerCase());
  if (sv.isEmpty) sv = 'server';
  if (sv.length > 20) sv = sv.substring(0, 20);
  var t = clean(tool);
  if (t.isEmpty) t = 'tool';
  final name = 'mcp__${sv}__$t';
  if (name.length <= 64) return name;
  final h = (tool.hashCode & 0xffff).toRadixString(36);
  return '${name.substring(0, 64 - h.length - 1)}_$h';
}

/// (server, tool) parts of an `mcp__` name for display, or null.
(String, String)? splitMcpName(String name) {
  if (!name.startsWith('mcp__')) return null;
  final rest = name.substring(5);
  final i = rest.indexOf('__');
  if (i < 0) return null;
  return (rest.substring(0, i), rest.substring(i + 2));
}

/// Turns a tools/call result into the text the model reads. Images are saved
/// in the workspace (`mcp/`) and listed as `image: <path>` lines so the chat
/// shows them.
Future<String> mcpResultText(Map<String, dynamic> r, {String? workspace}) async {
  final out = <String>[];
  final content = r['content'];
  if (content is List) {
    for (final c in content) {
      if (c is! Map) continue;
      switch (c['type']) {
        case 'text':
          out.add(c['text']?.toString() ?? '');
        case 'image':
          final data = c['data']?.toString() ?? '';
          final mime = c['mimeType']?.toString() ?? 'image/png';
          if (workspace == null || data.isEmpty) {
            out.add('[image: $mime]');
            continue;
          }
          if (data.length > kMaxMcpBase64Chars) {
            out.add('[image too large: $mime]');
            continue;
          }
          try {
            final ext = switch (mime) {
              'image/jpeg' => 'jpg',
              'image/webp' => 'webp',
              'image/gif' => 'gif',
              _ => 'png',
            };
            final rel = p.join('mcp', '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}.$ext');
            final f = File(p.join(workspace, rel));
            await f.parent.create(recursive: true);
            await f.writeAsBytes(base64Decode(data));
            out.add('image: $rel');
          } catch (_) {
            out.add('[image could not be saved]');
          }
        case 'resource':
          final res = c['resource'];
          if (res is Map) {
            if (res['text'] != null) {
              out.add('${res['uri'] ?? ''}\n${res['text']}'.trim());
            } else {
              out.add('[resource ${res['uri'] ?? ''} (${res['mimeType'] ?? 'binary'})]');
            }
          }
        case 'resource_link':
          out.add('[${c['name'] ?? 'link'}](${c['uri'] ?? ''})');
        case 'audio':
          out.add('[audio: ${c['mimeType'] ?? ''}]');
      }
    }
  }
  if (out.isEmpty && r['structuredContent'] != null) out.add(jsonEncode(r['structuredContent']));
  final text = out.join('\n\n').trim();
  if (r['isError'] == true) throw ToolFailure(text.isEmpty ? 'the MCP tool reported an error' : clip(text, 2000));
  return text.isEmpty ? '(no content)' : text;
}

/// One MCP tool offered to the model.
class McpAgentTool extends AgentTool {
  final McpServerConfig server;
  final McpToolInfo info;
  final McpClient client;
  final String? Function() workspace;
  McpAgentTool({required this.server, required this.info, required this.client, required this.workspace});

  @override
  String get name => mcpToolName(server.name, info.name);
  @override
  String get group => 'mcp';
  @override
  String get description {
    final d = info.description.trim();
    final s = '[MCP · ${server.name}] ${d.isEmpty ? info.name : d}';
    return s.length > 1000 ? '${s.substring(0, 1000)}…' : s;
  }

  @override
  Map<String, dynamic> get parameters {
    final s = Map<String, dynamic>.from(info.inputSchema);
    s['type'] = 'object';
    s.putIfAbsent('properties', () => <String, dynamic>{});
    s.remove(r'$schema');
    return s;
  }

  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    try {
      final r = await client.callTool(info.name, args, cancel: cancel);
      return clip(await mcpResultText(r, workspace: workspace()), 20000);
    } on McpError catch (e) {
      throw ToolFailure('MCP ${server.name}: ${e.message}');
    }
  }
}

// ---------------------------------------------------------------- manager

enum McpState { off, connecting, connected, error }

class _InFlight {
  final String url;
  final Future<void> future;
  _InFlight(this.url, this.future);
}

class McpStatus {
  McpState state = McpState.off;
  String? error;
  List<McpToolInfo> tools = const [];
  DateTime? at;
}

/// Tools of the built-in web tools that a Keenable MCP server would repeat.
const kKeenableDuplicates = {'search_web_pages': 'web_search', 'fetch_page_content': 'fetch_url'};

/// Keeps one client per enabled server and their tool lists.
class McpManager {
  final List<McpServerConfig> Function() servers;
  final Future<String?> Function(String id) secretFor;
  final http.Client Function()? clientFactory;
  final String? Function() workspace;
  void Function()? onChange;

  /// Approved tool fingerprints by agent tool name (kept in settings).
  final Map<String, String> Function() pins;

  /// Saves [pins] after they change.
  final Future<void> Function()? savePins;

  McpManager({required this.servers, required this.secretFor, this.clientFactory, required this.workspace, Map<String, String> Function()? pins, this.savePins})
    : pins = pins ?? (() => _noPins);

  static final Map<String, String> _noPins = {};

  /// Tool names whose definition changed since the user approved it, per server.
  final Map<String, Set<String>> _changed = {};

  /// Tools of [serverId] withheld because their definition changed.
  Set<String> changedTools(String serverId) => _changed[serverId] ?? const {};

  /// The user re-approved the current definitions of [serverId]'s tools.
  Future<void> trustChanges(McpServerConfig s) async {
    final pinMap = pins();
    for (final t in statusOf(s.id).tools) {
      pinMap[mcpToolName(s.name, t.name)] = toolFingerprint(t);
    }
    _changed.remove(s.id);
    await savePins?.call();
    onChange?.call();
  }

  /// First sight pins a tool (trust on first use); a different fingerprint later marks it changed.
  Future<void> _checkPins(McpServerConfig s, List<McpToolInfo> tools) async {
    final pinMap = pins();
    final changed = <String>{};
    var dirty = false;
    for (final t in tools) {
      final name = mcpToolName(s.name, t.name);
      final fp = toolFingerprint(t);
      final old = pinMap[name];
      if (old == null) {
        pinMap[name] = fp;
        dirty = true;
      } else if (old != fp) {
        changed.add(t.name);
      }
    }
    if (changed.isEmpty) {
      _changed.remove(s.id);
    } else {
      _changed[s.id] = changed;
    }
    if (dirty) await savePins?.call();
  }

  final Map<String, McpClient> _clients = {};
  final Map<String, McpStatus> _status = {};

  /// A connect attempt in progress, with the URL it was started for.
  final Map<String, _InFlight> _inFlight = {};

  McpStatus statusOf(String id) => _status.putIfAbsent(id, McpStatus.new);

  McpClient _clientFor(McpServerConfig s) {
    final old = _clients[s.id];
    if (old != null && old.config == s && old.config.url == s.url) return old;
    old?.close();
    return _clients[s.id] = McpClient(config: s, clientFactory: clientFactory, token: () => secretFor(mcpSecretId(s.id)));
  }

  /// Connects [s] now (Settings "Test" and after an edit). Returns null on success, else the error.
  /// In-flight connects are shared per id+URL, so editing the URL during a
  /// connect never reuses the old server's future.
  Future<String?> connect(McpServerConfig s) {
    final existing = _inFlight[s.id];
    if (existing != null && existing.url == s.url.trim()) {
      return existing.future.then((_) => statusOf(s.id).state == McpState.connected ? null : statusOf(s.id).error);
    }
    final f = _connect(s);
    final entry = _InFlight(s.url.trim(), f);
    _inFlight[s.id] = entry;
    f.whenComplete(() {
      // A newer in-flight connect for this id (e.g. after a URL edit) wins.
      if (identical(_inFlight[s.id], entry)) _inFlight.remove(s.id);
    });
    return f.then((_) => statusOf(s.id).state == McpState.connected ? null : statusOf(s.id).error);
  }

  Future<void> _connect(McpServerConfig s) async {
    final st = statusOf(s.id)
      ..state = McpState.connecting
      ..error = null;
    onChange?.call();
    try {
      final c = _clientFor(s);
      st.tools = await c.connect();
      await _checkPins(s, st.tools);
      st.state = McpState.connected;
    } catch (e) {
      st
        ..state = McpState.error
        ..error = e.toString()
        ..tools = const [];
    }
    st.at = DateTime.now();
    onChange?.call();
  }

  /// Before a run: starts every enabled server that is not connected yet
  /// (a failed one is retried after a minute). Servers never connected
  /// before are awaited, at most [timeout], so their tools are ready for
  /// the run; a re-connect of a server that already failed once runs in the
  /// background — waiting for it delayed the first token of every turn
  /// while its tools cannot join this run anyway.
  Future<void> ensureConnected({Duration timeout = const Duration(seconds: 8)}) async {
    final todo = <Future<void>>[];
    for (final s in servers().where((s) => s.enabled && s.url.trim().isNotEmpty)) {
      final st = statusOf(s.id);
      final stale = st.state == McpState.error && (st.at == null || DateTime.now().difference(st.at!) > const Duration(minutes: 1));
      if (st.state == McpState.off) {
        todo.add(connect(s));
      } else if (stale) {
        unawaited(connect(s));
      }
    }
    if (todo.isEmpty) return;
    try {
      await Future.wait(todo).timeout(timeout);
    } catch (_) {}
  }

  void forget(String id) {
    _clients.remove(id)?.close();
    _status.remove(id);
    onChange?.call();
  }

  /// Drops every client and status (used by tests to reset between cases).
  void resetForTests() {
    for (final id in _clients.keys.toList()) {
      forget(id);
    }
    _status.clear();
  }

  void disconnect(String id) {
    _clients.remove(id)?.close();
    statusOf(id)
      ..state = McpState.off
      ..tools = const []
      ..error = null;
    onChange?.call();
  }

  /// Agent tools for every connected, enabled server. [builtIn] names the
  /// app's own tools in use: a Keenable server's search/fetch tools are left
  /// out when web_search / fetch_url are on, and no name is offered twice.
  List<AgentTool> tools({Set<String> builtIn = const {}}) {
    final out = <AgentTool>[];
    final names = {...builtIn};
    for (final s in servers().where((s) => s.enabled)) {
      final st = statusOf(s.id);
      final c = _clients[s.id];
      if (st.state != McpState.connected || c == null) continue;
      final changed = changedTools(s.id);
      for (final t in st.tools) {
        if (changed.contains(t.name)) continue; // changed since approved: withheld until re-approved
        final dup = kKeenableDuplicates[t.name];
        if (s.isKeenable && dup != null && builtIn.contains(dup)) continue;
        final tool = McpAgentTool(server: s, info: t, client: c, workspace: workspace);
        if (!names.add(tool.name)) continue;
        out.add(tool);
      }
    }
    return out;
  }

  /// Tools a server offers to the agent after de-duplication (for the settings count).
  int offeredCount(McpServerConfig s, {Set<String> builtIn = const {}}) {
    final st = statusOf(s.id);
    if (st.state != McpState.connected) return 0;
    final changed = changedTools(s.id);
    return st.tools.where((t) => !changed.contains(t.name) && !(s.isKeenable && builtIn.contains(kKeenableDuplicates[t.name]))).length;
  }
}
