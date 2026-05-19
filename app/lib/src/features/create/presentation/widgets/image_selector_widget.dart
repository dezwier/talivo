import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/create/domain/selected_image_data.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class ImageSelectorWidget extends StatefulWidget {
  final SelectedImageData? initialImage;
  final ValueChanged<SelectedImageData?>? onImageChanged;
  /// When true, tap opens multi-image picker; use [onImagesChanged] for list of 2+.
  final bool allowMultiple;
  final ValueChanged<List<SelectedImageData>>? onImagesChanged;
  /// Max number of images that can be added from this picker (e.g. remaining quota). When 0, tap calls [onAtLimitTap].
  final int? maxAdditionalImages;
  /// Called when user taps to add images but [maxAdditionalImages] is 0.
  final VoidCallback? onAtLimitTap;
  /// Called when user taps generate image from caption while no image is selected.
  final VoidCallback? onGenerateFromCaptionTap;
  /// Whether to show the generate-from-caption control in the placeholder.
  final bool showGenerateFromCaption;
  /// Whether generate-from-caption is currently in progress.
  final bool isGeneratingFromCaption;

  const ImageSelectorWidget({
    super.key,
    this.initialImage,
    this.onImageChanged,
    this.allowMultiple = false,
    this.onImagesChanged,
    this.maxAdditionalImages,
    this.onAtLimitTap,
    this.onGenerateFromCaptionTap,
    this.showGenerateFromCaption = false,
    this.isGeneratingFromCaption = false,
  });

  @override
  State<ImageSelectorWidget> createState() => _ImageSelectorWidgetState();
}

class _ImageSelectorWidgetState extends State<ImageSelectorWidget> {
  SelectedImageData? _selectedImage;
  /// Cached so Image.memory gets a stable reference across parent rebuilds (avoids flicker when typing in caption).
  Uint8List? _cachedBytes;
  final ImagePicker _imagePicker = ImagePicker();

  void _syncFromSelectedImage() {
    if (_selectedImage == null) {
      _cachedBytes = null;
    } else {
      _cachedBytes = Uint8List.fromList(_selectedImage!.bytes);
    }
  }

  @override
  void initState() {
    super.initState();
    _selectedImage = widget.initialImage;
    _syncFromSelectedImage();
  }

  @override
  void didUpdateWidget(ImageSelectorWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialImage != oldWidget.initialImage) {
      _selectedImage = widget.initialImage;
      _syncFromSelectedImage();
    }
  }

  Future<void> _pickImageFromGallery() async {
    try {
      // Use full quality to preserve EXIF (photo date, GPS) for concept metadata
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 100,
      );

      if (image != null) {
        final bytes = await image.readAsBytes();
        final filename = image.name.isEmpty ? 'image.jpg' : image.name;
        final data = SelectedImageData(bytes: bytes, filename: filename);
        setState(() {
          _selectedImage = data;
          _syncFromSelectedImage();
        });
        widget.onImageChanged?.call(data);
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.showError(context, 'Failed to pick image: ${e.toString()}');
      }
    }
  }

  Future<void> _pickMultipleImagesFromGallery() async {
    final maxAdditional = widget.maxAdditionalImages;
    if (maxAdditional != null && maxAdditional <= 0) {
      widget.onAtLimitTap?.call();
      return;
    }
    // When only one slot can be filled, use single-image picker (pickMultiImage requires limit >= 2).
    if (maxAdditional == 1) {
      await _pickImageFromGallery();
      return;
    }
    try {
      final rawLimit = maxAdditional != null
          ? (maxAdditional < 20 ? maxAdditional : 20)
          : 20;
      final pickLimit = rawLimit < 2 ? 2 : rawLimit;
      final List<XFile> files = await _imagePicker.pickMultiImage(
        imageQuality: 100,
        limit: pickLimit,
      );
      if (files.isEmpty || !mounted) return;
      final List<SelectedImageData> list = [];
      for (final x in files) {
        final bytes = await x.readAsBytes();
        final filename = x.name.isEmpty ? 'image.jpg' : x.name;
        list.add(SelectedImageData(bytes: bytes, filename: filename));
      }
      if (!mounted || list.isEmpty) return;
      List<SelectedImageData> trimmed = list;
      if (maxAdditional != null && list.length > maxAdditional) {
        trimmed = list.take(maxAdditional).toList();
      }
      setState(() {
        _selectedImage = trimmed[0];
        _syncFromSelectedImage();
      });
      if (trimmed.length == 1) {
        widget.onImageChanged?.call(trimmed[0]);
      } else {
        widget.onImagesChanged?.call(trimmed);
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.showError(context, 'Failed to pick images: ${e.toString()}');
      }
    }
  }

  void _removeSelectedImage() {
    setState(() {
      _selectedImage = null;
      _cachedBytes = null;
    });
    widget.onImageChanged?.call(null);
  }

  Widget _buildOverlayButton({
    required IconData icon,
    required VoidCallback? onTap,
    String? tooltip,
    bool isEnabled = true,
    bool isLoading = false,
  }) {
    final isDisabled = !isEnabled || onTap == null || isLoading;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: isDisabled ? null : onTap,
        child: Tooltip(
          message: tooltip ?? '',
          waitDuration: Duration.zero,
          excludeFromSemantics: true,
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: Stack(
        children: [
          // Image or placeholder
          _selectedImage != null
              ? Container(
                  width: double.infinity,
                  height: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Theme.of(context)
                          .colorScheme
                          .outline
                          .withValues(alpha: 0.15),
                      width: 1,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Image.memory(
                    _cachedBytes!,
                    fit: BoxFit.cover,
                  ),
                )
              : Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: widget.allowMultiple
                        ? _pickMultipleImagesFromGallery
                        : _pickImageFromGallery, // single-image path ignores maxAdditionalImages
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      width: double.infinity,
                      height: double.infinity,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: Theme.of(context)
                              .colorScheme
                              .outline
                              .withValues(alpha: 0.15),
                          width: 1,
                        ),
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                      ),
                      child: Center(
                        child: Icon(
                          Icons.add_photo_alternate,
                          size: 48,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.4),
                        ),
                      ),
                    ),
                  ),
                ),
          // Discard button overlay only when image is selected
          if (_selectedImage != null)
            Positioned(
              top: 8,
              right: 4,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildOverlayButton(
                    icon: Icons.close,
                    onTap: _removeSelectedImage,
                    tooltip: 'Discard',
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          if (_selectedImage == null && widget.showGenerateFromCaption)
            Positioned(
              top: 8,
              right: 4,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildOverlayButton(
                    icon: Icons.auto_awesome,
                    onTap: widget.isGeneratingFromCaption
                        ? null
                        : widget.onGenerateFromCaptionTap,
                    tooltip: AppLocalizations.of(context)!.premiumAiImageCaption,
                    isLoading: widget.isGeneratingFromCaption,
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
