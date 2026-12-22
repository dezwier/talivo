/// The signed-in user's languages no other user has yet (GET
/// /users/me/first-learner). The nightly jobs make their translations.
class FirstLearnerStatus {
  const FirstLearnerStatus({required this.languages});

  factory FirstLearnerStatus.fromJson(Map<String, dynamic> json) {
    final languages = (json['languages'] as List<dynamic>? ?? const [])
        .map((code) => code.toString().trim().toLowerCase())
        .where((code) => code.isNotEmpty)
        .toSet();
    return FirstLearnerStatus(languages: languages);
  }

  final Set<String> languages;
}
