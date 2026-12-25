/// Chat / message export: a plain, secret-free document model and its
/// Markdown form. Pure Dart (no Flutter), so the PDF step can run it in a
/// background isolate. See `pdf_export.dart` for the PDF renderer.
library;

import 'package:intl/intl.dart' show DateFormat;

import '../models.dart';
import '../plan.dart';

/// Localized words the export needs, resolved on the UI isolate.
class ExportLabels {
  final String you;
  final String assistant;
  final String exportedOn;
  final String tools;
  final String attachments;
  final String files;
  final String error;
  final String mathNote;

  /// "Page {page} of {total}" with the markers [kPageMark] / [kTotalMark].
  final String pageTemplate;
  final String Function(String status) status;

  /// Heading of the plan checklist, and the word for a step's status.
  final String plan;
  final String Function(String status)? planStatus;

  const ExportLabels({
    this.plan = 'Plan',
    this.planStatus,
    required this.you,
    required this.assistant,
    required this.exportedOn,
    required this.tools,
    required this.attachments,
    required this.files,
    required this.error,
    required this.mathNote,
    required this.pageTemplate,
    required this.status,
  });
}

const kPageMark = 909091;
const kTotalMark = 909092;

/// One message in the export.
class ExportSection {
  final bool user;
  final String heading; // "You" / "Assistant · provider"
  final String time; // yyyy-MM-dd HH:mm
  final String body; // Markdown as written (code fences, tables, math source)
  final List<String> tools; // "`name` — status"
  final List<String> attachments; // file names only
  final List<String> files; // artifacts made in the turn, names only
  final String? error;

  /// The turn's plan as checklist lines: (done, "title" or "title (status)").
  final List<(bool, String)> plan;

  const ExportSection({
    this.plan = const [],
    required this.user,
    required this.heading,
    required this.time,
    required this.body,
    this.tools = const [],
    this.attachments = const [],
    this.files = const [],
    this.error,
  });
}

/// What gets written: already redacted, nothing that points back into the app.
class ExportDoc {
  final String title;
  final String exportedLine;
  final String pageTemplate;
  final String mathNote;
  final String toolsLabel, attachmentsLabel, filesLabel, errorLabel, planLabel;
  final List<ExportSection> sections;
  const ExportDoc({
    this.planLabel = 'Plan',
    required this.title,
    required this.exportedLine,
    required this.pageTemplate,
    required this.mathNote,
    required this.sections,
    this.toolsLabel = 'Tools',
    this.attachmentsLabel = 'Attachments',
    this.filesLabel = 'Files',
    this.errorLabel = 'Error',
  });

  /// Some section carries LaTeX ($…$, $$…$$, \(…\), \[…\]).
  bool get hasMath => sections.any((s) => looksLikeMath(s.body));
}

final _fmt = DateFormat('yyyy-MM-dd HH:mm');

/// Builds the export for [chat], or for the single message [only].
/// [secrets] are the values currently saved in the keystore (API keys,
/// passwords): every occurrence is masked, as are common key shapes.
ExportDoc buildExportDoc(Chat chat, ExportLabels l, {required String title, ChatMessage? only, Iterable<String> secrets = const [], DateTime? now}) {
  final known = [for (final s in secrets) if (s.trim().length >= 6) s.trim()]..sort((a, b) => b.length.compareTo(a.length));
  String clean(String s) => redactSecrets(s, known);
  final msgs = only == null ? chat.messages : [only];
  final sections = <ExportSection>[];
  for (final m in msgs) {
    final user = m.role == 'user';
    final provider = m.provider == null ? '' : ' · ${clean(m.provider!)}';
    sections.add(
      ExportSection(
        user: user,
        heading: user ? l.you : '${l.assistant}$provider',
        time: _fmt.format(m.at),
        body: clean(m.content.trimRight()),
        tools: [
          for (final t in m.toolCalls)
            if (t.name != kPlanUpdateTool) '`${_oneLine(t.name)}` — ${l.status(t.status.name)}',
        ],
        plan: [
          for (final st in m.plan?.steps ?? const <PlanStep>[])
            (
              st.status == PlanStatus.done,
              clean(sanitizePlanText(st.title)) +
                  (st.status == PlanStatus.done || st.status == PlanStatus.pending ? '' : ' (${(l.planStatus ?? (s) => s)(st.status.wire)})'),
            ),
        ],
        attachments: [for (final a in m.attachments) clean(_baseName(a.name.isEmpty ? a.path : a.name))],
        files: [for (final a in m.artifacts) clean(_baseName(a))],
        error: m.error == null || m.error == 'stopped' ? null : clean(_short(m.error!, 300)),
      ),
    );
  }
  return ExportDoc(
    title: clean(_oneLine(title)),
    exportedLine: '${l.exportedOn}: ${_fmt.format(now ?? DateTime.now())}',
    pageTemplate: l.pageTemplate,
    mathNote: l.mathNote,
    sections: sections,
    toolsLabel: l.tools,
    attachmentsLabel: l.attachments,
    filesLabel: l.files,
    errorLabel: l.error,
    planLabel: l.plan,
  );
}

/// The Markdown export: title, date, a heading per message, the message's own
/// Markdown untouched, then tools / attachments / files as short lists.
String exportToMarkdown(ExportDoc d, ExportLabels l) {
  final b = StringBuffer()
    ..writeln('# ${d.title}')
    ..writeln()
    ..writeln('_${d.exportedLine}_')
    ..writeln();
  for (final s in d.sections) {
    b
      ..writeln('---')
      ..writeln()
      ..writeln('## ${s.heading}')
      ..writeln()
      ..writeln('_${s.time}_')
      ..writeln();
    if (s.plan.isNotEmpty) {
      b.writeln('**${l.plan}:**');
      for (final (done, text) in s.plan) {
        b.writeln('- [${done ? 'x' : ' '}] ${escapeMarkdownInline(text)}');
      }
      b.writeln();
    }
    if (s.tools.isNotEmpty) {
      b.writeln('**${l.tools}:**');
      for (final t in s.tools) {
        b.writeln('- $t');
      }
      b.writeln();
    }
    if (s.body.isNotEmpty) {
      b
        ..writeln(s.body)
        ..writeln();
      // An unclosed fence would swallow everything after it.
      if (_openFence(s.body)) {
        b
          ..writeln('```')
          ..writeln();
      }
    }
    if (s.attachments.isNotEmpty) b.writeln('**${l.attachments}:** ${s.attachments.map(_mdName).join(', ')}\n');
    if (s.files.isNotEmpty) b.writeln('**${l.files}:** ${s.files.map(_mdName).join(', ')}\n');
    if (s.error != null) b.writeln('> **${l.error}:** ${_oneLine(s.error!)}\n');
  }
  return b.toString();
}

/// Plain text as inert Markdown: no links, emphasis, HTML or headings.
String escapeMarkdownInline(String s) => s.replaceAllMapped(RegExp(r'[\\`*_{}\[\]()<>#+!|~]'), (m) => '\\${m[0]}');

String _mdName(String n) => '`${n.replaceAll('`', "'")}`';

bool _openFence(String body) {
  String? open;
  for (final line in body.split('\n')) {
    final m = RegExp(r'^\s{0,3}(`{3,}|~{3,})').firstMatch(line);
    if (m == null) continue;
    final f = m.group(1)!;
    if (open == null) {
      open = f;
    } else if (f[0] == open[0] && f.length >= open.length && line.trim() == f) {
      open = null;
    }
  }
  return open != null;
}

final _mathRe = RegExp(r'\$\$[\s\S]+?\$\$|\\\[[\s\S]+?\\\]|\\\([\s\S]+?\\\)|(?<![\\$\w])\$[^\s$][^$\n]*?(?<!\s)\$(?!\w)');
bool looksLikeMath(String s) => _mathRe.hasMatch(s);

String _oneLine(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();
String _short(String s, int n) => s.length <= n ? s : '${s.substring(0, n)}…';
String _baseName(String p) {
  final parts = p.split(RegExp(r'[\\/]'));
  return parts.isEmpty ? p : parts.last;
}

const kRedacted = '[REDACTED]';

final _secretShapes = <RegExp>[
  RegExp(r'\bsk-(?:proj-|ant-|or-v1-)?[A-Za-z0-9_\-]{16,}'), // OpenAI / Anthropic / OpenRouter
  RegExp(r'\bAIza[0-9A-Za-z_\-]{30,}'), // Google
  RegExp(r'\b(?:gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,})'), // GitHub
  RegExp(r'\bxox[abprs]-[A-Za-z0-9\-]{10,}'), // Slack
  RegExp(r'\b(?:gsk|xai|pplx|tvly|BSA)[_-][A-Za-z0-9_\-]{16,}'), // Groq / xAI / Perplexity / Tavily / Brave
  RegExp(r'\bhf_[A-Za-z0-9]{20,}'), // Hugging Face
  RegExp(r'-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?(?:-----END [A-Z ]*PRIVATE KEY-----|$)'),
];
final _bearer = RegExp(r'(\b(?:Bearer|Basic)\s+)[A-Za-z0-9._~+/=\-]{12,}', caseSensitive: false);
final _query = RegExp(r'([?&](?:key|api[_-]?key|token|access[_-]?token|auth|secret|password)=)[^&\s#)]+', caseSensitive: false);
final _assign = RegExp(r'''((?:api[_-]?key|x-api-key|secret|password|passwd|token)["']?\s*[:=]\s*["']?)[^\s"',;]{6,}''', caseSensitive: false);

/// Masks every [known] secret value and anything shaped like a key or token.
String redactSecrets(String s, [Iterable<String> known = const []]) {
  if (s.isEmpty) return s;
  var out = s;
  for (final k in known) {
    if (k.isNotEmpty && out.contains(k)) out = out.replaceAll(k, kRedacted);
  }
  for (final r in _secretShapes) {
    out = out.replaceAll(r, kRedacted);
  }
  out = out.replaceAllMapped(_bearer, (m) => '${m[1]}$kRedacted');
  out = out.replaceAllMapped(_query, (m) => '${m[1]}$kRedacted');
  out = out.replaceAllMapped(_assign, (m) => '${m[1]}$kRedacted');
  return out;
}

/// A safe file name: title (letters of any script kept) + date + extension.
String exportFileName(String title, DateTime at, String ext) {
  var t = title.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F\u200B-\u200F\u202A-\u202E]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.length > 60) t = t.substring(0, 60).trim();
  if (t.isEmpty || RegExp(r'^\.+$').hasMatch(t)) t = 'chat';
  final d = DateFormat('yyyy-MM-dd_HHmm').format(at);
  return '$t $d.$ext';
}
