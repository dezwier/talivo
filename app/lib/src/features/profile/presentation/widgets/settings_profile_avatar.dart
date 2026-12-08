import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Talivo's photo at the top of the shared Profile tab: tap to pick and
/// upload a new one.
class SettingsProfileAvatar extends StatefulWidget {
  const SettingsProfileAvatar({super.key, required this.currentUser});

  final User currentUser;

  static String getImageUrl(String imageUrl) {
    if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
      return imageUrl;
    }
    final cleanUrl = imageUrl.startsWith('/') ? imageUrl.substring(1) : imageUrl;
    return '${ApiConfig.baseUrl}/$cleanUrl';
  }

  @override
  State<SettingsProfileAvatar> createState() => _SettingsProfileAvatarState();
}

class _SettingsProfileAvatarState extends State<SettingsProfileAvatar> {
  static const double _avatarSize = 88;
  final ImagePicker _imagePicker = ImagePicker();
  bool _isUploadingImage = false;

  Future<void> _pickProfileImage() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    if (authProvider.currentUser == null || _isUploadingImage) return;
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (image == null || !mounted) return;
      setState(() => _isUploadingImage = true);
      final bytes = await image.readAsBytes();
      final filename = image.name.isEmpty ? 'profile.jpg' : image.name;
      final result = await authProvider.uploadProfileImage((bytes: bytes, filename: filename));
      if (!mounted) return;
      setState(() => _isUploadingImage = false);
      final l10n = AppLocalizations.of(context)!;
      if (result['success'] == true) {
        AppSnackbar.showSuccess(context, result['message'] as String? ?? l10n.settingsSavedSuccessfully);
      } else {
        AppSnackbar.showError(context, result['message'] as String? ?? l10n.profileFailedToUpdateProfile);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploadingImage = false);
        AppSnackbar.showError(context, 'Failed to upload: ${e.toString()}');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = Icon(Icons.person, size: _avatarSize * 0.7, color: scheme.primary);
    return Consumer<AuthProvider>(
      builder: (context, authProvider, _) {
        final user = authProvider.currentUser ?? widget.currentUser;
        final imageUrl = user.imageUrl;
        return GestureDetector(
          onTap: _isUploadingImage ? null : _pickProfileImage,
          child: Stack(
            children: [
              Container(
                width: _avatarSize,
                height: _avatarSize,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: scheme.primaryContainer),
                child: _isUploadingImage
                    ? const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2))
                    : imageUrl != null && imageUrl.isNotEmpty
                        ? ClipOval(
                            child: Image.network(
                              SettingsProfileAvatar.getImageUrl(imageUrl),
                              width: _avatarSize,
                              height: _avatarSize,
                              fit: BoxFit.cover,
                              cacheWidth: 176,
                              cacheHeight: 176,
                              filterQuality: FilterQuality.low,
                              errorBuilder: (_, __, ___) => placeholder,
                            ),
                          )
                        : placeholder,
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: CircleAvatar(
                  radius: 14,
                  backgroundColor: scheme.primary,
                  child: Icon(Icons.photo_camera, size: 16, color: scheme.onPrimary),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
