import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/ui/launch_intro.dart';
import 'package:neonagent/ui/theme.dart';

String _read(String p) => File(p).readAsStringSync();
const _res = 'android/app/src/main/res';

void main() {
  test('adaptive icon has foreground, background and monochrome', () {
    final x = _read('$_res/mipmap-anydpi-v26/ic_launcher.xml');
    for (final tag in ['<foreground', '<background', '<monochrome']) {
      expect(x, contains(tag));
    }
    expect(_read('android/app/src/main/AndroidManifest.xml'), contains('android:roundIcon="@mipmap/ic_launcher_round"'));
  });

  test('splash uses splash_orb (Android 12+ and legacy)', () {
    expect(_read('$_res/values-v31/styles.xml'), contains('@drawable/splash_orb'));
    expect(_read('$_res/drawable/launch_background.xml'), contains('@drawable/splash_orb'));
  });

  test('Orbitron font + OFL are bundled and declared', () {
    expect(File('assets/fonts/Orbitron-Variable.ttf').existsSync(), isTrue);
    expect(File('assets/fonts/Orbitron-OFL.txt').existsSync(), isTrue);
    final pub = _read('pubspec.yaml');
    expect(pub, contains('family: $kBrandFont'));
    expect(pub, contains('assets/fonts/Orbitron-Variable.ttf'));
  });

  testWidgets('intro at t=0: orb shown, letters fully transparent', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const LaunchIntro(intro: AlwaysStoppedAnimation(0), pulse: AlwaysStoppedAnimation(0), exit: AlwaysStoppedAnimation(0)),
      ),
    );
    expect(find.byType(OrbView), findsOneWidget);
    final rich = tester.widget<RichText>(find.descendant(of: find.byType(NeonWordmark), matching: find.byType(RichText)));
    final letters = <TextSpan>[];
    rich.text.visitChildren((s) {
      if (s is TextSpan && (s.text ?? '').isNotEmpty) letters.add(s);
      return true;
    });
    expect(letters, hasLength('Neon Agent'.length));
    for (final s in letters) {
      expect(s.style!.color!.a, 0);
    }
  });
}
