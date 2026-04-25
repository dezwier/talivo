import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_controller.dart';

void mirrorLearnFiltersToDictionary(
  LearnController learn,
  DictionaryController dict,
) {
  dict.batchUpdateFilters(
    topicIds: Set<int>.from(learn.selectedTopicIds),
    showLemmasWithoutTopic: learn.showLemmasWithoutTopic,
    hasImages: learn.hasImages,
    hasNoImages: learn.hasNoImages,
    hasAudio: learn.hasAudio,
    hasNoAudio: learn.hasNoAudio,
    isComplete: learn.isComplete,
    isIncomplete: learn.isIncomplete,
    leitnerBins: Set<int>.from(learn.selectedLeitnerBins),
    learningStatus: Set<String>.from(learn.selectedLearningStatus),
    learningScriptCodes: Set<String>.from(learn.selectedLearningScriptCodes),
  );
}

void mirrorDictionaryFiltersToLearn(
  DictionaryController dict,
  LearnController learn,
) {
  learn.batchUpdateFilters(
    topicIds: Set<int>.from(dict.selectedTopicIds),
    showLemmasWithoutTopic: dict.showLemmasWithoutTopic,
    hasImages: dict.hasImages,
    hasNoImages: dict.hasNoImages,
    hasAudio: dict.hasAudio,
    hasNoAudio: dict.hasNoAudio,
    isComplete: dict.isComplete,
    isIncomplete: dict.isIncomplete,
    leitnerBins: Set<int>.from(dict.selectedLeitnerBins),
    learningStatus: Set<String>.from(dict.selectedLearningStatus),
    learningScriptCodes: Set<String>.from(dict.selectedLearningScriptCodes),
  );
}
