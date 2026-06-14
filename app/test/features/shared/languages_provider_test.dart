import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:flutter_test/flutter_test.dart';

Language _language(String code) => Language(
      code: code,
      name: code,
      hasGender: false,
      hasMultipleArticles: false,
      hasTts: false,
    );

void main() {
  test('refresh failure does not initialize an empty language catalog', () async {
    final provider = LanguagesProvider(
      autoRefresh: false,
      loadLanguages: () async => throw ApiException('network unavailable'),
    );
    addTearDown(provider.dispose);

    await provider.refresh();

    expect(provider.languages, isEmpty);
    expect(provider.isInitialized, isFalse);
    expect(provider.errorMessage, contains('network unavailable'));
  });

  test('refresh failure preserves an already loaded language catalog', () async {
    var shouldFail = false;
    final loadedLanguages = [_language('en'), _language('fr')];
    final provider = LanguagesProvider(
      autoRefresh: false,
      loadLanguages: () async {
        if (shouldFail) {
          throw ApiException('network unavailable');
        }
        return loadedLanguages;
      },
    );
    addTearDown(provider.dispose);

    await provider.refresh();
    expect(provider.languages, loadedLanguages);
    expect(provider.isInitialized, isTrue);

    shouldFail = true;
    await provider.refresh(force: true);

    expect(provider.languages, loadedLanguages);
    expect(provider.isInitialized, isTrue);
    expect(provider.errorMessage, contains('network unavailable'));
  });
}
