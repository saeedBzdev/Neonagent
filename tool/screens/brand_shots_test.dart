// Brand screenshots of the launch intro (light + dark, several moments):
//   flutter test tool/screens/brand_shots_test.dart --update-goldens
// Writes into shots/brand/ (frame 0 = what the Android splash shows).
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/ui/launch_intro.dart';

Future<void> main() async {
  setUpAll(() async {
    final l = FontLoader('Orbitron')..addFont(Future.value(ByteData.sublistView(File('assets/fonts/Orbitron-Variable.ttf').readAsBytesSync())));
    await l.load();
  });
  for (final b in Brightness.values) {
    final tag = b == Brightness.light ? 'light' : 'dark';
    for (final ms in [0, 900, 1700, 2600]) {
      testWidgets('$tag intro @${ms}ms', (tester) async {
        tester.view.physicalSize = const Size(1080, 2340);
        tester.view.devicePixelRatio = 2.625;
        tester.platformDispatcher.platformBrightnessTestValue = b;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        final orb = await tester.runAsync(() => loadOrbImage());
        expect(orb, isNotNull);
        final never = Completer<int>();
        await tester.pumpWidget(LaunchGate<int>(init: () => never.future, orb: orb, builder: (_, _) => const SizedBox()));
        await tester.pump(Duration(milliseconds: ms));
        await expectLater(find.byType(LaunchIntro), matchesGoldenFile('../../shots/brand/splash-$tag-${ms}ms.png'));
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
