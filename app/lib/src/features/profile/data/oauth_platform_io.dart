import 'dart:io';

bool get isAppleSignInAvailablePlatform =>
    Platform.isIOS || Platform.isMacOS;

bool get isAndroid => Platform.isAndroid;
