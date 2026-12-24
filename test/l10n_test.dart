import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/l10n/app_localizations.dart';
import 'package:neonagent/main.dart';

Map<String, dynamic> arb(String loc) => jsonDecode(File('lib/l10n/app_$loc.arb').readAsStringSync()) as Map<String, dynamic>;

Set<String> keys(Map<String, dynamic> m) => m.keys.where((k) => !k.startsWith('@')).toSet();

/// Placeholders declared in the template's @metadata for [key].
Set<String> declared(Map<String, dynamic> template, String key) =>
    ((template['@$key'] as Map?)?['placeholders'] as Map?)?.keys.cast<String>().toSet() ?? {};

void main() {
  final fa = arb('fa'), en = arb('en');

  test('fa and en ARB files have exactly the same keys', () {
    expect(keys(fa).difference(keys(en)), isEmpty, reason: 'missing in app_en.arb');
    expect(keys(en).difference(keys(fa)), isEmpty, reason: 'missing in app_fa.arb');
    expect(keys(fa).length, greaterThan(100));
  });

  test('no empty strings and matching placeholders', () {
    for (final k in keys(fa)) {
      expect((fa[k] as String).trim(), isNotEmpty, reason: 'fa:$k empty');
      expect((en[k] as String).trim(), isNotEmpty, reason: 'en:$k empty');
      for (final p in declared(fa, k)) {
        expect(fa[k], contains('{$p'), reason: 'fa:$k lacks {$p}');
        expect(en[k], contains('{$p'), reason: 'en:$k lacks {$p}');
      }
    }
  });

  test('both locales load through the delegate', () async {
    expect(L.supportedLocales.map((l) => l.languageCode), containsAll(['fa', 'en']));
    final lfa = await L.delegate.load(const Locale('fa'));
    final len = await L.delegate.load(const Locale('en'));
    expect(lfa.appTitle, 'نئون ایجنت');
    expect(len.appTitle, 'Neon Agent');
    expect(lfa.localeName, 'fa');
    expect(lfa.defaultSystemPrompt, contains('فارسی'));
    expect(len.defaultSystemPrompt, contains('English'));
    expect(lfa.messagesCount(3), contains('3'));
    expect(len.messagesCount(1), '1 message');
  });

  test('every tool has a translated label in both languages', () async {
    final lfa = await L.delegate.load(const Locale('fa'));
    final len = await L.delegate.load(const Locale('en'));
    for (final t in kToolNames) {
      expect(lfa.toolLabel(t), isNot(t), reason: 'fa label for $t');
      expect(len.toolLabel(t), isNot(t), reason: 'en label for $t');
    }
    for (final s in ['pending', 'running', 'done', 'denied', 'error']) {
      expect(lfa.toolStatus(s), isNot(s));
    }
  });

  test('locale resolution: explicit choice, else Persian only for a Persian phone', () {
    expect(resolveAppLocale('en', const [Locale('fa')]), const Locale('en'));
    expect(resolveAppLocale('fa', const [Locale('en')]), const Locale('fa'));
    expect(resolveAppLocale('system', const [Locale('de'), Locale('en', 'US')]), const Locale('en'));
    expect(resolveAppLocale('system', const [Locale('fa', 'IR')]), const Locale('fa'));
    // Regression: a non-fa/en phone used to fall back to Persian.
    expect(resolveAppLocale('system', const [Locale('de')]), const Locale('en'));
    // Only the primary language counts: fa as a secondary language is not enough.
    expect(resolveAppLocale('system', const [Locale('de'), Locale('fa')]), const Locale('en'));
    expect(resolveAppLocale('system', const [Locale('fa'), Locale('en')]), const Locale('fa'));
    expect(resolveAppLocale('system', null), const Locale('en'));
    expect(resolveAppLocale('system', const []), const Locale('en'));
    expect(resolveAppLocale('bogus', const [Locale('fa')]), const Locale('fa'));
  });
}
