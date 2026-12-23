import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// A complete style sheet (every text style set) so nothing falls back to
/// the legacy material defaults flutter_markdown_plus would otherwise read.
MarkdownStyleSheet markdownStyle(Palette pal) {
  TextStyle t(double size, [FontWeight w = FontWeight.w400]) =>
      TextStyle(color: pal.text, fontSize: size, fontWeight: w, height: 1.7, fontFamily: 'Vazirmatn');
  final mono = TextStyle(fontFamily: 'monospace', fontSize: 13, color: pal.accent, height: 1.5);
  return MarkdownStyleSheet(
    a: TextStyle(color: pal.accent, decoration: TextDecoration.underline, decorationColor: pal.accent),
    p: t(15),
    code: mono.copyWith(backgroundColor: pal.card),
    h1: t(22, FontWeight.w800),
    h2: t(19, FontWeight.w700),
    h3: t(17, FontWeight.w700),
    h4: t(16, FontWeight.w700),
    h5: t(15, FontWeight.w700),
    h6: t(14, FontWeight.w700),
    em: const TextStyle(fontStyle: FontStyle.italic),
    strong: const TextStyle(fontWeight: FontWeight.w700),
    del: const TextStyle(decoration: TextDecoration.lineThrough),
    blockquote: t(14).copyWith(color: pal.muted),
    img: t(14),
    checkbox: t(15).copyWith(color: pal.accent),
    blockSpacing: 10,
    listIndent: 22,
    listBullet: t(15),
    tableHead: t(14, FontWeight.w700),
    tableBody: t(14),
    tableBorder: TableBorder.all(color: pal.line),
    tableCellsPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    blockquotePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    blockquoteDecoration: BoxDecoration(
      color: pal.card,
      border: BorderDirectional(start: BorderSide(color: pal.accent, width: 3)),
    ),
    codeblockPadding: const EdgeInsets.all(12),
    codeblockDecoration: BoxDecoration(
      color: pal.card,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: pal.line),
    ),
    horizontalRuleDecoration: BoxDecoration(
      border: Border(top: BorderSide(color: pal.line)),
    ),
  );
}
