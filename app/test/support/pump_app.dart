import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Pumps [child] inside a localized [MaterialApp] with a deterministic viewport.
///
/// Most widget tests in this repo need the same three things: the generated
/// `AppLocalizations` delegates, a tall fixed-size surface so scrollable
/// content is laid out predictably, and a text scale that does not depend on
/// the host machine. Sharing one entry point keeps those choices identical
/// across tests and restores the view afterwards.
Future<void> pumpLocalizedApp(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(800, 2200),
  double devicePixelRatio = 1.0,
  double textScale = 1.0,
  ThemeData? theme,
  bool scrollable = false,
  double? width,
  List<SingleChildWidget> providers = const <SingleChildWidget>[],
}) async {
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = devicePixelRatio;

  Widget body = child;
  if (width != null) {
    body = SizedBox(width: width, child: body);
  }
  if (scrollable) {
    body = SingleChildScrollView(child: body);
  }
  if (providers.isNotEmpty) {
    body = MultiProvider(providers: providers, child: body);
  }

  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, inner) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: inner!,
      ),
      home: Scaffold(body: body),
    ),
  );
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
