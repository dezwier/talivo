import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/create/data/flashcard_service.dart';
import 'package:archipelago/src/utils/exif_utils.dart';

class ConceptImageWidget extends StatefulWidget {
  final PairedDictionaryItem item;
  final Function(PairedDictionaryItem)? onItemUpdated;
  final double? size;
  final bool showEditButtons;
  final VoidCallback? onEditButtonsChanged;

  const ConceptImageWidget({
    super.key,
    required this.item,
    this.onItemUpdated,
    this.size,
    this.showEditButtons = false,
    this.onEditButtonsChanged,
  });

  @override
  State<ConceptImageWidget> createState() => _ConceptImageWidgetState();
}

class _ConceptImageWidgetState extends State<ConceptImageWidget> {
  bool _isGenerating = false;
  bool _isLoadingCamera = false;
  bool _isLoadingGallery = false;
  bool _showButtons = false;
  final ImagePicker _imagePicker = ImagePicker();

  String? _previousImageUrl;
  /// After generate we fetch bytes and show with Image.memory so cache never shows old image.
  Uint8List? _overrideImageBytes;
  int? _overrideForConceptId;
  /// Fetched with no-cache so refresh always shows current file (no HTTP/image cache).
  Uint8List? _fetchedImageBytes;
  String? _fetchedForImageUrl;

  String? get _rawImageUrl => widget.item.imageUrl ?? widget.item.imagePath1;

  /// Full asset URL (app root, not /api/v1) for fetching.
  String? get _fullAssetUrl {
    final url = _rawImageUrl;
    if (url == null || url.isEmpty) return null;
    if (url.startsWith('http://') || url.startsWith('https://')) return url;
    final path = url.startsWith('/') ? url : '/$url';
    return '${ApiConfig.baseUrl}$path';
  }

  @override
  void didUpdateWidget(ConceptImageWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final currentImageUrl = _rawImageUrl;
    final changed = currentImageUrl != _previousImageUrl || widget.item.conceptId != oldWidget.item.conceptId;
    if (changed) {
      _previousImageUrl = currentImageUrl;
      _overrideImageBytes = null;
      _overrideForConceptId = null;
      _fetchedImageBytes = null;
      _fetchedForImageUrl = null;
      setState(() {});
    }
    _loadNetworkImageIfNeeded();
  }

  @override
  void initState() {
    super.initState();
    _previousImageUrl = _rawImageUrl;
    _loadNetworkImageIfNeeded();
  }

  Future<void> _loadNetworkImageIfNeeded() async {
    final fullUrl = _fullAssetUrl;
    if (fullUrl == null || fullUrl.isEmpty) return;
    if (_overrideImageBytes != null && _overrideForConceptId == widget.item.conceptId) return;
    if (_fetchedForImageUrl == fullUrl) return;

    final urlToFetch = fullUrl;
    setState(() {
      _fetchedForImageUrl = urlToFetch;
      _fetchedImageBytes = null;
    });
    try {
      final bytes = await ApiClient().getBytesFromUrl(
        urlToFetch,
        additionalHeaders: const {'Cache-Control': 'no-cache', 'Pragma': 'no-cache'},
      );
      if (!mounted) return;
      if (_fullAssetUrl != urlToFetch) return;
      setState(() {
        _fetchedImageBytes = Uint8List.fromList(bytes);
      });
    } catch (_) {
      if (!mounted) return;
      if (_fullAssetUrl != urlToFetch) return;
      setState(() {
        _fetchedImageBytes = null;
      });
    }
  }

  Future<void> _generateImage() async {
    if (_isGenerating || _isLoadingCamera || _isLoadingGallery) return;
    
    setState(() {
      _isGenerating = true;
    });

    try {
      // Get concept data
      final term = widget.item.conceptTerm ?? widget.item.sourceCard?.translation ?? '';
      if (term.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Concept term is missing'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      final description = widget.item.conceptDescription;
      final topicId = widget.item.topicId;
      final topicDescription = widget.item.topicDescription;

      final requestBody = <String, dynamic>{
        'concept_id': widget.item.conceptId,
        'term': term,
      };
      
      if (description != null && description.isNotEmpty) {
        requestBody['description'] = description;
      }
      
      if (topicId != null) {
        requestBody['topic_id'] = topicId;
      }
      
      if (topicDescription != null && topicDescription.isNotEmpty) {
        requestBody['topic_description'] = topicDescription;
      }

      try {
        // When Redis is set, the API returns JSON with job_id and we must poll for completion.
        // Otherwise it returns the image bytes synchronously.
        final bodyBytes = await ApiClient().postBytes('/concept-image/generate', body: requestBody);

        if (!mounted) return;

        String? imageUrl;
        // Check if response is JSON (async job) — small response starting with '{'
        if (bodyBytes.length < 1024 &&
            bodyBytes.isNotEmpty &&
            bodyBytes[0] == 0x7B /* '{' */) {
          try {
            final json = jsonDecode(utf8.decode(bodyBytes)) as Map<String, dynamic>?;
            final jobId = json?['job_id'] as String?;
            if (jobId != null && jobId.isNotEmpty) {
              // Poll until completed or failed
              const pollInterval = Duration(milliseconds: 1500);
              const timeout = Duration(minutes: 2);
              final deadline = DateTime.now().add(timeout);
              while (DateTime.now().isBefore(deadline)) {
                if (!mounted) return;
                await Future<void>.delayed(pollInterval);
                if (!mounted) return;
                final statusJson = await ApiClient().get('/concept-image/status/$jobId')
                    as Map<String, dynamic>?;
                final status = statusJson?['status'] as String?;
                if (status == 'completed') {
                  final result = statusJson?['result'] as Map<String, dynamic>?;
                  imageUrl = result?['image_url'] as String?;
                  break;
                }
                if (status == 'failed' || statusJson?['error'] != null) {
                  final err = statusJson?['error'] as String? ?? 'Generation failed';
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Error generating image: $err'),
                        backgroundColor: Theme.of(context).colorScheme.error,
                      ),
                    );
                  }
                  return;
                }
              }
              if (imageUrl == null && mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Image generation timed out'),
                    backgroundColor: Colors.orange,
                  ),
                );
                return;
              }
            }
          } catch (_) {
            // Not JSON or parse error — treat as non-job response, fall through
          }
        }
        // Sync path or async result: use returned image_url or default pattern
        imageUrl ??= '/assets/${widget.item.conceptId}.jpg';

        // Fetch the new image bytes (same URL, backend just overwrote the file) so we never show cache.
        // Assets are served at app root (/assets/...), not under /api/v1.
        final assetPath = imageUrl.startsWith('/') ? imageUrl : '/$imageUrl';
        final fullAssetUrl = '${ApiConfig.baseUrl}$assetPath';
        List<int> imageBytes;
        try {
          imageBytes = await ApiClient().getBytesFromUrl(
            fullAssetUrl,
            additionalHeaders: const {'Cache-Control': 'no-cache', 'Pragma': 'no-cache'},
          );
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Image generated but failed to load: $e'),
                backgroundColor: Theme.of(context).colorScheme.error,
              ),
            );
          }
          return;
        }
        if (!mounted) return;

        final updatedItem = PairedDictionaryItem(
          conceptId: widget.item.conceptId,
          userId: widget.item.userId,
          cards: widget.item.cards,
          sourceCard: widget.item.sourceCard,
          targetCard: widget.item.targetCard,
          imagePath1: widget.item.imagePath1,
          imageUrl: imageUrl,
          conceptTerm: widget.item.conceptTerm,
          conceptDescription: widget.item.conceptDescription,
          topicName: widget.item.topicName,
          topicId: widget.item.topicId,
          topicDescription: widget.item.topicDescription,
          topicIcon: widget.item.topicIcon,
          topics: widget.item.topics,
        );

        setState(() {
          _overrideImageBytes = Uint8List.fromList(imageBytes);
          _overrideForConceptId = widget.item.conceptId;
          _showButtons = false;
          _previousImageUrl = updatedItem.imageUrl;
        });
        widget.onItemUpdated?.call(updatedItem);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Image generated successfully'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } on ApiException catch (e) {
        if (!mounted) return;
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error generating image: ${e.message}'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error generating image: ${e.toString()}'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isGenerating = false;
        });
      }
    }
  }

  Future<void> _reloadFromLibrary() async {
    if (_isLoadingGallery || _isLoadingCamera || _isGenerating) return;
    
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

      final imageFile = File(image.path);

      // Upload the selected image
      final uploadResult = await FlashcardService.uploadConceptImage(
        conceptId: widget.item.conceptId,
        imageFile: imageFile,
      );

      if (!mounted) return;

      if (uploadResult['success'] == true) {
        // Read EXIF from the new image and update concept photo metadata
        final exifMeta = await readExifPhotoMetadata(imageFile);
        try {
          await DictionaryService.instance.updateConcept(
            conceptId: widget.item.conceptId,
            updatePhotoMetadata: true,
            photoCreatedAt: exifMeta.photoCreatedAt,
          );
        } catch (_) {
          // Non-fatal: image is uploaded; metadata update may fail
        }

        if (!mounted) return;

        // Update the item with the new image URL and photo metadata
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

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Image uploaded successfully'),
            backgroundColor: Colors.green,
          ),
        );
      } else {
        final errorMessage = uploadResult['message'] as String? ?? 'Failed to upload image';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error picking/uploading image: ${e.toString()}'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingGallery = false;
        });
      }
    }
  }

  Future<void> _pickImageFromCamera() async {
    if (_isLoadingCamera || _isLoadingGallery || _isGenerating) return;
    
    try {
      // Use full quality to preserve EXIF (photo date)
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 100,
      );
      
      if (image == null) {
        // User cancelled image picker
        return;
      }
      
      setState(() {
        _isLoadingCamera = true;
      });

      final imageFile = File(image.path);

      // Upload the selected image
      final uploadResult = await FlashcardService.uploadConceptImage(
        conceptId: widget.item.conceptId,
        imageFile: imageFile,
      );

      if (!mounted) return;

      if (uploadResult['success'] == true) {
        // Read EXIF from the new image and update concept photo metadata
        final exifMeta = await readExifPhotoMetadata(imageFile);
        try {
          await DictionaryService.instance.updateConcept(
            conceptId: widget.item.conceptId,
            updatePhotoMetadata: true,
            photoCreatedAt: exifMeta.photoCreatedAt,
          );
        } catch (_) {
          // Non-fatal: image is uploaded; metadata update may fail
        }

        if (!mounted) return;

        // Update the item with the new image URL and photo metadata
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

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Image uploaded successfully'),
            backgroundColor: Colors.green,
          ),
        );
      } else {
        final errorMessage = uploadResult['message'] as String? ?? 'Failed to upload image';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      
      String errorMessage = 'Failed to capture image';
      if (e.toString().contains('permission') || e.toString().contains('Permission')) {
        errorMessage = 'Camera permission denied. Please enable camera access in settings.';
      } else if (e.toString().contains('camera') || e.toString().contains('Camera')) {
        errorMessage = 'Camera not available. Please check your device settings.';
      } else {
        errorMessage = 'Error capturing/uploading image: ${e.toString()}';
      }
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMessage),
          backgroundColor: Theme.of(context).colorScheme.error,
          duration: const Duration(seconds: 4),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingCamera = false;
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
    final hasOverrideBytes = _overrideImageBytes != null && _overrideForConceptId == widget.item.conceptId;
    final fullUrl = _fullAssetUrl;
    final hasFetchedBytes = fullUrl != null && _fetchedForImageUrl == fullUrl && _fetchedImageBytes != null;
    final hasImage = hasOverrideBytes || hasFetchedBytes;
    final isLoading = fullUrl != null && !hasOverrideBytes && _fetchedForImageUrl == fullUrl && _fetchedImageBytes == null;
    final shouldShowButtons = widget.showEditButtons &&
        (!hasImage && !isLoading || _showButtons);

    if (hasImage) {
      final bytes = hasOverrideBytes ? _overrideImageBytes! : _fetchedImageBytes!;
      final imageContent = Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.15),
            width: 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Image.memory(
          bytes,
          key: ValueKey('mem_${widget.item.conceptId}_${hasOverrideBytes}_$_fetchedForImageUrl'),
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          cacheWidth: (size * 2).round(),
          cacheHeight: (size * 2).round(),
          filterQuality: FilterQuality.low,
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
                      icon: Icons.photo_library,
                      onTap: (_isLoadingGallery || _isLoadingCamera || _isGenerating) ? null : _reloadFromLibrary,
                      isLoading: _isLoadingGallery,
                    ),
                    const SizedBox(width: 8),
                    // Camera button
                    _buildOverlayButton(
                      icon: Icons.camera_alt,
                      onTap: (_isLoadingCamera || _isLoadingGallery || _isGenerating) ? null : _pickImageFromCamera,
                      isLoading: _isLoadingCamera,
                    ),
                    const SizedBox(width: 8),
                    // Generate button
                    _buildOverlayButton(
                      icon: Icons.auto_awesome,
                      onTap: (_isGenerating || _isLoadingCamera || _isLoadingGallery) ? null : _generateImage,
                      isLoading: _isGenerating,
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
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.15),
                width: 1,
              ),
              color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
            ),
            child: (_isLoadingCamera || _isLoadingGallery || isLoading)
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
                  // Gallery button
                  _buildOverlayButton(
                    icon: Icons.photo_library,
                    onTap: (_isLoadingGallery || _isLoadingCamera || _isGenerating) ? null : _reloadFromLibrary,
                    isLoading: _isLoadingGallery,
                  ),
                  const SizedBox(width: 8),
                  // Camera button
                  _buildOverlayButton(
                    icon: Icons.camera_alt,
                    onTap: (_isLoadingCamera || _isLoadingGallery || _isGenerating) ? null : _pickImageFromCamera,
                    isLoading: _isLoadingCamera,
                  ),
                  const SizedBox(width: 8),
                  // Generate button
                  _buildOverlayButton(
                    icon: Icons.auto_awesome,
                    onTap: (_isGenerating || _isLoadingCamera || _isLoadingGallery) ? null : _generateImage,
                    isLoading: _isGenerating,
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