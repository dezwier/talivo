import 'package:lfd_social/lfd_social.dart';

import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/features/community/domain/leaderboard_entry.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';

/// Friends and blocks through the shared lfd_social package (learnfromdata/shared/social/SPEC.md).
class UserRelationshipService {
  UserRelationshipService._();

  static final SocialApi api = SocialApi(
    get: (path, query) => ApiClient().get(path, queryParameters: query),
    post: (path, body) => ApiClient().post(path, body: body),
  );

  /// One page of friends by username, as rows for the user lists.
  static Future<({List<LeaderboardEntry> entries, int total})> friends({
    int offset = 0,
    int limit = 20,
  }) async {
    final page = await api.friends(offset: offset, limit: limit);
    var rank = offset;
    final entries = [
      for (final json in page.users) LeaderboardEntry(user: User.fromJson(json), count: 0, rank: ++rank),
    ];
    return (entries: entries, total: page.total);
  }
}
