// Every UI language has every message of app_en.arb, with its placeholders;
// a regional variant (app_en_US.arb) has only the messages that differ from
// its language. The same languages are declared everywhere the phone reads them.
// gen-l10n alone would silently show English for a missing message.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

const _dir = 'lib/src/l10n';

Map<String, dynamic> _arb(String code) =>
    jsonDecode(File('$_dir/app_$code.arb').readAsStringSync())
        as Map<String, dynamic>;

Set<String> _messages(Map<String, dynamic> arb) =>
    arb.keys.where((k) => !k.startsWith('@')).toSet();

/// Placeholder names a message uses: `{name}` or `{name, plural|select, ...}`,
/// not a plural or select branch such as `one{card}` or `=1{word}`.
Set<String> _placeholders(String message) =>
    RegExp(r'(?<!\w)\{(\w+)(?:\}|\s*,\s*(?:plural|select)\b)')
        .allMatches(message)
        .map((m) => m.group(1)!)
        .toSet();

List<String> _arbLanguages() {
  final codes = [
    for (final f in Directory(_dir).listSync())
      if (RegExp(r'app_(\w+)\.arb$').firstMatch(f.path) case final m?)
        m.group(1)!,
  ]..sort();
  return codes;
}

void main() {
  final en = _arb('en');
  final enMessages = _messages(en);
  final others = _arbLanguages().where((c) => c != 'en');

  for (final code in others) {
    final variantOf = code.contains('_') ? code.split('_').first : null;
    if (variantOf == null) {
      test('$code has every English message and no others', () {
        final messages = _messages(_arb(code));
        expect(enMessages.difference(messages), isEmpty,
            reason: 'missing in app_$code.arb');
        expect(messages.difference(enMessages), isEmpty,
            reason: 'not in app_en.arb');
      });
    } else {
      test('$code only has messages that differ from $variantOf', () {
        final arb = _arb(code);
        final base = _arb(variantOf);
        final messages = _messages(arb);
        expect(messages.difference(enMessages), isEmpty,
            reason: 'not in app_en.arb');
        expect([for (final k in messages) if (arb[k] == base[k]) k], isEmpty,
            reason: 'the same as app_$variantOf.arb: leave them out');
      });
    }

    test('$code uses the same placeholders as English', () {
      final arb = _arb(code);
      final wrong = <String>[];
      for (final key in enMessages.intersection(_messages(arb))) {
        final want = _placeholders(en[key] as String);
        final got = _placeholders(arb[key] as String);
        if (!got.containsAll(want) || !want.containsAll(got)) {
          wrong.add('$key: $got, English $want');
        }
      }
      expect(wrong, isEmpty);
    });
  }

  test('the ARB languages are declared to the app, iOS and Android', () {
    final arb = _arbLanguages();
    final main = File('lib/main.dart').readAsStringSync();
    final load =
        RegExp(r'AppSettings\.load\(\s*languages:\s*const\s*\[([^\]]*)\]')
            .firstMatch(main);
    expect(load, isNotNull,
        reason: 'AppSettings.load(languages: const [...]) in main.dart');
    final app =
        RegExp(r"'(\w+)'").allMatches(load!.group(1)!).map((m) => m.group(1)!);
    expect(app.first, 'en', reason: 'English is the fallback');

    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    final ios = RegExp(
            r'<key>CFBundleLocalizations</key>\s*<array>(.*?)</array>',
            dotAll: true)
        .firstMatch(plist);
    expect(ios, isNotNull, reason: 'CFBundleLocalizations in Info.plist');
    // iOS and Android write a region with a hyphen: en-US.
    final iosCodes = RegExp(r'<string>([\w-]+)</string>')
        .allMatches(ios!.group(1)!)
        .map((m) => m.group(1)!.replaceAll('-', '_'));

    final xml = File('android/app/src/main/res/xml/locales_config.xml')
        .readAsStringSync();
    final android =
        RegExp(r'android:name="([\w-]+)"')
            .allMatches(xml)
            .map((m) => m.group(1)!.replaceAll('-', '_'));

    expect(app.toList()..sort(), arb, reason: 'main.dart');
    expect(iosCodes.toList()..sort(), arb, reason: 'Info.plist');
    expect(android.toList()..sort(), arb, reason: 'locales_config.xml');
  });

  test('counts take the plural form of each language', () {
    String cards(String code, int n) =>
        lookupAppLocalizations(Locale(code)).cardsMyCardsCount(n);
    expect(cards('en', 1), '1 flashcard');
    expect(cards('en', 2), '2 flashcards');
    expect(cards('de', 1), '1 Karte');
    // French "one" covers 0 and 1.
    expect([0, 1, 2].map((n) => cards('fr', n)),
        ['0 carte', '1 carte', '2 cartes']);
    expect([1, 2, 10, 21].map((n) => cards('lt', n)),
        ['1 kortelė', '2 kortelės', '10 kortelių', '21 kortelė']);
  });

  test('a regional variant falls back to its language', () {
    final us = lookupAppLocalizations(const Locale('en', 'US'));
    expect(us.courseLessonPracticeEmpty, 'No cards to practice yet');
    expect(us.cardsMyCardsCount(2), '2 flashcards');
    expect(lookupAppLocalizations(const Locale('en')).courseLessonPracticeEmpty,
        'No cards to practise yet');
    final nl = lookupAppLocalizations(const Locale('nl', 'NL'));
    expect(nl.authSignIn, 'Inloggen');
    expect(lookupAppLocalizations(const Locale('nl')).authSignIn, 'Aanmelden');
    expect(nl.cardsMyCardsCount(1),
        lookupAppLocalizations(const Locale('nl')).cardsMyCardsCount(1));
  });
}
