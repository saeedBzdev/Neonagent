import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/l10n/app_localizations.dart';
import 'package:neonagent/ui/chat_page.dart';
import 'package:neonagent/ui/motion.dart';
import 'package:neonagent/ui/permission_sheet.dart';
import 'package:neonagent/ui/theme.dart';

Widget host(Widget child, {String lang = 'en'}) => MaterialApp(
  theme: buildTheme(Brightness.light),
  locale: Locale(lang),
  supportedLocales: L.supportedLocales,
  localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
  home: Scaffold(
    body: Padding(padding: const EdgeInsets.all(16), child: child),
  ),
);

void main() {
  final call = ToolCallRec(id: 'c', name: 'shell', args: '{"command":"ls"}', status: ToolStatus.done, result: 'a.txt');

  testWidgets('reduced motion: tool card opens in a single frame', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(host(ToolCard(call: call)));
    expect(find.text('a.txt'), findsNothing);
    await tester.tap(find.text('Shell command'));
    await tester.pump(); // one frame, no settling needed
    expect(find.text('a.txt'), findsOneWidget);
    expect(Motion.of(tester.element(find.byType(ToolCard))).base, Duration.zero);
  });

  testWidgets('tool card animates open normally and collapses again', (tester) async {
    await tester.pumpWidget(host(ToolCard(call: call)));
    await tester.tap(find.text('Shell command'));
    await tester.pumpAndSettle();
    expect(find.text('a.txt'), findsOneWidget);
    await tester.tap(find.text('Shell command'));
    await tester.pumpAndSettle();
    expect(find.text('a.txt'), findsNothing);
  });

  testWidgets('permission sheet: sensitive Allow arms after a delay, dismiss = deny', (tester) async {
    PermissionAnswer? result;
    await tester.pumpWidget(
      host(
        Builder(
          builder: (context) => TextButton(onPressed: () async => result = await askPermission(context, call), child: const Text('go')),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Allow once'), warnIfMissed: false); // not armed yet
    await tester.pump();
    expect(result, isNull);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('perm-args')), findsOneWidget); // exact input is shown
    expect(find.text('Always allow this tool'), findsNothing); // never "always" for a sensitive tool
    expect(find.text('Allow in this chat'), findsNothing);
    await tester.tap(find.text('Allow once'));
    await tester.pumpAndSettle();
    expect(result, PermissionAnswer.once);

    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10)); // scrim
    await tester.pumpAndSettle();
    expect(result, PermissionAnswer.deny);
  });

  testWidgets('pill switch reports taps and ignores re-selecting', (tester) async {
    final picks = <String>[];
    await tester.pumpWidget(
      host(
        PillSwitch<String>(options: const [('system', 'System'), ('fa', 'فارسی'), ('en', 'English')], value: 'fa', onChanged: picks.add),
        lang: 'fa',
      ),
    );
    await tester.tap(find.text('English'));
    await tester.tap(find.text('فارسی'));
    await tester.pumpAndSettle();
    expect(picks, ['en']);
  });
}
