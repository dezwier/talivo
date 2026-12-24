import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/shared/domain/study_mode.dart';

/// Remembers on this device, per user and language pair, the [StudyMode] picked last and whether
/// the pair had a course and symbols the last time it was asked (so the switch shows at once,
/// offline too).
class StudyModeStore {
  const StudyModeStore();

  static const _modePrefix = 'study_mode_v1_';
  static const _coursePrefix = 'study_mode_has_course_v1_';
  static const _symbolsPrefix = 'study_mode_has_symbols_v1_';

  static String _pair(int userId, String native, String learning) => '${userId}_${native}_$learning';

  Future<({StudyMode? mode, bool? hasCourse, bool? hasSymbols})> read(int userId, String native, String learning) async {
    final prefs = await SharedPreferences.getInstance();
    final pair = _pair(userId, native, learning);
    return (
      mode: StudyMode.fromName(prefs.getString('$_modePrefix$pair')),
      hasCourse: prefs.getBool('$_coursePrefix$pair'),
      hasSymbols: prefs.getBool('$_symbolsPrefix$pair'),
    );
  }

  Future<void> saveMode(int userId, String native, String learning, StudyMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_modePrefix${_pair(userId, native, learning)}', mode.name);
  }

  Future<void> saveHasCourse(int userId, String native, String learning, bool hasCourse) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_coursePrefix${_pair(userId, native, learning)}', hasCourse);
  }

  Future<void> saveHasSymbols(int userId, String native, String learning, bool hasSymbols) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_symbolsPrefix${_pair(userId, native, learning)}', hasSymbols);
  }
}
