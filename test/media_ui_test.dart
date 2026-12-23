import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/l10n/app_localizations.dart';
import 'package:neonagent/ui/attachments.dart';
import 'package:neonagent/ui/chat_page.dart';
import 'package:neonagent/ui/composer.dart';
import 'package:neonagent/ui/theme.dart';

Widget host(Widget child, {String lang = 'fa'}) => MaterialApp(
  theme: buildTheme(Brightness.light),
  locale: Locale(lang),
  supportedLocales: L.supportedLocales,
  localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
  home: Scaffold(body: child),
);

void main() {
  testWidgets('composer shows picked files with remove buttons and allows sending files only', (tester) async {
    final input = TextEditingController();
    var sent = 0, attachTaps = 0;
    final removed = <Attachment>[];
    const a = Attachment(path: 'uploads/report.pdf', name: 'report.pdf', kind: 'pdf');
    await tester.pumpWidget(
      host(
        Align(
          alignment: Alignment.bottomCenter,
          child: Composer(
            controller: input,
            running: false,
            onSend: () => sent++,
            onStop: () {},
            onAttach: () => attachTaps++,
            attachments: const [a],
            onRemoveAttachment: removed.add,
            workspace: Directory.systemTemp.path,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('report.pdf'), findsOneWidget);
    await tester.tap(find.byTooltip('پیوست فایل یا عکس'));
    expect(attachTaps, 1);
    await tester.tap(find.byIcon(Icons.close));
    expect(removed, [a]);
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    expect(sent, 1, reason: 'attachments alone can be sent');
    expect(tester.takeException(), isNull);
  });

  testWidgets('generate_image tool card shows the image', (tester) async {
    final ws = Directory.systemTemp.createTempSync('na_ui');
    addTearDown(() => ws.deleteSync(recursive: true));
    final call = ToolCallRec(
      id: 'c',
      name: 'generate_image',
      args: '{"prompt":"fox"}',
      status: ToolStatus.done,
      result: 'Generated 1 image(s):\nimage: images/x.png',
    );
    await tester.pumpWidget(
      host(
        ToolCard(call: call, workspace: ws.path),
        lang: 'en',
      ),
    );
    await tester.pump();
    expect(find.text('Generate image'), findsOneWidget);
    expect(find.byType(GeneratedImages), findsOneWidget);
    expect(find.byIcon(Icons.image_outlined), findsOneWidget);
  });
}
