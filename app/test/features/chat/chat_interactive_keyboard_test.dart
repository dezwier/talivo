import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/chat/data/chat_interactive_keyboard.dart';

void main() {
  test('keeps full height until the pointer reaches the composer', () {
    expect(
      chatDraggedKeyboardInset(
        pointerY: 400,
        screenHeight: 800,
        restingInset: 300,
        grabTop: 436,
      ),
      300,
    );
  });

  test('starts shrinking as soon as the pointer is on the composer', () {
    expect(
      chatDraggedKeyboardInset(
        pointerY: 456,
        screenHeight: 800,
        restingInset: 300,
        grabTop: 436,
      ),
      280,
    );
  });

  test('maps composer top onto the keyboard top for iOS', () {
    expect(
      chatInteractiveKeyboardPointerY(
        pointerY: 436,
        screenHeight: 800,
        restingInset: 300,
        grabTop: 436,
      ),
      500,
    );
  });

  test('reaches zero after dragging the resting inset past the composer', () {
    expect(
      chatDraggedKeyboardInset(
        pointerY: 736,
        screenHeight: 800,
        restingInset: 300,
        grabTop: 436,
      ),
      0,
    );
  });

  test('flick up keeps the keyboard even after dragging past halfway', () {
    expect(
      chatShouldDismissInteractiveKeyboard(
        lastDeltaY: -8,
        inset: 100,
        restingInset: 300,
      ),
      isFalse,
    );
  });

  test('dismisses when dragged past halfway even if the last delta is tiny',
      () {
    expect(
      chatShouldDismissInteractiveKeyboard(
        lastDeltaY: 0,
        inset: 100,
        restingInset: 300,
      ),
      isTrue,
    );
    expect(
      chatShouldDismissInteractiveKeyboard(
        lastDeltaY: -2,
        inset: 280,
        restingInset: 300,
      ),
      isFalse,
    );
  });

  test('home-indicator cap is zero while the keyboard covers it', () {
    expect(
      chatCappedHomeIndicatorInset(
        viewPaddingBottom: 34,
        viewInsetsBottom: 300,
        cap: 24,
      ),
      0,
    );
  });

  test('home-indicator cap interpolates through the last keyboard frames', () {
    expect(
      chatCappedHomeIndicatorInset(
        viewPaddingBottom: 34,
        viewInsetsBottom: 17,
        cap: 24,
      ),
      12,
    );
    expect(
      chatCappedHomeIndicatorInset(
        viewPaddingBottom: 34,
        viewInsetsBottom: 0,
        cap: 24,
      ),
      24,
    );
  });

  test('keyboard inset override keeps padding in lockstep', () {
    const mq = MediaQueryData(
      padding: EdgeInsets.only(bottom: 0),
      viewPadding: EdgeInsets.only(bottom: 34),
      viewInsets: EdgeInsets.only(bottom: 300),
    );
    final next = mediaQueryWithKeyboardInset(mq, 17);
    expect(next.viewInsets.bottom, 17);
    expect(next.padding.bottom, 17);
  });
}
