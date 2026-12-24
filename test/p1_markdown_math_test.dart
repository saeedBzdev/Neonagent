// Priority 1 / item 1: Markdown tables and LaTeX math in replies.
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/l10n/app_localizations.dart';
import 'package:neonagent/ui/markdown_extras.dart';
import 'package:neonagent/ui/markdown_math.dart';
import 'package:neonagent/ui/theme.dart';

Widget host(Widget child, {String lang = 'en', Brightness b = Brightness.light}) => MaterialApp(
  theme: buildTheme(b),
  locale: Locale(lang),
  supportedLocales: L.supportedLocales,
  localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

List<md.Element> mathOf(String src) {
  final doc = md.Document(
    extensionSet: md.ExtensionSet.gitHubFlavored,
    blockSyntaxes: mathBlockSyntaxes,
    inlineSyntaxes: mathInlineSyntaxes(),
    encodeHtml: false,
  );
  final out = <md.Element>[];
  void walk(List<md.Node>? nodes) {
    for (final n in nodes ?? const <md.Node>[]) {
      if (n is md.Element) {
        if (n.tag == kMathInlineTag || n.tag == kMathBlockTag) out.add(n);
        walk(n.children);
      }
    }
  }

  walk(doc.parseLines(src.split('\n')));
  return out;
}

void main() {
  group('math parsing', () {
    test(r'inline $..$ and \(..\)', () {
      final m = mathOf(r'Energy $E=mc^2$ and \(a+b\) here.');
      expect(m.map((e) => e.textContent), ['E=mc^2', 'a+b']);
      expect(m.every((e) => e.tag == kMathInlineTag && e.attributes['display'] == '0'), isTrue);
    });

    test('prices are not math', () {
      expect(mathOf(r'It costs $5 and $10 today.'), isEmpty);
      expect(mathOf(r'between $ 3 and 4 $'), isEmpty);
    });

    test(r'block $$..$$ over several lines and \[..\]', () {
      final m = mathOf('Before\n\n\$\$\n\\int_0^1 x\\,dx\n= \\frac12\n\$\$\n\nAfter\n\n\\[ a^2+b^2=c^2 \\]');
      expect(m.length, 2);
      expect(m.first.tag, kMathBlockTag);
      expect(m.first.textContent, contains(r'\frac12'));
      expect(m.last.textContent, 'a^2+b^2=c^2');
    });

    test(r'one-line $$..$$ inside a paragraph is display math', () {
      final m = mathOf(r'so $$x^2$$ holds');
      expect(m.single.attributes['display'], '1');
    });

    test('an unclosed block (still streaming) stays text', () {
      expect(mathOf('\$\$\n\\frac{1}{2'), isEmpty);
    });

    test('math inside code is left alone', () {
      expect(mathOf('`\$x\$` and\n\n```\n\$\$y\$\$\n```'), isEmpty);
    });

    test('math inside a table cell', () {
      final m = mathOf('| a | b |\n|---|---|\n| \$x^2\$ | 2 |');
      expect(m.single.textContent, 'x^2');
    });
  });

  group('rendering', () {
    for (final b in Brightness.values) {
      testWidgets('inline and block math render LTR inside a Persian reply ($b)', (tester) async {
        await tester.pumpWidget(host(
          const Directionality(
            textDirection: TextDirection.rtl,
            child: AssistantMarkdown(data: 'فرمول \$E=mc^2\$ است.\n\n\$\$\n\\sum_{i=1}^n i = \\frac{n(n+1)}{2}\n\$\$', workspace: ''),
          ),
          lang: 'fa',
          b: b,
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final views = tester.widgetList<MathView>(find.byType(MathView)).toList();
        expect(views.length, 2);
        expect(views.where((v) => v.display).length, 1);
        expect(find.byType(Math), findsNWidgets(2));
        for (final e in find.byType(Math).evaluate()) {
          expect(Directionality.of(e), TextDirection.ltr);
        }
      });
    }

    testWidgets('a bad formula shows its source, not an error', (tester) async {
      await tester.pumpWidget(host(const AssistantMarkdown(data: r'bad $\frac{1$ end', workspace: '')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(r'$\frac{1$'), findsOneWidget);
    });

    testWidgets('a wide table scrolls sideways instead of overflowing', (tester) async {
      final header = List.generate(8, (i) => 'Column number $i').join(' | ');
      final sep = List.filled(8, '---').join('|');
      final row = List.generate(8, (i) => 'value $i with words').join(' | ');
      await tester.pumpWidget(host(AssistantMarkdown(data: '| $header |\n|$sep|\n| $row |', workspace: '')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(Table), findsOneWidget);
      final scroll = find.ancestor(of: find.byType(Table), matching: find.byType(SingleChildScrollView));
      expect(tester.widgetList<SingleChildScrollView>(scroll).any((s) => s.scrollDirection == Axis.horizontal), isTrue);
    });

    testWidgets('a Persian table follows the reply direction (RTL)', (tester) async {
      await tester.pumpWidget(host(
        const Directionality(
          textDirection: TextDirection.rtl,
          child: AssistantMarkdown(data: '| نام | مقدار |\n|---|---|\n| الف | ۱ |', workspace: ''),
        ),
        lang: 'fa',
        b: Brightness.dark,
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final nameX = tester.getCenter(find.text('نام')).dx;
      final valueX = tester.getCenter(find.text('مقدار')).dx;
      expect(nameX, greaterThan(valueX), reason: 'first column on the right in RTL');
    });
  });
}
