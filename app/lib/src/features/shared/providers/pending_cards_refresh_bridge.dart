import 'package:flutter/foundation.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_concept_chrome.dart';

/// Connects Create flow to Dictionary list for optimistic cards.
class PendingCardsRefreshBridge extends ChangeNotifier {
  Future<void> Function(int conceptId)? onConceptReady;
  Future<void> Function(int conceptId)? onConceptPartialUpdate;
  void Function(DictionaryConceptChrome chrome)? onRegisterPendingChrome;

  Future<void> notifyConceptReady(int conceptId) async {
    final handler = onConceptReady;
    if (handler == null) return;
    await handler(conceptId);
  }

  Future<void> notifyConceptPartialUpdate(int conceptId) async {
    final handler = onConceptPartialUpdate;
    if (handler == null) return;
    await handler(conceptId);
  }

  void notifyRegisterPendingChrome(DictionaryConceptChrome chrome) {
    onRegisterPendingChrome?.call(chrome);
  }
}
