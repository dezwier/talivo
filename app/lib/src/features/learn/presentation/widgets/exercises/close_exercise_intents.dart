import 'package:flutter/widgets.dart';

/// Intents wired into [CloseExerciseWidget]'s `Shortcuts`/`Actions` map for
/// the keyboard shortcuts (Enter to advance, Skip, Hint).
///
/// They live in their own file so the close-exercise widget can stay focused on
/// rendering and exercise mechanics. Keep these as plain `Intent` subclasses;
/// Dart's `Actions` lookup is by runtime type, so the move is behavior-
/// preserving as long as call sites import this file.
class CloseExerciseNextIntent extends Intent {
  const CloseExerciseNextIntent();
}

class CloseExerciseSkipIntent extends Intent {
  const CloseExerciseSkipIntent();
}

class CloseExerciseHintIntent extends Intent {
  const CloseExerciseHintIntent();
}
