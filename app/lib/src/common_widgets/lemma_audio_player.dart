import 'package:flutter/material.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:provider/provider.dart';

/// Tap-to-play audio button. On tap or autoplay: disables, ensures audio
/// exists (generating via API if `audioPath` is empty), plays, then re-enables.
/// Long-press (when [enableForceRefreshOnLongPress]) re-runs the flow with
/// forced regeneration.
class LemmaAudioPlayer extends StatefulWidget {
  final int lemmaId;
  final String? audioPath;
  final String? term;
  final String? description;
  final String? languageCode;
  final void Function(String audioUrl)? onAudioUrlUpdated;
  final VoidCallback? onPlaybackComplete;
  final double iconSize;
  final bool autoPlay;
  final bool alwaysShowVolumeIcon;
  final bool useTermOverrideWhenGenerating;
  final bool enableForceRefreshOnLongPress;

  const LemmaAudioPlayer({
    super.key,
    required this.lemmaId,
    this.audioPath,
    this.term,
    this.description,
    this.languageCode,
    this.onAudioUrlUpdated,
    this.onPlaybackComplete,
    this.iconSize = 16.0,
    this.autoPlay = false,
    this.alwaysShowVolumeIcon = false,
    this.useTermOverrideWhenGenerating = false,
    this.enableForceRefreshOnLongPress = false,
  });

  @override
  State<LemmaAudioPlayer> createState() => _LemmaAudioPlayerState();
}

class _LemmaAudioPlayerState extends State<LemmaAudioPlayer> {
  bool _isBusy = false;
  bool _hasAutoPlayed = false;
  OverlayEntry? _refreshTooltipEntry;

  @override
  void initState() {
    super.initState();
    _maybeAutoPlay();
  }

  @override
  void didUpdateWidget(LemmaAudioPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.autoPlay && !oldWidget.autoPlay) {
      _hasAutoPlayed = false;
      _maybeAutoPlay();
    }
    if (!widget.autoPlay && oldWidget.autoPlay) {
      _hasAutoPlayed = false;
    }
  }

  @override
  void dispose() {
    _refreshTooltipEntry?.remove();
    _refreshTooltipEntry = null;
    super.dispose();
  }

  void _maybeAutoPlay() {
    if (!widget.autoPlay || _hasAutoPlayed || _isBusy) return;
    _hasAutoPlayed = true;
    // Mark busy synchronously so the first frame draws the disabled state —
    // skipping `setState` and the post-frame indirection avoids a 1-frame
    // "enabled flicker" before the autoplay handler kicks in.
    _isBusy = true;
    _runPlay();
  }

  Future<void> _play({bool forceGenerate = false}) async {
    if (!mounted || _isBusy) return;
    setState(() => _isBusy = true);
    await _runPlay(forceGenerate: forceGenerate);
  }

  Future<void> _runPlay({bool forceGenerate = false}) async {
    try {
      final generated = await LemmaAudioService.playLemma(
        lemmaId: widget.lemmaId,
        audioPath: widget.audioPath,
        term: widget.term,
        description: widget.description,
        languageCode: widget.languageCode,
        useTermOverride: widget.useTermOverrideWhenGenerating,
        forceRegenerate: forceGenerate,
        onAudioBackfilled: widget.onAudioUrlUpdated,
      );
      if (!mounted) return;
      if (forceGenerate && generated != null) {
        _showApiRefreshedTooltip(_ttsInputLabel(generated));
      }
      widget.onPlaybackComplete?.call();
    } catch (_) {
      if (!mounted) return;
      if (widget.autoPlay) {
        widget.onPlaybackComplete?.call();
      } else {
        AppSnackbar.showError(
          context,
          forceGenerate ? 'Failed to generate audio' : 'Could not play audio',
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  static String _ttsInputLabel(GeneratedAudio g) {
    final input = g.ttsInputText?.trim();
    if (input != null && input.isNotEmpty) return input;
    final override = g.termOverrideSent?.trim();
    if (override != null && override.isNotEmpty) return override;
    return 'server pronunciation script';
  }

  void _showApiRefreshedTooltip(String ttsInputLabel) {
    final overlay = Overlay.of(context);
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.attached) return;

    _refreshTooltipEntry?.remove();
    final globalOffset = renderObject.localToGlobal(Offset.zero);
    final size = renderObject.size;
    const badgeWidth = 250.0;
    _refreshTooltipEntry = OverlayEntry(
      builder: (ctx) {
        final screenWidth = MediaQuery.of(ctx).size.width;
        final rawLeft = globalOffset.dx + (size.width / 2) - (badgeWidth / 2);
        final left =
            rawLeft.clamp(8.0, screenWidth - badgeWidth - 8.0).toDouble();
        return Positioned(
          left: left,
          top: globalOffset.dy - 52,
          child: IgnorePointer(
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: badgeWidth,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Theme.of(ctx).colorScheme.inverseSurface,
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black26,
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  'Refreshed with API\nTTS input: $ttsInputLabel',
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                        color: Theme.of(ctx).colorScheme.onInverseSurface,
                        fontSize: 11,
                      ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
        );
      },
    );
    final entry = _refreshTooltipEntry!;
    overlay.insert(entry);
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (!mounted) return;
      if (_refreshTooltipEntry == entry) {
        entry.remove();
        _refreshTooltipEntry = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final languageCode = widget.languageCode?.trim().toLowerCase();
    if (languageCode != null && languageCode.isNotEmpty) {
      final languagesProvider = context.watch<LanguagesProvider>();
      if (!languagesProvider.hasTts(languageCode)) {
        return const SizedBox.shrink();
      }
    }

    final hasAudio = (widget.audioPath ?? '').isNotEmpty;
    final showVolumeIcon = hasAudio || widget.alwaysShowVolumeIcon;

    // Reflect the global active lemma so rebuilds (e.g. parent backfilling
    // `audioPath` mid-flight) cannot re-enable the button while this lemma is
    // still loading or playing.
    return ListenableBuilder(
      listenable: LemmaAudioService.playingLemmaIdNotifier,
      builder: (context, _) {
        final lemmaActive =
            LemmaAudioService.playingLemmaIdNotifier.value == widget.lemmaId;
        final busy = _isBusy || lemmaActive;
        final iconAlpha = busy ? 0.35 : 0.7;

        return Tooltip(
          message: widget.enableForceRefreshOnLongPress
              ? '${hasAudio ? 'Play audio' : 'Load and play audio'}\nLong press to refresh from API'
              : (hasAudio ? 'Play audio' : 'Load and play audio'),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: busy ? null : _play,
              onLongPress: (busy || !widget.enableForceRefreshOnLongPress)
                  ? null
                  : () => _play(forceGenerate: true),
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                width: widget.iconSize,
                height: widget.iconSize,
                child: Center(
                  child: Icon(
                    showVolumeIcon ? Icons.volume_up : Icons.auto_awesome,
                    size: widget.iconSize,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: iconAlpha),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
