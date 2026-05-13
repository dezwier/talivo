import 'package:archipelago/src/features/shared/domain/user.dart';

/// Leaderboard entry for a user.
class LeaderboardEntry {
  final User user;
  final int count;
  final int rank;

  LeaderboardEntry({
    required this.user,
    required this.count,
    required this.rank,
  });

  factory LeaderboardEntry.fromJson(Map<String, dynamic> json) {
    return LeaderboardEntry(
      user: User.fromJson(json['user'] as Map<String, dynamic>),
      count: json['count'] as int? ?? 0,
      rank: json['rank'] as int? ?? 0,
    );
  }
}
