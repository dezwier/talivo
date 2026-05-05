import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Profile tab: avatar, username, full name.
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
  });

  final User currentUser;
  final TextEditingController fullNameController;
  final TextEditingController usernameController;
  final bool? usernameAvailable;
  final String? usernameError;
  final bool isCheckingUsername;
  final bool isUploadingImage;
  final VoidCallback onPickImage;

  InputDecoration _buildCreateStyleDecoration(
    BuildContext context, {
    required String labelText,
    Widget? suffixIcon,
    String? errorText,
    String? counterText,
  }) {
    final outlineColor = Theme.of(context).brightness == Brightness.light
        ? Theme.of(context).colorScheme.outline.withValues(alpha: 0.3)
        : Theme.of(context).colorScheme.outline.withValues(alpha: 0.5);

    return InputDecoration(
      labelText: labelText,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      suffixIcon: suffixIcon,
      errorText: errorText,
      counterText: counterText,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: outlineColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: outlineColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(
          color: Theme.of(context).colorScheme.primary,
          width: 2,
        ),
      ),
    );
  }

  static String getImageUrl(String imageUrl) {
    if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
      return imageUrl;
    }
    final cleanUrl = imageUrl.startsWith('/') ? imageUrl.substring(1) : imageUrl;
    return '${ApiConfig.baseUrl}/$cleanUrl';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final finePrintStyle = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurface.withValues(alpha: 0.7),
    );
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusScope.of(context).unfocus(),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
          const SizedBox(height: 24),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.navProfile,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.settingsProfileDescription,
                      style: finePrintStyle,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Consumer<AuthProvider>(
                builder: (context, authProvider, _) {
                  final user = authProvider.currentUser ?? currentUser;
                  return GestureDetector(
                    onTap: isUploadingImage ? null : onPickImage,
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: scheme.primaryContainer,
                      ),
                      child: isUploadingImage
                          ? Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  scheme.primary,
                                ),
                              ),
                            )
                          : user.imageUrl != null && user.imageUrl!.isNotEmpty
                              ? ClipOval(
                                  child: Image.network(
                                    getImageUrl(user.imageUrl!),
                                    width: 64,
                                    height: 64,
                                    fit: BoxFit.cover,
                                    cacheWidth: 128,
                                    cacheHeight: 128,
                                    filterQuality: FilterQuality.low,
                                    errorBuilder: (_, __, ___) => Icon(
                                      Icons.person,
                                      size: 64,
                                      color: scheme.primary,
                                    ),
                                  ),
                                )
                              : Icon(
                                  Icons.person,
                                  size: 64,
                                  color: scheme.primary,
                                ),
                  ));
                },
              ),
            ],
          ),
          const SizedBox(height: 18),
          TextFormField(
            controller: usernameController,
            decoration: _buildCreateStyleDecoration(
              context,
              labelText: l10n.profileUsernameLabel,
              suffixIcon: isCheckingUsername
                  ? const Padding(
                      padding: EdgeInsets.all(12.0),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : usernameAvailable == true
                      ? const Icon(Icons.check_circle, color: Colors.green)
                      : usernameAvailable == false
                          ? const Icon(Icons.cancel, color: Colors.red)
                          : null,
              errorText: usernameError,
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return l10n.profileUsernameRequired;
              }
              if (value.trim().length < 3) {
                return l10n.profileUsernameMin3;
              }
              if (value.trim().length > 50) {
                return l10n.profileUsernameMax50;
              }
              if (value.trim() != currentUser.username &&
                  usernameAvailable != true) {
                return l10n.profileUsernameNotAvailable;
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: fullNameController,
            decoration: _buildCreateStyleDecoration(
              context,
              labelText: l10n.profileFullNameLabel,
              counterText: '',
            ),
            textCapitalization: TextCapitalization.words,
            maxLength: 200,
          ),
            SizedBox(height: MediaQuery.of(context).padding.bottom + 24),
          ],
        ),
      ),
    );
  }
}
