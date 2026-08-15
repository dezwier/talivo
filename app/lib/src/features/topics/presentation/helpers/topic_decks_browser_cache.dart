import 'package:archipelago/src/features/shared/domain/topic.dart';

/// In-memory Topic Decks browser cache. Must be keyed by user so logging out
/// and into another account never shows the previous user's private decks.
class TopicDecksBrowserCache {
  TopicDecksBrowserCache._();

  static int? privateOwnerUserId;
  static List<Topic>? privateDecks;
  static int? privateTotal;
  static int? privateOffset;
  static bool? hasMorePrivate;
  static Map<int, int>? privateCounts;

  static int? communityOwnerUserId;
  static final Map<String, List<Topic>> communityByType = {};
  static final Map<String, int> communityTotalByType = {};
  static Map<int, int>? communityCounts;

  static bool privateReadyFor(int? userId) {
    return privateOwnerUserId == userId &&
        privateDecks != null &&
        privateTotal != null &&
        privateOffset != null &&
        hasMorePrivate != null;
  }

  static bool communityReadyFor(int? userId) {
    return communityOwnerUserId == userId &&
        communityByType.containsKey('sentences') &&
        communityByType.containsKey('words') &&
        communityTotalByType.containsKey('sentences') &&
        communityTotalByType.containsKey('words') &&
        communityCounts != null;
  }

  static void clear() {
    privateOwnerUserId = null;
    privateDecks = null;
    privateTotal = null;
    privateOffset = null;
    hasMorePrivate = null;
    privateCounts = null;
    communityOwnerUserId = null;
    communityByType.clear();
    communityTotalByType.clear();
    communityCounts = null;
  }
}
