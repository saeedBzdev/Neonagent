import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../core/llm.dart';
import '../core/native.dart';
import 'tool.dart';

/// Resolves [rel] inside [root]; refuses anything that escapes it, also
/// through a symbolic link (the deepest existing part of the path is
/// resolved and must still be inside the real root).
String safeJoin(String root, String rel) {
  final r = p.normalize(p.absolute(root));
  final full = p.normalize(p.join(r, rel.replaceFirst(RegExp(r'^/+'), '')));
  if (full != r && !p.isWithin(r, full)) throw ToolFailure('path outside workspace');
  if (!isInsideReal(r, full)) throw ToolFailure('path outside workspace (symbolic link)');
  return full;
}

/// True when [path] (absolute, normalized) stays inside [root] once every
/// symbolic link is resolved. For a path that does not exist yet, its
/// nearest existing ancestor is checked.
bool isInsideReal(String root, String path) {
  String realRoot;
  try {
    realRoot = Directory(root).existsSync() ? Directory(root).resolveSymbolicLinksSync() : p.normalize(root);
  } on FileSystemException {
    realRoot = p.normalize(root);
  }
  var probe = path;
  var tail = <String>[];
  while (FileSystemEntity.typeSync(probe, followLinks: false) == FileSystemEntityType.notFound) {
    final parent = p.dirname(probe);
    if (parent == probe) return false;
    tail = [p.basename(probe), ...tail];
    probe = parent;
  }
  String real;
  try {
    real = p.normalize(p.joinAll([File(probe).resolveSymbolicLinksSync(), ...tail]));
  } on FileSystemException {
    return false; // dangling link
  }
  return real == realRoot || p.isWithin(realRoot, real);
}

class FileListTool extends AgentTool {
  final String Function() root;
  FileListTool(this.root);
  @override
  String get name => 'file_list';
  @override
  String get description => 'List files in the app workspace folder (path relative to the workspace).';
  @override
  Map<String, dynamic> get parameters => obj({'path': str('folder, default "."')});
  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    final d = Directory(safeJoin(root(), argStr(args, 'path', def: '.')));
    if (!await d.exists()) throw ToolFailure('no such folder');
    final items = await d.list().toList();
    items.sort((a, b) => a.path.compareTo(b.path));
    if (items.isEmpty) return '(empty)';
    return [
      for (final e in items.take(500)) e is Directory ? '${p.basename(e.path)}/' : '${p.basename(e.path)}  ${(e as File).lengthSync()} B',
    ].join('\n');
  }
}

class FileReadTool extends AgentTool {
  final String Function() root;
  FileReadTool(this.root);
  @override
  String get name => 'file_read';
  @override
  String get description =>
      'Read a text file from the app workspace. Files the user attached are in uploads/; for a PDF this returns its extracted text when available.';
  @override
  Map<String, dynamic> get parameters => obj({'path': str('file path relative to workspace')}, ['path']);
  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    var f = File(safeJoin(root(), argStr(args, 'path')));
    if (!await f.exists()) throw ToolFailure('no such file');
    final ext = p.extension(f.path).toLowerCase();
    if (const {'.pdf', '.docx', '.pptx', '.xlsx', '.odt', '.odp', '.ods'}.contains(ext)) {
      final side = File('${f.path}.txt'); // text extracted when the file was attached
      if (!await side.exists()) throw ToolFailure('text of this ${ext.substring(1).toUpperCase()} is not available on this device');
      f = side;
    }
    if (await f.length() > 2 << 20) throw ToolFailure('file larger than 2 MB');
    final bytes = await f.readAsBytes();
    if (bytes.take(4096).contains(0)) throw ToolFailure('binary file (${bytes.length} bytes), not text');
    return clip(utf8.decode(bytes, allowMalformed: true));
  }
}

class FileWriteTool extends AgentTool {
  final String Function() root;
  FileWriteTool(this.root);
  @override
  String get name => 'file_write';
  @override
  String get description => 'Write (or append to) a text file in the app workspace. Creates folders as needed.';
  @override
  Map<String, dynamic> get parameters => obj(
    {
      'path': str('file path relative to workspace'),
      'content': str('text to write'),
      'append': {'type': 'boolean', 'description': 'append instead of overwrite'},
    },
    ['path', 'content'],
  );
  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    final f = File(safeJoin(root(), argStr(args, 'path')));
    await f.parent.create(recursive: true);
    final c = argStr(args, 'content');
    await f.writeAsString(c, mode: args['append'] == true ? FileMode.append : FileMode.write);
    return 'wrote ${c.length} chars to ${p.relative(f.path, from: root())}';
  }
}

/// Opens the system picker so the USER chooses a file; returns its text.
class PickFileTool extends AgentTool {
  final NativeBridge native;
  PickFileTool(this.native);
  @override
  String get name => 'pick_file';
  @override
  String get description => 'Ask the user to pick a file from their phone (system picker) and return its text content.';
  @override
  Map<String, dynamic> get parameters => obj({});
  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    final r = await native.pickFile();
    if (r == null) return 'user cancelled the picker';
    if (r['error'] != null) throw ToolFailure(r['error'].toString());
    return clip('file: ${r['name']} (${r['size']} bytes)\n\n${r['text'] ?? '(binary file, not shown)'}');
  }
}

/// Opens the system "save as" dialog so the USER chooses where to save.
class SaveFileTool extends AgentTool {
  final NativeBridge native;
  SaveFileTool(this.native);
  @override
  String get name => 'save_file';
  @override
  String get description => 'Save text to a file the user chooses on their phone (system save dialog).';
  @override
  Map<String, dynamic> get parameters => obj({'name': str('suggested file name'), 'content': str('text')}, ['name', 'content']);
  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    final uri = await native.saveFile(argStr(args, 'name'), argStr(args, 'content'));
    return uri == null ? 'user cancelled' : 'saved to $uri';
  }
}
