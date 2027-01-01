import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/shared/providers/languages_provider.dart';

import '../../support/account_server.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final server = AccountServer();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server.reset();
  });

  /// A provider whose first load, started when it is made, ended.
  Future<LanguagesProvider> loaded() async {
    final provider = LanguagesProvider();
    while (provider.isLoading) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    return provider;
  }

  test('the list of languages is kept and used when the request fails at start', () async {
    server.languages = [
      {'code': 'pt', 'name': 'Portuguese', 'has_tts': true, 'variant_group': 'portuguese'},
      {'code': 'la', 'name': 'Latin', 'category': 'ancient'},
    ];
    (await loaded()).dispose();

    server.offline = true;
    final provider = await loaded();
    while (provider.errorMessage == null) {
      await Future<void>.delayed(const Duration(milliseconds: 10)); // the request fails behind it
    }
    expect([for (final language in provider.languages) language.code], ['pt', 'la']);
    expect(provider.languages.first.variantGroup, 'portuguese');
    expect(provider.hasTts('pt'), isTrue);
    expect(provider.languages.last.canBeNative, isFalse);
    expect(provider.isInitialized, isTrue);

    // The kept list does not count as loaded: the next refresh asks again.
    server
      ..offline = false
      ..languages = [
        {'code': 'es', 'name': 'Spanish'},
      ];
    await provider.refresh();
    expect(provider.languages.single.code, 'es');
    provider.dispose();
  });

  test('the kept list shows before the request answers, and the answer replaces it', () async {
    server.languages = [
      {'code': 'pt', 'name': 'Portuguese'},
    ];
    (await loaded()).dispose();

    server.languages = [
      {'code': 'es', 'name': 'Spanish'},
    ];
    final answer = server.holding['language list'] = Completer<void>();
    final provider = LanguagesProvider();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(provider.languages.single.code, 'pt');
    expect(provider.isInitialized, isTrue);
    expect(provider.isLoading, isFalse);

    answer.complete();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(provider.languages.single.code, 'es');
    provider.dispose();
  });

  test('with nothing kept, a failed request leaves no languages', () async {
    server.offline = true;
    final provider = await loaded();
    expect(provider.languages, isEmpty);
    expect(provider.isInitialized, isFalse);
    provider.dispose();
  });
}
