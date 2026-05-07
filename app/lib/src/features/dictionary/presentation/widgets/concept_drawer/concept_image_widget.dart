import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/create/data/flashcard_service.dart';
import 'package:archipelago/src/utils/exif_utils.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/core/images/concept_image_cache.dart';

class ConceptImageWidget extends StatefulWidget {
  final PairedDictionaryItem item;
  final Function(PairedDictionaryItem)? onItemUpdated;
  /// Called after a successful upload (e.g. to refetch concept and show server-extracted EXIF date).
  final VoidCallback? onUploadComplete;
  final double? size;
  final bool showEditButtons;
  final VoidCallback? onEditButtonsChanged;
  final bool edgeToEdge;

  const ConceptImageWidget({
    super.key,
    required this.item,
    this.onItemUpdated,
    this.onUploadComplete,
    this.size,
    this.showEditButtons = false,
    this.onEditButtonsChanged,
    this.edgeToEdge = false,
  });

  @override
  State<ConceptImageWidget> createState() => _ConceptImageWidgetState();
}

class _ConceptImageWidgetState extends State<ConceptImageWidget> {
  bool _isLoadingGallery = false;
  bool _isGeneratingFromCaption = false;
  bool _showButtons = false;
  final ImagePicker _imagePicker = ImagePicker();

  String? _previousImageUrl;
  /// Fetched with no-cache so refresh always shows current file (no HTTP/image cache).
  Uint8List? _fetchedImageBytes;
  String? _fetchedForImageUrl;

  String? get _rawImageUrl => widget.item.imageUrl ?? widget.item.imagePath1;

  /// Normalized full asset URL (app root, not /api/v1) for fetching.
  String? get _fullAssetUrl {
    return ConceptImageCache.normalizeUrl(_rawImageUrl);
  }

  @override
  void didUpdateWidget(ConceptImageWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final currentImageUrl = _rawImageUrl;
    final changed = currentImageUrl != _previousImageUrl || widget.item.conceptId != oldWidget.item.conceptId;
    if (changed) {
      _previousImageUrl = currentImageUrl;
      _fetchedImageBytes = null;
      _fetchedForImageUrl = null;
      final warmBytes = ConceptImageCache.getMemoryImageBytes(_rawImageUrl);
      final fullUrl = _fullAssetUrl;
      if (warmBytes != null && fullUrl != null && fullUrl.isNotEmpty) {
        _fetchedImageBytes = warmBytes;
        _fetchedForImageUrl = fullUrl;
      }
      setState(() {});
    }
    _loadNetworkImageIfNeeded();
  }

  @override
  void initState() {
    super.initState();
    _previousImageUrl = _rawImageUrl;
    final warmBytes = ConceptImageCache.getMemoryImageBytes(_rawImageUrl);
    final fullUrl = _fullAssetUrl;
    if (warmBytes != null && fullUrl != null && fullUrl.isNotEmpty) {
      _fetchedImageBytes = warmBytes;
      _fetchedForImageUrl = fullUrl;
    }
    _loadNetworkImageIfNeeded();
  }

  Future<void> _loadNetworkImageIfNeeded() async {
    final fullUrl = _fullAssetUrl;
    if (fullUrl == null || fullUrl.isEmpty) return;
    if (_fetchedForImageUrl == fullUrl) return;

    final urlToFetch = fullUrl;
    setState(() {
      _fetchedForImageUrl = urlToFetch;
      _fetchedImageBytes = null;
    });
    try {
      final bytes = await ConceptImageCache.getImageBytes(urlToFetch);
      if (!mounted) return;
      if (_fullAssetUrl != urlToFetch) return;
      setState(() {
        _fetchedImageBytes = bytes;
      });
    } catch (_) {
      if (!mounted) return;
      if (_fullAssetUrl != urlToFetch) return;
      setState(() {
        _fetchedImageBytes = null;
      });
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
        conceptId: widget.item.conceptId,
        bytes: bytes,
        filename: filename,
      );

      if (!mounted) return;

      if (uploadResult['success'] == true) {
        await ConceptImageCache.evictConcept(widget.item.conceptId);
        // Read EXIF from bytes (no-op on web; uses temp file on mobile/desktop).
        // Server also extracts EXIF on upload, so date will be set even when client cannot read it.
        final exifMeta = await readExifPhotoMetadataFromBytes(bytes);
        if (exifMeta.photoCreatedAt != null) {
          try {
            await DictionaryService.instance.updateConcept(
              conceptId: widget.item.conceptId,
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
          conceptId: widget.item.conceptId,
          userId: widget.item.userId,
          cards: widget.item.cards,
          sourceCard: widget.item.sourceCard,
          targetCard: widget.item.targetCard,
          imagePath1: widget.item.imagePath1,
          imageUrl: '/assets/${widget.item.conceptId}.jpg',
          conceptTerm: widget.item.conceptTerm,
          conceptDescription: widget.item.conceptDescription,
          photoCreatedAt: exifMeta.photoCreatedAt,
          topicName: widget.item.topicName,
          topicId: widget.item.topicId,
          topicDescription: widget.item.topicDescription,
          topicIcon: widget.item.topicIcon,
          topics: widget.item.topics,
        );
        
        // Notify parent that item was updated
        widget.onItemUpdated?.call(updatedItem);
        
        // Force image reload by updating the key and cache-bust timestamp
        if (mounted) {
          setState(() {
            _fetchedImageBytes = null;
            _fetchedForImageUrl = null;
            _showButtons = false;
            _previousImageUrl = updatedItem.imageUrl;
          });
        }
        _loadNetworkImageIfNeeded();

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
    final caption = widget.item.conceptTerm?.trim() ?? '';
    if (caption.isEmpty) {
      AppSnackbar.showError(context, AppLocalizations.of(context)!.createCaptionRequired);
      return;
    }

    setState(() {
      _isGeneratingFromCaption = true;
    });
    try {
      final topicParts = <String>[];
      for (final t in widget.item.topics) {
        final description = t['description'] as String?;
        final name = t['name'] as String?;
        if (description != null && description.trim().isNotEmpty) {
          topicParts.add(description.trim());
        } else if (name != null && name.trim().isNotEmpty) {
          topicParts.add(name.trim());
        }
      }
      final topicDescription = topicParts.isEmpty ? widget.item.topicDescription : topicParts.join('; ');

      final generated = await FlashcardService.generateImagePreview(
        term: caption,
        description: widget.item.conceptDescription,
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
        conceptId: widget.item.conceptId,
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

      await ConceptImageCache.evictConcept(widget.item.conceptId);
      widget.onUploadComplete?.call();
      if (!mounted) return;

      final updatedItem = PairedDictionaryItem(
        conceptId: widget.item.conceptId,
        userId: widget.item.userId,
        cards: widget.item.cards,
        sourceCard: widget.item.sourceCard,
        targetCard: widget.item.targetCard,
        imagePath1: widget.item.imagePath1,
        imageUrl: '/assets/${widget.item.conceptId}.jpg',
        conceptTerm: widget.item.conceptTerm,
        conceptDescription: widget.item.conceptDescription,
        photoCreatedAt: widget.item.photoCreatedAt,
        topicName: widget.item.topicName,
        topicId: widget.item.topicId,
        topicDescription: widget.item.topicDescription,
        topicIcon: widget.item.topicIcon,
        topics: widget.item.topics,
      );
      widget.onItemUpdated?.call(updatedItem);
      if (mounted) {
        setState(() {
          _fetchedImageBytes = null;
          _fetchedForImageUrl = null;
          _showButtons = false;
          _previousImageUrl = updatedItem.imageUrl;
        });
      }
      _loadNetworkImageIfNeeded();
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
              ? SizedBox(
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

  @override
  Widget build(BuildContext context) {
    final size = widget.size ?? 185.0;
    final fullUrl = _fullAssetUrl;
    final hasFetchedBytes = fullUrl != null && _fetchedForImageUrl == fullUrl && _fetchedImageBytes != null;
    final hasImage = hasFetchedBytes;
    final isLoading = fullUrl != null && _fetchedForImageUrl == fullUrl && _fetchedImageBytes == null;
    final shouldShowButtons = widget.showEditButtons &&
        (!hasImage && !isLoading || _showButtons);

    if (hasImage) {
      final bytes = _fetchedImageBytes!;
      // iPhone-class: decode at physical pixels (size × DPR), capped at saved asset edge (1024).
      const maxDecode = 1024;
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final decodeSide = math.min(maxDecode, (size * dpr).ceil()).clamp(1, maxDecode);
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
          key: ValueKey('mem_${widget.item.conceptId}_$_fetchedForImageUrl'),
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          cacheWidth: decodeSide,
          cacheHeight: decodeSide,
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
      return SizedBox(
        width: size,
        height: size,
        child: Stack(
          children: [
            // Only wrap in GestureDetector when edit buttons are enabled (concept drawer);
            // otherwise tap passes through to parent (e.g. open drawer in overview).
            widget.showEditButtons
                ? GestureDetector(
                    onTap: () {
                      setState(() {
                        _showButtons = !_showButtons;
                      });
                    },
                    child: imageContent,
                  )
                : imageContent,
            // Edit buttons overlay at top right (only when showEditButtons and tapped or no image)
            if (shouldShowButtons)
              Positioned(
                top: 8,
                right: 4,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Gallery button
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
        ),
      );
    }

    // Show placeholder; only show edit buttons when showEditButtons is true (e.g. concept drawer)
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          Container(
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
              color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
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
          ),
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
      ),
    );
  }
}