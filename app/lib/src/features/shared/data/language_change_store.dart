import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A language pair chosen on the device that the API does not have yet, and the pair it has.
typedef LanguageChange = ({String native, String? learning, String serverNative, String? serverLearning});

/// The language change a user made without a connection, until the API has it. One per user: the
/// last one made.
class LanguageChangeStore {
  static const _keyPrefix = 'language_change_v1_';

  /// The change being sent now, never with an error; null: none is. What the API should get after
  /// it (the lessons done since) waits for this.
  static Future<void>? sending;

  /// The change of [userId] that waits; null when there is none, or none that can be read.
  static Future<LanguageChange?> read(int userId) async {
    final raw = (await SharedPreferences.getInstance()).getString('$_keyPrefix$userId');
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return (
        native: json['native'] as String,
        learning: json['learning'] as String?,
        serverNative: json['server_native'] as String,
        serverLearning: json['server_learning'] as String?,
      );
    } catch (error) {
      debugPrint('LanguageChangeStore: the change of user $userId is unreadable: $error');
      return null;
    }
  }

  static Future<void> write(
    int userId, {
    required String native,
    required String? learning,
    required String serverNative,
    required String? serverLearning,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$_keyPrefix$userId',
      jsonEncode({
        'native': native,
        'learning': learning,
        'server_native': serverNative,
        'server_learning': serverLearning,
      }),
    );
  }

  static Future<void> clear(int userId) async =>
      (await SharedPreferences.getInstance()).remove('$_keyPrefix$userId');

  static Future<bool> waiting(int userId) async => await read(userId) != null;
}
