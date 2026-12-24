import 'dart:io';

import 'package:path/path.dart' as p;

import '../tools/image_tools.dart' show imagePathsIn;
import 'models.dart';

/// What the agent made in a turn: a file in the app workspace the chat can
/// preview and open (a website, an image, a document, code…).
enum ArtifactKind { html, image, video, markdown, code, text, pdf, other }

const _codeExt = {
  'dart', 'py', 'js', 'mjs', 'cjs', 'ts', 'tsx', 'jsx', 'java', 'kt', 'kts', 'c', 'h', 'cc', 'cpp', 'hpp', 'cs', 'go', 'rs', //
  'rb', 'php', 'swift', 'sh', 'bash', 'zsh', 'ps1', 'bat', 'sql', 'lua', 'pl', 'scala', 'vue', 'svelte', 'css', 'scss', //
  'json', 'jsonl', 'yaml', 'yml', 'toml', 'xml', 'gradle', 'r', 'ini', 'cfg', 'conf', 'dockerfile', 'makefile',
};
const _textExt = {'txt', 'csv', 'tsv', 'log', 'srt', 'vtt', 'env', 'properties', 'tex'};
const _imageExt = {'png', 'jpg', 'jpeg', 'webp', 'gif', 'bmp'};
const _videoExt = {'mp4', 'webm', 'mov', 'm4v', '3gp', 'mkv'};

ArtifactKind artifactKindOf(String path) {
  final ext = p.extension(path).toLowerCase().replaceFirst('.', '');
  final base = p.basename(path).toLowerCase();
  if (ext == 'html' || ext == 'htm') return ArtifactKind.html;
  if (_imageExt.contains(ext)) return ArtifactKind.image;
  if (_videoExt.contains(ext)) return ArtifactKind.video;
  if (ext == 'md' || ext == 'markdown') return ArtifactKind.markdown;
  if (ext == 'pdf') return ArtifactKind.pdf;
  if (_codeExt.contains(ext) || _codeExt.contains(base)) return ArtifactKind.code;
  if (_textExt.contains(ext)) return ArtifactKind.text;
  if (ext == 'svg') return ArtifactKind.code;
  return ArtifactKind.other;
}

/// MIME type for "Open with…" / Share and the preview server.
String mimeOfPath(String path) => switch (p.extension(path).toLowerCase()) {
  '.html' || '.htm' => 'text/html',
  '.css' => 'text/css',
  '.js' || '.mjs' || '.cjs' => 'text/javascript',
  '.json' => 'application/json',
  '.svg' => 'image/svg+xml',
  '.png' => 'image/png',
  '.jpg' || '.jpeg' => 'image/jpeg',
  '.webp' => 'image/webp',
  '.gif' => 'image/gif',
  '.bmp' => 'image/bmp',
  '.ico' => 'image/x-icon',
  '.pdf' => 'application/pdf',
  '.md' || '.markdown' => 'text/markdown',
  '.csv' => 'text/csv',
  '.txt' || '.log' => 'text/plain',
  '.xml' => 'application/xml',
  '.wasm' => 'application/wasm',
  '.woff' => 'font/woff',
  '.woff2' => 'font/woff2',
  '.ttf' => 'font/ttf',
  '.otf' => 'font/otf',
  '.mp3' => 'audio/mpeg',
  '.mp4' => 'video/mp4',
  '.webm' => 'video/webm',
  '.mov' => 'video/quicktime',
  '.m4v' => 'video/x-m4v',
  '.3gp' => 'video/3gpp',
  '.mkv' => 'video/x-matroska',
  '.zip' => 'application/zip',
  '.docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  '.xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  '.pptx' => 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  _ => artifactKindOf(path) == ArtifactKind.code ? 'text/plain' : 'application/octet-stream',
};

/// Files that only support a website next to it (hidden when its page is shown).
const _siteAssetExt = {
  '.css', '.js', '.mjs', '.map', '.png', '.jpg', '.jpeg', '.svg', '.webp', '.gif', '.ico', '.woff', '.woff2', '.ttf', '.json',
};

/// Most artifact cards shown for one turn.
const kMaxArtifactsPerTurn = 6;

/// Workspace-relative paths a turn's tool calls wrote or named: `file_write`
/// targets and nothing else (images already show inside their tool card).
List<String> writtenPaths(Iterable<ChatMessage> turn) => [
  for (final m in turn)
    for (final t in m.toolCalls)
      if (t.name == 'file_write' && t.status == ToolStatus.done && (t.argMap['path'] ?? '').toString().trim().isNotEmpty)
        p.normalize(t.argMap['path'].toString().trim().replaceFirst(RegExp(r'^/+'), '')),
];

/// Images a tool call already shows inline (generate_image, MCP image results).
Set<String> inlineImagePaths(Iterable<ChatMessage> turn) => {
  for (final m in turn)
    for (final t in m.toolCalls) ...imagePathsIn(t.result).map(p.normalize),
};

/// Files in [workspace] changed at or after [since] (uploads excluded), as
/// workspace-relative paths, newest first. Catches files made by the shell too.
List<String> changedFiles(String workspace, DateTime since, {int limit = 400}) {
  final root = Directory(workspace);
  if (!root.existsSync()) return const [];
  final out = <(String, DateTime)>[];
  var seen = 0;
  try {
    for (final e in root.listSync(recursive: true, followLinks: false)) {
      if (++seen > 5000) break;
      if (e is! File) continue;
      final rel = p.relative(e.path, from: workspace);
      final top = p.split(rel).first;
      if (top == 'uploads' || top.startsWith('.') || rel.contains('${p.separator}.') || rel.contains('node_modules')) continue;
      final t = e.lastModifiedSync();
      // File systems keep seconds on some devices: allow a little slack.
      if (!t.isBefore(since.subtract(const Duration(seconds: 2)))) out.add((rel, t));
    }
  } catch (_) {}
  out.sort((a, b) => b.$2.compareTo(a.$2));
  return [for (final e in out.take(limit)) e.$1];
}

/// Picks the files worth a card: websites first, their assets folded into
/// them, images a tool card already shows dropped, at most [max].
List<String> pickArtifacts(List<String> candidates, {Set<String> skip = const {}, int max = kMaxArtifactsPerTurn}) {
  final uniq = <String>[];
  for (final c in candidates) {
    final n = p.normalize(c);
    if (!uniq.contains(n) && !skip.contains(n)) uniq.add(n);
  }
  final siteDirs = {for (final c in uniq) if (artifactKindOf(c) == ArtifactKind.html) p.dirname(c)};
  bool isAsset(String c) {
    if (artifactKindOf(c) == ArtifactKind.html) return false;
    if (!_siteAssetExt.contains(p.extension(c).toLowerCase())) return false;
    final d = p.dirname(c);
    return siteDirs.any((s) => s == d || p.isWithin(s, d));
  }

  final kept = uniq.where((c) => !isAsset(c)).toList();
  // Several pages in one site: keep index.html (or the first page) per folder.
  final pagesByDir = <String, List<String>>{};
  for (final c in kept.where((c) => artifactKindOf(c) == ArtifactKind.html)) {
    pagesByDir.putIfAbsent(p.dirname(c), () => []).add(c);
  }
  final dropPages = <String>{};
  pagesByDir.forEach((_, pages) {
    if (pages.length < 2) return;
    final main = pages.firstWhere((x) => p.basename(x).toLowerCase() == 'index.html', orElse: () => pages.first);
    dropPages.addAll(pages.where((x) => x != main));
  });
  final result = kept.where((c) => !dropPages.contains(c)).toList();
  result.sort((a, b) {
    final ka = artifactKindOf(a) == ArtifactKind.html ? 0 : 1;
    final kb = artifactKindOf(b) == ArtifactKind.html ? 0 : 1;
    return ka.compareTo(kb);
  });
  return result.take(max).toList();
}

/// Artifacts of the turn that ended with the last message of [chat]: files
/// its tool calls wrote plus files changed in [workspace] since [since].
List<String> artifactsForTurn(Chat chat, String workspace, DateTime since) {
  final start = chat.messages.lastIndexWhere((m) => m.role == 'user');
  final turn = chat.messages.sublist(start + 1);
  final written = writtenPaths(turn).where((rel) => File(p.join(workspace, rel)).existsSync()).toList();
  return pickArtifacts([...written, ...changedFiles(workspace, since)], skip: inlineImagePaths(turn));
}

String _escapeMd(String s) => s.replaceAllMapped(RegExp(r'[\\`*_\[\]<>~|]'), (m) => '\\${m[0]}');

/// Inline-code spans in assistant Markdown that name an existing workspace
/// file become links (`neonfile:<path>`) drawn in the link colour and
/// underlined, so tapping them opens the file.
/// Fenced code blocks are left alone.
String linkWorkspacePaths(String md, bool Function(String rel) exists) {
  if (!md.contains('`')) return md;
  final out = StringBuffer();
  var inFence = false;
  var checks = 0;
  final span = RegExp(r'(?<![\[`])`([^`\s]{2,200})`(?![`\]])');
  for (final line in md.split('\n')) {
    if (line.trimLeft().startsWith('```') || line.trimLeft().startsWith('~~~')) {
      inFence = !inFence;
      out.writeln(line);
      continue;
    }
    if (inFence) {
      out.writeln(line);
      continue;
    }
    out.writeln(
      line.replaceAllMapped(span, (m) {
        final raw = m.group(1)!;
        final rel = raw.replaceFirst(RegExp(r'^\./'), '');
        if (!rel.contains('.') || rel.contains('://') || checks > 40) return m.group(0)!;
        checks++;
        // Plain link text (not `code`): inline-code styling would hide the
        // link colour and underline, and the path should look tappable.
        return exists(rel) ? '[${_escapeMd(raw)}](neonfile:${Uri.encodeComponent(rel)})' : m.group(0)!;
      }),
    );
  }
  final s = out.toString();
  return md.endsWith('\n') ? s : s.substring(0, s.length - 1);
}
