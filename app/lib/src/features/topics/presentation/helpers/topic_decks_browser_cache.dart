import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';

/// The private decks a browser has loaded: how far it paged and how many the API has.
typedef PrivateDecksPage = ({List<Topic> decks, int total, int offset, bool hasMore});

/// The public decks of one kind a browser has loaded, and how many the API has.
typedef CommunityDecksPage = ({List<Topic> decks, int total});

/// In-memory Topic Decks browser cache. Must be keyed by user so logging out
/// and into another account never shows the previous user's private decks, and by
/// kind so Words and Phrases never show each other's (a null kind: both kinds).
class TopicDecksBrowserCache {
  TopicDecksBrowserCache._();

  static int? _privateOwnerUserId;
  static final Map<CardKind?, PrivateDecksPage> _private = {};
  static int? _communityOwnerUserId;
  static final Map<CardKind, CommunityDecksPage> _community = {};

  /// Card counts by deck id; deck ids differ between the kinds.
  static final Map<int, int> privateCounts = {};
  static final Map<int, int> communityCounts = {};

  static PrivateDecksPage? privateFor(int? userId, CardKind? kind) =>
      _privateOwnerUserId == userId ? _private[kind] : null;

  static CommunityDecksPage? communityFor(int? userId, CardKind kind) =>
      _communityOwnerUserId == userId ? _community[kind] : null;

  static void writePrivate(int? userId, CardKind? kind, PrivateDecksPage page) {
    if (_privateOwnerUserId != userId) {
      _private.clear();
      privateCounts.clear();
    }
    _privateOwnerUserId = userId;
    _private[kind] = page;
  }

  static void writeCommunity(int? userId, CardKind kind, CommunityDecksPage page) {
    if (_communityOwnerUserId != userId) {
      _community.clear();
      communityCounts.clear();
    }
    _communityOwnerUserId = userId;
    _community[kind] = page;
  }

  static void clear() {
    _privateOwnerUserId = null;
    _private.clear();
    privateCounts.clear();
    _communityOwnerUserId = null;
    _community.clear();
    communityCounts.clear();
  }
}
