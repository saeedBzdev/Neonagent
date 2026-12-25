/// PDF export (pure Dart `pdf` package, no native code). Text runs in
/// Vazirmatn (Persian + Latin), code and LaTeX in Fira Mono. Each paragraph
/// picks its own direction. Math is printed as its LaTeX source.
library;

import 'dart:isolate';
import 'dart:typed_data';

import 'package:intl/intl.dart' show Bidi;
import 'package:pdf/pdf.dart';
// The package's own Arabic-script shaper, used for Persian runs inside LTR
// lines (code, English paragraphs), which the package only shapes in RTL text.
// ignore: implementation_imports
import 'package:pdf/src/pdf/font/arabic.dart' as arabic;
import 'package:pdf/widgets.dart' as pw;

import 'chat_export.dart';

/// Font files the PDF embeds (read from the app's assets by the caller).
class ExportFonts {
  final ByteData regular;
  final ByteData bold;
  final ByteData mono;
  const ExportFonts({required this.regular, required this.bold, required this.mono});
}

/// Renders [doc] on a background isolate (fonts and layout are CPU heavy).
Future<Uint8List> buildPdfAsync(ExportDoc doc, ExportFonts fonts) => Isolate.run(() => buildPdf(doc, fonts));

const _codeBg = PdfColor.fromInt(0xFFF1F3F5);
const _rule = PdfColor.fromInt(0xFFD0D4D9);
const _muted = PdfColor.fromInt(0xFF5F6670);
const _accent = PdfColor.fromInt(0xFF0B7A75);
const _userBg = PdfColor.fromInt(0xFFEAF4F3);

const double _base = 10.5;
const double _mono = 8.6;
const int _codeChunk = 14; // lines per code box, so a box never outgrows a page
const int _codeWrap = 92; // hard wrap for long code lines (mono, A4)

Future<Uint8List> buildPdf(ExportDoc doc, ExportFonts fonts) async {
  final regular = pw.Font.ttf(fonts.regular);
  final bold = pw.Font.ttf(fonts.bold);
  final mono = pw.Font.ttf(fonts.mono);
  final glyphs = _Glyphs([fonts.regular, fonts.mono]);
  final pdf = pw.Document(title: doc.title, creator: 'Neon Agent', producer: 'Neon Agent', compress: true);
  final r = _Renderer(regular: regular, bold: bold, mono: mono, glyphs: glyphs);
  final titleRtl = r.isRtl(doc.title);

  pdf.addPage(
    pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(42, 36, 42, 36),
        theme: pw.ThemeData.withFont(base: regular, bold: bold, fontFallback: [mono]).copyWith(
          defaultTextStyle: pw.TextStyle(font: regular, fontBold: bold, fontSize: _base, lineSpacing: 2.5, fontFallback: [mono, regular]),
        ),
      ),
      maxPages: 2000,
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      header: (ctx) => ctx.pageNumber == 1
          ? pw.SizedBox()
          : pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 10),
              padding: const pw.EdgeInsets.only(bottom: 4),
              decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _rule, width: .5))),
              child: r.text(doc.title, size: 8.5, color: _muted, rtl: titleRtl, maxLines: 1),
            ),
      footer: (ctx) => pw.Container(
        alignment: pw.Alignment.center,
        margin: const pw.EdgeInsets.only(top: 8),
        child: r.text(
          doc.pageTemplate.replaceAll('$kPageMark', '${ctx.pageNumber}').replaceAll('$kTotalMark', '${ctx.pagesCount}'),
          size: 8,
          color: _muted,
          rtl: r.isRtl(doc.pageTemplate),
          align: pw.TextAlign.center,
          fill: false,
        ),
      ),
      build: (ctx) => [
        r.text(doc.title, size: 18, bold: true, rtl: titleRtl),
        pw.SizedBox(height: 4),
        r.text(doc.exportedLine, size: 8.5, color: _muted, rtl: r.isRtl(doc.exportedLine)),
        if (doc.hasMath) ...[pw.SizedBox(height: 2), r.text(doc.mathNote, size: 8.5, color: _muted, rtl: r.isRtl(doc.mathNote))],
        pw.SizedBox(height: 10),
        for (final s in doc.sections) ...r.section(doc, s),
      ],
    ),
  );
  return pdf.save();
}

/// Which characters the embedded fonts can draw; the rest (emoji, rare
/// scripts) are dropped instead of printing empty boxes.
class _Glyphs {
  final List<Set<int>> _maps;
  _Glyphs(List<ByteData> fonts) : _maps = [for (final f in fonts) TtfParser(f).charToGlyphIndexMap.keys.toSet()];
  final _cache = <int, bool>{};
  bool has(int rune) => _cache.putIfAbsent(rune, () => rune < 0x20 || rune == 0x200C || rune == 0x200D || _maps.any((m) => m.contains(rune)));
  String clean(String s) {
    final b = StringBuffer();
    for (final c in s.runes) {
      if (c == 0x09) {
        b.write('    ');
      } else if (has(c)) {
        b.writeCharCode(c);
      }
    }
    return b.toString();
  }
}

final _rtlRun = RegExp(r'[\u0600-\u06FF\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF]+(?:[ \u200C]+[\u0600-\u06FF\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF]+)*');

/// For text drawn left to right: each Persian / Arabic run is shaped and put
/// in visual order, so it reads correctly between Latin words.
String ltrVisual(String s) {
  if (!_rtlRun.hasMatch(s)) return s;
  return s.replaceAllMapped(_rtlRun, (m) => [for (final w in m[0]!.split(' ').reversed) arabic.convert(w)].join(' '));
}

class _Span {
  final String text;
  final bool mono, bold;
  const _Span(this.text, {this.mono = false, this.bold = false});
}

class _Renderer {
  final pw.Font regular, bold, mono;
  final _Glyphs glyphs;
  _Renderer({required this.regular, required this.bold, required this.mono, required this.glyphs});

  bool isRtl(String s) {
    final t = s.trim();
    if (t.isEmpty) return false;
    return Bidi.detectRtlDirectionality(t.length > 400 ? t.substring(0, 400) : t);
  }

  pw.TextDirection _dir(bool rtl) => rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr;

  /// [fill]: take the full line width, so right-aligned (RTL) text sits on the right.
  pw.Widget text(String s, {double size = _base, bool bold = false, PdfColor? color, required bool rtl, pw.TextAlign? align, int? maxLines, bool fill = true}) =>
      _fill(fill, _text(s, size: size, bold: bold, color: color, rtl: rtl, align: align, maxLines: maxLines));

  pw.Widget _fill(bool on, pw.Widget w) => on ? pw.SizedBox(width: double.infinity, child: w) : w;

  pw.Widget _text(String s, {required double size, required bool bold, PdfColor? color, required bool rtl, pw.TextAlign? align, int? maxLines}) => pw.Text(
    rtl ? glyphs.clean(s) : ltrVisual(glyphs.clean(s)),
    textDirection: _dir(rtl),
    textAlign: align ?? (rtl ? pw.TextAlign.right : pw.TextAlign.left),
    maxLines: maxLines,
    style: pw.TextStyle(fontSize: size, font: bold ? this.bold : regular, color: color),
  );

  List<pw.Widget> section(ExportDoc doc, ExportSection s) {
    final headRtl = isRtl(s.heading);
    final out = <pw.Widget>[
      pw.Container(
        margin: const pw.EdgeInsets.only(top: 10, bottom: 6),
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: pw.BoxDecoration(
          color: s.user ? _userBg : null,
          border: const pw.Border(bottom: pw.BorderSide(color: _rule, width: .6)),
        ),
        child: pw.Row(
          children: headRtl
              ? [text(s.time, size: 8, color: _muted, rtl: false, fill: false), pw.Spacer(), text(s.heading, size: 11.5, bold: true, color: _accent, rtl: true, fill: false)]
              : [text(s.heading, size: 11.5, bold: true, color: _accent, rtl: false, fill: false), pw.Spacer(), text(s.time, size: 8, color: _muted, rtl: false, fill: false)],
        ),
      ),
    ];
    if (s.plan.isNotEmpty) {
      final rtl = isRtl(doc.planLabel);
      out.add(pw.Padding(padding: const pw.EdgeInsets.only(bottom: 2), child: text(doc.planLabel, size: 9.5, bold: true, rtl: rtl)));
      for (final (done, t) in s.plan) {
        // ☑ / ☐ are not in the bundled fonts: plain [x] / [ ] instead.
        out.add(pw.Padding(padding: const pw.EdgeInsets.only(bottom: 1), child: text('${done ? '[x]' : '[ ]'} $t', size: 9.5, rtl: isRtl(t))));
      }
      out.add(pw.SizedBox(height: 6));
    }
    if (s.tools.isNotEmpty) {
      final line = s.tools.map((t) => t.replaceAll('`', '')).join('   ·   ');
      out.add(pw.Padding(padding: const pw.EdgeInsets.only(bottom: 6), child: text('${doc.toolsLabel}: $line', size: 8.5, color: _muted, rtl: isRtl(doc.toolsLabel))));
    }
    out.addAll(blocks(s.body));
    for (final (label, items) in [(doc.attachmentsLabel, s.attachments), (doc.filesLabel, s.files)]) {
      if (items.isEmpty) continue;
      final line = '$label: ${items.join(', ')}';
      out.add(pw.Padding(padding: const pw.EdgeInsets.only(top: 4), child: text(line, size: 8.5, color: _muted, rtl: isRtl(label))));
    }
    if (s.error != null) {
      out.add(pw.Padding(padding: const pw.EdgeInsets.only(top: 4), child: text('${doc.errorLabel}: ${s.error!}', size: 9, color: PdfColors.red800, rtl: isRtl(s.error!))));
    }
    return out;
  }

  // ------------------------------------------------------------- blocks

  List<pw.Widget> blocks(String md) {
    final out = <pw.Widget>[];
    final lines = md.replaceAll('\r\n', '\n').split('\n');
    final para = <String>[];
    void flush() {
      if (para.isEmpty) return;
      out.add(paragraph(para.join('\n')));
      para.clear();
    }

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final t = line.trim();
      final fence = RegExp(r'^\s{0,3}(`{3,}|~{3,})\s*([^`\s]*)').firstMatch(line);
      if (fence != null) {
        flush();
        final mark = fence.group(1)!;
        final body = <String>[];
        i++;
        while (i < lines.length && !(lines[i].trim().startsWith(mark[0] * mark.length) && lines[i].trim().replaceAll(mark[0], '').isEmpty)) {
          body.add(lines[i]);
          i++;
        }
        out.addAll(code(body.join('\n'), label: fence.group(2) ?? ''));
        continue;
      }
      if (t.startsWith(r'$$') || t.startsWith(r'\[')) {
        flush();
        final close = t.startsWith(r'$$') ? r'$$' : r'\]';
        final body = <String>[t];
        if (!(t.length > 2 && t.endsWith(close))) {
          i++;
          while (i < lines.length) {
            body.add(lines[i]);
            if (lines[i].trim().endsWith(close)) break;
            i++;
          }
        }
        out.addAll(code(body.join('\n'), label: 'LaTeX'));
        continue;
      }
      if (t.contains('|') && i + 1 < lines.length && _tableSep.hasMatch(lines[i + 1])) {
        flush();
        final rows = <List<String>>[_cells(line)];
        i += 2;
        while (i < lines.length && lines[i].trim().contains('|') && lines[i].trim().isNotEmpty) {
          rows.add(_cells(lines[i]));
          i++;
        }
        i--;
        out.add(table(rows));
        continue;
      }
      if (t.isEmpty) {
        flush();
        continue;
      }
      final h = RegExp(r'^(#{1,6})\s+(.*)$').firstMatch(t);
      if (h != null) {
        flush();
        final level = h.group(1)!.length;
        out.add(pw.Padding(padding: const pw.EdgeInsets.only(top: 6, bottom: 3), child: rich(h.group(2)!.replaceAll(RegExp(r'\s#+$'), ''), size: [15.0, 13.5, 12.0, 11.0, 10.5, 10.5][level - 1], bold: true)));
        continue;
      }
      if (RegExp(r'^([-*_])(\s*\1){2,}$').hasMatch(t)) {
        flush();
        out.add(pw.Divider(color: _rule, thickness: .5));
        continue;
      }
      final li = RegExp(r'^(\s*)([-*+]|\d{1,3}[.)])\s+(.*)$').firstMatch(line);
      if (li != null) {
        flush();
        final depth = (li.group(1)!.replaceAll('\t', '    ').length ~/ 2).clamp(0, 4);
        final marker = RegExp(r'^\d').hasMatch(li.group(2)!) ? li.group(2)! : '•';
        final body = li.group(3)!.replaceFirst(RegExp(r'^\[( |x|X)\]\s'), '');
        final checked = li.group(3)!.startsWith(RegExp(r'\[(x|X)\]')) ? '☑ ' : (li.group(3)!.startsWith('[ ]') ? '☐ ' : '');
        final rtl = isRtl(body);
        out.add(
          pw.Padding(
            padding: rtl ? pw.EdgeInsets.only(right: 10.0 + depth * 12, bottom: 2) : pw.EdgeInsets.only(left: 10.0 + depth * 12, bottom: 2),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                if (!rtl) ...[text(marker, rtl: false, fill: false), pw.SizedBox(width: 5)],
                pw.Expanded(child: rich('$checked$body', rtl: rtl)),
                if (rtl) ...[pw.SizedBox(width: 5), text(marker, rtl: false, fill: false)],
              ],
            ),
          ),
        );
        continue;
      }
      final q = RegExp(r'^>\s?(.*)$').firstMatch(t);
      if (q != null) {
        flush();
        final body = q.group(1)!;
        final rtl = isRtl(body);
        out.add(
          pw.Container(
            margin: const pw.EdgeInsets.symmetric(vertical: 2),
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: pw.BoxDecoration(border: rtl ? const pw.Border(right: pw.BorderSide(color: _rule, width: 2)) : const pw.Border(left: pw.BorderSide(color: _rule, width: 2))),
            child: rich(body, rtl: rtl, color: _muted),
          ),
        );
        continue;
      }
      para.add(line);
    }
    flush();
    return out;
  }

  static final _tableSep = RegExp(r'^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)*\|?\s*$');

  static List<String> _cells(String line) {
    var t = line.trim();
    if (t.startsWith('|')) t = t.substring(1);
    if (t.endsWith('|') && !t.endsWith(r'\|')) t = t.substring(0, t.length - 1);
    return [for (final c in t.split(RegExp(r'(?<!\\)\|'))) c.trim().replaceAll(r'\|', '|')];
  }

  pw.Widget paragraph(String s) => pw.Padding(padding: const pw.EdgeInsets.only(bottom: 5), child: rich(s));

  /// A paragraph with **bold**, `code` and inline math in mono.
  pw.Widget rich(String s, {double size = _base, bool bold = false, bool? rtl, PdfColor? color, bool fill = true}) {
    final dirRtl = rtl ?? isRtl(_plain(s));
    final spans = [
      for (final sp in _inline(s))
        pw.TextSpan(
          text: dirRtl ? glyphs.clean(sp.text) : ltrVisual(glyphs.clean(sp.text)),
          style: pw.TextStyle(
            font: sp.mono ? mono : (bold || sp.bold ? this.bold : regular),
            fontSize: sp.mono ? size * .88 : size,
            color: color,
            background: sp.mono ? const pw.BoxDecoration(color: _codeBg) : null,
          ),
        ),
    ];
    final t = pw.RichText(
      textDirection: _dir(dirRtl),
      textAlign: dirRtl ? pw.TextAlign.right : pw.TextAlign.left,
      text: pw.TextSpan(children: spans),
    );
    return fill ? _fill(true, t) : pw.Align(alignment: dirRtl ? pw.Alignment.centerRight : pw.Alignment.centerLeft, child: t);
  }

  static final _inlineRe = RegExp(
    r'(`+)([\s\S]+?)\1' // code
    r'|(\$\$[\s\S]+?\$\$|\\\([\s\S]+?\\\)|(?<![\\$\w])\$[^\s$][^$\n]*?(?<!\s)\$(?!\w))' // math
    r'|\*\*([\s\S]+?)\*\*|__([\s\S]+?)__' // bold
    r'|!\[([^\]]*)\]\(([^)\s]*)[^)]*\)' // image
    r'|\[([^\]]+)\]\(([^)\s]*)[^)]*\)', // link
  );

  static List<_Span> _inline(String s) {
    final out = <_Span>[];
    var at = 0;
    for (final m in _inlineRe.allMatches(s)) {
      if (m.start > at) out.add(_Span(_soft(s.substring(at, m.start))));
      if (m.group(1) != null) {
        out.add(_Span(m.group(2)!.trim(), mono: true));
      } else if (m.group(3) != null) {
        out.add(_Span(m.group(3)!, mono: true));
      } else if (m.group(4) != null || m.group(5) != null) {
        out.add(_Span(_soft(m.group(4) ?? m.group(5)!), bold: true));
      } else if (m.group(7) != null) {
        out.add(_Span('[${m.group(6)!.isEmpty ? 'image' : m.group(6)}]'));
      } else {
        final label = m.group(8)!, url = m.group(9)!;
        out.add(_Span(url.isEmpty || url == label ? label : '$label ($url)'));
      }
      at = m.end;
    }
    if (at < s.length) out.add(_Span(_soft(s.substring(at))));
    return out;
  }

  /// Drops single-star emphasis and escape backslashes.
  static String _soft(String s) => s.replaceAllMapped(RegExp(r'(?<![\w*])\*(?!\s)([^*\n]+?)(?<!\s)\*(?![\w*])'), (m) => m[1]!).replaceAllMapped(RegExp(r'\\([\\`*_{}\[\]()#+\-.!|>~])'), (m) => m[1]!);

  static String _plain(String s) => s.replaceAll(RegExp(r'`[^`]*`|\$[^$]*\$|\[[^\]]*\]\([^)]*\)|[*_#>|]'), ' ');

  /// Code (and display math): always LTR, mono, on a tinted box. Split into
  /// chunks so a long listing can break across pages.
  List<pw.Widget> code(String src, {String label = ''}) {
    final lines = <String>[];
    for (final raw in src.replaceAll('\t', '    ').split('\n')) {
      var l = raw;
      while (l.length > _codeWrap) {
        lines.add(l.substring(0, _codeWrap));
        l = '  ${l.substring(_codeWrap)}';
      }
      lines.add(l);
    }
    final chunks = <List<String>>[];
    for (var i = 0; i < lines.length; i += _codeChunk) {
      chunks.add(lines.sublist(i, i + _codeChunk > lines.length ? lines.length : i + _codeChunk));
    }
    if (chunks.isEmpty) chunks.add(['']);
    return [
      for (var c = 0; c < chunks.length; c++)
        pw.Container(
          width: double.infinity,
          margin: pw.EdgeInsets.only(top: c == 0 ? 3 : 0, bottom: c == chunks.length - 1 ? 7 : 0),
          padding: pw.EdgeInsets.fromLTRB(8, c == 0 ? 6 : 1, 8, c == chunks.length - 1 ? 6 : 1),
          color: _codeBg,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              if (c == 0 && label.isNotEmpty)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 3),
                  child: pw.Text(glyphs.clean(label), textDirection: pw.TextDirection.ltr, style: pw.TextStyle(font: mono, fontSize: 7, color: _muted)),
                ),
              pw.Text(
                ltrVisual(glyphs.clean(chunks[c].join('\n'))),
                textDirection: pw.TextDirection.ltr,
                textAlign: pw.TextAlign.left,
                style: pw.TextStyle(font: mono, fontSize: _mono, lineSpacing: 1.5, fontFallback: [regular]),
              ),
            ],
          ),
        ),
    ];
  }

  /// A Markdown table as a real PDF table; RTL tables run right to left.
  pw.Widget table(List<List<String>> rows) {
    final cols = rows.map((r) => r.length).fold<int>(0, (a, b) => a > b ? a : b);
    final norm = [
      for (final r in rows) [...r, for (var i = r.length; i < cols; i++) ''],
    ];
    final rtl = isRtl(norm.expand((r) => r).map(_plain).join(' '));
    final ordered = rtl ? [for (final r in norm) r.reversed.toList()] : norm;
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Table(
        border: pw.TableBorder.all(color: _rule, width: .5),
        defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
        children: [
          for (var i = 0; i < ordered.length; i++)
            pw.TableRow(
              decoration: i == 0 ? const pw.BoxDecoration(color: _codeBg) : null,
              repeat: i == 0,
              children: [
                for (final c in ordered[i])
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                    child: rich(c, size: 9, bold: i == 0, fill: false),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
