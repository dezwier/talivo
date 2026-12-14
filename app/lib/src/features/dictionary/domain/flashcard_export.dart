/// A flashcard PDF export the user asked for, as `GET /flashcard-exports` describes it.
///
/// The server prints it in the background (it carries on when the app closes) and keeps
/// the file for [FlashcardExportList.retentionDays] days; then it is [FlashcardExportStatus.expired]
/// and can be made again.
enum FlashcardExportStatus { queued, running, ready, failed, expired }

/// What the worker is doing while the export is queued or running.
enum FlashcardExportStage { queued, preparing, printing, saving }

class FlashcardExport {
  const FlashcardExport({
    required this.id,
    required this.status,
    required this.cardCount,
    required this.filename,
    this.createdAt,
    this.finishedAt,
    this.expiresAt,
    this.printedCount,
    this.pageCount,
    this.fileSize,
    this.languageFront,
    this.languageBack,
    this.topic,
    this.arrangeForA4 = false,
    this.includeTitleCard = false,
    this.landscape = false,
    this.stage,
    this.cardsDone,
    this.cardsTotal,
    this.error,
  });

  final String id;
  final FlashcardExportStatus status;
  final int cardCount;
  final String filename;
  final DateTime? createdAt;
  final DateTime? finishedAt;
  final DateTime? expiresAt;
  final int? printedCount;
  final int? pageCount;
  final int? fileSize;
  final String? languageFront;
  final String? languageBack;

  /// The topic the export was made from, by name.
  final String? topic;
  final bool arrangeForA4;
  final bool includeTitleCard;

  /// Cards on their side (photo beside the text).
  final bool landscape;
  final FlashcardExportStage? stage;
  final int? cardsDone;
  final int? cardsTotal;
  final String? error;

  bool get isActive =>
      status == FlashcardExportStatus.queued || status == FlashcardExportStatus.running;

  /// 0..1 while running (printing counts most; preparing the first fifth), else null.
  double? get fraction {
    if (!isActive) return null;
    final total = cardsTotal ?? 0;
    if (total <= 0) return null;
    final done = (cardsDone ?? 0).clamp(0, total) / total;
    switch (stage) {
      case FlashcardExportStage.preparing:
        return 0.2 * done;
      case FlashcardExportStage.printing:
        return 0.2 + 0.75 * done;
      case FlashcardExportStage.saving:
        return 0.97;
      case FlashcardExportStage.queued:
      case null:
        return null;
    }
  }

  static DateTime? _date(Object? raw) =>
      raw is String && raw.isNotEmpty ? DateTime.tryParse(raw)?.toLocal() : null;

  static FlashcardExportStatus _status(Object? raw) {
    for (final s in FlashcardExportStatus.values) {
      if (s.name == raw) return s;
    }
    return FlashcardExportStatus.failed;
  }

  static FlashcardExportStage? _stage(Object? raw) {
    for (final s in FlashcardExportStage.values) {
      if (s.name == raw) return s;
    }
    return null;
  }

  factory FlashcardExport.fromJson(Map<String, dynamic> json) {
    final progress = json['progress'] is Map ? json['progress'] as Map : const {};
    return FlashcardExport(
      id: json['id'].toString(),
      status: _status(json['status']),
      cardCount: (json['card_count'] as num?)?.toInt() ?? 0,
      filename: json['filename'] as String? ?? 'flashcards.pdf',
      createdAt: _date(json['created_at']),
      finishedAt: _date(json['finished_at']),
      expiresAt: _date(json['expires_at']),
      printedCount: (json['printed_count'] as num?)?.toInt(),
      pageCount: (json['page_count'] as num?)?.toInt(),
      fileSize: (json['file_size'] as num?)?.toInt(),
      languageFront: json['language_front'] as String?,
      languageBack: json['language_back'] as String?,
      topic: (json['topic'] as String?)?.trim().isNotEmpty == true ? (json['topic'] as String).trim() : null,
      arrangeForA4: json['arrange_for_a4'] == true,
      includeTitleCard: json['include_title_card'] == true,
      landscape: json['landscape'] == true,
      stage: _stage(progress['stage']),
      cardsDone: (progress['cards_done'] as num?)?.toInt(),
      cardsTotal: (progress['cards_total'] as num?)?.toInt(),
      error: json['error'] as String?,
    );
  }
}

class FlashcardExportList {
  const FlashcardExportList({
    required this.items,
    this.maxCards = defaultMaxCards,
    this.retentionDays = 7,
  });

  /// Most cards one export may hold (the server refuses more).
  static const int defaultMaxCards = 1500;

  final List<FlashcardExport> items;
  final int maxCards;
  final int retentionDays;

  factory FlashcardExportList.fromJson(Map<String, dynamic> json) {
    final raw = json['items'] as List<dynamic>? ?? const [];
    return FlashcardExportList(
      items: [
        for (final item in raw)
          if (item is Map<String, dynamic>) FlashcardExport.fromJson(item),
      ],
      maxCards: (json['max_cards'] as num?)?.toInt() ?? defaultMaxCards,
      retentionDays: (json['retention_days'] as num?)?.toInt() ?? 7,
    );
  }
}
