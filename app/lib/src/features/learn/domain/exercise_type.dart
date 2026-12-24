/// Enum representing different types of exercises
enum ExerciseType {
  discovery,
  summary,
  matchInfoImage,
  matchAudioImage,
  matchImageInfo,
  matchImageAudio,
  matchDescriptionPhrase,
  matchPhraseDescription,
  scaffoldFromImage,
  closeExercise,
  closeFreeExercise,
  swipeExercise,
  theoryDiscovery,
  theoryQuestion,
  symbolDiscovery,
  symbolSummary,
  symbolMatch,
  symbolTrace,
  symbolDraw;

  /// An exercise on a symbol of a script ([Exercise.symbolTask]), built by the app, not the API.
  bool get isSymbol =>
      this == symbolDiscovery || this == symbolSummary || this == symbolMatch || this == symbolTrace || this == symbolDraw;

  /// An exercise on a theory card ([Exercise.theoryCard]), built by the app, not the API.
  bool get isTheory => this == ExerciseType.theoryDiscovery || this == ExerciseType.theoryQuestion;

  /// Get display name for the exercise type
  String get displayName {
    switch (this) {
      case ExerciseType.discovery:
        return '0.1 Discovery';
      case ExerciseType.summary:
        return '0.2 Discovery Summary';
      case ExerciseType.matchInfoImage:
        return '1.1 Match Info to Image';
      case ExerciseType.matchImageInfo:
        return '1.2 Match Image to Info';
      case ExerciseType.matchAudioImage:
        return '1.3 Match Audio to Image';
      case ExerciseType.matchImageAudio:
        return '1.4 Match Image to Audio';
      case ExerciseType.matchDescriptionPhrase:
        return '1.5 Match Description to Phrase';
      case ExerciseType.matchPhraseDescription:
        return '1.6 Match Phrase to Description';
      case ExerciseType.scaffoldFromImage:
        return '2.1 Scaffold From Image';
      case ExerciseType.closeExercise:
        return '3.1 Close Exercise';
      case ExerciseType.closeFreeExercise:
        return '3.2 Cloze Free Exercise';
      case ExerciseType.swipeExercise:
        return '3.3 Swipe Exercise';
      case ExerciseType.theoryDiscovery:
        return '4.1 Theory Card';
      case ExerciseType.theoryQuestion:
        return '4.2 Theory Question';
      case ExerciseType.symbolDiscovery:
        return '5.1 Symbol';
      case ExerciseType.symbolSummary:
        return '5.2 Symbol Summary';
      case ExerciseType.symbolMatch:
        return '5.3 Symbol Match';
      case ExerciseType.symbolTrace:
        return '5.4 Symbol Trace';
      case ExerciseType.symbolDraw:
        return '5.5 Symbol Draw';
    }
  }

  /// Get API value (snake_case) for the exercise type
  String get apiValue {
    switch (this) {
      case ExerciseType.discovery:
        return 'discovery';
      case ExerciseType.summary:
        return 'summary';
      case ExerciseType.matchInfoImage:
        return 'match_info_image';
      case ExerciseType.matchAudioImage:
        return 'match_audio_image';
      case ExerciseType.matchImageInfo:
        return 'match_image_info';
      case ExerciseType.matchImageAudio:
        return 'match_image_audio';
      case ExerciseType.matchDescriptionPhrase:
        return 'match_description_phrase';
      case ExerciseType.matchPhraseDescription:
        return 'match_phrase_description';
      case ExerciseType.scaffoldFromImage:
        return 'scaffold_from_image';
      case ExerciseType.closeExercise:
        return 'close_exercise';
      case ExerciseType.closeFreeExercise:
        return 'close_free_exercise';
      case ExerciseType.swipeExercise:
        return 'swipe_exercise';
      case ExerciseType.theoryDiscovery:
        return 'theory_discovery';
      case ExerciseType.theoryQuestion:
        return 'theory_question';
      case ExerciseType.symbolDiscovery:
        return 'symbol_discovery';
      case ExerciseType.symbolSummary:
        return 'symbol_summary';
      case ExerciseType.symbolMatch:
        return 'symbol_match';
      case ExerciseType.symbolTrace:
        return 'symbol_trace';
      case ExerciseType.symbolDraw:
        return 'symbol_draw';
    }
  }
}
