import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';

/// Widget for playing lemma audio recordings.
///
/// Handles the flow:
/// - **Tap**: If audio exists in storage → play it; if first time (no audio) → generate via API, then play.
/// - **Long press** (opt-in): Force refresh from API, then play refreshed audio.
class LemmaAudioPlayer extends StatefulWidget {
  /// The lemma ID
  final int lemmaId;
  
  /// The current audio path/URL (may be null if audio hasn't been generated yet)
  final String? audioPath;
  
  /// The lemma term (used for TTS generation if audio doesn't exist)
  final String? term;
  
  /// Optional description (used for TTS context if audio doesn't exist)
  final String? description;
  
  /// The language code (used for TTS generation - helps Google TTS with proper pronunciation)
  final String? languageCode;
  
  /// Callback when audio URL is updated (so parent can refresh lemma data)
  final void Function(String audioUrl)? onAudioUrlUpdated;
  
  /// Callback when audio playback completes
  final VoidCallback? onPlaybackComplete;
  
  /// Callback when audio playback starts
  final VoidCallback? onPlayStart;
  
  /// The icon size
  final double iconSize;
  
  /// Whether to show a loading indicator when generating/playing audio
  final bool showLoadingIndicator;
  
  /// Whether to automatically play audio when the widget is first built
  final bool autoPlay;
  
  /// When true, always show volume icon (Icons.volume_up) even when audio not yet retrieved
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
    this.onPlayStart,
    this.iconSize = 16.0,
    this.showLoadingIndicator = true,
    this.autoPlay = false,
    this.alwaysShowVolumeIcon = false,
    this.useTermOverrideWhenGenerating = false,
    this.enableForceRefreshOnLongPress = false,
  });

  @override
  State<LemmaAudioPlayer> createState() => _LemmaAudioPlayerState();
}

class _LemmaAudioPlayerState extends State<LemmaAudioPlayer> {
  final AudioPlayer _audioPlayer = AudioPlayer();
  bool _isPlayingAudio = false;
  bool _isGeneratingAudio = false;
  String? _generatedAudioPath; // Track generated audio path internally
  bool _hasAutoPlayed = false; // Track if we've already autoplayed for this widget instance
  OverlayEntry? _refreshTooltipEntry;
  String _lastTtsInputLabel = 'server pronunciation script';

  void _stopAndRelease() {
    _audioPlayer.stop();
    LemmaAudioService.releasePlay(widget.lemmaId);
    if (mounted) {
      setState(() => _isPlayingAudio = false);
    }
  }

  @override
  void initState() {
    super.initState();
    LemmaAudioService.registerStopCallback(widget.lemmaId, _stopAndRelease);
    // Auto-play audio if requested (only once per widget instance)
    if (widget.autoPlay && !_hasAutoPlayed) {
      _hasAutoPlayed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _playAudio();
        }
      });
    }
  }

  @override
  void didUpdateWidget(LemmaAudioPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    // If parent updated audioPath, clear internal generated path (parent now has it)
    if (widget.audioPath != null && 
        widget.audioPath!.isNotEmpty && 
        widget.audioPath != oldWidget.audioPath) {
      _generatedAudioPath = null;
    }
    // Auto-play if autoPlay changed from false to true and we haven't autoplayed yet
    // This handles the case when navigating to a new card
    if (widget.autoPlay && !oldWidget.autoPlay && !_hasAutoPlayed) {
      _hasAutoPlayed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _playAudio();
        }
      });
    }
    // Reset autoplay flag if autoPlay becomes false (e.g., when navigating backward)
    if (!widget.autoPlay && oldWidget.autoPlay) {
      _hasAutoPlayed = false;
    }
  }

  @override
  void dispose() {
    _refreshTooltipEntry?.remove();
    _refreshTooltipEntry = null;
    LemmaAudioService.unregisterStopCallback(widget.lemmaId);
    if (_isPlayingAudio) LemmaAudioService.releasePlay(widget.lemmaId);
    _audioPlayer.dispose();
    super.dispose();
  }

  /// Use API endpoint for playback so the server streams the file (works when
  /// static /assets is not reachable, e.g. worker vs web on Railway).
  String _getPlaybackUrl() => LemmaAudioService.getPlaybackUrl(widget.lemmaId);

  Future<void> _playAudio() async {
    // Check if audio already exists (from widget prop or internally generated)
    final audioPath = widget.audioPath ?? _generatedAudioPath;
    if (audioPath != null && audioPath.isNotEmpty) {
      // Audio exists, play via API so storage is found (e.g. Railway)
      await _playExistingAudio();
    } else {
      // No audio, generate it first
      await _generateAndPlayAudio();
    }
  }

  Future<void> _forceRefreshAudio() async {
    final refreshed = await _generateAndPlayAudio();
    if (!mounted || !refreshed) return;
    _showApiRefreshedTooltip(_lastTtsInputLabel);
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
        final left = rawLeft.clamp(8.0, screenWidth - badgeWidth - 8.0).toDouble();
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

  Future<void> _playExistingAudio() async {
    if (!mounted) return;
    if (!LemmaAudioService.tryAcquirePlay(widget.lemmaId)) return; // Dedupe: already playing this lemma
    setState(() {
      _isPlayingAudio = true;
    });

    try {
      final audioUrl = _getPlaybackUrl();
      await _audioPlayer.play(UrlSource(audioUrl, mimeType: LemmaAudioService.lemmaAudioMimeType));
      if (!mounted) return;
      widget.onPlayStart?.call();
      _audioPlayer.onPlayerComplete.listen((_) {
        LemmaAudioService.releasePlay(widget.lemmaId);
        if (mounted) {
          setState(() {
            _isPlayingAudio = false;
          });
          widget.onPlaybackComplete?.call();
        }
      });
    } catch (e) {
      LemmaAudioService.releasePlay(widget.lemmaId);
      if (mounted) {
        setState(() {
          _isPlayingAudio = false;
        });
        AppSnackbar.showError(context, 'Error playing audio: $e');
      }
    }
  }

  Future<bool> _generateAndPlayAudio() async {
    if (!mounted) return false;
    setState(() {
      _isGeneratingAudio = true;
    });

    try {
      final result = await LemmaAudioService.generateAudio(
        lemmaId: widget.lemmaId,
        term: widget.term,
        description: widget.description,
        languageCode: widget.languageCode,
        useTermOverride: widget.useTermOverrideWhenGenerating,
      );

      if (!mounted) return false;
      if (!result['success']) {
        setState(() {
          _isGeneratingAudio = false;
        });
        AppSnackbar.showError(context, result['message'] ?? 'Failed to generate audio');
        return false;
      }

      final audioUrl = result['audioUrl'] as String?;
      final ttsInputText = (result['ttsInputText'] as String?)?.trim();
      final termOverrideSent = (result['termOverrideSent'] as String?)?.trim();
      _lastTtsInputLabel = (ttsInputText != null && ttsInputText.isNotEmpty)
          ? ttsInputText
          : ((termOverrideSent != null && termOverrideSent.isNotEmpty)
                ? termOverrideSent
                : 'server pronunciation script');
      if (audioUrl == null) {
        setState(() {
          _isGeneratingAudio = false;
        });
        AppSnackbar.showError(context, 'Failed to generate audio');
        return false;
      }

      setState(() {
        _generatedAudioPath = audioUrl;
        _isGeneratingAudio = false;
        _isPlayingAudio = true;
      });
      widget.onAudioUrlUpdated?.call(audioUrl);

      if (!LemmaAudioService.tryAcquirePlay(widget.lemmaId)) {
        if (mounted) setState(() => _isPlayingAudio = false);
        return true;
      }
      final playbackUrl = _getPlaybackUrl();
      await _audioPlayer.play(UrlSource(playbackUrl, mimeType: LemmaAudioService.lemmaAudioMimeType));
      if (!mounted) return false;
      widget.onPlayStart?.call();
      _audioPlayer.onPlayerComplete.listen((_) {
        LemmaAudioService.releasePlay(widget.lemmaId);
        if (mounted) {
          setState(() {
            _isPlayingAudio = false;
          });
          widget.onPlaybackComplete?.call();
        }
      });
      return true;
    } catch (e) {
      LemmaAudioService.releasePlay(widget.lemmaId);
      if (mounted) {
        setState(() {
          _isGeneratingAudio = false;
        });
        AppSnackbar.showError(context, 'Error generating audio: $e');
      }
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Only show spinner when generating, not when playing
    final isGenerating = _isGeneratingAudio;
    // Button is disabled when generating or playing
    final isDisabled = _isGeneratingAudio || _isPlayingAudio;
    // Check if audio exists (from widget prop or internally generated)
    final hasAudio = (widget.audioPath != null && widget.audioPath!.isNotEmpty) ||
                     (_generatedAudioPath != null && _generatedAudioPath!.isNotEmpty);
    final showVolumeIcon = hasAudio || widget.alwaysShowVolumeIcon;

    return Tooltip(
      message: widget.enableForceRefreshOnLongPress
          ? '${hasAudio ? 'Play audio' : 'Generate and play audio'}\nLong press to refresh from API'
          : (hasAudio ? 'Play audio' : 'Generate and play audio'),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: isDisabled ? null : _playAudio,
          onLongPress: (isDisabled || !widget.enableForceRefreshOnLongPress)
              ? null
              : _forceRefreshAudio,
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            width: widget.iconSize,
            height: widget.iconSize,
            child: Center(
              child: isGenerating
                  ? SizedBox(
                      width: widget.iconSize,
                      height: widget.iconSize,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                    )
                  : Icon(
                      showVolumeIcon ? Icons.volume_up : Icons.auto_awesome,
                      size: widget.iconSize,
                      color: isDisabled
                          ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.4)
                          : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

