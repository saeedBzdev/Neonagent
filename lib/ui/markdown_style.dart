import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// A complete style sheet (every text style set) so nothing falls back to
/// the legacy material defaults flutter_markdown_plus would otherwise read.
MarkdownStyleSheet markdownStyle(Palette pal) {
  TextStyle t(double size, [FontWeight w = FontWeight.w400, double height = 1.75]) =>
      TextStyle(color: pal.text, fontSize: size, fontWeight: w, height: height, fontFamily: 'Vazirmatn');
  final mono = TextStyle(fontFamily: 'monospace', fontFamilyFallback: const ['Vazirmatn'], fontSize: 13.5, color: pal.text, height: 1.55);
  return MarkdownStyleSheet(
    a: TextStyle(color: pal.accent, decoration: TextDecoration.underline, decorationColor: pal.accent.withValues(alpha: .5)),
    p: t(16),
    code: mono.copyWith(backgroundColor: pal.surfaceHigh, fontSize: 13.5),
    h1: t(22, FontWeight.w700, 1.5),
    h2: t(19, FontWeight.w700, 1.5),
    h3: t(17, FontWeight.w700, 1.5),
    h4: t(16, FontWeight.w700, 1.5),
    h5: t(15.5, FontWeight.w700, 1.5),
    h6: t(15, FontWeight.w500, 1.5),
    em: const TextStyle(fontStyle: FontStyle.italic),
    strong: const TextStyle(fontWeight: FontWeight.w700),
    del: const TextStyle(decoration: TextDecoration.lineThrough),
    blockquote: t(15).copyWith(color: pal.muted),
    img: t(14),
    checkbox: t(16).copyWith(color: pal.accent),
    blockSpacing: 12,
    listIndent: 22,
    listBullet: t(16).copyWith(color: pal.muted),
    tableHead: t(14, FontWeight.w700, 1.5),
    tableBody: t(14, FontWeight.w400, 1.5),
    // Columns take their content's width and the table scrolls sideways
    // (with a scrollbar) instead of squeezing cells on a phone screen.
    tableColumnWidth: const IntrinsicColumnWidth(),
    tableScrollbarThumbVisibility: false,
    tableBorder: TableBorder.all(color: pal.line, borderRadius: BorderRadius.circular(12)),
    tableHeadAlign: TextAlign.start,
    tableCellsPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    tableHeadCellsDecoration: BoxDecoration(color: pal.surfaceHigh),
    tableCellsDecoration: BoxDecoration(color: pal.surface),
    blockquotePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    blockquoteDecoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(14)),
    codeblockPadding: const EdgeInsets.all(14),
    codeblockDecoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(16)),
    horizontalRuleDecoration: BoxDecoration(
      border: Border(top: BorderSide(color: pal.line)),
    ),
  );
}
