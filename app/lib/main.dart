import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/shared/providers/app_locale_provider.dart';
import 'package:archipelago/src/features/shared/providers/theme_mode_provider.dart';
import 'src/app.dart';
import 'src/features/shared/providers/auth_provider.dart';
import 'src/features/shared/providers/topics_provider.dart';
import 'src/features/shared/providers/languages_provider.dart';
import 'src/features/shared/providers/task_notification_store.dart';
import 'src/features/shared/providers/card_processing_store.dart';
import 'src/features/shared/providers/user_notification_store.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Use Android Photo Picker (no READ_MEDIA_IMAGES) for gallery picks on Android.
  final ImagePickerPlatform imagePickerImplementation =
      ImagePickerPlatform.instance;
  if (imagePickerImplementation is ImagePickerAndroid) {
    imagePickerImplementation.useAndroidPhotoPicker = true;
  }
  await ApiConfig.loadApiKeyFromAsset();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppLocaleProvider()),
        ChangeNotifierProvider(create: (_) => ThemeModeProvider()),
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProxyProvider<AuthProvider, TopicsProvider>(
          create: (context) {
            final authProvider = Provider.of<AuthProvider>(context, listen: false);
            return TopicsProvider(authProvider);
          },
          update: (context, authProvider, previous) {
            // If previous instance exists, just update the auth provider reference
            // Otherwise create a new one
            return previous ?? TopicsProvider(authProvider);
          },
        ),
        ChangeNotifierProvider(create: (_) => LanguagesProvider()),
        ChangeNotifierProvider(create: (_) => TaskNotificationStore()),
        ChangeNotifierProvider(create: (_) => CardProcessingStore()),
        ChangeNotifierProvider(create: (_) => UserNotificationStore()),
      ],
      child: const TalivoApp(),
    ),
  );
}

