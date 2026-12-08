import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The localized [MaterialApp] widget tests wrap their subject in.
///
/// [child] becomes the body of a [Scaffold] (or the home itself when
/// [scaffold] is false). [providers] sit above the app so routes, dialogs and
/// sheets pushed by the subject see them too.
Widget localizedApp(
  Widget child, {
  bool scaffold = true,
  Locale? locale,
  ThemeData? theme,
  ThemeData? darkTheme,
  ThemeMode? themeMode,
  double? textScale,
  bool scrollable = false,
  double? width,
  List<SingleChildWidget> providers = const <SingleChildWidget>[],
  List<NavigatorObserver> navigatorObservers = const <NavigatorObserver>[],
}) {
  Widget body = child;
  if (width != null) {
    body = SizedBox(width: width, child: body);
  }
  if (scrollable) {
    body = SingleChildScrollView(child: body);
  }
  final Widget app = MaterialApp(
    theme: theme,
    darkTheme: darkTheme,
    themeMode: themeMode,
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    navigatorObservers: navigatorObservers,
    builder: textScale == null
        ? null
        : (context, inner) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(textScale),
              ),
              child: inner!,
            ),
    home: scaffold ? Scaffold(body: body) : body,
  );
  if (providers.isEmpty) return app;
  return MultiProvider(providers: providers, child: app);
}

/// Pumps [child] inside [localizedApp]; [size] (physical pixels at
/// [devicePixelRatio]) resizes the test view until the test ends.
Future<void> pumpLocalizedApp(
  WidgetTester tester,
  Widget child, {
  Size? size,
  double devicePixelRatio = 1.0,
  bool scaffold = true,
  Locale? locale,
  ThemeData? theme,
  ThemeData? darkTheme,
  ThemeMode? themeMode,
  double? textScale,
  bool scrollable = false,
  double? width,
  List<SingleChildWidget> providers = const <SingleChildWidget>[],
  List<NavigatorObserver> navigatorObservers = const <NavigatorObserver>[],
}) async {
  if (size != null) {
    setTestViewSize(tester, size, devicePixelRatio: devicePixelRatio);
  }
  await tester.pumpWidget(
    localizedApp(
      child,
      scaffold: scaffold,
      locale: locale,
      theme: theme,
      darkTheme: darkTheme,
      themeMode: themeMode,
      textScale: textScale,
      scrollable: scrollable,
      width: width,
      providers: providers,
      navigatorObservers: navigatorObservers,
    ),
  );
}

/// Sets the test view to [size] physical pixels at [devicePixelRatio] and
/// restores both when the test ends.
void setTestViewSize(
  WidgetTester tester,
  Size size, {
  double devicePixelRatio = 1.0,
}) {
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = devicePixelRatio;
}

/// Finds text rendered through `Text.rich`/`RichText`.
///
/// Several card widgets compose a `TextSpan` (inline language flag plus
/// per-script spans), so `find.text` never matches them; this flattens the
/// span tree instead.
Finder findRichText(String substring) {
  return find.byWidgetPredicate(
    (widget) =>
        widget is RichText && widget.text.toPlainText().contains(substring),
    description: 'RichText containing "$substring"',
  );
}

/// Providers the shared concept-card widgets resolve from the tree.
///
/// `ConceptContentCardWidget` and `SelectableConceptCardWidget` both read
/// `LanguagesProvider` for script and TTS decisions, so any test pumping an
/// exercise widget needs it present. The provider's constructor kicks off a
/// `/languages` fetch that the test binding fails harmlessly, leaving an empty
/// language list.
List<SingleChildWidget> conceptCardProviders() => <SingleChildWidget>[
      ChangeNotifierProvider<LanguagesProvider>(
        create: (_) => LanguagesProvider(),
      ),
    ];

/// Providers a dictionary item card reads: no signed-in user, plus
/// [conceptCardProviders].
List<SingleChildWidget> dictionaryItemProviders() => <SingleChildWidget>[
      Provider<AuthProvider?>.value(value: null),
      ...conceptCardProviders(),
    ];

/// A dictionary item card, 400 wide in a scroll view, with its providers.
Widget dictionaryItemApp(Widget child) => localizedApp(
      child,
      scrollable: true,
      width: 400,
      providers: dictionaryItemProviders(),
    );
