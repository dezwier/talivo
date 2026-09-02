import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/chat/domain/ai_conversation.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_message_bubble.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

AiMessage _message({required String text, String role = 'assistant'}) {
  return AiMessage(
    id: 1,
    role: role,
    text: text,
    modality: 'text',
    seq: 1,
    createdAt: DateTime.utc(2026, 1, 1),
    hasAudio: false,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('long-press copies the message and shows the Copied badge',
      (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ChatMessageBubble(
            message: _message(text: 'Shall we order coffee?'),
          ),
        ),
      ),
    );

    await tester.longPress(find.text('Shall we order coffee?'));
    await tester.pump();

    expect(find.text('Copied'), findsOneWidget);
    expect(copied, 'Shall we order coffee?');

    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('Copied'), findsNothing);
  });
}
