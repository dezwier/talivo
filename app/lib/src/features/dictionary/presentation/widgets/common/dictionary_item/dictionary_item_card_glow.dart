import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:archipelago/src/common_widgets/card_photo_glow.dart';
import 'package:archipelago/src/core/images/concept_image_cache.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_concept_chrome.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_logged_out_dummy.dart';

/// [CardPhotoGlow] behind a dictionary card's face, made of the same photo as
/// [DictionaryItemCollectorImage] shows (the same byte cache, so no second
/// download).
class DictionaryItemCardGlow extends StatefulWidget {
  const DictionaryItemCardGlow({super.key, required this.chrome});

  final DictionaryConceptChrome chrome;

  @override
  State<DictionaryItemCardGlow> createState() => _DictionaryItemCardGlowState();
}

class _DictionaryItemCardGlowState extends State<DictionaryItemCardGlow> {
  Uint8List? _bytes;
  String? _source;

  String? get _url => widget.chrome.conceptId == 0
      ? dictionaryLoggedOutDummyImageAsset
      : widget.chrome.imageAssetPath?.trim();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(DictionaryItemCardGlow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_url != _source) _load();
  }

  Future<void> _load() async {
    final source = _url;
    _source = source;
    final conceptId = widget.chrome.conceptId;
    Uint8List? bytes;
    if (conceptId == 0) {
      bytes = (await rootBundle.load(dictionaryLoggedOutDummyImageAsset))
          .buffer
          .asUint8List();
    } else if (source != null && source.isNotEmpty) {
      bytes = ConceptImageCache.getMemoryImageBytes(source) ??
          ConceptImageCache.getMemoryImageBytesForConcept(conceptId) ??
          await ConceptImageCache.getImageBytes(source);
    }
    if (!mounted || _source != source) return;
    setState(() => _bytes = bytes);
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    return CardPhotoGlow(
      bytes: bytes,
      cacheKey: '${_source ?? ''}#${bytes?.length ?? 0}',
    );
  }
}
