class User {
  final int id;
  final String username;
  final String email;
  final String langNative;
  final String? langLearning;
  final String createdAt;
  final String? fullName;
  /// The shared avatar id (lfd_account `Avatars`); the API always sends one.
  final String? avatar;
  final int leitnerIntervalStart;
  final int dailyGoal;
  final bool isSubscriber;
  final bool isAdmin;
  final String? timezone; // IANA or "offset:MINUTES" for daily quota "today"
  final bool pushCardCreationEnabled;
  final bool pushCardsDueEnabled;
  final bool pushDailyReminderEnabled;
  final bool pushTrophyEnabled;
  final bool pushSharingEnabled;
  final bool pushFriendRequestsEnabled;
  final int dailyReminderMinutes; // 0-1439; 480 = 8:00

  User({
    required this.id,
    required this.username,
    required this.email,
    required this.langNative,
    this.langLearning,
    required this.createdAt,
    this.fullName,
    this.avatar,
    this.leitnerIntervalStart = 5,
    this.dailyGoal = 10,
    this.isSubscriber = false,
    this.isAdmin = false,
    this.timezone,
    this.pushCardCreationEnabled = true,
    this.pushCardsDueEnabled = true,
    this.pushDailyReminderEnabled = true,
    this.pushTrophyEnabled = true,
    this.pushSharingEnabled = true,
    this.pushFriendRequestsEnabled = true,
    this.dailyReminderMinutes = 480,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id'] as int,
      username: json['username'] as String,
      email: json['email'] as String? ?? '',
      langNative: json['lang_native'] as String,
      langLearning: _parseLangLearning(json['lang_learning']),
      createdAt: json['created_at'] as String,
      fullName: json['full_name'] as String?,
      avatar: json['avatar'] as String?,
      leitnerIntervalStart: json['leitner_interval_start'] as int? ?? 5,
      dailyGoal: json['daily_goal'] as int? ?? 10,
      isSubscriber: json['is_subscriber'] as bool? ?? false,
      isAdmin: json['is_admin'] as bool? ?? false,
      timezone: json['timezone'] as String?,
      pushCardCreationEnabled:
          json['push_card_creation_enabled'] as bool? ?? true,
      pushCardsDueEnabled: json['push_cards_due_enabled'] as bool? ?? true,
      pushDailyReminderEnabled:
          json['push_daily_reminder_enabled'] as bool? ?? true,
      pushTrophyEnabled: json['push_trophy_enabled'] as bool? ?? true,
      pushSharingEnabled: json['push_sharing_enabled'] as bool? ?? true,
      pushFriendRequestsEnabled:
          json['push_friend_requests_enabled'] as bool? ?? true,
      dailyReminderMinutes: json['daily_reminder_minutes'] as int? ?? 480,
    );
  }

  static String? _parseLangLearning(dynamic raw) {
    if (raw == null) return null;
    final s = raw as String;
    return s.isEmpty ? null : s;
  }

  /// True when the user has not set a learning language (new account or empty in API).
  bool get needsLanguageSetup {
    final l = langLearning;
    return l == null || l.isEmpty;
  }

  /// This user with another language pair.
  User withLanguages({required String langNative, required String? langLearning}) =>
      User.fromJson({...toJson(), 'lang_native': langNative, 'lang_learning': langLearning});

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'username': username,
      'email': email,
      'lang_native': langNative,
      'lang_learning': langLearning,
      'created_at': createdAt,
      'full_name': fullName,
      'avatar': avatar,
      'leitner_interval_start': leitnerIntervalStart,
      'daily_goal': dailyGoal,
      'is_subscriber': isSubscriber,
      'is_admin': isAdmin,
      'timezone': timezone,
      'push_card_creation_enabled': pushCardCreationEnabled,
      'push_cards_due_enabled': pushCardsDueEnabled,
      'push_daily_reminder_enabled': pushDailyReminderEnabled,
      'push_trophy_enabled': pushTrophyEnabled,
      'push_sharing_enabled': pushSharingEnabled,
      'push_friend_requests_enabled': pushFriendRequestsEnabled,
      'daily_reminder_minutes': dailyReminderMinutes,
    };
  }
}
