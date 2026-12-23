import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:neonagent/core/agent.dart';
import 'package:neonagent/core/llm.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/permissions.dart';
import 'package:neonagent/tools/file_tools.dart';
import 'package:neonagent/tools/image_tools.dart';
import 'package:neonagent/tools/tool.dart';

/// Smallest valid-looking PNG header + some payload.
final pngBytes = <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, ...List.filled(32, 7)];
final jpgBytes = <int>[0xFF, 0xD8, 0xFF, 0xE0, ...List.filled(32, 3)];

void main() {
  late Directory ws;

  setUp(() {
    ws = Directory.systemTemp.createTempSync('na_media');
    Directory('${ws.path}/uploads').createSync();
  });

  tearDown(() {
    try {
      ws.deleteSync(recursive: true);
    } catch (_) {}
  });

  Attachment img(String name, List<int> bytes, {String mime = 'image/png'}) {
    File('${ws.path}/uploads/$name').writeAsBytesSync(bytes);
    return Attachment(path: 'uploads/$name', name: name, mime: mime, kind: 'image', size: bytes.length);
  }

  Attachment doc(String name, String text) {
    File('${ws.path}/uploads/$name').writeAsStringSync(text);
    return Attachment(path: 'uploads/$name', name: name, mime: 'text/plain', kind: 'text', size: text.length);
  }

  group('toWire with attachments', () {
    test('images become image_url parts, documents are inlined with their name', () {
      final m = ChatMessage(
        role: 'user',
        content: 'What is in these?',
        attachments: [img('a.png', pngBytes), doc('notes.md', '# Hello\nسلام')],
      );
      final w = toWire('sys', [m], workspace: ws.path);
      expect(w, hasLength(2));
      final content = w[1]['content'] as List;
      expect(content.first['type'], 'text');
      final text = content.first['text'] as String;
      expect(text, startsWith('What is in these?'));
      expect(text, contains('notes.md'));
      expect(text, contains('# Hello\nسلام'));
      expect(content, hasLength(2));
      expect(content[1]['type'], 'image_url');
      final url = (content[1]['image_url'] as Map)['url'] as String;
      expect(url, startsWith('data:image/png;base64,'));
      expect(base64Decode(url.substring('data:image/png;base64,'.length)), pngBytes);
      expect(wireHasImages(w), isTrue);
    });

    test('mime comes from the bytes, not the stored type', () {
      final m = ChatMessage(role: 'user', content: '', attachments: [img('b.png', jpgBytes)]);
      final content = toWire('', [m], workspace: ws.path).single['content'] as List;
      expect(((content[1] as Map)['image_url'] as Map)['url'], startsWith('data:image/jpeg;base64,'));
    });

    test('plain messages and text-only attachments stay string content', () {
      final w = toWire('', [
        ChatMessage(role: 'user', content: 'hi'),
        ChatMessage(role: 'user', content: 'read', attachments: [doc('a.csv', 'x,y\n1,2')]),
      ], workspace: ws.path);
      expect(w[0], {'role': 'user', 'content': 'hi'});
      expect(w[1]['content'], isA<String>());
      expect(w[1]['content'], contains('x,y\n1,2'));
      expect(wireHasImages(w), isFalse);
    });

    test('at most 4 images per message', () {
      final atts = [for (var i = 0; i < 6; i++) img('i$i.png', pngBytes)];
      final content =
          toWire('', [ChatMessage(role: 'user', content: 'x', attachments: atts)], workspace: ws.path).single['content'] as List;
      expect(content.where((p) => (p as Map)['type'] == 'image_url'), hasLength(kMaxImagesPerMessage));
    });

    test('long documents are clipped', () {
      final big = 'a' * (kMaxDocChars + 5000);
      final w = toWire('', [
        ChatMessage(role: 'user', content: '', attachments: [doc('big.txt', big)]),
      ], workspace: ws.path);
      final s = w.single['content'] as String;
      expect(s.length, lessThan(kMaxDocChars + 400));
      expect(s, contains('truncated'));
    });

    test('oversized and missing images become notes, not parts', () {
      final huge = img('huge.png', [...pngBytes, ...List.filled(kMaxImageBytes, 1)]);
      const gone = Attachment(path: 'uploads/gone.png', name: 'gone.png', kind: 'image');
      final w = toWire('', [
        ChatMessage(role: 'user', content: 'x', attachments: [huge, gone]),
      ], workspace: ws.path);
      expect(w.single['content'], isA<String>());
      expect(w.single['content'], contains('huge.png'));
      expect(w.single['content'], contains('gone.png'));
    });

    test('only the most recent image messages re-send their images', () {
      final history = [
        for (var i = 0; i < kImageHistoryMessages + 2; i++)
          ChatMessage(role: 'user', content: 'pic $i', attachments: [img('p$i.png', pngBytes)]),
      ];
      final w = toWire('', history, workspace: ws.path);
      expect(w.first['content'], isA<String>());
      expect(w.first['content'], contains('not re-sent'));
      expect(w.last['content'], isA<List>());
      expect(w.where((m) => m['content'] is List), hasLength(kImageHistoryMessages));
    });

    test('PDF uses its extracted text, or a note when there is none', () {
      File('${ws.path}/uploads/r.pdf').writeAsBytesSync([0x25, 0x50, 0x44, 0x46]);
      File('${ws.path}/uploads/r.pdf.txt').writeAsStringSync('Quarterly report text');
      const withText = Attachment(path: 'uploads/r.pdf', name: 'r.pdf', kind: 'pdf', textPath: 'uploads/r.pdf.txt');
      const noText = Attachment(path: 'uploads/s.pdf', name: 's.pdf', kind: 'pdf');
      final w = toWire('', [
        ChatMessage(role: 'user', content: '', attachments: [withText, noText]),
      ], workspace: ws.path);
      final s = w.single['content'] as String;
      expect(s, contains('Quarterly report text'));
      expect(s, contains('s.pdf'));
      expect(s, contains('could not be extracted'));
    });

    test('file_read returns the extracted text of an attached PDF', () async {
      File('${ws.path}/uploads/r.pdf').writeAsBytesSync([0x25, 0x50, 0x44, 0x46, 0]);
      File('${ws.path}/uploads/r.pdf.txt').writeAsStringSync('PDF body');
      expect(await FileReadTool(() => ws.path).run({'path': 'uploads/r.pdf'}, CancelToken()), 'PDF body');
      File('${ws.path}/uploads/x.bin').writeAsBytesSync([1, 0, 2]);
      await expectLater(FileReadTool(() => ws.path).run({'path': 'uploads/x.bin'}, CancelToken()), throwsA(isA<ToolFailure>()));
    });
  });

  group('models', () {
    test('ChatMessage attachments survive a JSON round-trip; old JSON has none', () {
      final m = ChatMessage(
        role: 'user',
        content: 'x',
        attachments: const [
          Attachment(path: 'uploads/a.jpg', name: 'a.jpg', mime: 'image/jpeg', kind: 'image', size: 12),
          Attachment(path: 'uploads/b.pdf', name: 'b.pdf', mime: 'application/pdf', kind: 'pdf', size: 3, textPath: 'uploads/b.pdf.txt'),
        ],
      );
      final back = ChatMessage.fromJson(jsonDecode(jsonEncode(m.toJson())) as Map<String, dynamic>);
      expect(back.attachments, hasLength(2));
      expect(back.attachments[0].isImage, isTrue);
      expect(back.attachments[0].mime, 'image/jpeg');
      expect(back.attachments[1].textPath, 'uploads/b.pdf.txt');
      expect(back.attachments[1].size, 3);
      final old = ChatMessage.fromJson({'id': '1', 'role': 'user', 'content': 'hi', 'at': 0});
      expect(old.attachments, isEmpty);
      expect(ChatMessage(role: 'user', content: 'hi').toJson().containsKey('attachments'), isFalse);
    });

    test('AppSettings image generation settings round-trip with defaults', () {
      final s = AppSettings()
        ..imageProviderId = 'prov1'
        ..imageModel = 'gpt-image-1';
      final back = AppSettings.fromJson(jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>);
      expect(back.imageProviderId, 'prov1');
      expect(back.imageModel, 'gpt-image-1');
      final old = AppSettings.fromJson({'language': 'fa', 'theme': 'neon', 'maxSteps': 8});
      expect(old.imageProviderId, isNull);
      expect(old.imageModel, '');
      expect(old.policyFor('generate_image'), ToolPolicy.ask);
    });

    test('imagesUri is derived from the base URL like chatUri', () {
      ProviderConfig pc(String b) => ProviderConfig(name: 'x', baseUrl: b, model: 'm');
      expect(pc('https://h/v1').imagesUri.toString(), 'https://h/v1/images/generations');
      expect(pc('https://h/v1/').imagesUri.toString(), 'https://h/v1/images/generations');
      expect(pc('https://h/v1/chat/completions').imagesUri.toString(), 'https://h/v1/images/generations');
      expect(pc('https://h/v1/images/generations').imagesUri.toString(), 'https://h/v1/images/generations');
    });

    test('attachmentKind', () {
      expect(attachmentKind('a.JPG', null), 'image');
      expect(attachmentKind('x', 'image/webp'), 'image');
      expect(attachmentKind('r.pdf', 'application/octet-stream'), 'pdf');
      expect(attachmentKind('main.dart', 'application/octet-stream'), 'text');
      expect(attachmentKind('d.csv', 'text/csv'), 'text');
      expect(attachmentKind('app.apk', 'application/vnd.android.package-archive', binary: true), isNull);
      expect(attachmentKind('clip.mp4', 'video/mp4'), isNull);
    });

    test('vision rejection detection', () {
      expect(isVisionRejection(400, 'This model does not support image input'), isTrue);
      expect(isVisionRejection(400, 'messages[0].content must be a string'), isTrue);
      expect(isVisionRejection(429, 'image quota'), isFalse);
      expect(isVisionRejection(null, 'image'), isFalse);
      expect(isVisionRejection(400, 'invalid model id'), isFalse);
    });
  });

  group('image generation', () {
    test('parseImagesResponse reads b64_json, url and data URLs', () {
      final r = parseImagesResponse({
        'data': [
          {'b64_json': base64Encode(pngBytes), 'revised_prompt': 'a cat'},
          {'url': 'https://cdn.test/x.png'},
          {'url': 'data:image/jpeg;base64,${base64Encode(jpgBytes)}'},
        ],
      });
      expect(r, hasLength(3));
      expect(r[0].bytes, pngBytes);
      expect(r[0].revisedPrompt, 'a cat');
      expect(r[1].url, 'https://cdn.test/x.png');
      expect(r[2].bytes, jpgBytes);
      expect(imageExtension(r[0].bytes!), 'png');
      expect(imageExtension(r[2].bytes!), 'jpg');
    });

    test('parseImagesResponse surfaces API errors and empty results', () {
      expect(
        () => parseImagesResponse({
          'error': {'message': 'billing hard limit'},
        }),
        throwsA(isA<ToolFailure>().having((e) => e.message, 'message', 'billing hard limit')),
      );
      expect(() => parseImagesResponse({'data': []}), throwsA(isA<ToolFailure>()));
    });

    test('imagePathsIn finds the saved images in a tool result', () {
      expect(imagePathsIn('Generated 2 image(s):\nimage: images/a.png\nimage: images/b.jpg\nrevised prompt: x'), [
        'images/a.png',
        'images/b.jpg',
      ]);
      expect(imagePathsIn(null), isEmpty);
    });

    test('GenerateImageTool posts to /images/generations and saves the file', () async {
      final pc = ProviderConfig(id: 'p1', name: 'OpenAI', baseUrl: 'https://api.test/v1', model: 'chat');
      late http.Request seen;
      final tool = GenerateImageTool(
        config: () => (provider: pc, model: 'gpt-image-1'),
        keyFor: (id) async => id == 'p1' ? 'sk-test' : null,
        root: () => ws.path,
        client: () => MockClient((req) async {
          seen = req;
          return http.Response(
            jsonEncode({
              'data': [
                {'b64_json': base64Encode(pngBytes)},
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      expect(tool.schema['function']['name'], 'generate_image');
      final out = await tool.run({'prompt': 'a neon fox'}, CancelToken());
      expect(seen.url.toString(), 'https://api.test/v1/images/generations');
      expect(seen.headers['Authorization'], 'Bearer sk-test');
      final body = jsonDecode(seen.body) as Map;
      expect(body['model'], 'gpt-image-1');
      expect(body['size'], '1024x1024');
      expect(body['n'], 1);
      final paths = imagePathsIn(out);
      expect(paths, hasLength(1));
      expect(paths.single, startsWith('images/'));
      expect(File('${ws.path}/${paths.single}').readAsBytesSync(), pngBytes);
    });

    test('GenerateImageTool downloads url results and reports HTTP errors', () async {
      final pc = ProviderConfig(id: 'p1', name: 'X', baseUrl: 'https://api.test/v1', model: 'chat');
      var calls = 0;
      final tool = GenerateImageTool(
        config: () => (provider: pc, model: 'dall-e-3'),
        keyFor: (_) async => 'k',
        root: () => ws.path,
        client: () => MockClient((req) async {
          calls++;
          if (req.method == 'GET') return http.Response.bytes(jpgBytes, 200);
          return http.Response(
            jsonEncode({
              'data': [
                {'url': 'https://cdn.test/img'},
              ],
            }),
            200,
          );
        }),
      );
      final out = await tool.run({'prompt': 'x', 'size': '1024x1792'}, CancelToken());
      expect(calls, 2);
      expect(imagePathsIn(out).single, endsWith('.jpg'));

      final failing = GenerateImageTool(
        config: () => (provider: pc, model: 'm'),
        keyFor: (_) async => 'k',
        root: () => ws.path,
        client: () => MockClient((req) async => http.Response('{"error":{"message":"bad size"}}', 400)),
      );
      await expectLater(
        failing.run({'prompt': 'x'}, CancelToken()),
        throwsA(isA<ToolFailure>().having((e) => e.message, 'message', contains('bad size'))),
      );
    });

    test('GenerateImageTool without settings explains how to set it up', () async {
      final tool = GenerateImageTool(config: () => null, keyFor: (_) async => null, root: () => ws.path);
      await expectLater(tool.run({'prompt': 'x'}, CancelToken()), throwsA(isA<ToolFailure>()));
    });
  });

  test('a provider rejecting images ends the turn with a clear no-vision error', () async {
    final pool = ProviderPool(
      providers: () => [ProviderConfig(id: 'p', name: 'P', baseUrl: 'https://p.test/v1', model: 'text-only')],
      keyFor: (_) async => 'k',
      clientFactory: () => MockClient.streaming(
        (req, body) async => http.StreamedResponse(
          Stream.value(utf8.encode('{"error":{"message":"Model does not support image_url content"}}')),
          400,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
    final agent = Agent(
      pool: pool,
      tools: () => [],
      gate: PermissionGate(policyOf: (_) => ToolPolicy.allow),
      workspace: () => ws.path,
    );
    final chat = Chat(
      messages: [
        ChatMessage(role: 'user', content: 'what is this?', attachments: [img('q.png', pngBytes)]),
      ],
    );
    await agent.run(chat: chat, systemPrompt: 'sys', maxSteps: 3, cancel: CancelToken(), onUpdate: () {});
    expect(chat.messages.last.error, startsWith('no-vision'));
    expect(chat.messages.last.error, contains('image_url'));
  });
}
