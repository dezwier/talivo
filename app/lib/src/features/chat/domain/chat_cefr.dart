import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';

const chatCefrLevels = ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];

/// Fallback when communication progress has not reached A1 yet (Pre-A1).
const String chatDefaultCefrLevel = 'A1';

/// Talks difficulty CEFR from the communication progress track.
///
/// Uses the earned level on the Talks progress bar. Pre-A1 (`level == null`)
/// and unknown values fall back to [chatDefaultCefrLevel]. Not user-overridable.
String talksCefrFromCommunicationProgress(CefrProgress? progress) {
  final level = progress?.communication.level?.trim();
  if (level != null && chatCefrLevels.contains(level)) return level;
  return chatDefaultCefrLevel;
}
