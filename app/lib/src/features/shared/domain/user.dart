class User {
  final int id;
  final String username;
  final String email;
  final String langNative;
  final String? langLearning;
  final String createdAt;
  final String? fullName;
  final String? imageUrl;
  final int leitnerIntervalStart;
  final int dailyGoal;

  User({
    required this.id,
    required this.username,
    required this.email,
    required this.langNative,
    this.langLearning,
    required this.createdAt,
    this.fullName,
    this.imageUrl,
    this.leitnerIntervalStart = 23,
    this.dailyGoal = 15,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id'] as int,
      username: json['username'] as String,
      email: json['email'] as String,
      langNative: json['lang_native'] as String,
      langLearning: json['lang_learning'] as String?,
      createdAt: json['created_at'] as String,
      fullName: json['full_name'] as String?,
      imageUrl: json['image_url'] as String?,
      leitnerIntervalStart: json['leitner_interval_start'] as int? ?? 23,
      dailyGoal: json['daily_goal'] as int? ?? 15,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'username': username,
      'email': email,
      'lang_native': langNative,
      'lang_learning': langLearning,
      'created_at': createdAt,
      'full_name': fullName,
      'image_url': imageUrl,
      'leitner_interval_start': leitnerIntervalStart,
      'daily_goal': dailyGoal,
    };
  }
}

