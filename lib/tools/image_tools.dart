import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../core/llm.dart';
import '../core/models.dart';
import '../core/net_guard.dart';
import 'tool.dart';

/// One image from an OpenAI-style `/images/generations` response: either
/// inline bytes (`b64_json`) or a URL to download.
class GeneratedImage {
  final List<int>? bytes;
  final String? url;
  final String? revisedPrompt;
  const GeneratedImage({this.bytes, this.url, this.revisedPrompt});
}

/// Parses `{"data": [{"b64_json": …} | {"url": …}]}`. Data URLs in `url`
/// are decoded in place. Throws [ToolFailure] on an error body or no images.
List<GeneratedImage> parseImagesResponse(Map<String, dynamic> j) {
  final data = j['data'];
  if (data is! List) {
    final e = j['error'];
    if (e is Map && e['message'] is String) throw ToolFailure(e['message'] as String);
    if (e is String) throw ToolFailure(e);
    throw ToolFailure('unexpected response from the image API');
  }
  final out = <GeneratedImage>[];
  for (final item in data) {
    if (item is! Map) continue;
    final rp = item['revised_prompt'] is String ? item['revised_prompt'] as String : null;
    final b64 = item['b64_json'];
    final url = item['url'];
    if (b64 is String && b64.isNotEmpty) {
      out.add(GeneratedImage(bytes: base64Decode(b64.replaceAll(RegExp(r'\s'), '')), revisedPrompt: rp));
    } else if (url is String && url.startsWith('data:')) {
      final comma = url.indexOf(',');
      if (comma > 0) out.add(GeneratedImage(bytes: base64Decode(url.substring(comma + 1)), revisedPrompt: rp));
    } else if (url is String && url.isNotEmpty) {
      out.add(GeneratedImage(url: url, revisedPrompt: rp));
    }
  }
  if (out.isEmpty) throw ToolFailure('the image API returned no images');
  return out;
}

/// File extension for image bytes (png when unknown).
String imageExtension(List<int> bytes) => switch (sniffImageMime(bytes)) {
  'image/jpeg' => 'jpg',
  'image/webp' => 'webp',
  'image/gif' => 'gif',
  _ => 'png',
};

/// Workspace paths of images listed in a generate_image result.
List<String> imagePathsIn(String? result) {
  if (result == null) return const [];
  return [for (final m in RegExp(r'^image: (\S+)$', multiLine: true).allMatches(result)) m.group(1)!];
}

typedef ImageGenConfig = ({ProviderConfig provider, String model});

/// Generates images with the provider + model chosen in Settings → Image
/// generation (OpenAI-compatible `/images/generations`) and saves them in
/// `workspace/images/`.
class GenerateImageTool extends AgentTool {
  final ImageGenConfig? Function() config;
  final Future<String?> Function(String providerId) keyFor;
  final String Function() root;
  final http.Client Function() clientFactory;
  final Duration timeout;

  GenerateImageTool({
    required this.config,
    required this.keyFor,
    required this.root,
    http.Client Function()? client,
    this.timeout = const Duration(seconds: 180),
    this.seed,
  }) : clientFactory = client ?? http.Client.new;

  /// Random seed for the free service (tests inject a fixed one).
  final int Function()? seed;

  @override
  String get name => kGenerateImageTool;

  bool get _free => config()?.provider.presetId == kNeonFreeImageId;

  @override
  String get description => _free
      ? 'Generate an image from a text prompt with the free public image service (Neon Free, at most 768 px, one image every '
            '45 seconds). Prompts and images may be cached publicly by that service: never put personal or private details in '
            'the prompt. The image is saved in the workspace (images/) and shown to the user in the chat automatically. '
            'Only use it when the user asks for an image.'
      : 'Generate an image from a text prompt with the image model the user chose in Settings. '
            'The image is saved in the workspace (images/) and shown to the user in the chat automatically. '
            'It costs the user money: only use it when the user asks for an image.';
  @override
  Map<String, dynamic> get parameters => obj(
    {
      'prompt': str('detailed description of the image, in English for best results'),
      'size': str('WIDTHxHEIGHT, e.g. 1024x1024 (default), 1024x1536, 1536x1024'),
      'n': int_('number of images, default 1 (max 4)'),
    },
    ['prompt'],
  );

  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    final cfg = config();
    if (cfg == null) {
      throw ToolFailure('image generation is not set up; ask the user to pick a provider and model in Settings → Image generation');
    }
    final prompt = argStr(args, 'prompt').trim();
    if (prompt.isEmpty) throw ToolFailure('empty prompt');
    var size = argStr(args, 'size', def: '1024x1024').trim().toLowerCase();
    if (size.isEmpty) size = '1024x1024';
    if (size != 'auto' && !RegExp(r'^\d{3,4}x\d{3,4}$').hasMatch(size)) throw ToolFailure('size must look like 1024x1024');
    final n = argInt(args, 'n', 1).clamp(1, 4);
    if (cfg.provider.presetId == kNeonFreeImageId) return _runFree(prompt, size, cancel);
    final insecure = insecureEndpointReason(cfg.provider.imagesUri);
    if (insecure != null) throw ToolFailure(insecure);
    final rawKey = await keyFor(cfg.provider.id);
    final key = rawKey == null ? null : cleanConfigText(rawKey);
    final model = cleanConfigText(cfg.model);
    final client = clientFactory();
    final offCancel = cancel.onCancel(client.close);
    try {
      final headers = {'Content-Type': 'application/json', if (key != null && key.isNotEmpty) 'Authorization': 'Bearer $key'};
      final http.Response res;
      try {
        res = await client
            .post(
              cfg.provider.imagesUri,
              headers: headers,
              body: jsonEncode({
                'model': model,
                'prompt': prompt,
                'n': n,
                'size': size,
                // Gemini's OpenAI-compatible images endpoint returns inline bytes when asked.
                if (cfg.provider.isGemini) 'response_format': 'b64_json',
              }),
            )
            .timeout(timeout);
      } on TimeoutException {
        throw ToolFailure('timeout');
      } on http.ClientException catch (e) {
        if (cancel.isCancelled) throw CancelledException();
        throw ToolFailure('network: ${e.message}');
      } on SocketException catch (e) {
        throw ToolFailure('network: ${e.message}');
      }
      if (res.statusCode != 200) throw ToolFailure('HTTP ${res.statusCode}: ${apiErrorText(res.body)}');
      final Object? body;
      try {
        body = jsonDecode(res.body);
      } catch (_) {
        throw ToolFailure('the image API did not return JSON');
      }
      final err = body is Map && body['data'] is List ? null : errorFromJson(body);
      if (err != null) throw ToolFailure(err.text);
      if (body is! Map) throw ToolFailure('unexpected response from the image API');
      final images = parseImagesResponse(Map<String, dynamic>.from(body));
      final dir = Directory(p.join(root(), 'images'));
      await dir.create(recursive: true);
      final stamp = DateTime.now().toIso8601String().replaceAll(RegExp(r'[^0-9]'), '').substring(0, 17);
      final lines = <String>[];
      String? revised;
      for (var i = 0; i < images.length; i++) {
        if (cancel.isCancelled) throw CancelledException();
        var bytes = images[i].bytes;
        if (bytes == null) {
          final r = await client.get(Uri.parse(images[i].url!)).timeout(timeout);
          if (r.statusCode != 200) throw ToolFailure('could not download the image (HTTP ${r.statusCode})');
          bytes = r.bodyBytes;
        }
        final rel = 'images/img_${stamp}_${i + 1}.${imageExtension(bytes)}';
        await File(p.join(root(), rel)).writeAsBytes(bytes);
        lines.add('image: $rel');
        revised ??= images[i].revisedPrompt;
      }
      return [
        'Generated ${lines.length} image(s) with $model, saved in the workspace:',
        ...lines,
        if (revised != null) 'revised prompt: $revised',
        'The image is already shown to the user in the chat; do not embed it again.',
      ].join('\n');
    } finally {
      offCancel();
      client.close();
    }
  }

  /// Neon Free: one keyless GET to the public image service (no key, no
  /// account; the prompt is in the URL and may be cached publicly).
  Future<String> _runFree(String prompt, String size, CancelToken cancel) async {
    final uri = neonFreeImageUri(prompt, size, seed: seed?.call() ?? DateTime.now().millisecondsSinceEpoch % 1000000);
    final client = clientFactory();
    final offCancel = cancel.onCancel(client.close);
    try {
      final http.Response res;
      try {
        res = await client.get(uri, headers: {'Accept': 'image/*'}).timeout(timeout);
      } on TimeoutException {
        throw ToolFailure('timeout');
      } on http.ClientException catch (e) {
        if (cancel.isCancelled) throw CancelledException();
        throw ToolFailure('network: ${e.message}');
      } on SocketException catch (e) {
        throw ToolFailure('network: ${e.message}');
      }
      final kind = neonFreeErrorKind(res.statusCode, '');
      if (kind == kFreeLimitError) {
        final wait = neonFreeRetrySeconds(res.headers['retry-after'], res.body);
        throw ToolFailure('the free image service allows one image every $kNeonFreeIntervalSeconds seconds; try again in $wait s');
      }
      if (res.statusCode != 200) throw ToolFailure('HTTP ${res.statusCode}: ${apiErrorText(res.body)}');
      final bytes = res.bodyBytes;
      if (sniffImageMime(bytes) == null) throw ToolFailure('the free image service did not return an image');
      final dir = Directory(p.join(root(), 'images'));
      await dir.create(recursive: true);
      final stamp = DateTime.now().toIso8601String().replaceAll(RegExp(r'[^0-9]'), '').substring(0, 17);
      final rel = 'images/img_${stamp}_1.${imageExtension(bytes)}';
      await File(p.join(root(), rel)).writeAsBytes(bytes);
      final (w, h) = neonFreeImageSize(size);
      return [
        'Generated 1 image (${w}x$h) with the free image service (Neon Free), saved in the workspace:',
        'image: $rel',
        'The image is already shown to the user in the chat; do not embed it again.',
      ].join('\n');
    } finally {
      offCancel();
      client.close();
    }
  }
}
