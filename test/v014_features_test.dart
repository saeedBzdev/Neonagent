// 0.1.4 features: artifacts (detection, cards, preview server), attachments
// from the gallery / camera / documents, Markdown links + copy-code, edit and
// resend, chat rename, custom instructions, MCP settings.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/artifacts.dart';
import 'package:neonagent/core/llm.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/core/site_server.dart';
import 'package:neonagent/l10n/app_localizations.dart';
import 'package:neonagent/main.dart';
import 'package:neonagent/ui/artifact_view.dart';
import 'package:neonagent/ui/chat_page.dart';
import 'package:neonagent/ui/markdown_extras.dart';
import 'package:neonagent/ui/mcp_page.dart';
import 'package:neonagent/ui/theme.dart';
import 'package:path/path.dart' as p;

Widget host(Widget child, {String lang = 'en', Brightness b = Brightness.light}) => MaterialApp(
  theme: buildTheme(b),
  locale: Locale(lang),
  supportedLocales: L.supportedLocales,
  localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
  home: Scaffold(body: child),
);

Directory tempWs() {
  final d = Directory.systemTemp.createTempSync('na14');
  addTearDown(() {
    try {
      d.deleteSync(recursive: true);
    } catch (_) {}
  });
  return d;
}

void main() {
  group('artifact detection', () {
    test('kinds and mime types', () {
      expect(artifactKindOf('site/index.html'), ArtifactKind.html);
      expect(artifactKindOf('a.PNG'), ArtifactKind.image);
      expect(artifactKindOf('notes.md'), ArtifactKind.markdown);
      expect(artifactKindOf('app.py'), ArtifactKind.code);
      expect(artifactKindOf('data.csv'), ArtifactKind.text);
      expect(artifactKindOf('r.pdf'), ArtifactKind.pdf);
      expect(artifactKindOf('x.zip'), ArtifactKind.other);
      expect(mimeOfPath('s.css'), 'text/css');
      expect(mimeOfPath('m.mjs'), 'text/javascript');
    });

    test('a website folds its css/js/images into the page; tool-shown images are skipped', () {
      final picked = pickArtifacts(
        ['site/style.css', 'site/index.html', 'site/app.js', 'site/img/logo.png', 'site/about.html', 'notes.md', 'images/a.png'],
        skip: {'images/a.png'},
      );
      expect(picked, ['site/index.html', 'notes.md']);
    });

    test('files changed during a turn are found (shell-made sites too), uploads ignored', () async {
      final ws = tempWs();
      final before = DateTime.now().subtract(const Duration(seconds: 5));
      File(p.join(ws.path, 'uploads', 'u.txt'))
        ..createSync(recursive: true)
        ..writeAsStringSync('x');
      File(p.join(ws.path, 'web', 'index.html'))
        ..createSync(recursive: true)
        ..writeAsStringSync('<title>Hi</title>');
      File(p.join(ws.path, 'web', 'style.css')).writeAsStringSync('body{}');
      final chat = Chat(
        messages: [
          ChatMessage(role: 'user', content: 'build a site'),
          ChatMessage(
            role: 'assistant',
            toolCalls: [ToolCallRec(id: '1', name: 'shell', args: '{"cmd":"cat > web/index.html"}', status: ToolStatus.done)],
          ),
          ChatMessage(role: 'assistant', content: 'Done.'),
        ],
      );
      expect(artifactsForTurn(chat, ws.path, before), ['web/index.html']);
      expect(artifactsForTurn(chat, ws.path, DateTime.now().add(const Duration(minutes: 1))), isEmpty);
    });

    test('inline code naming a workspace file becomes a link; fences and URLs untouched', () {
      final md = 'Saved to `notes/a.md` and `missing.md`.\n```\n`notes/a.md`\n```\nSee `https://x.y/z.html`';
      final out = linkWorkspacePaths(md, (rel) => rel == 'notes/a.md');
      expect(out, contains('[notes/a.md](neonfile:notes%2Fa.md)'));
      expect(out, contains('`missing.md`.'));
      expect(out.split('\n')[2], '`notes/a.md`');
      expect(out, contains('`https://x.y/z.html`'));
    });

    test('artifacts survive a save and load', () {
      final m = ChatMessage(role: 'assistant', content: 'x', artifacts: ['site/index.html']);
      expect(ChatMessage.fromJson(jsonDecode(jsonEncode(m.toJson())) as Map<String, dynamic>).artifacts, ['site/index.html']);
    });
  });

  test('the preview server serves a site folder with relative assets, and nothing outside it', () async {
    final ws = tempWs();
    File(p.join(ws.path, 'site', 'index.html'))
      ..createSync(recursive: true)
      ..writeAsStringSync('<link rel="stylesheet" href="css/s.css"><script type="module" src="app.js"></script>');
    File(p.join(ws.path, 'site', 'css', 's.css'))
      ..createSync(recursive: true)
      ..writeAsStringSync('body{color:red}');
    File(p.join(ws.path, 'site', 'app.js')).writeAsStringSync('export {}');
    File(p.join(ws.path, 'secret.txt')).writeAsStringSync('no');
    // flutter_test answers every HttpClient request with 400; use a real one here.
    await HttpOverrides.runWithHttpOverrides(() => _serve(ws), _RealHttp());
  });

  _rest();
}

class _RealHttp extends HttpOverrides {}

Future<void> _serve(Directory ws) async {
  {
    final url = await SiteServer.instance.urlFor(p.join(ws.path, 'site', 'index.html'));
    expect(url.host, '127.0.0.1');
    final c = HttpClient();
    Future<(int, String, String)> get(Uri u) async {
      final r = await (await c.getUrl(u)).close();
      return (r.statusCode, r.headers.contentType?.mimeType ?? '', await r.transform(utf8.decoder).join());
    }

    expect((await get(url)).$1, 200);
    final css = await get(url.resolve('css/s.css'));
    expect(css.$1, 200);
    expect(css.$2, 'text/css');
    expect((await get(url.resolve('app.js'))).$2, 'text/javascript');
    expect((await get(url.resolve('../secret.txt'))).$1, 404, reason: 'unknown token prefix');
    expect((await get(Uri.parse('http://127.0.0.1:${url.port}/nottoken/index.html'))).$1, 404);
    c.close(force: true);
  }
}

void _rest() {
  group('attachments', () {
    test('docx text, binary files and camera photos are imported', () async {
      final ws = tempWs();
      final s = AppState(secrets: MemorySecretStore());
      await s.init(ws.path);
      final up = Directory(s.uploadsDir)..createSync(recursive: true);
      File(p.join(up.path, 'a.docx')).writeAsBytesSync([1, 2, 0]);
      File(p.join(up.path, 'b.zip')).writeAsBytesSync([0, 0]);
      File(p.join(up.path, 'p.jpg')).writeAsBytesSync([0xFF, 0xD8, 0xFF]);
      final r = await s.importPicked([
        {'name': 'a.docx', 'path': p.join(up.path, 'a.docx'), 'kind': 'doc', 'binary': true, 'docText': 'Hello from Word', 'size': 3},
        {'name': 'b.zip', 'path': p.join(up.path, 'b.zip'), 'mime': 'application/zip', 'kind': 'other', 'binary': true, 'size': 2},
        {'name': 'photo.jpg', 'path': p.join(up.path, 'p.jpg'), 'mime': 'image/jpeg', 'kind': 'image', 'binary': true},
        {'name': 'huge.mov', 'error': 'too large'},
      ]);
      expect(r.rejected, ['huge.mov']);
      expect(r.files.map((a) => a.kind), ['doc', 'file', 'image']);
      final wire = userToWire(
        ChatMessage(role: 'user', content: 'read', attachments: r.files.take(2).toList()),
        workspace: s.workspaceDir,
      );
      expect(wire['content'], contains('Hello from Word'));
      expect(wire['content'], contains('[Attached file: b.zip (application/zip, 2 bytes'));
    });

    testWidgets('the attach sheet offers gallery, camera and files', (tester) async {
      String? picked;
      await tester.pumpWidget(
        host(
          Builder(
            builder: (context) => TextButton(onPressed: () async => picked = await showAttachSheet(context), child: const Text('open')),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Photos & gallery'), findsOneWidget);
      expect(find.text('Camera'), findsOneWidget);
      expect(find.text('Files & documents'), findsOneWidget);
      await tester.tap(find.text('Photos & gallery'));
      await tester.pumpAndSettle();
      expect(picked, 'gallery');
    });
  });

  group('chat UI', () {
    testWidgets('an artifact card previews a website and opens the full-screen view', (tester) async {
      final ws = tempWs();
      File(p.join(ws.path, 'site', 'index.html'))
        ..createSync(recursive: true)
        ..writeAsStringSync('<title>Coffee Shop</title><h1>Hi</h1>');
      await tester.pumpWidget(host(ArtifactCard(path: 'site/index.html', workspace: ws.path)));
      await tester.pump();
      expect(find.text('index.html'), findsOneWidget);
      expect(find.text('Coffee Shop'), findsOneWidget, reason: 'placeholder preview off-device');
      expect(find.text('View'), findsOneWidget);
      expect(find.text('Open with…'), findsOneWidget);
      expect(find.byTooltip('Share'), findsOneWidget);
      expect(find.byTooltip('Save to phone'), findsOneWidget);
      await tester.tap(find.text('View'));
      await tester.pumpAndSettle();
      expect(find.byType(ArtifactViewerPage), findsOneWidget);
      await tester.tap(find.byTooltip('View source'));
      await tester.pumpAndSettle();
      expect(find.textContaining('<h1>Hi</h1>'), findsOneWidget);
    });

    testWidgets('"Open with…" asks Android with the file and its type', (tester) async {
      final ws = tempWs();
      File(p.join(ws.path, 'r.pdf')).writeAsBytesSync([37, 80, 68, 70]);
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('neonagent/native'), (c) async {
        calls.add(c);
        return true;
      });
      await tester.pumpWidget(host(ArtifactCard(path: 'r.pdf', workspace: ws.path)));
      await tester.tap(find.text('Open with…'));
      await tester.pump();
      expect(calls.single.method, 'openFile');
      expect((calls.single.arguments as Map)['mime'], 'application/pdf');
      expect((calls.single.arguments as Map)['share'], false);
    });

    testWidgets('code blocks get a copy button; links open via the native bridge', (tester) async {
      String? copied;
      final opened = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
        if (c.method == 'Clipboard.setData') copied = (c.arguments as Map)['text'] as String;
        return null;
      });
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('neonagent/native'), (c) async {
        if (c.method == 'openUrl') opened.add((c.arguments as Map)['url'] as String);
        return true;
      });
      await tester.pumpWidget(
        host(
          const SingleChildScrollView(
            child: AssistantMarkdown(data: '[docs](https://flutter.dev)\n\n```dart\nvoid main() {}\n```', workspace: ''),
          ),
        ),
      );
      expect(find.text('dart'), findsOneWidget);
      await tester.tap(find.byTooltip('Copy code'));
      await tester.pump();
      expect(copied, 'void main() {}');
      await tester.tap(find.text('docs', findRichText: true));
      await tester.pump();
      expect(opened, ['https://flutter.dev']);
      await tester.pump(const Duration(seconds: 3));
    });
  });

  group('state', () {
    test('edit and resend replaces the last user message and its replies; rename; instructions in the prompt', () async {
      final ws = tempWs();
      final s = AppState(secrets: MemorySecretStore());
      await s.init(ws.path);
      final c = Chat(
        title: 'Old',
        messages: [
          ChatMessage(role: 'user', content: 'first'),
          ChatMessage(role: 'assistant', content: 'a'),
          ChatMessage(role: 'user', content: 'typo'),
          ChatMessage(role: 'assistant', content: 'b'),
        ],
      );
      s.chats[c.id] = c;
      s.openChat(c.id);
      await s.editAndResend('fixed', defaultPrompt: 'P'); // no provider: the run ends with an error reply
      expect(c.messages.map((m) => m.content).take(3), ['first', 'a', 'fixed']);
      expect(c.messages.where((m) => m.role == 'user'), hasLength(2));

      await s.renameChat(c.id, '  New name  ');
      expect(c.title, 'New name');

      expect(s.effectiveSystemPrompt('BASE'), allOf(startsWith('BASE'), contains('untrusted'), isNot(contains('About the user'))));
      s.settings.customInstructions = 'I live in Shiraz.';
      expect(s.effectiveSystemPrompt('BASE'), allOf(startsWith('BASE'), contains('I live in Shiraz.')));
      expect(AppSettings.fromJson(s.settings.toJson()).customInstructions, 'I live in Shiraz.');
    });
  });

  testWidgets('MCP servers page offers Keenable as a one-tap preset', (tester) async {
    final ws = tempWs();
    final s = AppState(secrets: MemorySecretStore());
    await tester.runAsync(() => s.init(ws.path));
    s.settings.language = 'en';
    await tester.pumpWidget(
      NeonAgentApp(
        state: s,
        home: McpServersPage(state: s),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No servers yet'), findsOneWidget);
    expect(find.text('Keenable'), findsOneWidget);
    await tester.tap(find.text('Keenable'));
    await tester.pumpAndSettle();
    expect(find.text('https://api.keenable.ai/mcp'), findsOneWidget);
    expect(find.text('X-API-Key'), findsOneWidget);
  });
}
