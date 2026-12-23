import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/core/api/api_client.dart';

typedef PackPreviewCard = ({String term, String translation, String imageUrl});

/// A few cards of a vocab pack ([pack], `A1.2`), to show on the Premium screen.
class PackPreview {
  const PackPreview({required this.pack, required this.cards});

  final String pack;
  final List<PackPreviewCard> cards;
}

class PackPreviewService {
  PackPreviewService._();

  /// `GET /lessons/pack-preview`; replaced in tests.
  static Future<dynamic> Function(String native, String learning, String? pack) fetch = _fetch;

  static Future<dynamic> _fetch(String native, String learning, String? pack) => ApiClient().get(
        '/lessons/pack-preview',
        queryParameters: {'native_language': native, 'learning_language': learning, if (pack != null) 'pack': pack},
      );

  /// The cards of [pack], or of the first premium pack. Null without such a pack and when the API
  /// does not answer.
  static Future<PackPreview?> load({required String native, required String learning, String? pack}) async {
    try {
      final data = await fetch(native, learning, pack);
      if (data is! Map || data['pack'] is! String) return null;
      return PackPreview(
        pack: data['pack'] as String,
        cards: [
          for (final card in data['cards'] as List)
            (
              term: card['term'] as String,
              translation: card['translation'] as String,
              imageUrl: ApiConfig.absoluteUrl(card['image_url'] as String),
            ),
        ],
      );
    } catch (_) {
      return null;
    }
  }
}
