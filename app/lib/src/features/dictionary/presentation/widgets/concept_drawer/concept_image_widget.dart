import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_concept_chrome.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/create/data/flashcard_service.dart';
import 'package:archipelago/src/utils/exif_utils.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/core/images/concept_image_cache.dart';

class ConceptImageWidget extends StatefulWidget {
  /// Stable display chrome for dictionary list cards (image path latched).
  final DictionaryConceptChrome? chrome;
  final PairedDictionaryItem? item;
  final Function(PairedDictionaryItem)? onItemUpdated;
  /// Called after a successful upload (e.g. to refetch concept and show server-extracted EXIF date).
  final VoidCallback? onUploadComplete;
  final double? size;
  final bool showEditButtons;
  final VoidCallback? onEditButtonsChanged;
  final bool edgeToEdge;

  const ConceptImageWidget({
    super.key,
    this.chrome,
    this.item,
    this.onItemUpdated,
    this.onUploadComplete,
    this.size,
    this.showEditButtons = false,
    this.onEditButtonsChanged,
    this.edgeToEdge = false,
  }) : assert(chrome != null || item != null);

  int get conceptId => chrome?.conceptId ?? item!.conceptId;

  @override
  State<ConceptImageWidget> createState() => _ConceptImageWidgetState();
}

class _ConceptImageWidgetState extends State<ConceptImageWidget> {
  bool _isLoadingGallery = false;
  bool _isGeneratingFromCaption = false;
  bool _showButtons = false;
  final ImagePicker _imagePicker = ImagePicker();

  String? _previousImageUrl;
  Uint8List? _fetchedImageBytes;
  String? _fetchedForImageUrl;
  int? _stableDecodeSide;

  int get _conceptId => widget.conceptId;

  PairedDictionaryItem get _item =>
      widget.item ?? widget.chrome!.toPairedItem();

  String? get _rawImageUrl {
    final chromePath = widget.chrome?.imageAssetPath;
    if (chromePath != null && chromePath.trim().isNotEmpty) {
      return chromePath;
    }
    return widget.item?.imageUrl ?? widget.item?.imagePath1;
  }

  /// Normalized full asset URL (app root, not /api/v1) for fetching.
  String? get _fullAssetUrl {
    return ConceptImageCache.normalizeUrl(_rawImageUrl);
  }

  bool _hasLoadedBytesForCurrentConcept() {
    return _conceptId > 0 && _fetchedImageBytes != null;
  }

  Uint8List? _warmMemoryBytes() {
    return ConceptImageCache.getMemoryImageBytes(_rawImageUrl) ??
        ConceptImageCache.getMemoryImageBytesForConcept(_conceptId);
  }

  void _pinBytesInMemoryCache(Uint8List bytes) {
    if (_conceptId > 0) {
      ConceptImageCache.warmLocalImageForConcept(_conceptId, bytes);
    }
  }

  /// Bytes to paint: widget state first, then global memory (survives remounts).
  Uint8List? get _displayBytes => _fetchedImageBytes ?? _warmMemoryBytes();

  void _applyDisplayBytes(Uint8List bytes, {String? forUrl}) {
    _pinBytesInMemoryCache(bytes);
    _fetchedImageBytes = bytes;
    _fetchedForImageUrl = forUrl ?? _fullAssetUrl;
  }

  @override
  void didUpdateWidget(ConceptImageWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final currentImageUrl = _rawImageUrl;
    if (_conceptId != oldWidget.conceptId) {
      _stableDecodeSide = null;
      _previousImageUrl = currentImageUrl;
      final warmBytes = _warmMemoryBytes();
      if (warmBytes != null) {
        _applyDisplayBytes(warmBytes);
      } else {
        _fetchedImageBytes = null;
        _fetchedForImageUrl = null;
      }
      _loadNetworkImageIfNeeded();
      if (warmBytes != null) setState(() {});
      return;
    }

    final fullUrl = _fullAssetUrl;
    final cacheRevisionChanged = fullUrl != null &&
        fullUrl.isNotEmpty &&
        _fetchedForImageUrl != null &&
        _fetchedForImageUrl != fullUrl;

    if (currentImageUrl != _previousImageUrl || cacheRevisionChanged) {
      _previousImageUrl = currentImageUrl;
      if (cacheRevisionChanged) {
        // Upload/evict bumps ?v= while the latched asset path stays the same.
        _fetchedImageBytes = null;
        _fetchedForImageUrl = null;
      }
      final warmBytes = _warmMemoryBytes();
      if (warmBytes != null) {
        _applyDisplayBytes(warmBytes, forUrl: fullUrl);
        setState(() {});
      }
      _loadNetworkImageIfNeeded();
      return;
    }

    if (!_hasLoadedBytesForCurrentConcept()) {
      _loadNetworkImageIfNeeded();
    }
  }

  @override
  void initState() {
    super.initState();
    _previousImageUrl = _rawImageUrl;
    final warmBytes = _warmMemoryBytes();
    final fullUrl = _fullAssetUrl;
    if (warmBytes != null && fullUrl != null && fullUrl.isNotEmpty) {
      _applyDisplayBytes(warmBytes, forUrl: fullUrl);
    }
    _loadNetworkImageIfNeeded();
  }

  Future<void> _loadNetworkImageIfNeeded() async {
    final fullUrl = _fullAssetUrl;
    if (fullUrl == null || fullUrl.isEmpty) return;
    if (_fetchedForImageUrl == fullUrl && _fetchedImageBytes != null) return;

    final warmBytes = _warmMemoryBytes();
    if (warmBytes != null) {
      if (_fetchedImageBytes != warmBytes || _fetchedForImageUrl != fullUrl) {
        setState(() => _applyDisplayBytes(warmBytes, forUrl: fullUrl));
      }
      return;
    }

    final urlToFetch = fullUrl;
    if (_fetchedForImageUrl == urlToFetch && _displayBytes != null) return;
    try {
      final bytes = await ConceptImageCache.getImageBytes(urlToFetch);
      if (!mounted) return;
      if (_fullAssetUrl != urlToFetch) return;
      if (bytes == null) return;
      setState(() => _applyDisplayBytes(bytes, forUrl: urlToFetch));
    } catch (_) {
      // Keep last good frame visible; never flash blank on transient errors.
    }
  }

  Future<void> _reloadFromLibrary() async {
    if (_isLoadingGallery) return;
    
    try {
      // Use full quality to preserve EXIF (photo date, GPS)
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 100,
      );
      
      if (image == null) {
        // User cancelled image picker
        return;
      }
      
      setState(() {
        _isLoadingGallery = true;
      });

      final bytes = await image.readAsBytes();
      final filename = image.name;

      // Upload the selected image (bytes work on web and mobile)
      final uploadResult = await FlashcardService.uploadConceptImage(
        conceptId: _item.conceptId,
        bytes: bytes,
        filename: filename,
      );

      if (!mounted) return;

      if (uploadResult['success'] == true) {
        await ConceptImageCache.evictConcept(_item.conceptId);
        // Read EXIF from bytes (no-op on web; uses temp file on mobile/desktop).
        // Server also extracts EXIF on upload, so date will be set even when client cannot read it.
        final exifMeta = await readExifPhotoMetadataFromBytes(bytes);
        if (exifMeta.photoCreatedAt != null) {
          try {
            await DictionaryService.instance.updateConcept(
              conceptId: _item.conceptId,
              updatePhotoMetadata: true,
              photoCreatedAt: exifMeta.photoCreatedAt,
            );
          } catch (_) {
            // Non-fatal: image is uploaded; metadata update may fail
          }
        }
        // When client could not read EXIF (e.g. web), refetch so drawer shows server-extracted date
        widget.onUploadComplete?.call();

        if (!mounted) return;

        // Update the item with the new image URL and photo metadata (client EXIF when available)
        final updatedItem = PairedDictionaryItem(
          conceptId: _item.conceptId,
          userId: _item.userId,
          cards: _item.cards,
          sourceCard: _item.sourceCard,
          targetCard: _item.targetCard,
          imagePath1: _item.imagePath1,
          imageUrl: '/assets/${_item.conceptId}.jpg',
          conceptTerm: _item.conceptTerm,
          conceptDescription: _item.conceptDescription,
          photoCreatedAt: exifMeta.photoCreatedAt,
          topicName: _item.topicName,
          topicId: _item.topicId,
          topicDescription: _item.topicDescription,
          topicIcon: _item.topicIcon,
          topics: _item.topics,
        );
        
        // Notify parent that item was updated
        widget.onItemUpdated?.call(updatedItem);
        
        // Force image reload by updating the key and cache-bust timestamp
        if (mounted) {
          setState(() {
            _applyDisplayBytes(Uint8List.fromList(bytes));
            _showButtons = false;
            _previousImageUrl = updatedItem.imageUrl;
          });
        } else {
          _applyDisplayBytes(Uint8List.fromList(bytes));
        }

        AppSnackbar.showSuccess(context, AppLocalizations.of(context)!.createImageUploadSuccess);
      } else {
        final errorMessage = uploadResult['message'] as String? ?? AppLocalizations.of(context)!.createImageUploadFailed;
        AppSnackbar.showError(context, errorMessage);
      }
    } catch (e) {
      if (!mounted) return;

      AppSnackbar.showError(context, '${AppLocalizations.of(context)!.createImagePickError}: ${e.toString()}');
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingGallery = false;
        });
      }
    }
  }

  Future<void> _generateFromCaption() async {
    if (_isGeneratingFromCaption || _isLoadingGallery) return;
    final caption = _item.conceptTerm?.trim() ?? '';
    if (caption.isEmpty) {
      AppSnackbar.showError(context, AppLocalizations.of(context)!.createCaptionRequired);
      return;
    }

    setState(() {
      _isGeneratingFromCaption = true;
    });
    try {
      final topicParts = <String>[];
      for (final t in _item.topics) {
        final description = t['description'] as String?;
        final name = t['name'] as String?;
        if (description != null && description.trim().isNotEmpty) {
          topicParts.add(description.trim());
        } else if (name != null && name.trim().isNotEmpty) {
          topicParts.add(name.trim());
        }
      }
      final topicDescription = topicParts.isEmpty ? _item.topicDescription : topicParts.join('; ');

      final generated = await FlashcardService.generateImagePreview(
        term: caption,
        description: _item.conceptDescription,
        topicDescription: topicDescription,
      );
      if (!mounted) return;
      if (generated['success'] != true) {
        final message = generated['message'] as String? ??
            AppLocalizations.of(context)!.createImageUploadFailed;
        AppSnackbar.showError(context, message);
        return;
      }

      final dynamic generatedFile = generated['data'];
      final List<int> bytes = List<int>.from(await generatedFile.readAsBytes() as List);
      var filename = 'generated_image.jpg';
      final dynamic path = generatedFile.path;
      if (path is String && path.isNotEmpty) {
        final segments = path.split('/');
        if (segments.isNotEmpty && segments.last.isNotEmpty) {
          filename = segments.last;
        }
      }

      final uploadResult = await FlashcardService.uploadConceptImage(
        conceptId: _item.conceptId,
        bytes: bytes,
        filename: filename,
      );
      if (!mounted) return;
      if (uploadResult['success'] != true) {
        final message = uploadResult['message'] as String? ??
            AppLocalizations.of(context)!.createImageUploadFailed;
        AppSnackbar.showError(context, message);
        return;
      }

      await ConceptImageCache.evictConcept(_item.conceptId);
      widget.onUploadComplete?.call();
      if (!mounted) return;

      final updatedItem = PairedDictionaryItem(
        conceptId: _item.conceptId,
        userId: _item.userId,
        cards: _item.cards,
        sourceCard: _item.sourceCard,
        targetCard: _item.targetCard,
        imagePath1: _item.imagePath1,
        imageUrl: '/assets/${_item.conceptId}.jpg',
        conceptTerm: _item.conceptTerm,
        conceptDescription: _item.conceptDescription,
        photoCreatedAt: _item.photoCreatedAt,
        topicName: _item.topicName,
        topicId: _item.topicId,
        topicDescription: _item.topicDescription,
        topicIcon: _item.topicIcon,
        topics: _item.topics,
      );
      widget.onItemUpdated?.call(updatedItem);
      final uploaded = Uint8List.fromList(bytes);
      if (mounted) {
        setState(() {
          _applyDisplayBytes(uploaded);
          _showButtons = false;
          _previousImageUrl = updatedItem.imageUrl;
        });
      } else {
        _applyDisplayBytes(uploaded);
      }
      AppSnackbar.showSuccess(context, AppLocalizations.of(context)!.createImageUploadSuccess);
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.showError(context, e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _isGeneratingFromCaption = false;
        });
      }
    }
  }

  Widget _buildOverlayButton({
    required IconData icon,
    required VoidCallback? onTap,
    bool isLoading = false,
  }) {
    final isDisabled = onTap == null || isLoading;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: isDisabled ? null : onTap,
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: isDisabled 
                ? Colors.black.withValues(alpha: 0.2)
                : Colors.black.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(4),
          ),
          child: isLoading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                )
              : Icon(
                  icon,
                  color: isDisabled 
                      ? Colors.white.withValues(alpha: 0.5)
                      : Colors.white,
                  size: 18,
                ),
        ),
      ),
    );
  }

  double _layoutSideFromConstraints(BoxConstraints constraints, double fallback) {
    final width = constraints.hasBoundedWidth && constraints.maxWidth.isFinite
        ? constraints.maxWidth
        : null;
    final height = constraints.hasBoundedHeight && constraints.maxHeight.isFinite
        ? constraints.maxHeight
        : null;
    if (width != null && width > 0 && height != null && height > 0) {
      return math.min(width, height);
    }
    if (width != null && width > 0) return width;
    if (height != null && height > 0) return height;
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    final fallbackSize = widget.size ?? 185.0;
    if (widget.edgeToEdge) {
      return LayoutBuilder(
        builder: (context, constraints) => _buildBody(
          context,
          layoutSide: _layoutSideFromConstraints(constraints, fallbackSize),
        ),
      );
    }
    return _buildBody(context, layoutSide: fallbackSize);
  }

  Widget _buildBody(BuildContext context, {required double layoutSide}) {
    final fullUrl = _fullAssetUrl;
    final bytes = _displayBytes;
    final hasImage = bytes != null;
    final isLoading = !hasImage && fullUrl != null && fullUrl.isNotEmpty;
    final shouldShowButtons = widget.showEditButtons &&
        (!hasImage && !isLoading || _showButtons);

    if (hasImage) {
      // Decode at display width; omit cacheHeight so portrait sources are not squashed.
      const maxDecode = 1024;
      final dpr = MediaQuery.devicePixelRatioOf(context);
      _stableDecodeSide ??=
          math.min(maxDecode, (layoutSide * dpr).ceil()).clamp(1, maxDecode);
      final decodeSide = _stableDecodeSide!;
      final imageBorderRadius = widget.edgeToEdge
          ? BorderRadius.zero
          : BorderRadius.circular(8);
      final imageContent = Container(
        decoration: BoxDecoration(
          borderRadius: imageBorderRadius,
          border: widget.edgeToEdge
              ? null
              : Border.all(
                  color:
                      Theme.of(context).colorScheme.outline.withValues(alpha: 0.15),
                  width: 1,
                ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Image.memory(
          bytes,
          key: ValueKey<int>(_conceptId),
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          gaplessPlayback: true,
          cacheWidth: decodeSide,
          filterQuality: FilterQuality.medium,
          errorBuilder: (context, error, stackTrace) {
            return Container(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: Icon(
                Icons.broken_image,
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
                size: 24,
              ),
            );
          },
        ),
      );
      final imageStack = Stack(
        fit: widget.edgeToEdge ? StackFit.expand : StackFit.loose,
        children: [
          if (widget.edgeToEdge)
            Positioned.fill(child: imageContent)
          else if (widget.showEditButtons)
            GestureDetector(
              onTap: () {
                setState(() {
                  _showButtons = !_showButtons;
                });
              },
              child: imageContent,
            )
          else
            imageContent,
          if (shouldShowButtons)
            Positioned(
              top: 8,
              right: 4,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildOverlayButton(
                    icon: Icons.auto_awesome,
                    onTap: _isLoadingGallery || _isGeneratingFromCaption
                        ? null
                        : _generateFromCaption,
                    isLoading: _isGeneratingFromCaption,
                  ),
                  const SizedBox(width: 4),
                  _buildOverlayButton(
                    icon: Icons.photo_library,
                    onTap: _isLoadingGallery || _isGeneratingFromCaption
                        ? null
                        : _reloadFromLibrary,
                    isLoading: _isLoadingGallery,
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
        ],
      );
      if (widget.edgeToEdge) {
        return SizedBox.expand(child: imageStack);
      }
      return SizedBox(
        width: layoutSide,
        height: layoutSide,
        child: imageStack,
      );
    }

    final placeholderBox = Container(
      decoration: BoxDecoration(
        borderRadius: widget.edgeToEdge
            ? BorderRadius.zero
            : BorderRadius.circular(8),
        border: widget.edgeToEdge
            ? null
            : Border.all(
                color:
                    Theme.of(context).colorScheme.outline.withValues(alpha: 0.15),
                width: 1,
              ),
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(alpha: 0.3),
      ),
      child: (_isLoadingGallery || isLoading)
          ? Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(
                  Theme.of(context).colorScheme.primary,
                ),
              ),
            )
          : null,
    );

    final placeholderStack = Stack(
      fit: widget.edgeToEdge ? StackFit.expand : StackFit.loose,
      children: [
        Positioned.fill(child: placeholderBox),
          if (widget.showEditButtons)
            Positioned(
              top: 8,
              right: 4,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildOverlayButton(
                    icon: Icons.auto_awesome,
                    onTap: _isLoadingGallery || _isGeneratingFromCaption
                        ? null
                        : _generateFromCaption,
                    isLoading: _isGeneratingFromCaption,
                  ),
                  const SizedBox(width: 4),
                  // Gallery button
                  _buildOverlayButton(
                    icon: Icons.photo_library,
                    onTap: _isLoadingGallery || _isGeneratingFromCaption
                        ? null
                        : _reloadFromLibrary,
                    isLoading: _isLoadingGallery,
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
      ],
    );
    if (widget.edgeToEdge) {
      return SizedBox.expand(child: placeholderStack);
    }
    return SizedBox(
      width: layoutSide,
      height: layoutSide,
      child: placeholderStack,
    );
  }
}