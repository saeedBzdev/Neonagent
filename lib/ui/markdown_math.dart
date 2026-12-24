/// LaTeX math in replies: `$..$` / `\(..\)` inline, `$$..$$` / `\[..\]` display.
///
/// Formulas always lay out left-to-right (also inside a Persian reply) and
/// scroll horizontally when wider than the bubble; a formula that does not
/// parse falls back to its source text instead of an error box.
library;

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

const kMathInlineTag = 'math';
const kMathBlockTag = 'mathblock';

/// `$..$`: no space just inside either `$`, and the closing `$` is not followed
/// by a digit, so prices like "$5 and $10" stay plain text.
class DollarMathSyntax extends md.InlineSyntax {
  DollarMathSyntax() : super(r'\$\$((?:\\.|[^$\\])+?)\$\$|\$(?![\s$])((?:\\.|[^$\\\n])+?)(?<!\s)\$(?!\d)', startCharacter: 0x24);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final display = match[1] != null;
    final tex = (match[1] ?? match[2] ?? '').trim();
    if (tex.isEmpty) return false;
    parser.addNode(md.Element.text(kMathInlineTag, tex)..attributes['display'] = display ? '1' : '0');
    return true;
  }
}

/// `\(..\)` inline and `\[..\]` display written inside a paragraph.
class BracketMathSyntax extends md.InlineSyntax {
  BracketMathSyntax() : super(r'\\\(([\s\S]+?)\\\)|\\\[([\s\S]+?)\\\]', startCharacter: 0x5C);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final display = match[2] != null;
    final tex = (match[1] ?? match[2] ?? '').trim();
    if (tex.isEmpty) return false;
    parser.addNode(md.Element.text(kMathInlineTag, tex)..attributes['display'] = display ? '1' : '0');
    return true;
  }
}

/// A display formula on its own lines: `$$` or `\[` opens, `$$` or `\]` closes
/// (possibly on the same line). Without a closing line it stays plain text,
/// so a half-streamed formula does not swallow the rest of the reply.
class MathBlockSyntax extends md.BlockSyntax {
  const MathBlockSyntax();

  static final _open = RegExp(r'^ {0,3}(\$\$|\\\[)(.*)$');

  @override
  RegExp get pattern => _open;

  static String _closer(String opener) => opener == r'$$' ? r'$$' : r'\]';

  @override
  bool canParse(md.BlockParser parser) {
    final m = _open.firstMatch(parser.current.content);
    if (m == null) return false;
    final close = _closer(m[1]!);
    if (m[2]!.contains(close)) return m[2]!.trimRight().endsWith(close);
    for (var i = 1;; i++) {
      final next = parser.peek(i);
      if (next == null) return false;
      if (next.content.contains(close)) return true;
    }
  }

  @override
  md.Node? parse(md.BlockParser parser) {
    final m = _open.firstMatch(parser.current.content)!;
    final close = _closer(m[1]!);
    final buf = StringBuffer();
    var rest = m[2]!;
    parser.advance();
    while (true) {
      final i = rest.indexOf(close);
      if (i >= 0) {
        buf.write(rest.substring(0, i));
        break;
      }
      buf.writeln(rest);
      if (parser.isDone) break;
      rest = parser.current.content;
      parser.advance();
    }
    return md.Element.text(kMathBlockTag, buf.toString().trim());
  }
}

/// Syntaxes to hand to MarkdownBody (block and inline).
const List<md.BlockSyntax> mathBlockSyntaxes = [MathBlockSyntax()];
List<md.InlineSyntax> mathInlineSyntaxes() => [DollarMathSyntax(), BracketMathSyntax()];

/// One formula: LTR, horizontally scrollable, raw source on parse errors.
class MathView extends StatelessWidget {
  final String tex;
  final bool display;
  final Palette pal;
  const MathView({super.key, required this.tex, required this.display, required this.pal});

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(color: pal.text, fontSize: display ? 17 : 15.5);
    final math = Math.tex(
      tex,
      mathStyle: display ? MathStyle.display : MathStyle.text,
      textStyle: style,
      onErrorFallback: (_) => Text(
        display ? '\$\$$tex\$\$' : '\$$tex\$',
        style: TextStyle(fontFamily: 'monospace', fontSize: 13.5, color: pal.muted),
      ),
    );
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Semantics(
        label: tex,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: display ? const EdgeInsets.symmetric(vertical: 6) : EdgeInsets.zero,
          child: math,
        ),
      ),
    );
  }
}

class MathInlineBuilder extends MarkdownElementBuilder {
  final Palette pal;
  MathInlineBuilder(this.pal);

  @override
  Widget? visitElementAfterWithContext(BuildContext context, md.Element element, TextStyle? preferredStyle, TextStyle? parentStyle) {
    final display = element.attributes['display'] == '1';
    return Text.rich(
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: MathView(tex: element.textContent, display: display, pal: pal),
      ),
    );
  }
}

class MathBlockBuilder extends MarkdownElementBuilder {
  final Palette pal;
  MathBlockBuilder(this.pal);

  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(BuildContext context, md.Element element, TextStyle? preferredStyle, TextStyle? parentStyle) =>
      Center(child: MathView(tex: element.textContent, display: true, pal: pal));
}
