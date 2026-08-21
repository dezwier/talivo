/// Identity of one grammar-catalog fetch (user + native–learning pair).
///
/// Course / Guide stay mounted in the home [IndexedStack]. In-flight list
/// responses must be dropped when this scope no longer matches, otherwise a
/// slower request can pin the wrong language's catalog (or another account's
/// read/favorite flags) until a later force reload.
class GrammarCatalogRequestScope {
  const GrammarCatalogRequestScope({
    required this.userId,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
  });

  final int? userId;
  final String learningLanguageCode;
  final String nativeLanguageCode;

  /// Null when either language code is missing.
  static GrammarCatalogRequestScope? tryParse({
    int? userId,
    String? learningLanguageCode,
    String? nativeLanguageCode,
  }) {
    final learning = learningLanguageCode?.trim().toLowerCase() ?? '';
    final native = nativeLanguageCode?.trim().toLowerCase() ?? '';
    if (learning.isEmpty || native.isEmpty) return null;
    return GrammarCatalogRequestScope(
      userId: userId,
      learningLanguageCode: learning,
      nativeLanguageCode: native,
    );
  }

  String get pairKey => '$learningLanguageCode::$nativeLanguageCode';

  /// In-flight / cache key. Includes [userId] so concurrent logins cannot share
  /// a Future that was fetched with another account's auth token.
  String get cacheKey => '${userId ?? 'anon'}|$pairKey';

  bool matches(GrammarCatalogRequestScope? other) {
    if (other == null) return false;
    return userId == other.userId &&
        learningLanguageCode == other.learningLanguageCode &&
        nativeLanguageCode == other.nativeLanguageCode;
  }
}
