import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/data/token_storage.dart';

/// Persists and restores the current user in [SharedPreferences] (with JWT validation).
class AuthLocalStore {
  static const String _userKey = 'current_user';

  /// Returns [User] from prefs if a JWT exists; otherwise clears stale prefs and returns null.
  Future<User?> loadUserIfTokenExists() async {
    final prefs = await SharedPreferences.getInstance();
    final userJson = prefs.getString(_userKey);
    if (userJson == null) return null;
    final hasToken = await TokenStorage.hasToken();
    if (!hasToken) {
      await prefs.remove(_userKey);
      return null;
    }
    final userMap = jsonDecode(userJson) as Map<String, dynamic>;
    return User.fromJson(userMap);
  }

  Future<void> saveUser(User user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_userKey, jsonEncode(user.toJson()));
  }

  Future<void> clearUser() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_userKey);
    await TokenStorage.clearToken();
  }
}
