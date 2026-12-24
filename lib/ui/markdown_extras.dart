import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../core/artifacts.dart' show linkWorkspacePaths;
import '../core/native.dart';
import '../l10n/app_localizations.dart';
import 'artifact_view.dart' show openArtifact;
import 'markdown_math.dart';
import 'markdown_style.dart';
import 'motion.dart';
import 'theme.dart';

/// Fenced code block: language label and a copy button over a calm,
/// horizontally scrollable mono block (always left-to-right).
class CodeBlockBuilder extends MarkdownElementBuilder {
  final Palette pal;
  CodeBlockBuilder(this.pal);

  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(BuildContext context, md.Element element, TextStyle? preferredStyle, TextStyle? parentStyle) {
    var code = element.textContent;
    if (code.endsWith('\n')) code = code.substring(0, code.length - 1);
    String lang = '';
    final first = element.children?.isNotEmpty == true ? element.children!.first : null;
    if (first is md.Element) {
      final cls = first.attributes['class'] ?? '';
      if (cls.startsWith('language-')) lang = cls.substring('language-'.length);
    }
    return CodeBlock(code: code, language: lang, pal: pal);
  }
}

class CodeBlock extends StatelessWidget {
  final String code, language;
  final Palette pal;
  const CodeBlock({super.key, required this.code, required this.language, required this.pal});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(16)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 2, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      language.isEmpty ? 'code' : language,
                      style: TextStyle(color: pal.muted, fontSize: 12, fontFamily: 'monospace'),
                    ),
                  ),
                  IconButton(
                    tooltip: l.copyCode,
                    style: IconButton.styleFrom(minimumSize: const Size(44, 40)),
                    icon: Icon(Icons.content_copy_rounded, size: 16, color: pal.muted),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: code));
                      Haptics.tap();
                      showToast(context, Icons.check_circle_outline, l.copied);
                    },
                  ),
                ],
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Text(
                code,
                style: TextStyle(fontFamily: 'monospace', fontFamilyFallback: const ['Vazirmatn'], fontSize: 13, height: 1.55, color: pal.text),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// An assistant reply as Markdown: links open in the browser, workspace file
/// paths written as `code` open in the in-app viewer, code blocks get a copy button,
/// tables scroll sideways and LaTeX math renders (see markdown_math.dart).
class AssistantMarkdown extends StatelessWidget {
  final String data;
  final String workspace;
  final NativeBridge native;
  const AssistantMarkdown({super.key, required this.data, required this.workspace, this.native = const NativeBridge()});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final linked = workspace.isEmpty
        ? data
        : linkWorkspacePaths(data, (rel) {
            try {
              final full = p.normalize(p.join(workspace, rel));
              return p.isWithin(workspace, full) && File(full).existsSync();
            } catch (_) {
              return false;
            }
          });
    return MarkdownBody(
      data: linked,
      styleSheet: markdownStyle(pal),
      blockSyntaxes: mathBlockSyntaxes,
      inlineSyntaxes: mathInlineSyntaxes(),
      builders: {
        'pre': CodeBlockBuilder(pal),
        kMathInlineTag: MathInlineBuilder(pal),
        kMathBlockTag: MathBlockBuilder(pal),
      },
      onTapLink: (text, href, title) => openLink(context, href, workspace: workspace, native: native),
    );
  }
}

/// Opens a link from a reply: `neonfile:` paths in the viewer, web links in the browser.
Future<void> openLink(BuildContext context, String? href, {required String workspace, NativeBridge native = const NativeBridge()}) async {
  if (href == null || href.isEmpty) return;
  Haptics.tap();
  if (href.startsWith('neonfile:')) {
    await openArtifact(context, workspace, Uri.decodeComponent(href.substring('neonfile:'.length)), native: native);
    return;
  }
  final u = Uri.tryParse(href);
  if (u != null && (u.scheme == 'http' || u.scheme == 'https')) {
    final ok = await native.openUrl(href).catchError((_) => false);
    if (!ok && context.mounted) {
      await Clipboard.setData(ClipboardData(text: href));
      if (context.mounted) showToast(context, Icons.link_rounded, L.of(context).linkCopied);
    }
    return;
  }
  // A relative link to a workspace file.
  if (u != null && u.scheme.isEmpty && workspace.isNotEmpty) {
    await openArtifact(context, workspace, u.path, native: native);
  }
}
