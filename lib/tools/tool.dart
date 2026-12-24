import 'dart:async';

import '../core/llm.dart';

/// Zone key under which the agent puts a `void Function(String)` that shows a
/// running tool's progress on its card (see [reportToolProgress]).
const kToolProgressKey = #neonToolProgress;

/// Shows [note] (e.g. "rendering 40%") on the running tool's card. No-op
/// outside an agent run.
void reportToolProgress(String note) {
  final f = Zone.current[kToolProgressKey];
  if (f is void Function(String)) f(note);
}

/// Thrown by a tool to return a short error string to the model.
class ToolFailure implements Exception {
  final String message;
  ToolFailure(this.message);
  @override
  String toString() => message;
}

abstract class AgentTool {
  String get name;
  String get description;
  Map<String, dynamic> get parameters;

  /// Tool family (built-in "general", or "mcp").
  String get group => 'general';

  Map<String, dynamic> get schema => {
    'type': 'function',
    'function': {'name': name, 'description': description, 'parameters': parameters},
  };

  Future<String> run(Map<String, dynamic> args, CancelToken cancel);
}

Map<String, dynamic> obj(Map<String, dynamic> props, [List<String> required = const []]) => {
  'type': 'object',
  'properties': props,
  if (required.isNotEmpty) 'required': required,
};

Map<String, dynamic> str(String d) => {'type': 'string', 'description': d};
Map<String, dynamic> int_(String d) => {'type': 'integer', 'description': d};

String argStr(Map<String, dynamic> a, String k, {String? def}) {
  final v = a[k];
  if (v == null) {
    if (def != null) return def;
    throw ToolFailure('missing argument: $k');
  }
  return v.toString();
}

int argInt(Map<String, dynamic> a, String k, int def) {
  final v = a[k];
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? def;
  return def;
}

String clip(String s, [int max = 12000]) => s.length <= max ? s : '${s.substring(0, max)}\n…[truncated ${s.length - max} chars]';
