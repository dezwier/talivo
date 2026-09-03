import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/cefr_progress_track_card.dart';
import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';
import 'package:archipelago/src/features/shared/providers/cefr_progress_provider.dart';

/// The single track a hub owns (Cards → vocabulary, Course → theory,
/// Talks → communication), wired to [CefrProgressProvider].
///
/// Renders nothing until there is something to show, so hubs stay unchanged for
/// signed-out users or when the tracks cannot be loaded.
class CefrHubTrack extends StatefulWidget {
  const CefrHubTrack({super.key, required this.kind});

  final CefrTrackKind kind;

  @override
  State<CefrHubTrack> createState() => _CefrHubTrackState();
}

class _CefrHubTrackState extends State<CefrHubTrack> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Opening a hub is the moment its counts matter, and Talks rebuilds this
      // on every return from a conversation, so re-fetch rather than reuse.
      context.read<CefrProgressProvider>().refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CefrProgressProvider>();
    final progress = provider.progress;
    if (progress == null) {
      if (!provider.isLoading) return const SizedBox.shrink();
      return CefrProgressTrackCard(
        track: CefrTrackProgress.empty(widget.kind),
        isLoading: true,
        compact: true,
      );
    }
    return CefrProgressTrackCard(
      track: progress.track(widget.kind),
      compact: true,
    );
  }
}
