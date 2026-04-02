import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'package:archipelago/src/features/profile/data/oauth_sign_in_service.dart';

/// Stub for non-web: no GIS button, no-op pending callback.
void setPendingWebGoogleSignIn(void Function(GoogleSignInResult)? callback) {}

/// Returns null on non-web (use regular signIn() flow).
Widget? getGoogleSignInButtonWidget(GoogleSignIn? googleSignIn) => null;

/// No-op on non-web. On web, call early (e.g. when profile tab loads) so the GIS button is ready sooner.
void warmUpGoogleSignInWeb() {}
