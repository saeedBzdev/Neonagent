/// Saves images a chat model returned inline into `workspace/images/`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../llm/wire_format.dart' show sniffImageMime;
import '../net_guard.dart';

/// Largest inline image kept (decoded or downloaded).
const kMaxInlineImageBytes = 10 * 1024 * 1024;

/// Most inline images kept from one reply.
const kMaxInlineImagesPerReply = 6;

/// Bytes of a `data:image/…;base64,…` URI, or null when it is not one.
List<int>? decodeImageDataUri(String uri) {
  if (!uri.startsWith('data:image/')) return null;
  final comma = uri.indexOf(',');
  if (comma < 0 || !uri.substring(0, comma).contains(';base64')) return null;
  try {
    return base64Decode(uri.substring(comma + 1).replaceAll(RegExp(r'\s'), ''));
  } catch (_) {
    return null;
  }
}

String _ext(List<int> b) => switch (sniffImageMime(b)) {
  'image/jpeg' => 'jpg',
  'image/webp' => 'webp',
  'image/gif' => 'gif',
  'image/png' => 'png',
  _ => '',
};

/// Writes each image in [refs] (data URIs, or https URLs downloaded with a
/// size cap; private-network hosts are refused) to `images/chat_<stamp>_<n>.<ext>`
/// under [workspace]. Returns the workspace-relative paths that were saved;
/// anything that is not a real image (by its bytes) is skipped.
Future<List<String>> saveInlineImages(
  List<String> refs,
  String workspace, {
  http.Client Function()? client,
  HostLookup? lookup,
  DateTime? now,
}) async {
  if (refs.isEmpty) return const [];
  final dir = Directory(p.join(workspace, 'images'));
  await dir.create(recursive: true);
  final stamp = (now ?? DateTime.now()).toIso8601String().replaceAll(RegExp(r'[^0-9]'), '').substring(0, 17);
  final out = <String>[];
  http.Client? c;
  try {
    for (final ref in refs.take(kMaxInlineImagesPerReply)) {
      List<int>? bytes = decodeImageDataUri(ref);
      if (bytes == null) {
        final u = Uri.tryParse(ref);
        if (u == null || u.scheme != 'https' || await isLocalHost(u.host, lookup: lookup)) continue;
        c ??= (client ?? http.Client.new)();
        try {
          final res = await c.send(http.Request('GET', u)..followRedirects = false).timeout(const Duration(seconds: 60));
          if (res.statusCode != 200) continue;
          final (b, cut) = await readCapped(res.stream, max: kMaxInlineImageBytes);
          if (cut) continue;
          bytes = b;
        } catch (_) {
          continue;
        }
      }
      if (bytes.length > kMaxInlineImageBytes) continue;
      final ext = _ext(bytes);
      if (ext.isEmpty) continue;
      final rel = 'images/chat_${stamp}_${out.length + 1}.$ext';
      await File(p.join(workspace, rel)).writeAsBytes(bytes);
      out.add(rel);
    }
  } finally {
    c?.close();
  }
  return out;
}
