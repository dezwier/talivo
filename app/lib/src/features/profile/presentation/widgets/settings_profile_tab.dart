import 'package:flutter/material.dart';
import 'package:lfd_account/lfd_account.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';

/// Profile tab: Talivo's photo (tap to upload) in the shared [ProfileTab]
/// (username, full name). The sheet owns the controllers and the Save.
class SettingsProfileTab extends StatelessWidget {
  const SettingsProfileTab({
    super.key,
    required this.currentUser,
    required this.fullNameController,
    required this.usernameController,
    required this.usernameAvailable,
    required this.usernameError,
    required this.isCheckingUsername,
    required this.isUploadingImage,
    required this.onPickImage,
    required this.onUsernameChanged,
    required this.strings,
  });

  final User currentUser;
  final TextEditingController fullNameController;
  final TextEditingController usernameController;
  final bool? usernameAvailable;
  final String? usernameError;
  final bool isCheckingUsername;
  final bool isUploadingImage;
  final VoidCallback onPickImage;
  final ValueChanged<String> onUsernameChanged;
  final AccountStrings strings;

  static const double _avatarSize = 88;

  static String getImageUrl(String imageUrl) {
    if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
      return imageUrl;
    }
    final cleanUrl = imageUrl.startsWith('/') ? imageUrl.substring(1) : imageUrl;
    return '${ApiConfig.baseUrl}/$cleanUrl';
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusScope.of(context).unfocus(),
      child: ProfileTab(
        fullNameMaxLength: 200,
        avatar: _avatar(context),
        usernameController: usernameController,
        fullNameController: fullNameController,
        usernameError: usernameError,
        usernameSuffix: _usernameSuffix(),
        onUsernameChanged: onUsernameChanged,
        strings: strings,
        padding: EdgeInsets.fromLTRB(16, 24, 16, MediaQuery.of(context).padding.bottom + 24),
      ),
    );
  }

  Widget? _usernameSuffix() {
    if (isCheckingUsername) {
      return const Padding(
        padding: EdgeInsets.all(12.0),
        child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (usernameAvailable == true) return const Icon(Icons.check_circle, color: Colors.green);
    if (usernameAvailable == false) return const Icon(Icons.cancel, color: Colors.red);
    return null;
  }

  Widget _avatar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = Icon(Icons.person, size: _avatarSize * 0.7, color: scheme.primary);
    return Consumer<AuthProvider>(
      builder: (context, authProvider, _) {
        final user = authProvider.currentUser ?? currentUser;
        final imageUrl = user.imageUrl;
        return GestureDetector(
          onTap: isUploadingImage ? null : onPickImage,
          child: Stack(
            children: [
              Container(
                width: _avatarSize,
                height: _avatarSize,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: scheme.primaryContainer),
                child: isUploadingImage
                    ? const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2))
                    : imageUrl != null && imageUrl.isNotEmpty
                        ? ClipOval(
                            child: Image.network(
                              getImageUrl(imageUrl),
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
