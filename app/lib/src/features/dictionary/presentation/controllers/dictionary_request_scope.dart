/// Identity of a dictionary fetch: user + native/learning pair.
///
/// Used to drop stale network results after an account or language change, and
/// to write disk cache under the pair that actually issued the request.
class DictionaryRequestScope {
  final int? userId;
  final String learning;
  final String native;

  const DictionaryRequestScope({
    required this.userId,
    required this.learning,
    required this.native,
  });

  String get cacheName {
    if (learning.isEmpty && native.isEmpty) return 'dictionary';
    return 'dictionary_${native}_$learning';
  }

  bool sameAs(DictionaryRequestScope other) {
    return userId == other.userId &&
        learning == other.learning &&
        native == other.native;
  }
}

DictionaryRequestScope dictionaryRequestScope({
  required int? userId,
  required String? learning,
  required String? native,
}) {
  return DictionaryRequestScope(
    userId: userId,
    learning: (learning ?? '').trim().toLowerCase(),
    native: (native ?? '').trim().toLowerCase(),
  );
}
