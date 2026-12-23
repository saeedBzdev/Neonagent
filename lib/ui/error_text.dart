import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import 'motion.dart';
import 'theme.dart';

/// A provider error shown in full: wraps, can be selected, and has a copy
/// button. Long errors start collapsed to [collapsedLines]; tapping the text
/// (or "Show more") expands it.
class ErrorDetailText extends StatefulWidget {
  final String text;
  final int collapsedLines;
  final TextStyle? style;
  const ErrorDetailText(this.text, {super.key, this.collapsedLines = 3, this.style});

  @override
  State<ErrorDetailText> createState() => _ErrorDetailTextState();
}

class _ErrorDetailTextState extends State<ErrorDetailText> {
  bool open = false;

  bool _long(BoxConstraints c, TextStyle style) {
    final tp = TextPainter(
      text: TextSpan(text: widget.text, style: style),
      maxLines: widget.collapsedLines,
      textDirection: Directionality.of(context),
    )..layout(maxWidth: c.maxWidth.isFinite ? c.maxWidth : 400);
    final r = tp.didExceedMaxLines;
    tp.dispose();
    return r;
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final style = widget.style ?? TextStyle(color: pal.muted, fontSize: 12, height: 1.5);
    return LayoutBuilder(
      builder: (context, c) {
        final long = _long(c, style);
        final showAll = open || !long;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showAll)
              SelectableText(widget.text, style: style)
            else
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => open = true),
                child: Text(widget.text, style: style, maxLines: widget.collapsedLines, overflow: TextOverflow.ellipsis),
              ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (long)
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      foregroundColor: pal.accent,
                    ),
                    onPressed: () => setState(() => open = !open),
                    child: Text(open ? l.showLess : l.showMore, style: const TextStyle(fontSize: 12.5)),
                  ),
                IconButton(
                  tooltip: l.copyError,
                  style: IconButton.styleFrom(minimumSize: const Size(40, 36), foregroundColor: pal.muted),
                  icon: const Icon(Icons.content_copy_rounded, size: 15),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: widget.text));
                    Haptics.tap();
                    showToast(context, Icons.check_circle_outline, l.copied);
                  },
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
