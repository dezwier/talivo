import 'dart:io';

bool get isAppleSignInAvailablePlatform =>
    Platform.isIOS || Platform.isMacOS;
