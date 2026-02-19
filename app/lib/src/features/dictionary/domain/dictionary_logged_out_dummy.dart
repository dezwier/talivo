import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';

/// Dummy dictionary item shown when the user is logged out (one card, same layout as real cards).
/// Hardcoded English and Italian lemmas with IPA and short descriptions; image uses assets/images/cards.png.
PairedDictionaryItem get dictionaryLoggedOutDummyItem {
  const conceptId = 0;
  final enCard = DictionaryCard(
    id: 0,
    conceptId: conceptId,
    languageCode: 'en',
    translation: 'Create your own cards',
    description: 'Make flashcards with your own photos and captions in any language. '
        'Add topic islands and practise with spaced repetition.',
    ipa: '/kriːˈeɪt jɔːr oʊn kɑːrdz/',
    audioPath: null,
    notes: null,
    userLemmaId: null,
    leitnerBin: null,
    lastReviewTime: null,
    nextReviewAt: null,
  );
  final itCard = DictionaryCard(
    id: 0,
    conceptId: conceptId,
    languageCode: 'it',
    translation: 'Crea le tue carte',
    description: 'Crea flashcard con le tue foto e didascalie. '
        'Aggiungi isole tematiche e allenati con la ripetizione dilazionata.',
    ipa: '/ˈkrɛːa le ˈtuːe ˈkarte/',
    audioPath: null,
    notes: null,
    userLemmaId: null,
    leitnerBin: null,
    lastReviewTime: null,
    nextReviewAt: null,
  );
  return PairedDictionaryItem(
    conceptId: conceptId,
    userId: null,
    cards: [enCard, itCard],
    sourceCard: enCard,
    targetCard: itCard,
    imagePath1: null,
    imageUrl: null,
    conceptTerm: 'Create your own cards',
    conceptDescription: null,
    conceptAttribution: null,
    photoCreatedAt: null,
    topicName: null,
    topicId: null,
    topicDescription: null,
    topicIcon: null,
    topics: [],
  );
}

/// Asset path for the dummy card image when logged out.
const String dictionaryLoggedOutDummyImageAsset = 'assets/images/cards.png';
