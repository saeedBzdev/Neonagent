/// `fetch_url`: guarded page fetch (no private networks, size cap).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../core/llm.dart';
import '../../core/net_guard.dart';
import '../tool.dart';
import 'keenable.dart';
import 'search_parsers.dart';
import 'web_common.dart';

class FetchUrlTool extends AgentTool {
  final http.Client Function() client;
  final Future<String?> Function(String id)? keyFor;
  final String Function()? proxyUrl;

  /// Settings → Web search → "Use the Neon proxy" (default on).
  final bool Function()? useProxy;

  /// Asks the user before reading a loopback / LAN / link-local address
  /// (the first URL or any redirect hop). Null = always refuse.
  final Future<bool> Function(Uri target, CancelToken cancel)? allowLocal;

  /// DNS lookup used by the guard (tests inject one).
  final HostLookup? lookup;

  FetchUrlTool({http.Client Function()? client, this.keyFor, this.proxyUrl, this.useProxy, this.allowLocal, this.lookup})
    : client = client ?? http.Client.new;

  static const maxRedirects = 5;

  /// Refuses [u] when it is local and the user does not allow it.
  Future<void> _guard(Uri u, Set<String> approved, CancelToken cancel) async {
    if (approved.contains(u.host)) return;
    if (!await isLocalHost(u.host, lookup: lookup)) return;
    final ok = allowLocal != null && await allowLocal!(u, cancel);
    if (!ok) {
      throw ToolFailure('blocked: ${u.host} is a local network address (loopback, LAN or link-local) and the user did not allow it');
    }
    approved.add(u.host);
  }
  @override
  String get name => 'fetch_url';
  @override
  String get description => 'Read a web page and return its main text as Markdown (truncated).';
  @override
  Map<String, dynamic> get parameters => obj({'url': str('http(s) URL'), 'max_chars': int_('default 8000')}, ['url']);

  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    final u = Uri.tryParse(argStr(args, 'url').trim());
    if (u == null || !(u.scheme == 'http' || u.scheme == 'https') || u.host.isEmpty) throw ToolFailure('only http(s) URLs');
    final max = argInt(args, 'max_chars', 8000).clamp(500, 30000);
    final approved = <String>{};
    await _guard(u, approved, cancel);
    // Local addresses and URLs with private-looking query/fragment go straight to the site.
    final direct = approved.contains(u.host) || hasSensitiveParts(u);
    final proxy = useProxy?.call() ?? true;
    final c = client();
    final offCancel = cancel.onCancel(c.close);
    final notes = <String>[];
    try {
      // 1-3: Keenable (proxy, own key, keyless) returns clean Markdown.
      String? key;
      try {
        key = (await keyFor?.call(kKeenableKeyId))?.trim();
      } catch (_) {}
      final body = jsonEncode({
        'urls': [u.toString()],
        'content': {'max_chars': max},
      });
      // Never sent to a remote reader: local addresses and private-looking URLs (direct GET only).
      for (final route in [
        if (!direct && proxy) KeenableRoute.proxy,
        if (!direct && key != null && key.isNotEmpty) KeenableRoute.key,
        if (!direct) KeenableRoute.public,
      ]) {
        if (cancel.isCancelled) break;
        try {
          final (uri, headers) = keenableRequest(route, 'fetch', key: key, proxyUrl: proxyUrl?.call());
          final res = await c.post(uri, headers: headers, body: body).timeout(const Duration(seconds: 25));
          final text = utf8.decode(res.bodyBytes, allowMalformed: true);
          if (res.statusCode != 200) {
            notes.add(keenableFailure(route, res.statusCode, text));
            continue;
          }
          String? why;
          final page = parseKeenableFetch(text, error: (e) => why = e);
          if (page == null) {
            notes.add('${route.name}: ${why ?? 'no page'}');
            // The page itself failed (404, blocked site…): a direct GET will say why.
            if (why != null && !why!.contains('rate') && !why!.contains('requires_api_key')) break;
            continue;
          }
          final title = page.title.isEmpty ? '' : '# ${page.title}\n\n';
          return clip('${page.url.isEmpty ? u : page.url}\n\n$title${page.content}', max);
        } on FormatException {
          notes.add('${route.name}: bad answer');
        } catch (e) {
          if (cancel.isCancelled) rethrow;
          notes.add('${route.name}: ${e is TimeoutException ? 'timeout' : 'unreachable'}');
        }
      }
      // 4: the page itself. Redirects are followed by hand so every hop is checked.
      var cur = u;
      http.StreamedResponse? res;
      for (var hop = 0; ; hop++) {
        final req = http.Request('GET', cur)
          ..followRedirects = false
          ..headers.addAll({...kBrowserHeaders, 'Accept': 'text/html,application/xhtml+xml,text/plain,application/json;q=0.9,*/*;q=0.8'});
        final r = await c.send(req).timeout(const Duration(seconds: 30));
        final loc = r.headers['location'];
        if (r.statusCode >= 300 && r.statusCode < 400 && loc != null && loc.isNotEmpty) {
          unawaited(r.stream.drain<void>().catchError((_) {}));
          if (hop >= maxRedirects) throw ToolFailure('too many redirects ($u)');
          final next = cur.resolve(loc);
          if (!(next.scheme == 'http' || next.scheme == 'https') || next.host.isEmpty) throw ToolFailure('redirect to an unsupported URL ($next)');
          await _guard(next, approved, cancel);
          cur = next;
          continue;
        }
        res = r;
        break;
      }
      final ct = res.headers['content-type'] ?? '';
      if (res.statusCode >= 400) {
        final reason = switch (res.statusCode) {
          403 || 429 => 'the site blocked the request',
          404 || 410 => 'page not found',
          >= 500 => 'the site had an error',
          _ => 'request refused',
        };
        unawaited(res.stream.drain<void>().catchError((_) {}));
        throw ToolFailure('HTTP ${res.statusCode}: $reason ($cur)');
      }
      if (ct.startsWith('image/') || ct.startsWith('video/') || ct.startsWith('audio/') || ct.contains('octet-stream') || ct.contains('zip')) {
        unawaited(res.stream.drain<void>().catchError((_) {}));
        throw ToolFailure('not a text page ($ct${res.contentLength != null ? ', ${res.contentLength} bytes' : ''})');
      }
      final (bytes, cut) = await readCapped(res.stream).timeout(const Duration(seconds: 60));
      final raw = decodeBody(bytes, ct);
      final text = ct.contains('html') || raw.trimLeft().startsWith('<') ? readableText(raw) : raw;
      if (isBlockedResponse(200, raw) && text.length < 400) throw ToolFailure('the site answered with a bot check ($u)');
      return clip('HTTP ${res.statusCode} $cur${cut ? ' (body cut at ${kMaxFetchBytes ~/ (1024 * 1024)} MB)' : ''}\n\n$text', max);
    } on TimeoutException {
      throw ToolFailure('timed out reading $u${notes.isEmpty ? '' : ' (${notes.join(', ')})'}');
    } on SocketException catch (e) {
      throw ToolFailure('could not reach ${u.host} (${e.osError?.message ?? e.message})');
    } on http.ClientException catch (e) {
      if (cancel.isCancelled) rethrow;
      throw ToolFailure('could not reach ${u.host} (${e.message})');
    } on HandshakeException {
      throw ToolFailure('secure connection to ${u.host} failed');
    } finally {
      offCancel();
      c.close();
    }
  }
}
