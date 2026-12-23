// 0.1.5 UI: full provider errors (expand, select, copy) and tappable-looking
// workspace file paths in replies.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/l10n/app_localizations.dart';
import 'package:neonagent/ui/error_text.dart';
import 'package:neonagent/ui/markdown_extras.dart';
import 'package:neonagent/ui/theme.dart';

Widget host(Widget child, {String lang = 'en'}) => MaterialApp(
  theme: buildTheme(Brightness.light),
  locale: Locale(lang),
  supportedLocales: L.supportedLocales,
  localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
  home: Scaffold(
    body: SingleChildScrollView(child: SizedBox(width: 320, child: child)),
  ),
);

void main() {
  final long = 'Gemini: HTTP 400: INVALID_ARGUMENT: ${List.filled(40, 'Function call is missing a thought_signature.').join(' ')}';

  testWidgets('a long error starts collapsed and expands to selectable full text', (tester) async {
    await tester.pumpWidget(host(ErrorDetailText(long)));
    expect(find.text('Show more'), findsOneWidget);
    expect(find.byType(SelectableText), findsNothing);
    await tester.tap(find.text('Show more'));
    await tester.pump();
    expect(find.byType(SelectableText), findsOneWidget);
    expect((tester.widget(find.byType(SelectableText)) as SelectableText).data, long);
    expect(find.text('Show less'), findsOneWidget);
  });

  testWidgets('a short error is shown whole and selectable; copy puts it on the clipboard', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    await tester.pumpWidget(host(const ErrorDetailText('HTTP 429: RESOURCE_EXHAUSTED: quota')));
    expect(find.text('Show more'), findsNothing);
    expect(find.byType(SelectableText), findsOneWidget);
    await tester.tap(find.byTooltip('Copy error'));
    await tester.pump(const Duration(seconds: 3));
    expect(copied, 'HTTP 429: RESOURCE_EXHAUSTED: quota');
  });

  testWidgets('Persian labels render', (tester) async {
    await tester.pumpWidget(host(ErrorDetailText(long), lang: 'fa'));
    expect(find.text('بیشتر'), findsOneWidget);
  });

  testWidgets('a workspace path in a reply renders as an accent, underlined link', (tester) async {
    final ws = Directory.systemTemp.createTempSync('neon_ws');
    File('${ws.path}/notes.md').writeAsStringSync('# hi');
    File('${ws.path}/my_file_v2.txt').writeAsStringSync('x');
    await tester.pumpWidget(host(AssistantMarkdown(data: 'Saved to `notes.md` and `my_file_v2.txt`.', workspace: ws.path)));
    final rich = tester.widgetList<RichText>(find.descendant(of: find.byType(MarkdownBody), matching: find.byType(RichText)));
    for (final name in ['notes.md', 'my_file_v2.txt']) {
      TextSpan? pathSpan;
      for (final r in rich) {
        r.text.visitChildren((sp) {
          if (sp is TextSpan && sp.text == name) pathSpan = sp;
          return true;
        });
      }
      expect(pathSpan, isNotNull, reason: name);
      expect(pathSpan!.style!.color, Palette.white.accent);
      expect(pathSpan!.style!.decoration, TextDecoration.underline);
      expect(pathSpan!.recognizer, isNotNull);
    }
    ws.deleteSync(recursive: true);
  });
}
