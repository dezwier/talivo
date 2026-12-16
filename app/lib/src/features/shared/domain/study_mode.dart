/// What the app is about, app-wide: the vocabulary cards (Cards and Learn as they always were) or
/// the theory cards of the Course (Cards lists the learned ones, Learn is the Course path).
enum StudyMode {
  vocabulary,
  theory;

  /// Null for anything else than a [StudyMode.name].
  static StudyMode? fromName(String? name) {
    for (final mode in values) {
      if (mode.name == name) return mode;
    }
    return null;
  }
}
