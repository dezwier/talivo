import 'package:flutter/material.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';

/// Controller for managing learn state: concepts, exercises, loading, counts, and lesson state.
class LearnStateController extends ChangeNotifier {
  List<Map<String, dynamic>> _concepts =
      []; // List of concepts, each with learning_lemma and native_lemma
  List<Exercise> _exercises = []; // List of exercises generated from concepts

  /// The lesson's theory cards, asked after its word exercises (learned and practice lessons).
  List<TheoryCard> _theoryCards = [];
  bool _isLoading = true;
  bool _isRefreshing = false;
  String? _errorMessage;
  String? _learningLanguage;
  String? _nativeLanguage;

  // Counts for cascading display
  int _totalConceptsCount = 0;
  int _filteredConceptsCount = 0;
  int _conceptsWithBothLanguagesCount = 0;
  int _conceptsWithoutCardsCount = 0;
  int _dueCardsCount = 0;

  // Lesson state
  bool _isLessonActive = false;
  int _currentLessonIndex = 0; // Now tracks exercise index
  int _cardsToLearn = 10; // Number of cards to learn (fixed at 10)
  bool _showReportCard = false;
  String _cardMode = 'learned'; // 'new', 'learned', or 'practice'
  LessonScenario _activeLessonScenario = LessonScenario.reviewCards;

  /// The word exercises are done and the lesson's theory cards are on screen.
  bool _isTheoryPhase = false;

  // Getters
  List<Map<String, dynamic>> get concepts => _concepts;
  List<Exercise> get exercises => _exercises;
  bool get isLoading => _isLoading;
  bool get isRefreshing => _isRefreshing;
  String? get errorMessage => _errorMessage;

  /// Shown while the signed-in user has no learning language yet.
  static const noLearningLanguageError =
      'Please set your learning language in Profile settings';

  bool get hasNoLearningLanguageError =>
      _errorMessage == noLearningLanguageError;

  void setNoLearningLanguageError() => setErrorMessage(noLearningLanguageError);

  /// The error the hub keeps showing while the languages switch. Not the
  /// missing-language one: the switch is what answers it.
  String? get errorHeldThroughLanguageSwitch =>
      hasNoLearningLanguageError ? null : _errorMessage;
  String? get learningLanguage => _learningLanguage;
  String? get nativeLanguage => _nativeLanguage;

  // Count getters
  int get totalConceptsCount => _totalConceptsCount;
  int get filteredConceptsCount => _filteredConceptsCount;
  int get conceptsWithBothLanguagesCount => _conceptsWithBothLanguagesCount;
  int get conceptsWithoutCardsCount => _conceptsWithoutCardsCount;
  int get dueCardsCount => _dueCardsCount;

  // Lesson state getters
  bool get isLessonActive => _isLessonActive;
  int get currentLessonIndex => _currentLessonIndex;
  int get cardsToLearn => _cardsToLearn;
  bool get showReportCard => _showReportCard;
  String get cardMode => _cardMode;
  bool get includeNewCards => _cardMode == 'new';
  bool get includeLearnedCards =>
      _cardMode == 'learned' || _cardMode == 'practice';
  LessonScenario get activeLessonScenario => _activeLessonScenario;

  // Setters
  void setLoading(bool loading) {
    if (_isLoading != loading) {
      _isLoading = loading;
      notifyListeners();
    }
  }

  void setRefreshing(bool refreshing) {
    if (_isRefreshing != refreshing) {
      _isRefreshing = refreshing;
      notifyListeners();
    }
  }

  void setErrorMessage(String? error) {
    if (_errorMessage != error) {
      _errorMessage = error;
      notifyListeners();
    }
  }

  void setLearningLanguage(String? language) {
    if (_learningLanguage != language) {
      _learningLanguage = language;
      notifyListeners();
    }
  }

  void setNativeLanguage(String? language) {
    if (_nativeLanguage != language) {
      _nativeLanguage = language;
      notifyListeners();
    }
  }

  void setConcepts(List<Map<String, dynamic>> concepts) {
    _concepts = concepts;
    notifyListeners();
  }

  List<TheoryCard> get theoryCards => _theoryCards;
  bool get isTheoryPhase => _isTheoryPhase;

  void setTheoryCards(List<TheoryCard> cards) {
    _theoryCards = cards;
    notifyListeners();
  }

  void setTheoryPhase(bool on) {
    if (_isTheoryPhase != on) {
      _isTheoryPhase = on;
      notifyListeners();
    }
  }

  void setExercises(List<Exercise> exercises) {
    _exercises = exercises;
    notifyListeners();
  }

  void setCounts({
    int? totalConceptsCount,
    int? filteredConceptsCount,
    int? conceptsWithBothLanguagesCount,
    int? conceptsWithoutCardsCount,
    int? dueCardsCount,
  }) {
    bool hasChanges = false;
    if (totalConceptsCount != null &&
        _totalConceptsCount != totalConceptsCount) {
      _totalConceptsCount = totalConceptsCount;
      hasChanges = true;
    }
    if (filteredConceptsCount != null &&
        _filteredConceptsCount != filteredConceptsCount) {
      _filteredConceptsCount = filteredConceptsCount;
      hasChanges = true;
    }
    if (conceptsWithBothLanguagesCount != null &&
        _conceptsWithBothLanguagesCount != conceptsWithBothLanguagesCount) {
      _conceptsWithBothLanguagesCount = conceptsWithBothLanguagesCount;
      hasChanges = true;
    }
    if (conceptsWithoutCardsCount != null &&
        _conceptsWithoutCardsCount != conceptsWithoutCardsCount) {
      _conceptsWithoutCardsCount = conceptsWithoutCardsCount;
      hasChanges = true;
    }
    if (dueCardsCount != null && _dueCardsCount != dueCardsCount) {
      _dueCardsCount = dueCardsCount;
      hasChanges = true;
    }
    if (hasChanges) {
      notifyListeners();
    }
  }

  /// Starting or ending a lesson also ends its theory phase.
  void setLessonActive(bool active) {
    if (_isLessonActive != active || _isTheoryPhase) {
      _isLessonActive = active;
      _isTheoryPhase = false;
      notifyListeners();
    }
  }

  void setCurrentLessonIndex(int index) {
    if (_currentLessonIndex != index) {
      _currentLessonIndex = index;
      notifyListeners();
    }
  }

  void setCardsToLearn(int count) {
    if (count != _cardsToLearn && count > 0) {
      _cardsToLearn = count;
      notifyListeners();
    }
  }

  void setShowReportCard(bool show) {
    if (_showReportCard != show) {
      _showReportCard = show;
      notifyListeners();
    }
  }

  void setCardMode(String mode) {
    if (_cardMode != mode) {
      _cardMode = mode;
      notifyListeners();
    }
  }

  void setActiveLessonScenario(LessonScenario scenario) {
    if (_activeLessonScenario != scenario) {
      _activeLessonScenario = scenario;
      notifyListeners();
    }
  }

  void resetLessonState() {
    _isLessonActive = false;
    _currentLessonIndex = 0;
    _showReportCard = false;
    _isTheoryPhase = false;
    notifyListeners();
  }

  /// A lesson is on screen: its cards, or its report.
  bool get lessonInProgress => _isLessonActive || _showReportCard;

  /// Clears the hub's workout for a background change (filters, a stale cache); false, and
  /// nothing cleared, while a lesson is on screen. A running lesson is only ended by the user:
  /// its cards stay, and the hub loads again when the lesson is over.
  bool clearWorkoutUnlessInLesson() {
    if (lessonInProgress) return false;
    clearConceptsAndExercises();
    resetLessonState();
    return true;
  }

  void clearConceptsAndExercises() {
    _concepts = [];
    _exercises = [];
    _theoryCards = [];
    notifyListeners();
  }
}
