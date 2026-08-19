import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// iOS engine API that slides a keyboard screenshot with the pointer.
bool get chatSupportsInteractiveKeyboard =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

/// When set, the home [Scaffold] uses this bottom inset instead of the real
/// keyboard inset so layout can follow an interactive keyboard drag.
final ValueNotifier<double?> chatKeyboardInsetOverride =
    ValueNotifier<double?>(null);

void setChatKeyboardInsetOverride(double? inset) {
  if (chatKeyboardInsetOverride.value == inset) return;
  chatKeyboardInsetOverride.value = inset;
}

/// Keep [MediaQuery.padding] in lockstep with [viewInsets]. Flutter's
/// `copyWith(viewInsets: …)` leaves padding stale, so the home-indicator
/// inset pops in on the last keyboard frame.
MediaQueryData mediaQueryWithKeyboardInset(MediaQueryData mq, double inset) {
  final bottomPad = math.max(0.0, mq.viewPadding.bottom - inset);
  return mq.copyWith(
    viewInsets: mq.viewInsets.copyWith(bottom: inset),
    padding: mq.padding.copyWith(bottom: bottomPad),
  );
}

/// Home-indicator overlap that should still be applied while the keyboard
/// animates through the last [viewPaddingBottom] pixels. Using a boolean
/// `padding.bottom > 0` snaps the tab bar by a full cap in one frame.
double chatCappedHomeIndicatorInset({
  required double viewPaddingBottom,
  required double viewInsetsBottom,
  required double cap,
}) {
  if (viewPaddingBottom <= 0 || cap <= 0) return 0;
  final visible = math.max(0.0, viewPaddingBottom - viewInsetsBottom);
  if (visible <= 0) return 0;
  if (visible >= viewPaddingBottom) return cap;
  return cap * (visible / viewPaddingBottom);
}

/// Maps a pointer on the composer onto the keyboard so iOS starts sliding
/// as soon as the finger hits [grabTop] instead of the keyboard itself.
double chatInteractiveKeyboardPointerY({
  required double pointerY,
  required double screenHeight,
  required double restingInset,
  required double grabTop,
}) {
  final keyboardTop = screenHeight - restingInset;
  if (grabTop >= keyboardTop) return pointerY;
  return pointerY + (keyboardTop - grabTop);
}

/// Visible keyboard height while the pointer is dragging from [grabTop].
double chatDraggedKeyboardInset({
  required double pointerY,
  required double screenHeight,
  required double restingInset,
  required double grabTop,
}) {
  final keyboardTop = screenHeight - restingInset;
  final start = grabTop < keyboardTop ? grabTop : keyboardTop;
  if (pointerY <= start) return restingInset;
  final next = restingInset - (pointerY - start);
  if (next <= 0) return 0;
  if (next > restingInset) return restingInset;
  return next;
}

bool chatShouldDismissInteractiveKeyboard({
  required double lastDeltaY,
  required double inset,
  required double restingInset,
}) {
  if (lastDeltaY < -0.5) return false;
  if (lastDeltaY > 0.5) return true;
  if (restingInset <= 0) return true;
  return inset < restingInset * 0.5;
}

Future<void> _keyboardChannel = Future<void>.value();

void _sendKeyboardPointer(String method, double pointerY) {
  if (!chatSupportsInteractiveKeyboard) return;
  _keyboardChannel = _keyboardChannel.then((_) {
    return SystemChannels.textInput.invokeMethod<void>(
      method,
      <String, double>{'pointerY': pointerY},
    );
  }).catchError((Object _) {});
}

void reportChatInteractiveKeyboardMove(double pointerY) {
  _sendKeyboardPointer(
    'TextInput.onPointerMoveForInteractiveKeyboard',
    pointerY,
  );
}

void reportChatInteractiveKeyboardUp(double pointerY) {
  _sendKeyboardPointer(
    'TextInput.onPointerUpForInteractiveKeyboard',
    pointerY,
  );
}

void showChatSoftwareKeyboard() {
  unawaited(SystemChannels.textInput.invokeMethod<void>('TextInput.show'));
}

/// Finishes an in-flight iOS keyboard screenshot. Always send this after the
/// first move, or the native screenshot stays on screen.
void finishChatInteractiveKeyboard({
  required bool dismiss,
  required double pointerY,
  required double screenHeight,
  required double restingInset,
  required double grabTop,
}) {
  if (!chatSupportsInteractiveKeyboard) return;
  if (dismiss) {
    reportChatInteractiveKeyboardMove(
      chatInteractiveKeyboardPointerY(
        pointerY: pointerY,
        screenHeight: screenHeight,
        restingInset: restingInset,
        grabTop: grabTop,
      ),
    );
    reportChatInteractiveKeyboardMove(screenHeight + 64);
    reportChatInteractiveKeyboardUp(screenHeight + 64);
    return;
  }
  final keyboardTop = screenHeight - restingInset;
  reportChatInteractiveKeyboardMove(keyboardTop);
  reportChatInteractiveKeyboardUp(keyboardTop);
}
