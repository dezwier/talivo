class FirebaseTokenExchangeRequest {
  final String idToken;
  final String? nativeLanguage;
  final String? learningLanguage;

  const FirebaseTokenExchangeRequest({
    required this.idToken,
    this.nativeLanguage,
    this.learningLanguage,
  });

  Map<String, dynamic> toJson() {
    final body = <String, dynamic>{'id_token': idToken};
    if (nativeLanguage != null && nativeLanguage!.isNotEmpty) {
      body['native_language'] = nativeLanguage;
    }
    if (learningLanguage != null && learningLanguage!.isNotEmpty) {
      body['learning_language'] = learningLanguage;
    }
    return body;
  }
}

class AuthApiEnvelope {
  final Map<String, dynamic> user;
  final String? accessToken;
  final String message;

  const AuthApiEnvelope({
    required this.user,
    required this.accessToken,
    required this.message,
  });

  factory AuthApiEnvelope.fromJson(Map<String, dynamic> json) {
    return AuthApiEnvelope(
      user: Map<String, dynamic>.from(
        json['user'] as Map<String, dynamic>? ?? const {},
      ),
      accessToken: json['access_token'] as String?,
      message: json['message'] as String? ?? 'Signed in.',
    );
  }
}
