import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:archipelago/src/features/chat/data/talks_cefr_prefs_store.dart';
import 'package:archipelago/src/features/chat/domain/chat_cefr.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_practice_progress_store.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';

typedef TalksCourseCefrLoader = Future<String?> Function({
  required String learningLanguageCode,
  required String nativeLanguageCode,
});

/// Course current CEFR for a catalog snapshot (same rule as the Course tab).
String? talksCourseCefrFrom({
  required List<GrammarCatalogFeature> features,
  Set<String> completedPracticeKeys = const {},
}) {
  if (features.isEmpty) return null;
  final levels = buildCourseCefrLevels(
    features,
    completedPracticeKeys: completedPracticeKeys,
  );
  return courseCurrentCefr(levels);
}

Future<String?> loadTalksCourseCefr({
  required String learningLanguageCode,
  required String nativeLanguageCode,
}) async {
  try {
    final features = await GrammarCatalogService.getFeatures(
      learningLanguageCode: learningLanguageCode,
      nativeLanguageCode: nativeLanguageCode,
    );
    final practice = await CoursePracticeProgressStore.load(
      learningLanguageCode: learningLanguageCode,
      nativeLanguageCode: nativeLanguageCode,
    );
    return talksCourseCefrFrom(
      features: features,
      completedPracticeKeys: practice,
    );
  } catch (_) {
    return null;
  }
}

/// Talks CEFR: Course unlock by default, optional per-language override.
class TalksCefrController extends ChangeNotifier {
  TalksCefrController({
    TalksCefrPrefsStore? store,
    TalksCourseCefrLoader? loadCourseCefr,
  })  : _store = store ?? const TalksCefrPrefsStore(),
        _loadCourseCefr = loadCourseCefr ?? loadTalksCourseCefr;

  final TalksCefrPrefsStore _store;
  final TalksCourseCefrLoader _loadCourseCefr;

  int? _userId;
  String? _learning;
  String? _native;
  String? _override;
  String? _courseCefr;
  int _bindSeq = 0;

  String? get courseCefr => _courseCefr;
  String? get overrideCefr => _override;

  String get effectiveCefr {
    final override = _override;
    if (override != null && chatCefrLevels.contains(override)) return override;
    final course = _courseCefr;
    if (course != null && chatCefrLevels.contains(course)) return course;
    return chatCefrLevels.first;
  }

  void bindFromUser(User? user) {
    if (user == null) return;
    unawaited(
      bind(
        userId: user.id,
        learningLanguageCode: user.langLearning,
        nativeLanguageCode: user.langNative,
      ),
    );
  }

  Future<void> bind({
    required int? userId,
    required String? learningLanguageCode,
    required String? nativeLanguageCode,
    bool refreshCourse = true,
  }) async {
    final learning = learningLanguageCode?.trim();
    final native = nativeLanguageCode?.trim();
    final identityChanged =
        userId != _userId || learning != _learning || native != _native;
    _userId = userId;
    _learning = learning;
    _native = native;
    final seq = ++_bindSeq;
    if (identityChanged) {
      _courseCefr = null;
      _override = await _store.load(
        userId: userId,
        learningLanguageCode: learning,
      );
      if (seq != _bindSeq) return;
      notifyListeners();
    }
    if (!refreshCourse && !identityChanged) return;
    if (learning == null ||
        learning.isEmpty ||
        native == null ||
        native.isEmpty) {
      _courseCefr = null;
      notifyListeners();
      return;
    }
    final course = await _loadCourseCefr(
      learningLanguageCode: learning,
      nativeLanguageCode: native,
    );
    if (seq != _bindSeq) return;
    _courseCefr = course;
    notifyListeners();
  }

  Future<void> refreshCourse() {
    return bind(
      userId: _userId,
      learningLanguageCode: _learning,
      nativeLanguageCode: _native,
      refreshCourse: true,
    );
  }

  Future<void> setLevel(String level) async {
    if (!chatCefrLevels.contains(level)) return;
    final userId = _userId;
    final learning = _learning;
    if (userId == null || learning == null || learning.isEmpty) return;
    final followsCourse = _courseCefr != null && level == _courseCefr;
    _override = followsCourse ? null : level;
    notifyListeners();
    await _store.save(
      userId: userId,
      learningLanguageCode: learning,
      level: _override,
    );
  }
}
