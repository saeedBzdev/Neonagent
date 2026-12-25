/// Tool activity log: one short entry per tool call (time, chat, tool,
/// permission decision, outcome, duration and a sanitized argument summary).
///
/// Kept in its own encrypted Hive box (`audit_enc`), capped FIFO at
/// [kAuditCap] entries. Never holds file contents or command output: only
/// a one-line summary of the arguments, with secrets masked by the export
/// redaction helper. Calls from a temporary chat are logged with no chat id
/// and no argument summary. The log is device-local: it is not part of
/// backups.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:hive_ce/hive_ce.dart';

import 'export/chat_export.dart' show redactSecrets;

const kAuditCap = 2000;

/// How the call got permission: asked and allowed (`allow`), refused by the
/// user, by policy or by a stop (`deny`), or allowed by an "Always allow"
/// policy without asking (`auto`).
enum AuditDecision { allow, deny, auto }

/// `notRun` for denied, cancelled or unknown calls.
enum AuditStatus { ok, error, notRun }

class AuditEntry {
  final DateTime at;
  final String chatId;
  final String tool;
  final AuditDecision decision;
  final AuditStatus status;
  final int durationMs;
  final String summary;
  final bool temporary;

  const AuditEntry({
    required this.at,
    required this.tool,
    required this.decision,
    required this.status,
    this.chatId = '',
    this.durationMs = 0,
    this.summary = '',
    this.temporary = false,
  });

  Map<String, dynamic> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'chat': chatId,
    'tool': tool,
    'decision': decision.name,
    'status': status.name,
    'ms': durationMs,
    'args': summary,
    if (temporary) 'temp': true,
  };

  factory AuditEntry.fromJson(Map<String, dynamic> j) => AuditEntry(
    at: DateTime.tryParse(j['at'] as String? ?? '')?.toLocal() ?? DateTime.fromMillisecondsSinceEpoch(0),
    chatId: j['chat'] as String? ?? '',
    tool: j['tool'] as String? ?? '?',
    decision: AuditDecision.values.asNameMap()[j['decision']] ?? AuditDecision.deny,
    status: AuditStatus.values.asNameMap()[j['status']] ?? AuditStatus.notRun,
    durationMs: (j['ms'] as num?)?.toInt() ?? 0,
    summary: j['args'] as String? ?? '',
    temporary: j['temp'] == true,
  );
}

/// Argument keys whose value is bulk data (file text, code, images): only
/// their length is kept.
const _bulkKeys = {
  'content',
  'text',
  'data',
  'body',
  'stdin',
  'input',
  'code',
  'patch',
  'diff',
  'image',
  'images',
  'base64',
  'old_string',
  'new_string',
  'old_text',
  'new_text',
  'html',
};

const kAuditSummaryMax = 200;
const _valueMax = 80;

/// One line describing [args] with bulk values reduced to their size, every
/// [secrets] value and anything shaped like a key or token masked, and the
/// whole clipped to [kAuditSummaryMax] characters.
String summarizeToolArgs(Map<String, dynamic> args, {Iterable<String> secrets = const []}) {
  String one(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();
  String clipTo(String s, int n) => s.length <= n ? s : '${s.substring(0, n)}…';
  final parts = <String>[];
  for (final e in args.entries) {
    final k = e.key;
    final v = e.value;
    String shown;
    if (v is String) {
      shown = _bulkKeys.contains(k.toLowerCase()) ? '<${v.length} chars>' : clipTo(one(redactSecrets(v, secrets)), _valueMax);
    } else if (v is num || v is bool || v == null) {
      shown = '$v';
    } else if (v is List) {
      shown = '[${v.length} items]';
    } else if (v is Map) {
      shown = '{${v.length} keys}';
    } else {
      shown = '…';
    }
    parts.add('$k: $shown');
  }
  return clipTo(redactSecrets(parts.join(', '), secrets), kAuditSummaryMax);
}

/// The encrypted, capped store. Entries are kept in memory too, oldest first.
class ToolAuditLog extends ChangeNotifier {
  final Box<String> _box;
  final int cap;
  final List<AuditEntry> _items = [];
  final List<String> _keys = [];
  int _seq = 0;

  ToolAuditLog(this._box, {this.cap = kAuditCap}) {
    final keys = _box.keys.map((k) => k.toString()).toList()..sort();
    for (final k in keys) {
      final v = _box.get(k);
      if (v == null) continue;
      try {
        _items.add(AuditEntry.fromJson(jsonDecode(v) as Map<String, dynamic>));
        _keys.add(k);
      } catch (_) {
        _box.delete(k).ignore(); // unreadable entry: drop it
      }
    }
  }

  /// Newest first.
  List<AuditEntry> get entries => _items.reversed.toList(growable: false);
  int get length => _items.length;

  Future<void> add(AuditEntry e) async {
    final key = '${e.at.microsecondsSinceEpoch.toString().padLeft(17, '0')}-${(_seq++ % 1000000).toString().padLeft(6, '0')}';
    _items.add(e);
    _keys.add(key);
    notifyListeners();
    await _box.put(key, jsonEncode(e.toJson()));
    if (_items.length > cap) {
      final n = _items.length - cap;
      final drop = _keys.sublist(0, n);
      _items.removeRange(0, n);
      _keys.removeRange(0, n);
      await _box.deleteAll(drop);
    }
  }

  Future<void> clear() async {
    _items.clear();
    _keys.clear();
    notifyListeners();
    await _box.clear();
  }
}

/// Labels for the Markdown export (localized by the caller).
class AuditLabels {
  final String title, exportedOn, time, tool, decision, status, duration, chat, args, temporary, empty;
  final String Function(AuditDecision) decisionName;
  final String Function(AuditStatus) statusName;
  final String Function(String tool) toolName;
  const AuditLabels({
    required this.title,
    required this.exportedOn,
    required this.time,
    required this.tool,
    required this.decision,
    required this.status,
    required this.duration,
    required this.chat,
    required this.args,
    required this.temporary,
    required this.empty,
    required this.decisionName,
    required this.statusName,
    required this.toolName,
  });
}

String _ts(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
}

/// The log as a Markdown table (newest first). Summaries are masked again
/// with [secrets] in case a key was saved after the entry was written.
String auditToMarkdown(List<AuditEntry> entries, AuditLabels l, {required DateTime now, Iterable<String> secrets = const []}) {
  String cell(String s) => s.replaceAll('\\', '\\\\').replaceAll('|', '\\|').replaceAll(RegExp(r'[\r\n]+'), ' ');
  final b = StringBuffer()
    ..writeln('# ${l.title}')
    ..writeln()
    ..writeln('${l.exportedOn}: ${_ts(now)}')
    ..writeln();
  if (entries.isEmpty) {
    b.writeln(l.empty);
    return b.toString();
  }
  b
    ..writeln('| ${l.time} | ${l.tool} | ${l.decision} | ${l.status} | ${l.duration} | ${l.chat} | ${l.args} |')
    ..writeln('|---|---|---|---|---|---|---|');
  for (final e in entries) {
    final chat = e.temporary ? l.temporary : (e.chatId.isEmpty ? '' : e.chatId);
    final args = e.summary.isEmpty ? '' : '`${cell(redactSecrets(e.summary, secrets)).replaceAll('`', "'")}`';
    b.writeln(
      '| ${_ts(e.at)} | ${cell(l.toolName(e.tool))} | ${l.decisionName(e.decision)} | ${l.statusName(e.status)} | ${e.durationMs} ms | ${cell(chat)} | $args |',
    );
  }
  return b.toString();
}
