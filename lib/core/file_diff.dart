/// Line-based unified diff for the permission sheet: what a file write will
/// change, shown before the user allows it.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../tools/file_tools.dart' show safeJoin;
import 'models.dart';

/// Tools that write a file in the workspace and get a diff preview.
const kFileWriteTools = {'file_write'};

/// Old files above this size are not read for a diff (sizes only).
const kDiffMaxReadBytes = 1 << 20;

/// At most this many diff lines (context included) are kept for display.
const kDiffMaxShownLines = 400;

/// Memory budget (ints) for the Myers search; a diff needing more is not
/// minimised: the changed block shows as removed then added.
const _maxTraceCells = 3000000;

/// Minimal edit script (Myers' O(ND) greedy algorithm), or null when it
/// needs more than [_maxTraceCells].
List<DiffLine>? _myers(List<String> a, List<String> b) {
  final n = a.length, m = b.length, max = n + m, off = max;
  final v = Int32List(2 * max + 2);
  final trace = <Int32List>[];
  for (var d = 0; d <= max; d++) {
    if ((d + 1) * (2 * max + 2) > _maxTraceCells) return null;
    trace.add(Int32List.fromList(v));
    for (var k = -d; k <= d; k += 2) {
      var x = (k == -d || (k != d && v[off + k - 1] < v[off + k + 1])) ? v[off + k + 1] : v[off + k - 1] + 1;
      var y = x - k;
      while (x < n && y < m && a[x] == b[y]) {
        x++;
        y++;
      }
      v[off + k] = x;
      if (x >= n && y >= m) return _backtrack(a, b, trace, off);
    }
  }
  return null;
}

List<DiffLine> _backtrack(List<String> a, List<String> b, List<Int32List> trace, int off) {
  final rev = <DiffLine>[];
  var x = a.length, y = b.length;
  for (var d = trace.length - 1; d >= 0; d--) {
    final v = trace[d];
    final k = x - y;
    final prevK = (k == -d || (k != d && v[off + k - 1] < v[off + k + 1])) ? k + 1 : k - 1;
    final prevX = v[off + prevK];
    final prevY = prevX - prevK;
    while (x > prevX && y > prevY) {
      rev.add(DiffLine(DiffOp.same, a[--x]));
      y--;
    }
    if (d > 0) {
      if (x == prevX) {
        rev.add(DiffLine(DiffOp.add, b[--y]));
      } else {
        rev.add(DiffLine(DiffOp.remove, a[--x]));
      }
    }
  }
  return rev.reversed.toList();
}

enum DiffOp { same, add, remove }

class DiffLine {
  final DiffOp op;
  final String text;
  const DiffLine(this.op, this.text);
  String get prefix => switch (op) {
    DiffOp.same => ' ',
    DiffOp.add => '+',
    DiffOp.remove => '-',
  };
}

class DiffHunk {
  final int oldStart, oldLen, newStart, newLen;
  final List<DiffLine> lines;
  const DiffHunk(this.oldStart, this.oldLen, this.newStart, this.newLen, this.lines);
  String get header => '@@ -$oldStart,$oldLen +$newStart,$newLen @@';
}

class FileDiff {
  final String path;

  /// The file does not exist yet (everything is added).
  final bool isNew;

  /// Old or new content is binary, or the old file is too big to read:
  /// only sizes are shown.
  final bool sizeOnly;
  final bool append;
  final int? oldBytes;
  final int newBytes;
  final int added, removed;
  final List<DiffHunk> hunks;

  /// Diff lines left out of [hunks] because of [kDiffMaxShownLines].
  final int hiddenLines;

  const FileDiff({
    required this.path,
    required this.newBytes,
    this.isNew = false,
    this.sizeOnly = false,
    this.append = false,
    this.oldBytes,
    this.added = 0,
    this.removed = 0,
    this.hunks = const [],
    this.hiddenLines = 0,
  });

  bool get truncated => hiddenLines > 0;
  bool get unchanged => !sizeOnly && added == 0 && removed == 0;

  /// Plain unified diff text (`---` / `+++` / `@@` hunks).
  String toUnified() {
    final b = StringBuffer()
      ..writeln(isNew ? '--- /dev/null' : '--- a/$path')
      ..writeln('+++ b/$path');
    for (final h in hunks) {
      b.writeln(h.header);
      for (final l in h.lines) {
        b.writeln('${l.prefix}${l.text}');
      }
    }
    if (hiddenLines > 0) b.writeln('… $hiddenLines more lines');
    return b.toString();
  }
}

List<String> _lines(String s) {
  if (s.isEmpty) return const [];
  final l = const LineSplitter().convert(s);
  return l;
}

/// Edit script between [a] and [b] (common prefix/suffix trimmed, Myers on
/// the middle when it fits the memory budget).
List<DiffLine> diffLines(List<String> a, List<String> b) {
  var pre = 0;
  while (pre < a.length && pre < b.length && a[pre] == b[pre]) {
    pre++;
  }
  var suf = 0;
  while (suf < a.length - pre && suf < b.length - pre && a[a.length - 1 - suf] == b[b.length - 1 - suf]) {
    suf++;
  }
  final am = a.sublist(pre, a.length - suf);
  final bm = b.sublist(pre, b.length - suf);
  final out = <DiffLine>[for (var i = 0; i < pre; i++) DiffLine(DiffOp.same, a[i])];
  final n = am.length, m = bm.length;
  final mid = n == 0 || m == 0 ? null : _myers(am, bm);
  if (mid == null) {
    out
      ..addAll(am.map((x) => DiffLine(DiffOp.remove, x)))
      ..addAll(bm.map((x) => DiffLine(DiffOp.add, x)));
  } else {
    out.addAll(mid);
  }
  for (var i = a.length - suf; i < a.length; i++) {
    out.add(DiffLine(DiffOp.same, a[i]));
  }
  return out;
}

/// Unified diff of [oldText] (null: new file) → [newText], with [context]
/// lines around each change and at most [maxLines] lines kept.
FileDiff computeFileDiff(String path, String? oldText, String newText, {int context = 3, int maxLines = kDiffMaxShownLines, bool append = false}) {
  final script = diffLines(_lines(oldText ?? ''), _lines(newText));
  var added = 0, removed = 0;
  for (final l in script) {
    if (l.op == DiffOp.add) added++;
    if (l.op == DiffOp.remove) removed++;
  }
  // Group changes into hunks with context.
  final hunks = <DiffHunk>[];
  var idx = 0;
  var shown = 0, hidden = 0;
  // Old/new line numbers (1-based) at each script position.
  final oldNo = List<int>.filled(script.length + 1, 0);
  final newNo = List<int>.filled(script.length + 1, 0);
  var o = 1, nn = 1;
  for (var k = 0; k < script.length; k++) {
    oldNo[k] = o;
    newNo[k] = nn;
    if (script[k].op != DiffOp.add) o++;
    if (script[k].op != DiffOp.remove) nn++;
  }
  oldNo[script.length] = o;
  newNo[script.length] = nn;
  while (idx < script.length) {
    while (idx < script.length && script[idx].op == DiffOp.same) {
      idx++;
    }
    if (idx >= script.length) break;
    final start = (idx - context).clamp(0, script.length);
    var end = idx;
    // Extend while the next change is within 2*context same lines.
    while (true) {
      while (end < script.length && script[end].op != DiffOp.same) {
        end++;
      }
      var gap = end;
      while (gap < script.length && script[gap].op == DiffOp.same && gap - end < 2 * context) {
        gap++;
      }
      if (gap < script.length && script[gap].op != DiffOp.same) {
        end = gap;
        continue;
      }
      end = (end + context).clamp(0, script.length);
      break;
    }
    final lines = script.sublist(start, end);
    var oldLen = 0, newLen = 0;
    for (final l in lines) {
      if (l.op != DiffOp.add) oldLen++;
      if (l.op != DiffOp.remove) newLen++;
    }
    final room = maxLines - shown;
    if (room <= 0) {
      hidden += lines.length;
    } else {
      final kept = lines.length <= room ? lines : lines.sublist(0, room);
      hidden += lines.length - kept.length;
      shown += kept.length;
      hunks.add(DiffHunk(oldLen == 0 ? oldNo[start] - 1 : oldNo[start], oldLen, newLen == 0 ? newNo[start] - 1 : newNo[start], newLen, kept));
    }
    idx = end;
  }
  return FileDiff(
    path: path,
    isNew: oldText == null,
    append: append,
    oldBytes: oldText == null ? null : utf8.encode(oldText).length,
    newBytes: utf8.encode(newText).length,
    added: added,
    removed: removed,
    hunks: hunks,
    hiddenLines: hidden,
  );
}

bool _looksBinary(List<int> bytes) {
  final n = bytes.length < 8000 ? bytes.length : 8000;
  for (var i = 0; i < n; i++) {
    if (bytes[i] == 0) return true;
  }
  return false;
}

/// The diff a workspace write tool call would make, read from the file as
/// it is now. Null when [call] is not a file write, its arguments are
/// incomplete, or the path is outside [workspace] (the tool refuses it).
Future<FileDiff?> previewFileWrite(String workspace, ToolCallRec call) async {
  if (!kFileWriteTools.contains(call.name)) return null;
  final a = call.argMap;
  final rel = a['path'];
  final content = a['content'];
  if (rel is! String || content == null) return null;
  final text = content is String ? content : content.toString();
  final append = a['append'] == true;
  String full;
  try {
    full = safeJoin(workspace, rel);
  } catch (_) {
    return null;
  }
  final shownPath = p.relative(full, from: p.normalize(p.absolute(workspace)));
  final f = File(full);
  final newBytesOnly = utf8.encode(text).length;
  if (!await f.exists()) {
    if (text.contains('\u0000')) return FileDiff(path: shownPath, isNew: true, sizeOnly: true, newBytes: newBytesOnly);
    return computeFileDiff(shownPath, null, text);
  }
  final size = await f.length();
  if (size > kDiffMaxReadBytes) {
    return FileDiff(path: shownPath, sizeOnly: true, append: append, oldBytes: size, newBytes: append ? size + newBytesOnly : newBytesOnly);
  }
  final bytes = await f.readAsBytes();
  if (_looksBinary(bytes) || text.contains('\u0000')) {
    return FileDiff(path: shownPath, sizeOnly: true, append: append, oldBytes: size, newBytes: append ? size + newBytesOnly : newBytesOnly);
  }
  final old = utf8.decode(bytes, allowMalformed: true);
  return computeFileDiff(shownPath, old, append ? old + text : text, append: append);
}
