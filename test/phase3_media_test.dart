import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/agent.dart';
import 'package:neonagent/core/artifacts.dart';
import 'package:neonagent/core/llm.dart';
import 'package:neonagent/core/media/inline_images.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/permissions.dart';
import 'package:neonagent/l10n/app_localizations.dart';
import 'package:neonagent/main.dart' show kSupportedLocales;
import 'package:neonagent/tools/tool.dart';
import 'package:neonagent/tools/video_tools.dart';
import 'package:neonagent/ui/artifact_view.dart';
import 'package:neonagent/ui/launch_intro.dart';
import 'package:neonagent/ui/theme.dart';

const _png1x1 = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
const _dataUri = 'data:image/png;base64,$_png1x1';

Map<String, dynamic> _delta(Map<String, dynamic> d, [String? finish]) => {
  'choices': [
    {'index': 0, 'delta': d, 'finish_reason': ?finish},
  ],
};

void main() {
  group('inline images from chat models', () {
    test('accumulator reads message.images, image parts, output_image and inline_data (deduped)', () {
      final acc = DeltaAccumulator()
        ..apply(_delta({'content': 'Here: '}))
        ..apply(_delta({
          'images': [
            {
              'type': 'image_url',
              'image_url': {'url': _dataUri},
            },
          ],
        }))
        ..apply(_delta({
          'content': [
            {'type': 'text', 'text': 'and more'},
            {'type': 'output_image', 'image_url': 'https://cdn.example.com/a.png'},
            {
              'inline_data': {'mime_type': 'image/webp', 'data': 'AAAA'},
            },
            {
              'type': 'image_url',
              'image_url': {'url': _dataUri},
            },
          ],
        }));
      expect(acc.content.toString(), 'Here: and more');
      expect(acc.images, [_dataUri, 'https://cdn.example.com/a.png', 'data:image/webp;base64,AAAA']);
    });

    test('saveInlineImages: data URIs and https saved by their real type; junk, http and private hosts skipped', () async {
      final ws = Directory.systemTemp.createTempSync('na_img').path;
      final saved = await saveInlineImages(
        [_dataUri, 'data:image/png;base64,bm90IGFuIGltYWdl', 'https://cdn.example.com/b', 'http://cdn.example.com/c', 'https://10.0.0.5/x.png'],
        ws,
        client: () => MockClient((r) async => http.Response.bytes(base64Decode(_png1x1), 200)),
        lookup: (h) async => [InternetAddress('93.184.216.34')],
        now: DateTime(2026, 12, 24, 10),
      );
      expect(saved, ['images/chat_20261224100000000_1.png', 'images/chat_20261224100000000_2.png']);
      for (final rel in saved) {
        expect(File('$ws/$rel').lengthSync(), greaterThan(40));
      }
    });

    test('the agent turns returned images into artifact cards on the reply', () async {
      final ws = Directory.systemTemp.createTempSync('na_img2').path;
      final pool = ProviderPool(
        providers: () => [ProviderConfig(id: 'p', name: 'P', baseUrl: 'https://p.test/v1', model: 'm')],
        keyFor: (_) async => 'k',
        clientFactory: () => MockClient.streaming((req, body) async {
          await body.drain<void>();
          final s = [
            _delta({'content': 'A cat.'}),
            _delta({
              'images': [
                {
                  'type': 'image_url',
                  'image_url': {'url': _dataUri},
                },
              ],
            }, 'stop'),
          ].map((c) => 'data: ${jsonEncode(c)}\n\n').join();
          return http.StreamedResponse(Stream.value(utf8.encode('${s}data: [DONE]\n\n')), 200);
        }),
      );
      final agent = Agent(pool: pool, tools: () => [], gate: PermissionGate(policyOf: (_) => ToolPolicy.allow), workspace: () => ws);
      final chat = Chat(messages: [ChatMessage(role: 'user', content: 'draw a cat')]);
      await agent.run(chat: chat, systemPrompt: 's', maxSteps: 2, cancel: CancelToken(), onUpdate: () {});
      final reply = chat.messages.last;
      expect(reply.content, 'A cat.');
      expect(reply.artifacts, hasLength(1));
      expect(artifactKindOf(reply.artifacts.single), ArtifactKind.image);
      expect(File('$ws/${reply.artifacts.single}').existsSync(), isTrue);
    });
  });

  group('generate_video (OpenAI-style /videos)', () {
    final pc = ProviderConfig(id: 'v', name: 'V', baseUrl: 'https://api.v.test/v1/chat/completions', model: 'x');

    GenerateVideoTool tool(String ws, Future<http.Response> Function(http.Request r) h, {Duration? timeout}) => GenerateVideoTool(
      config: () => (provider: pc, model: 'vid-1', seconds: '8', size: '1280x720'),
      keyFor: (_) async => 'sk',
      root: () => ws,
      client: () => MockClient(h),
      pollDelay: (_) => const Duration(milliseconds: 1),
      timeout: timeout ?? const Duration(minutes: 10),
    );

    test('create → poll with progress → download; saved as videos/<id>.mp4', () async {
      final ws = Directory.systemTemp.createTempSync('na_vid').path;
      final seen = <String>[];
      var polls = 0;
      final t = tool(ws, (r) async {
        seen.add('${r.method} ${r.url.path}');
        expect(r.headers['Authorization'], 'Bearer sk');
        if (r.method == 'POST') {
          final b = jsonDecode(r.body) as Map;
          expect(b, {'model': 'vid-1', 'prompt': 'a fox', 'seconds': '8', 'size': '1280x720'});
          return http.Response('{"id":"video_1","status":"queued","progress":0}', 200);
        }
        if (r.url.path.endsWith('/content')) return http.Response.bytes(List.filled(2048, 7), 200);
        polls++;
        return http.Response(polls < 2 ? '{"id":"video_1","status":"in_progress","progress":40}' : '{"id":"video_1","status":"completed","progress":100}', 200);
      });
      final notes = <String>[];
      final out = await runZoned(
        () => t.run({'prompt': 'a fox'}, CancelToken()),
        zoneValues: {kToolProgressKey: (String n) => notes.add(n)},
      );
      expect(seen.first, 'POST /v1/videos');
      expect(seen.last, 'GET /v1/videos/video_1/content');
      expect(notes, containsAllInOrder(['queued', 'in_progress 40%', 'downloading']));
      expect(videoPathsIn(out), ['videos/video_1.mp4']);
      expect(File('$ws/videos/video_1.mp4').lengthSync(), 2048);
      expect(artifactKindOf('videos/video_1.mp4'), ArtifactKind.video);
    });

    test('a failed job reports the API error', () async {
      final t = tool(Directory.systemTemp.createTempSync('na_vid2').path, (r) async {
        if (r.method == 'POST') return http.Response('{"id":"video_2","status":"queued"}', 200);
        return http.Response('{"id":"video_2","status":"failed","error":{"message":"policy"}}', 200);
      });
      expect(() => t.run({'prompt': 'x'}, CancelToken()), throwsA(isA<ToolFailure>().having((e) => e.message, 'm', contains('policy'))));
    });

    test('HTTP errors and timeouts become short tool errors; cancel stops polling', () async {
      final ws = Directory.systemTemp.createTempSync('na_vid3').path;
      final bad = tool(ws, (r) async => http.Response('{"error":{"message":"no such model"}}', 404));
      expect(() => bad.run({'prompt': 'x'}, CancelToken()), throwsA(isA<ToolFailure>().having((e) => e.message, 'm', contains('no such model'))));
      final slow = tool(ws, (r) async => http.Response('{"id":"v3","status":"in_progress"}', 200), timeout: Duration.zero);
      expect(() => slow.run({'prompt': 'x'}, CancelToken()), throwsA(isA<ToolFailure>().having((e) => e.message, 'm', contains('not ready'))));
      final cancel = CancelToken();
      final never = GenerateVideoTool(
        config: () => (provider: pc, model: 'vid-1', seconds: '', size: ''),
        keyFor: (_) async => null,
        root: () => ws,
        client: () => MockClient((r) async => http.Response('{"id":"v4","status":"queued"}', 200)),
        pollDelay: (_) => const Duration(seconds: 30),
      );
      final f = never.run({'prompt': 'x'}, cancel);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      cancel.cancel();
      await expectLater(f, throwsA(isA<CancelledException>()));
    });

    test('not set up → clear message; videosUri strips the chat tail', () {
      final t = GenerateVideoTool(config: () => null, keyFor: (_) async => null, root: () => '/tmp');
      expect(() => t.run({'prompt': 'x'}, CancelToken()), throwsA(isA<ToolFailure>()));
      expect(videosUri(pc).toString(), 'https://api.v.test/v1/videos');
    });
  });

  group('launch intro', () {
    Widget gate(Future<String> Function() init, {Duration intro = const Duration(milliseconds: 2600)}) => LaunchGate<String>(
      init: init,
      introDuration: intro,
      builder: (_, v) => MaterialApp(home: Scaffold(body: Text('app:$v'))),
    );

    testWidgets('app appears under the intro once ready; the intro fades after ~3 s', (t) async {
      await t.pumpWidget(gate(() async => 'ok'));
      await t.pump();
      expect(find.text('app:ok'), findsOneWidget); // built underneath already
      expect(find.byType(LaunchIntro), findsOneWidget);
      await t.pump(const Duration(milliseconds: 1500));
      expect(find.byType(LaunchIntro), findsOneWidget, reason: 'no early cut');
      await t.pump(const Duration(milliseconds: 1200)); // intro done → exit starts
      await t.pumpAndSettle();
      expect(find.byType(LaunchIntro), findsNothing);
      expect(find.text('app:ok'), findsOneWidget);
    });

    testWidgets('slow init keeps the intro animating; then it leaves', (t) async {
      final c = Completer<String>();
      await t.pumpWidget(gate(() => c.future));
      await t.pump(const Duration(seconds: 5));
      expect(find.byType(LaunchIntro), findsOneWidget);
      expect(t.binding.hasScheduledFrame, isTrue, reason: 'still animating while waiting');
      c.complete('late');
      await t.pump();
      await t.pumpAndSettle();
      expect(find.byType(LaunchIntro), findsNothing);
      expect(find.text('app:late'), findsOneWidget);
    });

    testWidgets('tap skips once ready (not before)', (t) async {
      final c = Completer<String>();
      await t.pumpWidget(gate(() => c.future));
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(find.byType(LaunchIntro));
      await t.pump(const Duration(milliseconds: 600));
      expect(find.byType(LaunchIntro), findsOneWidget);
      c.complete('x');
      await t.pump();
      await t.tap(find.byType(LaunchIntro));
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(milliseconds: 500));
      await t.pump();
      expect(find.byType(LaunchIntro), findsNothing, reason: 'well before the 2.6 s intro would end');
    });

    testWidgets('reduced motion: short hold and fade, no movement', (t) async {
      t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await t.pumpWidget(gate(() async => 'r'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 250));
      await t.pump();
      expect(find.byType(LaunchIntro), findsNothing);
    });

    testWidgets('init failure is shown instead of a blank screen', (t) async {
      await t.pumpWidget(gate(() async => throw StateError('db locked')));
      await t.pump(const Duration(seconds: 3));
      expect(find.textContaining('db locked'), findsOneWidget);
    });
  });

  group('media cards', () {
    Widget host(Widget child) => MaterialApp(
      theme: buildTheme(Brightness.light),
      locale: const Locale('fa'),
      supportedLocales: kSupportedLocales,
      localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

    testWidgets('a video card shows a play placeholder and no player until tapped', (t) async {
      final ws = Directory.systemTemp.createTempSync('na_vc').path;
      Directory('$ws/videos').createSync();
      File('$ws/videos/v.mp4').writeAsBytesSync(List.filled(64, 0));
      await t.pumpWidget(host(ArtifactCard(path: 'videos/v.mp4', workspace: ws)));
      await t.pumpAndSettle();
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
      expect(find.text('ویدیو · \u206664 B\u2069'), findsOneWidget);
      expect(find.byTooltip('اشتراک‌گذاری'), findsOneWidget);
      expect(find.byTooltip('ذخیره در گوشی'), findsOneWidget);
      expect(find.text('باز کردن با…'), findsOneWidget);
    });

    testWidgets('a broken image shows the error placeholder, not a crash', (t) async {
      final ws = Directory.systemTemp.createTempSync('na_ic').path;
      Directory('$ws/images').createSync();
      File('$ws/images/x.png').writeAsBytesSync(utf8.encode('not a png'));
      await t.pumpWidget(host(ArtifactCard(path: 'images/x.png', workspace: ws)));
      for (var i = 0; i < 5; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await t.pump();
      }
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('نمایش این فایل ممکن نشد'), findsOneWidget);
    });
  });
}
