/// Tool-call card and its helpers (icon, argument preview, pretty JSON).
library;

import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../l10n/app_localizations.dart';
import '../../tools/image_tools.dart';
import '../attachments.dart';
import '../motion.dart';
import '../theme.dart';
import '../tokens.dart';
import 'chat_text.dart';

// --------------------------------------------------------------------------- tool card

IconData toolIcon(String name) {
  if (name.startsWith('phone_')) return Icons.phone_android;
  if (name.startsWith('mcp__')) return Icons.extension_outlined;
  return switch (name) {
    'web_search' => Icons.travel_explore,
    'generate_image' => Icons.image_outlined,
    'generate_video' => Icons.movie_creation_outlined,
    'fetch_url' => Icons.language,
    'shell' => Icons.terminal,
    'ssh_run' => Icons.dns_outlined,
    'clipboard_read' || 'clipboard_write' => Icons.content_paste,
    'datetime' => Icons.schedule,
    'memory_save' => Icons.psychology_alt_outlined,
    'kb_search' => Icons.menu_book_outlined,
    'skill_load' => Icons.auto_stories_outlined,
    'browser_open' || 'browser_read' || 'browser_fill' || 'browser_click' => Icons.public,
    'browser_submit' => Icons.send_outlined,
    _ => Icons.description_outlined,
  };
}

String prettyJson(String raw) {
  try {
    return const JsonEncoder.withIndent('  ').convert(jsonDecode(raw.trim().isEmpty ? '{}' : raw));
  } catch (_) {
    return raw;
  }
}

/// One short line describing what a tool call is about: the first plain
/// value of its arguments (a query, a path, a command), squashed to one line.
String? toolArgPreview(String raw) {
  try {
    final j = jsonDecode(raw.trim().isEmpty ? '{}' : raw);
    if (j is! Map) return null;
    for (final v in j.values) {
      if (v is String || v is num) {
        final t = '$v'.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (t.isEmpty) continue;
        return t.length > 80 ? '${t.substring(0, 80)}…' : t;
      }
    }
  } catch (_) {}
  return null;
}

/// Collapsed-by-default tool card: a soft surface with the tool, a one-line
/// hint of what it was asked, and a small status. Tapping reveals the input
/// and result; the header keeps its place while the body grows (instant with
/// reduced motion).
class ToolCard extends StatefulWidget {
  final ToolCallRec call;
  final bool initiallyOpen;

  /// App workspace, to show images a tool produced (generate_image).
  final String? workspace;
  const ToolCard({super.key, required this.call, this.initiallyOpen = false, this.workspace});
  @override
  State<ToolCard> createState() => _ToolCardState();
}

class _ToolCardState extends State<ToolCard> {
  late bool open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final m = Motion.of(context);
    final c = widget.call;
    final failed = c.status == ToolStatus.error;
    final preview = toolArgPreview(c.args);
    final Widget statusMark = switch (c.status) {
      ToolStatus.running when !m.reduced => SizedBox(
        width: 14,
        height: 14,
        child: CircularProgressIndicator(strokeWidth: 1.8, color: pal.accent),
      ),
      ToolStatus.running => Icon(Icons.autorenew, size: 16, color: pal.accent),
      ToolStatus.pending => Icon(Icons.schedule_rounded, size: 16, color: pal.muted),
      ToolStatus.done => Icon(Icons.check_rounded, size: 16, color: pal.success),
      ToolStatus.denied => Icon(Icons.block_rounded, size: 15, color: pal.muted),
      ToolStatus.error => Icon(Icons.error_outline_rounded, size: 16, color: pal.error),
    };
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _codeSection(context, l.arguments, prettyJson(c.args), json: true),
        if (c.result != null) _codeSection(context, l.result, c.result!),
        const SizedBox(height: 6),
      ],
    );
    final statusColor = switch (c.status) {
      ToolStatus.done => pal.success,
      ToolStatus.error => pal.error,
      ToolStatus.running => pal.accent,
      _ => pal.muted,
    };
    final progress = c.status == ToolStatus.running ? c.progress : null;
    final pct = progress == null ? null : RegExp(r'(\d{1,3})%').firstMatch(progress)?.group(1);
    return DecoratedBox(
      decoration: BoxDecoration(color: pal.surface, borderRadius: Radii.card, border: pal.black ? Border.all(color: pal.line) : null),
      child: ClipRRect(
        borderRadius: Radii.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              expanded: open,
              child: InkWell(
                onTap: () {
                  Haptics.tap();
                  setState(() => open = !open);
                },
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 56),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(Space.md, Space.sm + 2, Space.sm, Space.sm + 2),
                    child: Row(
                      children: [
                        IconTile(
                          toolIcon(c.name),
                          size: 32,
                          color: failed ? pal.error : pal.accent,
                          background: failed ? pal.error.withValues(alpha: .12) : pal.accentSoft,
                        ),
                        const SizedBox(width: Space.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                toolTitle(l, c.name),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: pal.text, fontWeight: FontWeight.w500, fontSize: 14.5, height: 1.4),
                              ),
                              if (progress != null)
                                Text(
                                  progress,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textDirection: TextDirection.ltr,
                                  style: TextStyle(color: pal.accent, fontSize: TypeScale.caption, height: 1.45),
                                )
                              else if (preview != null && !open)
                                Text(
                                  preview,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textDirection: dirOf(preview, TextDirection.ltr),
                                  style: TextStyle(color: pal.muted, fontSize: 12.5, height: 1.45),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        AnimatedSwitcher(
                          duration: m.fast,
                          child: Container(
                            key: ValueKey(c.status),
                            padding: const EdgeInsetsDirectional.fromSTEB(Space.sm, 3, Space.sm + 2, 3),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: pal.dark ? .16 : .10),
                              borderRadius: BorderRadius.circular(Radii.pill),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                statusMark,
                                const SizedBox(width: Space.xs + 1),
                                Text(
                                  l.toolStatus(c.status.name),
                                  style: TextStyle(color: c.status == ToolStatus.done ? pal.success : (failed ? pal.error : pal.muted), fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        AnimatedRotation(
                          turns: open ? .5 : 0,
                          duration: m.base,
                          curve: m.settle,
                          child: Icon(Icons.expand_more_rounded, size: 20, color: pal.muted),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (pct != null)
              LinearProgressIndicator(
                value: (int.parse(pct) / 100).clamp(0, 1).toDouble(),
                minHeight: 2,
                color: pal.accent,
                backgroundColor: pal.surfaceHigh,
              ),
            if (c.status == ToolStatus.done && widget.workspace != null && imagePathsIn(c.result).isNotEmpty)
              GeneratedImages(paths: imagePathsIn(c.result), workspace: widget.workspace!),
            // AnimatedSize asserts with a zero duration, so reduced motion swaps the body directly.
            if (m.reduced)
              open ? body : const SizedBox(width: double.infinity)
            else
              AnimatedSize(
                duration: m.slow,
                curve: Curves.easeOutCubic,
                alignment: AlignmentDirectional.topCenter,
                child: open ? body : const SizedBox(width: double.infinity),
              ),
          ],
        ),
      ),
    );
  }

  Widget _codeSection(BuildContext context, String title, String body, {bool json = false}) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.md, 2, Space.md, Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: TextStyle(color: pal.muted, fontSize: 12.5, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 6),
          Container(
            constraints: const BoxConstraints(maxHeight: 260),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: pal.bg, borderRadius: BorderRadius.circular(Radii.sm)),
            child: SingleChildScrollView(
              child: SelectableText(
                body,
                // JSON is always left-to-right; free-text results follow their own script.
                textDirection: json ? TextDirection.ltr : dirOf(body, TextDirection.ltr),
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontFamilyFallback: const ['Vazirmatn'],
                  fontSize: 12.5,
                  color: pal.text,
                  height: 1.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
