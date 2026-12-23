import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';

/// Free and subscriber tier limits from GET /config/limits (platform config).
class PlatformTierLimits {
  const PlatformTierLimits({
    required this.dailyLimitConcepts,
    required this.weeklyExportLimit,
    required this.topicIslandsLimit,
    required this.aiImageCaptionLimit,
  });

  final int dailyLimitConcepts;
  final int? weeklyExportLimit;
  final int? topicIslandsLimit;
  final int aiImageCaptionLimit;

  factory PlatformTierLimits.fromJson(Map<String, dynamic> json) {
    return PlatformTierLimits(
      dailyLimitConcepts: json['daily_limit_concepts'] as int? ??
          json['dailyLimitConcepts'] as int? ??
          0,
      weeklyExportLimit: json['weekly_export_limit'] as int? ??
          json['weeklyExportLimit'] as int?,
      topicIslandsLimit: json['topic_islands_limit'] as int? ??
          json['topicIslandsLimit'] as int?,
      aiImageCaptionLimit: json['ai_image_caption_limit'] as int? ??
          json['aiImageCaptionLimit'] as int? ??
          0,
    );
  }
}

class PlatformLimits {
  const PlatformLimits({
    required this.free,
    required this.subscriber,
    this.freeVocabPacks = const ['A1.1'],
    this.freeTheoryLevels = const ['A1'],
  });

  final PlatformTierLimits free;
  final PlatformTierLimits subscriber;

  /// The vocab packs free users can learn (A1.1); premium has every pack.
  final List<String> freeVocabPacks;

  /// The Course levels free users can start new cards of; premium has every level.
  final List<String> freeTheoryLevels;

  factory PlatformLimits.fromJson(Map<String, dynamic> json) {
    return PlatformLimits(
      free: PlatformTierLimits.fromJson(
        json['free'] as Map<String, dynamic>? ?? {},
      ),
      subscriber: PlatformTierLimits.fromJson(
        json['subscriber'] as Map<String, dynamic>? ?? {},
      ),
      freeVocabPacks: (json['free_vocab_packs'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const ['A1.1'],
      freeTheoryLevels: (json['free_theory_levels'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const ['A1'],
    );
  }
}

/// Whether the user may use AI image/caption generation (UI + API quota).
bool aiImageCaptionEnabledForUser({
  required bool isAdmin,
  required bool isSubscriber,
  PlatformLimits? limits,
}) {
  if (isAdmin) return true;
  final freeLimit = limits?.free.aiImageCaptionLimit ?? 0;
  final subscriberLimit = limits?.subscriber.aiImageCaptionLimit ?? 0;
  if (isSubscriber) return subscriberLimit > 0;
  return freeLimit > 0;
}

class PlatformLimitsService {
  PlatformLimitsService._();

  static PlatformLimits? _cache;
  static DateTime? _cachedAt;
  static const Duration _cacheTtl = Duration(minutes: 5);

  /// Cached limits for [forceRefresh] false; TTL 5 minutes unless [forceRefresh].
  static Future<PlatformLimits?> getLimits({bool forceRefresh = false}) async {
    if (!forceRefresh && _cache != null && _cachedAt != null) {
      if (DateTime.now().difference(_cachedAt!) < _cacheTtl) {
        return _cache;
      }
    }
    try {
      final data =
          await ApiClient().get('/config/limits') as Map<String, dynamic>;
      _cache = PlatformLimits.fromJson(data);
      _cachedAt = DateTime.now();
      return _cache;
    } on ApiException {
      return null;
    } catch (_) {
      return null;
    }
  }

  static void clearCacheForTests() {
    _cache = null;
    _cachedAt = null;
  }
}
