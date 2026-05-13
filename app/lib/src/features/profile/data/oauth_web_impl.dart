// Web-only: Google Identity Services (GIS) button + userDataEvents stream.
// Avoids deprecated signIn() popup and COOP/403 issues on web.

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:google_sign_in_web/google_sign_in_web.dart';

import 'package:archipelago/src/features/profile/data/oauth_sign_in_service.dart';

bool _initialized = false;
void Function(GoogleSignInResult)? _pendingCallback;

/// Must be called before showing the button or setting the pending callback.
Future<void> _ensureWebInitialized(GoogleSignIn googleSignIn) async {
  if (!kIsWeb || _initialized) return;
  final platform = GoogleSignInPlatform.instance;
  if (platform is! GoogleSignInPlugin) return;
  try {
    await platform.init(
      clientId: OAuthSignInService.webClientIdForPlugin,
      scopes: const ['email', 'openid'],
    );
    _initialized = true;
    final events = platform.userDataEvents;
    if (events != null) {
      events.listen((GoogleSignInUserData? userData) {
        if (userData != null && _pendingCallback != null) {
          final idToken = userData.idToken;
          if (idToken != null && idToken.isNotEmpty) {
            _pendingCallback?.call(GoogleSignInResult(idToken: idToken));
          }
          _pendingCallback = null;
        }
      });
    }
  } catch (_) {
    rethrow;
  }
}

void setPendingWebGoogleSignIn(void Function(GoogleSignInResult)? callback) {
  if (!kIsWeb) return;
  _pendingCallback = callback;
}

/// Call early (e.g. when profile tab loads) so the GIS SDK and init complete before the user opens the auth view.
void warmUpGoogleSignInWeb() {
  if (!kIsWeb) return;
  unawaited(_ensureWebInitialized(OAuthSignInService.googleSignInForWeb));
}

Widget? getGoogleSignInButtonWidget(GoogleSignIn? googleSignIn) {
  if (!kIsWeb || googleSignIn == null) return null;
  final platform = GoogleSignInPlatform.instance;
  if (platform is! GoogleSignInPlugin) return null;
  unawaited(_ensureWebInitialized(googleSignIn));
  return _GoogleSignInButton(plugin: platform);
}

/// Renders the real GIS button (invisible) with a custom Flutter button on top that matches
/// the Apple button. Taps pass through to the GIS button via [IgnorePointer] so the flow still works.
class _GoogleSignInButton extends StatelessWidget {
  const _GoogleSignInButton({required this.plugin});

  final GoogleSignInPlugin plugin;

  @override
  Widget build(BuildContext context) {
    const double height = 44;
    final colorScheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Real GIS button: receives taps, invisible so our custom button shows
          Opacity(
            opacity: 0,
            child: SizedBox(
              height: height,
              width: double.infinity,
              child: plugin.renderButton(
                configuration: GSIButtonConfiguration(
                  theme: GSIButtonTheme.filledBlue,
                  size: GSIButtonSize.large,
                  shape: GSIButtonShape.pill,
                  text: GSIButtonText.continueWith,
                ),
              ),
            ),
          ),
          // Custom button matching Apple style; taps pass through to GIS button
          Positioned.fill(
            child: IgnorePointer(
              child: OutlinedButton.icon(
                onPressed: null,
                icon: Image.network(
                  'https://img.icons8.com/color/96/google-logo.png',
                  width: 18,
                  height: 18,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const Icon(
                    Icons.g_mobiledata,
                    size: 18,
                    color: Color(0xFF4285F4),
                  ),
                ),
                label: const Text('Google'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(height),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  side: BorderSide(color: colorScheme.outline.withValues(alpha: 0.5)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  foregroundColor: colorScheme.onSurface,
                  textStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
