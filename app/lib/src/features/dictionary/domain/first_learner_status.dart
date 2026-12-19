/// The signed-in user's languages no other user has yet, and whether nobody
/// else has their pair (GET /users/me/first-learner). The nightly jobs make
/// their translations and breakdowns.
class FirstLearnerStatus {
  const FirstLearnerStatus({required this.languages, required this.pair});

  factory FirstLearnerStatus.fromJson(Map<String, dynamic> json) {
    final languages = (json['languages'] as List<dynamic>? ?? const [])
        .map((code) => code.toString().trim().toLowerCase())
        .where((code) => code.isNotEmpty)
        .toSet();
    return FirstLearnerStatus(
      languages: languages,
      pair: json['pair'] == true,
    );
  }

  final Set<String> languages;
  final bool pair;
}
