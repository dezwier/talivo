import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_state_controller.dart';

void main() {
  group('DictionaryStateController auth reset', () {
    test('clears session-scoped items and request state', () {
      final controller = DictionaryStateController();
      controller.setItems([
        PairedDictionaryItem(conceptId: 1),
      ]);
      controller.setPagination(3, 42, true);
      controller.setErrorMessage('boom');
      controller.setRefreshing(true);
      controller.setLoadingMore(true);

      controller.resetForAuthChange(isLoading: false);

      expect(controller.pairedItems, isEmpty);
      expect(controller.currentPage, 1);
      expect(controller.totalItems, 0);
      expect(controller.hasNextPage, isFalse);
      expect(controller.errorMessage, isNull);
      expect(controller.isLoading, isFalse);
      expect(controller.isRefreshing, isFalse);
      expect(controller.isLoadingMore, isFalse);
    });

    test('can put the next logged-in session behind loading', () {
      final controller = DictionaryStateController();
      controller.setLoading(false);

      controller.resetForAuthChange(isLoading: true);

      expect(controller.isLoading, isTrue);
      expect(controller.pairedItems, isEmpty);
    });
  });
}
