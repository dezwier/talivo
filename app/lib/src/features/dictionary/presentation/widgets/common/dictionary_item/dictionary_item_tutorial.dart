import 'package:flutter/material.dart';

/// Wraps concept metadata for tutorial highlighting when [tutorialKey] is set.
Widget wrapDictionaryItemConceptInfo(
  Widget child, {
  required bool includeTutorialWrappers,
  GlobalKey? tutorialKey,
}) {
  if (!includeTutorialWrappers || tutorialKey == null) {
    return child;
  }
  return RepaintBoundary(key: tutorialKey, child: child);
}

/// Wraps lemma column for tutorial highlighting when [tutorialKey] is set.
List<Widget> wrapDictionaryItemLemmas(
  List<Widget> children, {
  required bool includeTutorialWrappers,
  GlobalKey? tutorialKey,
}) {
  if (!includeTutorialWrappers || tutorialKey == null) {
    return children;
  }
  return [
    RepaintBoundary(
      key: tutorialKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    ),
  ];
}
