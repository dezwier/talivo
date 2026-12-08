import 'package:flutter/material.dart';
import 'package:archipelago/src/core/images/concept_image_cache.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_concept_chrome.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/concept_image_widget.dart';

/// Stable concept artwork for cards (dictionary list, exercises). Uses in-memory
/// cache so remounts and parent rebuilds do not flash blank.
class ConceptCardImage extends StatelessWidget {
  const ConceptCardImage({
    super.key,
    required this.conceptId,
    this.imageUrl,
    this.edgeToEdge = true,
  });

  final int conceptId;
  final String? imageUrl;
  final bool edgeToEdge;

  static int? conceptIdFromImageUrl(String? url) {
    if (url == null || url.isEmpty) return null;
    final match = conceptImageUrlPattern.firstMatch(url);
    if (match == null) return null;
    return int.tryParse(match.group(1)!);
  }

  @override
  Widget build(BuildContext context) {
    if (conceptId <= 0) return const SizedBox.shrink();
    final path = (imageUrl != null && imageUrl!.trim().isNotEmpty)
        ? imageUrl!.trim()
        : null;
    return ConceptImageWidget(
      key: ValueKey<int>(conceptId),
      chrome: DictionaryConceptChrome(
        conceptId: conceptId,
        imageAssetPath: path,
      ),
      showEditButtons: false,
      onEditButtonsChanged: () {},
      edgeToEdge: edgeToEdge,
    );
  }
}
