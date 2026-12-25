import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/export/chat_export.dart';
import 'package:neonagent/core/export/export_files.dart';
import 'package:neonagent/core/export/pdf_export.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/native.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/l10n/app_localizations.dart';
import 'package:neonagent/tools/web/web_common.dart' show kKeenableKeyId;
import 'package:neonagent/ui/chat/export_sheet.dart';
import 'package:neonagent/ui/chat/message_widgets.dart';
import 'package:path/path.dart' as p;

const _key = 'sk-proj-ABCDEFGHIJKLMNOPQRSTUVWX1234567890';
const _custom = 'my-own-gateway-token-9f8e7d';

ExportLabels _labels() => ExportLabels(
  you: 'شما',
  assistant: 'دستیار',
  exportedOn: 'تاریخ خروجی',
  tools: 'ابزارها',
  attachments: 'پیوست‌ها',
  files: 'فایل‌ها',
  error: 'خطا',
  mathNote: 'Math is shown as its LaTeX source.',
  pageTemplate: 'صفحهٔ $kPageMark از $kTotalMark',
  status: (s) => s == 'done' ? 'انجام شد' : s,
);

Chat _chat() {
  final at = DateTime(2026, 12, 25, 19, 5);
  return Chat(
    title: 'گزارش Flutter و PDF',
    messages: [
      ChatMessage(
        role: 'user',
        at: at,
        content: 'سلام! یک جدول و کد Python بده. کلید من $_key است.',
        attachments: [Attachment(path: 'uploads/report.pdf', name: 'report.pdf', mime: 'application/pdf', kind: 'pdf', size: 10)],
      ),
      ChatMessage(
        role: 'assistant',
        at: at,
        provider: 'OpenAI',
        toolCalls: [ToolCallRec(id: 't1', name: 'web_search', args: '{"q":"$_custom"}', status: ToolStatus.done, result: 'secret result $_custom')],
        content: '''## نتیجه

این یک پاراگراف **فارسی** با `inline code` است.

This is an English paragraph with math \$E=mc^2\$ and the words سلام دنیا inside.

| نام | مقدار |
|---|---|
| alpha | ۱ |
| بتا | 2 |

```python
def hello(name):
    # سلام
    print(f"hi {name}")
```

\$\$
\\int_0^1 x^2\\,dx = \\frac{1}{3}
\$\$

- مورد اول
- second item 🚀
''',
        artifacts: ['out/chart.png'],
      ),
    ],
  );
}

ExportFonts _fonts() {
  ByteData f(String p) => ByteData.sublistView(File(p).readAsBytesSync());
  return ExportFonts(regular: f('assets/fonts/Vazirmatn-Regular.ttf'), bold: f('assets/fonts/Vazirmatn-Bold.ttf'), mono: f('assets/fonts/FiraMono-Regular.ttf'));
}

void main() {
  uiTests();
  messageActionTests();

  test('markdown keeps mixed fa/en text, code fences, tables and math source', () {
    final d = buildExportDoc(_chat(), _labels(), title: _chat().title, secrets: [_custom], now: DateTime(2026, 12, 25, 20));
    final md = exportToMarkdown(d, _labels());
    expect(md, startsWith('# گزارش Flutter و PDF\n'));
    expect(md, contains('_تاریخ خروجی: 2026-12-25 20:00_'));
    expect(md, contains('## شما'));
    expect(md, contains('## دستیار · OpenAI'));
    expect(md, contains('```python\ndef hello(name):\n    # سلام\n'));
    expect(md, contains('| نام | مقدار |\n|---|---|\n| alpha | ۱ |'));
    expect(md, contains(r'$$' '\n' r'\int_0^1 x^2\,dx = \frac{1}{3}'));
    expect(md, contains(r'$E=mc^2$'));
    expect(md, contains('- `web_search` — انجام شد'));
    expect(md, contains('**پیوست‌ها:** `report.pdf`'));
    expect(md, contains('`chart.png`'));
    expect(md, isNot(contains('uploads/')));
  });

  test('no API keys, tool arguments or tool results in the output', () {
    final d = buildExportDoc(_chat(), _labels(), title: 'x', secrets: [_custom, 'short']);
    final md = exportToMarkdown(d, _labels());
    expect(md, isNot(contains(_key)));
    expect(md, isNot(contains(_custom)));
    expect(md, isNot(contains('secret result')));
    expect(md, contains(kRedacted));
    expect(redactSecrets('Authorization: Bearer abcdefghijklmnop1234'), isNot(contains('abcdefghijklmnop1234')));
    expect(redactSecrets('https://x.dev/v1?key=AIzaSyA1234567890abcdefghijklmnopqrstu&q=1'), isNot(contains('AIzaSy')));
    expect(redactSecrets('api_key = "zzzzzzzzzzzz"'), isNot(contains('zzzzzzzzzzzz')));
    expect(redactSecrets('ghp_abcdefghijklmnopqrstuvwxyz0123'), kRedacted);
    expect(redactSecrets('plain text, no keys'), 'plain text, no keys');
  });

  test('single message export holds only that message', () {
    final c = _chat();
    final md = exportToMarkdown(buildExportDoc(c, _labels(), title: c.title, only: c.messages.first), _labels());
    expect(md, contains('## شما'));
    expect(md, isNot(contains('## دستیار')));
  });

  test('an unclosed code fence is closed so later sections stay readable', () {
    final c = Chat(title: 't', messages: [ChatMessage(role: 'assistant', content: '```dart\nvoid main() {}'), ChatMessage(role: 'user', content: 'next')]);
    final md = exportToMarkdown(buildExportDoc(c, _labels(), title: 't'), _labels());
    expect('```'.allMatches(md).length, 2);
  });

  test('PDF for fa+en is a real, non-empty PDF without secrets', () async {
    final d = buildExportDoc(_chat(), _labels(), title: _chat().title, secrets: [_custom]);
    final bytes = await buildPdf(d, _fonts());
    expect(bytes.length, greaterThan(2000));
    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
    final raw = latin1.decode(bytes);
    expect(raw, isNot(contains(_key)));
    expect(raw, isNot(contains(_custom)));
    if (Platform.environment['EXPORT_PDF_OUT'] case final out?) File(out).writeAsBytesSync(bytes);
  });

  test('PDF handles a long chat with long code over several pages', () async {
    final long = List.generate(200, (i) => 'line $i ${'x' * (i % 3 == 0 ? 150 : 20)}').join('\n');
    final c = Chat(
      title: 'long',
      messages: [
        for (var i = 0; i < 6; i++) ...[
          ChatMessage(role: 'user', content: 'پرسش شماره $i'),
          ChatMessage(role: 'assistant', content: 'Answer $i\n\n```\n$long\n```\n\n${'متن طولانی فارسی ' * 200}'),
        ],
      ],
    );
    final bytes = await buildPdfAsync(buildExportDoc(c, _labels(), title: 'long'), _fonts());
    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
    expect(RegExp(r'/Type\s*/Page\b').allMatches(latin1.decode(bytes)).length, greaterThan(5));
    if (Platform.environment['EXPORT_PDF_OUT'] case final out?) File('$out.long.pdf').writeAsBytesSync(bytes);
  });

  test('file names are safe and keep the title', () {
    final n = exportFileName('a/b: گفتگو?', DateTime(2026, 1, 2, 3, 4), 'md');
    expect(n, 'a b گفتگو 2026-01-02_0304.md');
    expect(exportFileName('..', DateTime(2026), 'pdf'), startsWith('chat '));
  });
}

// ------------------------------------------------------------------ UI flow

Directory _tmp() {
  final d = Directory.systemTemp.createTempSync('na_p9');
  addTearDown(() async {
    await Hive.close();
    try {
      d.deleteSync(recursive: true);
    } catch (_) {}
  });
  return d;
}

Future<void> _until(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }
}

void uiTests() {
  const native = MethodChannel('neonagent/native');

  Future<AppState> state() async {
    final s = AppState(secrets: MemorySecretStore());
    await s.init(_tmp().path);
    await s.secrets.write(kKeenableKeyId, _custom);
    s.startTemporaryChat();
    s.tempChat!.messages
      ..add(ChatMessage(role: 'user', content: 'کلید: $_custom و $_key'))
      ..add(ChatMessage(role: 'assistant', content: 'Hello **world**\n\n```dart\nvoid main() {}\n```'));
    return s;
  }

  Future<void> host(WidgetTester tester, AppState s) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: L.supportedLocales,
        localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(onPressed: () => showExportSheet(ctx, s, s.tempChat!), child: const Text('go')),
          ),
        ),
      ),
    );
  }

  testWidgets('temporary chat: Save as Markdown goes through SAF, no secrets, temp file removed, nothing stored', (tester) async {
    late AppState s;
    await tester.runAsync(() async => s = await state());
    String? saved;
    var externalDuring = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(native, (c) async {
      if (c.method == 'saveFileFrom') {
        externalDuring = ExternalUi.active;
        final a = c.arguments as Map;
        expect(a['name'], endsWith('.md'));
        expect(a['mime'], 'text/markdown');
        expect(p.isWithin(exportTmpDir(s.dataDir), a['path'] as String), isTrue);
        saved = File(a['path'] as String).readAsStringSync();
        return 'content://saved';
      }
      return null;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(native, null));
    await host(tester, s);
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('This chat is temporary. The file is only kept where you choose to put it.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('export-save-md')));
    await _until(tester, () => saved != null && find.text('File saved').evaluate().isNotEmpty);
    expect(externalDuring, isTrue, reason: 'the app lock grace covers the Save as screen');
    expect(saved, startsWith('# Temporary chat'));
    expect(saved, contains('```dart\nvoid main() {}\n```'));
    expect(saved, isNot(contains(_custom)));
    expect(saved, isNot(contains(_key)));
    await _until(tester, () => Directory(exportTmpDir(s.dataDir)).listSync().isEmpty);
    expect(Directory(exportTmpDir(s.dataDir)).listSync(), isEmpty);
    expect(s.chats, isEmpty, reason: 'a temporary chat is never persisted by an export');
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });

  testWidgets('Share as PDF hands a real PDF to the share sheet, then deletes it', (tester) async {
    late AppState s;
    await tester.runAsync(() async => s = await state());
    Uint8List? shared;
    String? path;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(native, (c) async {
      if (c.method == 'openFile') {
        final a = c.arguments as Map;
        expect(a['share'], isTrue);
        expect(a['mime'], 'application/pdf');
        path = a['path'] as String;
        shared = File(path!).readAsBytesSync();
        return true;
      }
      return null;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(native, null));
    await host(tester, s);
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('export-share-pdf')));
    await _until(tester, () => shared != null);
    expect(ascii.decode(shared!.sublist(0, 5)), '%PDF-');
    await tester.pump(kExportShareKeep + const Duration(seconds: 1));
    await _until(tester, () => !File(path!).existsSync());
    expect(File(path!).existsSync(), isFalse);
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });
}

void messageActionTests() {
  testWidgets('a finished reply offers Export message in its actions', (tester) async {
    var exported = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fa'),
        supportedLocales: L.supportedLocales,
        localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
        home: Scaffold(
          body: AssistantBlock(
            msg: ChatMessage(role: 'assistant', content: 'سلام'),
            workspace: '/tmp',
            streaming: false,
            canRegenerate: false,
            onRegenerate: () {},
            onExport: () => exported++,
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('خروجی گرفتن از پیام'));
    expect(exported, 1);
  });
}
