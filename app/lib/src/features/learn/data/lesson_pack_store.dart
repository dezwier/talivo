import 'dart:convert';

import 'package:archipelago/src/features/learn/domain/lesson_pack.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/data/kept_board_helper.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';

/// The lesson packs kept on the device: one per user, kind of card, mode and language pair.
class LessonPackStore {
  static String _name(CardKind kind, String cardMode, String native, String learning) =>
      'pack_${kind.name}_${cardMode}_${native}_$learning'.toLowerCase();

  /// The kept pack, or null when there is none that can be read.
  static Future<LessonPack?> read({
    required int userId,
    required CardKind kind,
    required String cardMode,
    required String native,
    required String learning,
  }) async {
    final raw = await ApiResponseCache.instance.get(_name(kind, cardMode, native, learning), userId);
    if (raw == null) return null;
    try {
      return LessonPack.fromJson(jsonDecode(raw));
    } on FormatException {
      return null;
    }
  }

  static Future<void> write({
    required int userId,
    required CardKind kind,
    required String native,
    required String learning,
    required LessonPack pack,
  }) =>
      ApiResponseCache.instance.set(_name(kind, pack.cardMode, native, learning), userId, pack.toJson());

  /// Holds back the Review and New packs of Words and Phrases kept for [userId] and the pair
  /// ([holdBackKept]); Practice moves no bins.
  static Future<void> holdBack(int userId, String native, String learning) async {
    for (final kind in CardKind.values) {
      for (final cardMode in const ['learned', 'new']) {
        await holdBackKept(_name(kind, cardMode, native, learning), userId);
      }
    }
  }
}
