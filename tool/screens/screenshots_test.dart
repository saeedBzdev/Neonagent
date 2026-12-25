// Regenerates the README screenshots in shots/ (Persian + English, light + dark):
//   flutter test tool/screens/screenshots_test.dart --update-goldens
// The theme setting stays on 'system' and the test flips the phone's
// brightness, so these also show the app following the system theme.
// All data is fictional. DejaVu Sans Mono (tool/screens/fonts) is loaded only
// here so code blocks render in golden tests; the APK uses the system monospace.
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/llm.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/main.dart';
import 'package:neonagent/ui/launch_intro.dart';
import 'package:neonagent/ui/mcp_page.dart';
import 'package:neonagent/ui/settings_page.dart';
import 'package:path/path.dart' as p;

Future<void> loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final l = FontLoader(family);
    for (final f in files) {
      l.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
    }
    await l.load();
  }

  final vz = [
    for (final w in ['Regular', 'Medium', 'Bold']) 'assets/fonts/Vazirmatn-$w.ttf',
  ];
  await load('Vazirmatn', vz);
  await load('Orbitron', ['assets/fonts/Orbitron-Variable.ttf']);
  await load('Roboto', vz);
  await load('monospace', ['tool/screens/fonts/DejaVuSansMono.ttf']);
  final root = Platform.environment['FLUTTER_ROOT'] ?? '/workspace/work/tools/flutter';
  await load('MaterialIcons', ['$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
}

Future<AppState> seeded(String lang) async {
  final s = AppState(secrets: MemorySecretStore());
  await s.init(Directory.systemTemp.createTempSync('na_shot').path);
  s.settings.language = lang;
  s.providers.addAll([
    ProviderConfig(id: 'p1', name: 'Inferaft', baseUrl: kPresets[0].baseUrl, model: kPresets[0].model, presetId: 'inferaft'),
    ProviderConfig(id: 'p2', name: 'Vaaya', baseUrl: kPresets[2].baseUrl, model: kPresets[2].model, presetId: 'vaaya'),
    ProviderConfig(id: 'p3', name: 'OrcaRouter', baseUrl: kPresets[3].baseUrl, model: kPresets[3].model, presetId: 'orcarouter'),
    ProviderConfig(
      id: 'p4',
      name: 'OVH AI Endpoints',
      baseUrl: kPresets[4].baseUrl,
      model: kPresets[4].model,
      presetId: 'ovh',
      enabled: false,
    ),
  ]);
  s.pool.statusOf('p1')
    ..health = ProviderHealth.rateLimited
    ..lastError = 'HTTP 429: daily token limit reached'
    ..cooldownUntil = DateTime.now().add(const Duration(minutes: 1));
  s.pool.statusOf('p2').health = ProviderHealth.ok;
  return s;
}

Chat faChat() => Chat(
  title: 'خبرهای فناوری امروز',
  messages: [
    ChatMessage(role: 'user', content: 'خلاصهٔ مهم‌ترین خبرهای فناوری امروز را پیدا کن و در یک فایل ذخیره کن.'),
    ChatMessage(
      role: 'assistant',
      provider: 'Vaaya',
      toolCalls: [
        ToolCallRec(
          id: 'c1',
          name: 'web_search',
          args: '{"query": "tech news today", "max_results": 5}',
          status: ToolStatus.done,
          result:
              '1. Example Times — New open-source phone OS released\n   https://news.example.com/os\n'
              '2. Sample Daily — Solar battery record\n   https://daily.example.org/solar',
        ),
      ],
    ),
    ChatMessage(
      role: 'assistant',
      provider: 'Vaaya',
      toolCalls: [
        ToolCallRec(
          id: 'c2',
          name: 'file_write',
          args: '{"path": "notes/tech-news.md", "content": "# خبرهای امروز\\n..."}',
          status: ToolStatus.done,
          result: 'wrote 412 chars to notes/tech-news.md',
        ),
      ],
    ),
    ChatMessage(
      role: 'assistant',
      provider: 'Vaaya',
      content:
          '## خلاصهٔ امروز\n\n'
          '- **سیستم‌عامل متن‌باز تازه** برای گوشی‌ها منتشر شد و روی مدل‌های قدیمی‌تر هم اجرا می‌شود.\n'
          '- رکورد تازه‌ای در **ذخیره‌سازی انرژی خورشیدی** ثبت شد.\n'
          '- نسخهٔ جدید یک زبان برنامه‌نویسی با `async` سریع‌تر آمد.\n\n'
          'خلاصه را در فایل `notes/tech-news.md` ذخیره کردم.',
    ),
  ],
);

Chat enChat() => Chat(
  title: 'Server check',
  messages: [
    ChatMessage(role: 'user', content: 'How much free disk space is left on my home server?'),
    ChatMessage(
      role: 'assistant',
      provider: 'Inferaft',
      toolCalls: [
        ToolCallRec(
          id: 'e1',
          name: 'ssh_run',
          args: '{"host": "home-nas", "command": "df -h /"}',
          status: ToolStatus.done,
          result: 'exit: 0\nstdout:\nFilesystem  Size  Used Avail Use% Mounted on\n/dev/sda1   916G  604G  266G  70% /',
        ),
      ],
    ),
    ChatMessage(
      role: 'assistant',
      provider: 'Inferaft',
      content:
          'Your **home-nas** root disk has **266 GB free** out of 916 GB (70% used).\n\n'
          '| Size | Used | Free |\n|---|---|---|\n| 916G | 604G | 266G |\n\nWant me to list the largest folders?',
    ),
  ],
);

/// A chat where the agent built a small website (files really exist in the workspace).
Future<Chat> mediaChat(AppState s) async {
  Directory(p.join(s.workspaceDir, 'images')).createSync(recursive: true);
  Directory(p.join(s.workspaceDir, 'videos')).createSync(recursive: true);
  File('tool/screens/fixtures/sunset.jpg').copySync(p.join(s.workspaceDir, 'images', 'chat_sunset_1.jpg'));
  File(p.join(s.workspaceDir, 'videos', 'video_beach.mp4')).writeAsBytesSync(List.filled(3 * 1024 * 1024 + 4096, 0));
  return Chat(
    title: 'غروب ساحل',
    messages: [
      ChatMessage(role: 'user', content: 'یک تصویر از غروب آفتاب روی دریا بساز و یک ویدیوی کوتاه از موج‌ها هم درست کن.'),
      ChatMessage(
        role: 'assistant',
        provider: 'Vaaya',
        content: 'تصویر غروب آماده است. ویدیو هم ساخته شد؛ برای پخش روی آن بزنید.',
        toolCalls: [
          ToolCallRec(
            id: 'v1',
            name: 'generate_video',
            args: '{"prompt": "slow waves at sunset, wide shot", "seconds": "8"}',
            status: ToolStatus.done,
            result: 'Generated a video with vid-1, saved in the workspace:\nvideo: videos/video_beach.mp4',
          ),
        ],
        artifacts: ['images/chat_sunset_1.jpg', 'videos/video_beach.mp4'],
      ),
    ],
  );
}

Future<Chat> siteChat(AppState s) async {
  final dir = Directory(p.join(s.workspaceDir, 'cafe-site'))..createSync(recursive: true);
  File(p.join(dir.path, 'index.html')).writeAsStringSync(
    '<!doctype html><html lang="fa" dir="rtl"><head><meta charset="utf-8"><title>کافه نئون — منو</title>'
    '<link rel="stylesheet" href="style.css"></head><body><h1>کافه نئون</h1><p>منوی امروز</p><script src="app.js"></script></body></html>',
  );
  File(p.join(dir.path, 'style.css')).writeAsStringSync('body{font-family:sans-serif;margin:0;padding:24px}');
  File(p.join(dir.path, 'app.js')).writeAsStringSync('document.title += "";');
  File(p.join(s.workspaceDir, 'notes', 'menu.md'))
    ..createSync(recursive: true)
    ..writeAsStringSync('# منوی کافه\n\n- اسپرسو — ۸۵ هزار\n- لاته — ۱۱۰ هزار\n- کیک شکلاتی — ۹۵ هزار\n');
  return Chat(
    title: 'سایت منوی کافه',
    messages: [
      ChatMessage(role: 'user', content: 'یک سایت ساده و تمیز برای منوی کافه‌ام بساز.'),
      ChatMessage(
        role: 'assistant',
        provider: 'Vaaya',
        toolCalls: [
          for (final f in ['index.html', 'style.css', 'app.js'])
            ToolCallRec(
              id: f,
              name: 'file_write',
              args: '{"path": "cafe-site/$f", "content": "..."}',
              status: ToolStatus.done,
              result: 'wrote 600 chars to cafe-site/$f',
            ),
        ],
      ),
      ChatMessage(
        role: 'assistant',
        provider: 'Vaaya',
        content: 'سایت آماده است: یک صفحهٔ راست‌به‌چپ با منو و قیمت‌ها. فهرست اقلام را هم در `notes/menu.md` گذاشتم.',
        artifacts: ['cafe-site/index.html', 'notes/menu.md'],
      ),
    ],
  );
}

void main() {
  setUpAll(loadFonts);

  Future<void> shot(
    WidgetTester tester,
    Widget app,
    String file, {
    Brightness brightness = Brightness.light,
    Future<void> Function()? after,
  }) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    if (after != null) await after();
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../shots/$file'));
  }

  for (final b in Brightness.values) {
    final tag = b == Brightness.light ? 'light' : 'dark';

    testWidgets('$tag – Persian empty chat', (tester) async {
      late AppState s;
      await tester.runAsync(() async => s = await seeded('fa'));
      await shot(tester, NeonAgentApp(state: s), 'empty-$tag.png', brightness: b);
    });

    testWidgets('$tag – Persian chat with tool cards', (tester) async {
      late AppState s;
      await tester.runAsync(() async => s = await seeded('fa'));
      final c = faChat();
      s.chats[c.id] = c;
      s.openChat(c.id);
      await shot(tester, NeonAgentApp(state: s), 'chat-$tag.png', brightness: b);
    });

    testWidgets('$tag – Persian confirmation before phone control', (tester) async {
      late AppState s;
      await tester.runAsync(() async => s = await seeded('fa'));
      final c = Chat(
        title: 'باز کردن تقویم',
        messages: [
          ChatMessage(role: 'user', content: 'تقویم را باز کن و ببین فردا چه برنامه‌ای دارم.'),
          ChatMessage(
            role: 'assistant',
            provider: 'Vaaya',
            content: 'اول برنامهٔ تقویم را باز می‌کنم.',
            toolCalls: [ToolCallRec(id: 'p1', name: 'phone_open_app', args: '{"name": "تقویم"}', status: ToolStatus.pending)],
          ),
        ],
      );
      s.chats[c.id] = c;
      s.openChat(c.id);
      await shot(
        tester,
        NeonAgentApp(state: s),
        'permission-$tag.png',
        brightness: b,
        after: () async {
          s.gate.ask!(c.messages.last.toolCalls.first, chatId: c.id);
          await tester.pumpAndSettle();
        },
      );
    });

    testWidgets('$tag – Persian chat with artifact cards (website + note)', (tester) async {
      late AppState s;
      late Chat c;
      await tester.runAsync(() async {
        s = await seeded('fa');
        c = await siteChat(s);
      });
      s.chats[c.id] = c;
      s.openChat(c.id);
      await shot(
        tester,
        NeonAgentApp(state: s),
        'artifact-$tag.png',
        brightness: b,
        after: () async {
          await tester.drag(find.byType(ListView).first, const Offset(0, -600));
          await tester.pumpAndSettle();
        },
      );
    });

    testWidgets('$tag – Persian chat with image + video cards', (tester) async {
      late AppState s;
      late Chat c;
      await tester.runAsync(() async {
        s = await seeded('fa');
        c = await mediaChat(s);
      });
      s.chats[c.id] = c;
      s.openChat(c.id);
      await shot(
        tester,
        NeonAgentApp(state: s),
        'media-$tag.png',
        brightness: b,
        after: () async {
          // Let the real image decode finish (fake time does not run it).
          for (var i = 0; i < 6; i++) {
            await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
            await tester.pump();
          }
          await tester.pumpAndSettle();
          await tester.drag(find.byType(ListView).first, const Offset(0, -500));
          await tester.pumpAndSettle();
        },
      );
    });

    testWidgets('$tag – launch intro frame', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.625;
      tester.platformDispatcher.platformBrightnessTestValue = b;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final never = Completer<int>();
      final orb = await tester.runAsync(() => loadOrbImage());
      await tester.pumpWidget(LaunchGate<int>(init: () => never.future, orb: orb, builder: (_, _) => const SizedBox()));
      await tester.pump(const Duration(milliseconds: 2400));
      await expectLater(find.byType(LaunchIntro), matchesGoldenFile('../../shots/splash-$tag.png'));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('$tag – Persian attach sheet', (tester) async {
      late AppState s;
      await tester.runAsync(() async => s = await seeded('fa'));
      await shot(
        tester,
        NeonAgentApp(state: s),
        'attach-$tag.png',
        brightness: b,
        after: () async {
          await tester.tap(find.byTooltip('پیوست فایل یا عکس'));
          await tester.pumpAndSettle();
        },
      );
    });

    testWidgets('$tag – Persian settings', (tester) async {
      late AppState s;
      await tester.runAsync(() async => s = await seeded('fa'));
      await shot(
        tester,
        NeonAgentApp(
          state: s,
          home: SettingsPage(state: s),
        ),
        'settings-$tag.png',
        brightness: b,
      );
    });

    testWidgets('$tag – drawer', (tester) async {
      late AppState s;
      await tester.runAsync(() async => s = await seeded('fa'));
      for (final c in [enChat(), faChat()]) {
        s.chats[c.id] = c;
      }
      s.openChat(s.chatList.first.id);
      await shot(
        tester,
        NeonAgentApp(state: s),
        'drawer-$tag.png',
        brightness: b,
        after: () async {
          await tester.tap(
            find.byTooltip('Open navigation menu').evaluate().isNotEmpty ? find.byTooltip('Open navigation menu') : find.byIcon(Icons.menu),
          );
          await tester.pumpAndSettle();
        },
      );
    });

    testWidgets('$tag – English chat with SSH tool card open', (tester) async {
      late AppState s;
      await tester.runAsync(() async => s = await seeded('en'));
      final c = enChat();
      s.chats[c.id] = c;
      s.openChat(c.id);
      await shot(
        tester,
        NeonAgentApp(state: s),
        'en-chat-$tag.png',
        brightness: b,
        after: () async {
          await tester.tap(find.text('SSH command'));
          await tester.pumpAndSettle();
        },
      );
    });
  }

  testWidgets('Persian MCP servers with Keenable preset', (tester) async {
    late AppState s;
    await tester.runAsync(() async => s = await seeded('fa'));
    await shot(tester, NeonAgentApp(state: s, home: McpServersPage(state: s)), 'mcp-light.png');
  });

  testWidgets('Persian providers & key pool', (tester) async {
    late AppState s;
    await tester.runAsync(() async => s = await seeded('fa'));
    await shot(
      tester,
      NeonAgentApp(
        state: s,
        home: ProvidersPage(state: s),
      ),
      'providers-light.png',
    );
  });
}
