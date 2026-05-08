import 'package:flutter/material.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';

/// Tap-to-play audio button for a single lemma.
///
/// - **Tap / autoplay**: streams `GET /lemma-audio/{id}` (server lazy-generates
///   TTS on miss). When the lemma had no `audio_path` beforehand, the parent
///   is notified via [onAudioUrlUpdated] so it can backfill state.
/// - **Long-press** (admin only via [enableForceRefreshOnLongPress]): forces
///   `POST /lemma-audio/generate` to regenerate, then plays.
class LemmaAudioPlayer extends StatefulWidget {
  /// The lemma ID
  final int lemmaId;

  /// The current audio path/URL (may be null if audio hasn't been generated yet).
  final String? audioPath;

  /// The lemma term (used for TTS generation on long-press refresh)
  final String? term;

  /// Optional description (used for TTS context on long-press refresh)
  final String? description;

  /// The language code (used for TTS on long-press refresh)
  final String? languageCode;

  /// Callback when audio URL is updated (so parent can backfill `audio_path`)
  final void Function(String audioUrl)? onAudioUrlUpdated;

  /// Callback when audio playback completes
  final VoidCallback? onPlaybackComplete;

  /// The icon size
  final double iconSize;

  /// Whether to disable the button while loading or playing audio.
  ///
  /// When true, taps are ignored and the icon is rendered with reduced opacity
  /// from tap until playback ends (or play fails to start). No spinner is shown.
  final bool disableWhileLoading;

  /// Whether to automatically play audio when the widget is first built
  final bool autoPlay;

  /// When true, always show volume icon even when audio not yet retrieved.
  final bool alwaysShowVolumeIcon;

  /// When true, send [term] as explicit TTS input instead of server default script text.
  final bool useTermOverrideWhenGenerating;

  /// When true, long press bypasses existing audio and forces API regeneration.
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
    this.disableWhileLoading = true,
    this.autoPlay = false,
    this.alwaysShowVolumeIcon = false,
    this.useTermOverrideWhenGenerating = false,
    this.enableForceRefreshOnLongPress = false,
  });

  @override
  State<LemmaAudioPlayer> createState() => _LemmaAudioPlayerState();
}

class _LemmaAudioPlayerState extends State<LemmaAudioPlayer> {
  bool _isLoading = false;
  bool _hasAutoPlayed = false;
  OverlayEntry? _refreshTooltipEntry;
  String _lastTtsInputLabel = 'server pronunciation script';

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
    if (!widget.autoPlay || _hasAutoPlayed) return;
    _hasAutoPlayed = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _playAudio();
    });
  }

  void _clearPlayBusy() {
    if (!mounted || !_isLoading) return;
    setState(() => _isLoading = false);
  }

  Future<void> _playAudio() async {
    if (!mounted) return;
    if (LemmaAudioService.isLemmaCurrentlyPlaying(widget.lemmaId)) return;

    final hadPath = (widget.audioPath ?? '').isNotEmpty;
    if (widget.disableWhileLoading) {
      setState(() => _isLoading = true);
    }

    final ok = await LemmaAudioService.playLemma(
      widget.lemmaId,
      onComplete: widget.onPlaybackComplete,
      onPlaybackStopped: _clearPlayBusy,
    );

    if (!mounted) return;
    if (!ok) {
      _clearPlayBusy();
      if (widget.autoPlay) {
        widget.onPlaybackComplete?.call();
      } else {
        AppSnackbar.showError(context, 'Could not play audio');
      }
      return;
    }
    if (!hadPath) {
      widget.onAudioUrlUpdated
          ?.call(LemmaAudioService.canonicalAudioPathForLemma(widget.lemmaId));
    }
  }

  Future<void> _forceRefreshAudio() async {
    if (!mounted) return;
    if (LemmaAudioService.isLemmaCurrentlyPlaying(widget.lemmaId)) return;

    if (widget.disableWhileLoading) {
      setState(() => _isLoading = true);
    }
    try {
      final result = await LemmaAudioService.generateAudio(
        lemmaId: widget.lemmaId,
        term: widget.term,
        description: widget.description,
        languageCode: widget.languageCode,
        useTermOverride: widget.useTermOverrideWhenGenerating,
      );
      if (!mounted) return;
      if (result['success'] != true) {
        _clearPlayBusy();
        AppSnackbar.showError(
          context,
          result['message'] as String? ?? 'Failed to generate audio',
        );
        return;
      }

      final audioUrl = result['audioUrl'] as String? ??
          LemmaAudioService.canonicalAudioPathForLemma(widget.lemmaId);
      final ttsInputText = (result['ttsInputText'] as String?)?.trim();
      final termOverrideSent = (result['termOverrideSent'] as String?)?.trim();
      _lastTtsInputLabel = (ttsInputText != null && ttsInputText.isNotEmpty)
          ? ttsInputText
          : ((termOverrideSent != null && termOverrideSent.isNotEmpty)
              ? termOverrideSent
              : 'server pronunciation script');
      widget.onAudioUrlUpdated?.call(audioUrl);

      final ok = await LemmaAudioService.playLemma(
        widget.lemmaId,
        onComplete: widget.onPlaybackComplete,
        onPlaybackStopped: _clearPlayBusy,
      );
      if (!mounted) return;
      if (!ok) {
        _clearPlayBusy();
        AppSnackbar.showError(context, 'Could not play audio');
        return;
      }
      _showApiRefreshedTooltip(_lastTtsInputLabel);
    } catch (e) {
      if (!mounted) return;
      _clearPlayBusy();
      AppSnackbar.showError(context, 'Error generating audio: $e');
    }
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
    final hasAudio = (widget.audioPath ?? '').isNotEmpty;
    final showVolumeIcon = hasAudio || widget.alwaysShowVolumeIcon;

    // Also reflect the global playing-lemma so that rebuilds (e.g. parent
    // backfilling `audioPath` mid-playback) cannot re-enable the control while
    // this lemma is still loading or playing.
    return ListenableBuilder(
      listenable: LemmaAudioService.playingLemmaIdNotifier,
      builder: (context, _) {
        final lemmaActive =
            LemmaAudioService.playingLemmaIdNotifier.value == widget.lemmaId;
        final busy = _isLoading || lemmaActive;
        // Dim the icon while audio is loading, generating, or playing.
        final iconAlpha = busy ? 0.35 : 0.7;

        return Tooltip(
          message: widget.enableForceRefreshOnLongPress
              ? '${hasAudio ? 'Play audio' : 'Load and play audio'}\nLong press to refresh from API'
              : (hasAudio ? 'Play audio' : 'Load and play audio'),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: busy ? null : _playAudio,
              onLongPress: (busy || !widget.enableForceRefreshOnLongPress)
                  ? null
                  : _forceRefreshAudio,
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
