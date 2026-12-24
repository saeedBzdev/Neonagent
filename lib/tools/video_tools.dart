import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../core/llm.dart';
import '../core/models.dart';
import '../core/net_guard.dart';
import 'tool.dart';

typedef VideoGenConfig = ({ProviderConfig provider, String model, String seconds, String size});

/// Largest video kept (download is cut and refused beyond it).
const kMaxVideoBytes = 200 * 1024 * 1024;

/// `<base>/videos` of an OpenAI-style provider (a pasted chat URL has its tail stripped).
Uri videosUri(ProviderConfig pc) {
  var b = pc.modelsUri.toString();
  b = b.substring(0, b.length - '/models'.length);
  return Uri.parse('$b/videos');
}

/// A render job's state as the `/videos` API reports it.
typedef VideoJob = ({String id, String status, int? progress, String? error});

/// Reads `{id, status, progress, error}` from a `/videos` job body.
VideoJob parseVideoJob(Object? j) {
  if (j is! Map) throw ToolFailure('unexpected response from the video API');
  final err = j['error'];
  final id = j['id'];
  if (id is! String || id.isEmpty) {
    final e = errorFromJson(j);
    throw ToolFailure(e?.text ?? 'the video API returned no job id');
  }
  final msg = err is Map ? (err['message'] ?? err['code'])?.toString() : (err is String ? err : null);
  return (id: id, status: (j['status'] ?? 'queued').toString(), progress: (j['progress'] as num?)?.toInt(), error: msg);
}

/// Generates a short video with the provider + model chosen in Settings →
/// Video generation, through the OpenAI-style asynchronous Videos API:
/// `POST /videos` → poll `GET /videos/{id}` → `GET /videos/{id}/content`,
/// saved as `workspace/videos/<id>.mp4`. Cancelable; gives up after [timeout].
class GenerateVideoTool extends AgentTool {
  final VideoGenConfig? Function() config;
  final Future<String?> Function(String providerId) keyFor;
  final String Function() root;
  final http.Client Function() clientFactory;
  final Duration timeout;
  final Duration Function(int attempt) pollDelay;

  GenerateVideoTool({
    required this.config,
    required this.keyFor,
    required this.root,
    http.Client Function()? client,
    this.timeout = const Duration(minutes: 10),
    Duration Function(int attempt)? pollDelay,
  }) : clientFactory = client ?? http.Client.new,
       pollDelay = pollDelay ?? ((a) => Duration(seconds: (2 + a * 2).clamp(2, 10)));

  @override
  String get name => 'generate_video';
  @override
  String get description =>
      'Generate a short video clip from a text prompt with the video model the user chose in Settings. '
      'Takes minutes. The video is saved in the workspace (videos/) and shown to the user in the chat automatically. '
      'It costs the user money: only use it when the user asks for a video.';
  @override
  Map<String, dynamic> get parameters => obj(
    {
      'prompt': str('shot type, subject, action, setting and lighting; English works best'),
      'seconds': str('clip length in seconds, e.g. "4", "8" (default from Settings)'),
      'size': str('WIDTHxHEIGHT, e.g. 1280x720 (landscape) or 720x1280 (portrait)'),
    },
    ['prompt'],
  );

  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    final cfg = config();
    if (cfg == null) {
      throw ToolFailure('video generation is not set up; ask the user to pick a provider and model in Settings → Video generation');
    }
    final prompt = argStr(args, 'prompt').trim();
    if (prompt.isEmpty) throw ToolFailure('empty prompt');
    final seconds = argStr(args, 'seconds', def: cfg.seconds).trim();
    final size = argStr(args, 'size', def: cfg.size).trim().toLowerCase();
    if (size.isNotEmpty && !RegExp(r'^\d{3,4}x\d{3,4}$').hasMatch(size)) throw ToolFailure('size must look like 1280x720');
    if (seconds.isNotEmpty && int.tryParse(seconds) == null) throw ToolFailure('seconds must be a whole number');
    final base = videosUri(cfg.provider);
    final insecure = insecureEndpointReason(base);
    if (insecure != null) throw ToolFailure(insecure);
    final rawKey = await keyFor(cfg.provider.id);
    final key = rawKey == null ? null : cleanConfigText(rawKey);
    final model = cleanConfigText(cfg.model);
    final auth = {if (key != null && key.isNotEmpty) 'Authorization': 'Bearer $key'};
    final client = clientFactory();
    final offCancel = cancel.onCancel(client.close);
    final deadline = DateTime.now().add(timeout);
    Never fail(Object e) {
      if (cancel.isCancelled) throw CancelledException();
      if (e is ToolFailure) throw e;
      if (e is TimeoutException) throw ToolFailure('timeout');
      if (e is http.ClientException) throw ToolFailure('network: ${e.message}');
      if (e is SocketException) throw ToolFailure('network: ${e.message}');
      throw ToolFailure('$e');
    }

    try {
      reportToolProgress('queued');
      VideoJob job;
      try {
        final res = await client
            .post(
              base,
              headers: {...auth, 'Content-Type': 'application/json'},
              body: jsonEncode({'model': model, 'prompt': prompt, if (seconds.isNotEmpty) 'seconds': seconds, if (size.isNotEmpty) 'size': size}),
            )
            .timeout(const Duration(seconds: 60));
        if (res.statusCode != 200 && res.statusCode != 201 && res.statusCode != 202) {
          throw ToolFailure('HTTP ${res.statusCode}: ${apiErrorText(res.body)}');
        }
        job = parseVideoJob(jsonDecode(res.body));
      } catch (e) {
        fail(e);
      }
      for (var attempt = 0; job.status != 'completed'; attempt++) {
        if (job.status == 'failed' || job.status == 'cancelled' || job.status == 'expired') {
          throw ToolFailure('video ${job.status}${job.error != null ? ': ${job.error}' : ''}');
        }
        reportToolProgress(job.progress != null ? '${job.status} ${job.progress}%' : job.status);
        if (DateTime.now().isAfter(deadline)) throw ToolFailure('the video was not ready after ${timeout.inMinutes} minutes (job ${job.id})');
        await _sleep(pollDelay(attempt), cancel);
        try {
          final r = await client.get(base.replace(path: '${base.path}/${job.id}'), headers: auth).timeout(const Duration(seconds: 60));
          if (r.statusCode != 200) throw ToolFailure('HTTP ${r.statusCode}: ${apiErrorText(r.body)}');
          job = parseVideoJob(jsonDecode(r.body));
        } catch (e) {
          fail(e);
        }
      }
      reportToolProgress('downloading');
      final rel = 'videos/${job.id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}.mp4';
      try {
        final req = http.Request('GET', base.replace(path: '${base.path}/${job.id}/content'))..headers.addAll(auth);
        final res = await client.send(req).timeout(const Duration(seconds: 60));
        if (res.statusCode != 200) {
          final body = await res.stream.bytesToString().catchError((_) => '');
          throw ToolFailure('could not download the video (HTTP ${res.statusCode}: ${apiErrorText(body)})');
        }
        final (bytes, cut) = await readCapped(res.stream, max: kMaxVideoBytes).timeout(const Duration(minutes: 5));
        if (cut) throw ToolFailure('the video is larger than ${kMaxVideoBytes ~/ (1024 * 1024)} MB');
        if (bytes.isEmpty) throw ToolFailure('the video API returned an empty file');
        final f = File(p.join(root(), rel));
        await f.parent.create(recursive: true);
        await f.writeAsBytes(bytes);
      } catch (e) {
        fail(e);
      }
      return [
        'Generated a video with $model, saved in the workspace:',
        'video: $rel',
        'The video is already shown to the user in the chat; do not embed it again.',
      ].join('\n');
    } finally {
      offCancel();
      client.close();
    }
  }

  static Future<void> _sleep(Duration d, CancelToken cancel) async {
    final done = Completer<void>();
    final t = Timer(d, () {
      if (!done.isCompleted) done.complete();
    });
    final off = cancel.onCancel(() {
      t.cancel();
      if (!done.isCompleted) done.completeError(CancelledException());
    });
    try {
      await done.future;
    } finally {
      off();
    }
  }
}

/// Workspace paths of videos listed in a generate_video result.
List<String> videoPathsIn(String? result) {
  if (result == null) return const [];
  return [for (final m in RegExp(r'^video: (\S+)$', multiLine: true).allMatches(result)) m.group(1)!];
}
