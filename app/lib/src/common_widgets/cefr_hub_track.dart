import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/cefr_progress_track_card.dart';
import 'package:archipelago/src/common_widgets/screen_title_text.dart';
import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/cefr_progress_provider.dart';

/// Hub AppBar title: screen name, brand word, and the skill level badge.
///
/// The badge sits inline after the title. If the bar is tight, the title and
/// badge scale down together so they stay between the logo and the language
/// picker.
class HubAppBarTitle extends StatelessWidget {
  const HubAppBarTitle({
    super.key,
    required this.title,
    required this.brand,
    required this.kind,
  });

  final String title;
  final String brand;
  final CefrTrackKind kind;

  static const _gap = 8.0;

  @override
  Widget build(BuildContext context) {
    final language =
        context.watch<AuthProvider>().currentUser?.langLearning?.trim() ?? '';
    final provider = context.watch<CefrProgressProvider>();
    final progress = provider.progress;
    final showBadge = progress != null || provider.isLoading;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ScreenTitleText(
            title: title,
            brand: brand,
            onDark: true,
          ),
          if (showBadge) ...[
            const SizedBox(width: _gap),
            CefrHubTrack(
              key: ValueKey<String>('${kind.name}|$language'),
              kind: kind,
              onDark: true,
            ),
          ],
        ],
      ),
    );
  }
}

/// The single track a hub owns (Cards → vocabulary, Course → theory,
/// Talks → communication), wired to [CefrProgressProvider].
///
/// Renders nothing until there is something to show, so hubs stay unchanged for
/// signed-out users or when the tracks cannot be loaded.
class CefrHubTrack extends StatefulWidget {
  const CefrHubTrack({
    super.key,
    required this.kind,
    this.onDark = false,
  });

  final CefrTrackKind kind;
  final bool onDark;

  @override
  State<CefrHubTrack> createState() => _CefrHubTrackState();
}

class _CefrHubTrackState extends State<CefrHubTrack> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  @override
  void didUpdateWidget(covariant CefrHubTrack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.kind != widget.kind) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
    }
  }

  void _refresh() {
    if (!mounted) return;
    // Opening a hub is the moment its counts matter, and Talks rebuilds this
    // on every return from a conversation, so re-fetch rather than reuse.
    unawaited(refreshCefrProgress(context));
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final provider = context.watch<CefrProgressProvider>();
    final progress = provider.progress;
    if (progress == null) {
      if (!provider.isLoading) return const SizedBox.shrink();
      return CefrSkillLevelBadge(
        track: CefrTrackProgress.empty(widget.kind),
        isLoading: true,
        onDark: widget.onDark,
      );
    }
    return CefrSkillLevelBadge(
      track: progress.track(widget.kind),
      onDark: widget.onDark,
    );
  }
}
