/// The unified diff a file write will make, shown in the permission sheet:
/// added lines green, removed red, always LTR monospace, collapsible, with
/// counts and a note when lines were left out.
library;

import 'package:material_ui/material_ui.dart';

import '../core/file_diff.dart';
import '../l10n/app_localizations.dart';
import 'theme.dart';
import 'tokens.dart';

String formatBytes(int b) {
  if (b < 1024) return '$b B';
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)} KB';
  return '${(b / (1024 * 1024)).toStringAsFixed(1)} MB';
}

class DiffView extends StatefulWidget {
  final FileDiff diff;
  final double maxHeight;
  const DiffView({super.key, required this.diff, this.maxHeight = 280});
  @override
  State<DiffView> createState() => _DiffViewState();
}

class _DiffViewState extends State<DiffView> {
  bool open = true;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final d = widget.diff;
    const mono = TextStyle(fontFamily: 'monospace', fontSize: 12.5, height: 1.4);
    final tag = d.isNew ? l.diffNewFile : (d.append ? l.diffAppend : null);
    final header = InkWell(
      key: const ValueKey('diff-toggle'),
      onTap: () => setState(() => open = !open),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Icon(Icons.difference_outlined, size: 18, color: pal.muted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                d.path,
                textDirection: TextDirection.ltr,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: mono.copyWith(color: pal.text, fontSize: 13),
              ),
            ),
            if (tag != null) ...[Text(tag, style: TextStyle(color: pal.muted, fontSize: 12)), const SizedBox(width: 8)],
            if (!d.sizeOnly)
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text.rich(
                  key: const ValueKey('diff-counts'),
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '+${d.added}',
                        style: TextStyle(color: pal.success),
                      ),
                      const TextSpan(text: ' '),
                      TextSpan(
                        text: '−${d.removed}',
                        style: TextStyle(color: pal.error),
                      ),
                    ],
                  ),
                  style: mono.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            const SizedBox(width: 4),
            Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 20, color: pal.muted, semanticLabel: open ? l.diffHide : l.diffShow),
          ],
        ),
      ),
    );
    Widget body;
    if (d.sizeOnly) {
      body = Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.diffBinary, style: TextStyle(color: pal.muted, fontSize: 12.5)),
            const SizedBox(height: 4),
            Text(
              l.diffSizes(d.oldBytes == null ? '—' : formatBytes(d.oldBytes!), formatBytes(d.newBytes)),
              key: const ValueKey('diff-sizes'),
              style: TextStyle(color: pal.text, fontSize: 13),
            ),
          ],
        ),
      );
    } else if (d.unchanged) {
      body = Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Text(l.diffUnchanged, style: TextStyle(color: pal.muted, fontSize: 12.5)),
      );
    } else {
      final rows = <Widget>[];
      for (final h in d.hunks) {
        rows.add(
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: Text(h.header, style: mono.copyWith(color: pal.accent)),
          ),
        );
        for (final line in h.lines) {
          final c = switch (line.op) {
            DiffOp.add => pal.success,
            DiffOp.remove => pal.error,
            DiffOp.same => null,
          };
          rows.add(
            DiffRow(
              op: line.op,
              text: '${line.prefix} ${line.text}',
              color: c,
              style: mono.copyWith(color: c ?? pal.text),
            ),
          );
        }
      }
      if (d.truncated) {
        rows.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 2),
            child: Text(
              l.diffTruncated(d.hiddenLines),
              key: const ValueKey('diff-truncated'),
              style: TextStyle(color: pal.muted, fontSize: 12.5),
            ),
          ),
        );
      }
      body = ConstrainedBox(
        constraints: BoxConstraints(maxHeight: widget.maxHeight),
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 8),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
          ),
        ),
      );
    }
    return Container(
      key: const ValueKey('perm-diff'),
      decoration: BoxDecoration(color: pal.surfaceHigh, borderRadius: BorderRadius.circular(Radii.sm)),
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [header, if (open) body]),
    );
  }
}

/// One diff line: tinted green (added) / red (removed), LTR monospace.
class DiffRow extends StatelessWidget {
  final DiffOp op;
  final String text;
  final Color? color;
  final TextStyle style;
  const DiffRow({super.key, required this.op, required this.text, required this.color, required this.style});
  @override
  Widget build(BuildContext context) => Container(
    color: color?.withValues(alpha: .14),
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: Text(text, textDirection: TextDirection.ltr, textAlign: TextAlign.left, style: style),
  );
}
