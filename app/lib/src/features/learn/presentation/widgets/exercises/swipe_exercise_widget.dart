import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_flashcard_face_mode.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';

class SwipeExerciseWidget extends StatefulWidget {
  final Exercise exercise;
  final String? nativeLanguage;
  final String? learningLanguage;
  final VoidCallback onComplete;
  final Function(Exercise exercise)? onExerciseStart;
  final Function(
    Exercise exercise,
    ExerciseOutcome outcome, {
    int? hintCount,
    String? failureReason,
  })? onExerciseComplete;

  const SwipeExerciseWidget({
    super.key,
    required this.exercise,
    this.nativeLanguage,
    this.learningLanguage,
    required this.onComplete,
    this.onExerciseStart,
    this.onExerciseComplete,
  });

  @override
  State<SwipeExerciseWidget> createState() => _SwipeExerciseWidgetState();
}

class _SwipeExerciseWidgetState extends State<SwipeExerciseWidget>
    with SingleTickerProviderStateMixin {
  static const double _dismissThreshold = 110;
  static const double _maxTilt = 0.22;

  late final AnimationController _controller;
  Animation<Offset>? _offsetAnimation;
  Animation<double>? _rotationAnimation;
  Offset _dragOffset = Offset.zero;
  double _rotation = 0;
  bool _started = false;
  bool _locked = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..addListener(() {
        if (!mounted) return;
        if (_offsetAnimation != null && _rotationAnimation != null) {
          setState(() {
            _dragOffset = _offsetAnimation!.value;
            _rotation = _rotationAnimation!.value;
          });
        }
      });
    _markStarted();
  }

  @override
  void didUpdateWidget(covariant SwipeExerciseWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.exercise.id != widget.exercise.id) {
      _started = false;
      _locked = false;
      _dragOffset = Offset.zero;
      _rotation = 0;
      _markStarted();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _markStarted() {
    if (_started) return;
    _started = true;
    widget.onExerciseStart?.call(widget.exercise);
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (_locked) return;
    final nextOffset = _dragOffset + Offset(details.delta.dx, 0);
    final tilt = (nextOffset.dx / 380).clamp(-1.0, 1.0) * _maxTilt;
    setState(() {
      _dragOffset = nextOffset;
      _rotation = tilt;
    });
  }

  Future<void> _animateBackToCenter() async {
    final beginOffset = _dragOffset;
    final beginRotation = _rotation;
    _offsetAnimation =
        Tween<Offset>(begin: beginOffset, end: Offset.zero).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
    _rotationAnimation = Tween<double>(begin: beginRotation, end: 0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
    await _controller.forward(from: 0);
  }

  Future<void> _dismiss({
    required bool success,
    required double cardWidth,
  }) async {
    _locked = true;
    final targetDx = success ? cardWidth * 1.4 : -cardWidth * 1.4;
    _offsetAnimation = Tween<Offset>(
      begin: _dragOffset,
      end: Offset(targetDx, 0),
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInCubic));
    _rotationAnimation = Tween<double>(
      begin: _rotation,
      end: success ? _maxTilt : -_maxTilt,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInCubic));
    await _controller.forward(from: 0);
    if (!mounted) return;
    widget.onExerciseComplete?.call(
      widget.exercise,
      success ? ExerciseOutcome.succeeded : ExerciseOutcome.failed,
    );
    widget.onComplete();
  }

  void _onPanEnd(DragEndDetails details, double cardWidth) {
    if (_locked) return;
    final velocityX = details.velocity.pixelsPerSecond.dx;
    final shouldSwipeRight =
        _dragOffset.dx > _dismissThreshold || velocityX > 700;
    final shouldSwipeLeft =
        _dragOffset.dx < -_dismissThreshold || velocityX < -700;
    if (shouldSwipeRight) {
      _dismiss(success: true, cardWidth: cardWidth);
      return;
    }
    if (shouldSwipeLeft) {
      _dismiss(success: false, cardWidth: cardWidth);
      return;
    }
    _animateBackToCenter();
  }

  static void _addLanguageCode(List<String> out, String? raw) {
    final n = raw?.trim().toLowerCase();
    if (n == null || n.isEmpty) return;
    if (!out.contains(n)) out.add(n);
  }

  List<String> _languagesToShow(PairedDictionaryItem item) {
    final out = <String>[];
    // testing mode expects [learning, native] so front=native reproduction, back=learning immersion.
    _addLanguageCode(out, widget.learningLanguage);
    _addLanguageCode(out, widget.nativeLanguage);
    for (final card in item.cards) {
      _addLanguageCode(out, card.languageCode);
    }
    return out;
  }

  Map<String, bool> _languageVisibility(List<String> codes) =>
      {for (final c in codes) c: true};

  @override
  Widget build(BuildContext context) {
    final item =
        PairedDictionaryItem.tryFromWorkoutConcept(widget.exercise.concept);
    if (item == null) {
      return const Center(child: Text('Invalid concept data'));
    }
    final languagesToShow = _languagesToShow(item);
    if (languagesToShow.length < 2) {
      return const Center(child: Text('Invalid concept data'));
    }
    final languages =
        Provider.of<LanguagesProvider>(context, listen: false).languages;
    final languagesWithGender = languages
        .where((l) => l.hasGender)
        .map((l) => l.code.toLowerCase())
        .toSet();
    final languagesWithMultipleArticles = languages
        .where((l) => l.hasMultipleArticles)
        .map((l) => l.code.toLowerCase())
        .toSet();

    final confidence =
        (_dragOffset.dx.abs() / _dismissThreshold).clamp(0.0, 1.0);
    final showRight = _dragOffset.dx > 8;
    final showLeft = _dragOffset.dx < -8;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return Stack(
          alignment: Alignment.topCenter,
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 90),
                  opacity: confidence > 0.02 ? confidence * 0.95 : 0,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: showRight
                            ? [
                                Colors.transparent,
                                Colors.green.shade400.withValues(alpha: 0.08),
                                Colors.green.shade500.withValues(alpha: 0.22),
                              ]
                            : showLeft
                                ? [
                                    Theme.of(context)
                                        .colorScheme
                                        .error
                                        .withValues(alpha: 0.22),
                                    Theme.of(context)
                                        .colorScheme
                                        .error
                                        .withValues(alpha: 0.08),
                                    Colors.transparent,
                                  ]
                                : [
                                    Colors.transparent,
                                    Colors.transparent,
                                    Colors.transparent,
                                  ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
              child: Stack(
                alignment: Alignment.topCenter,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onHorizontalDragUpdate: _onPanUpdate,
                    onHorizontalDragEnd: (details) => _onPanEnd(details, width),
                    child: Transform.translate(
                      offset: _dragOffset,
                      child: Transform.rotate(
                        angle: _rotation,
                        child: DictionaryItemWidget(
                          key: ValueKey('swipe_${widget.exercise.id}'),
                          item: item,
                          sourceLanguageCode: widget.nativeLanguage,
                          targetLanguageCode: widget.learningLanguage,
                          languagesWithGender: languagesWithGender,
                          languagesWithMultipleArticles:
                              languagesWithMultipleArticles,
                          languageVisibility:
                              _languageVisibility(languagesToShow),
                          languagesToShow: languagesToShow,
                          allItems: [item],
                          showTopicIconsInCenteredMetadata: true,
                          showLongPressActions: false,
                          showActionButtons: false,
                          editEnabled: false,
                          editDisabledMessage: '',
                          onEditPressed: () {},
                          learnEnabled: false,
                          learnDisabledMessage: '',
                          onLearnPressed: () {},
                          reportEnabled: false,
                          reportDisabledMessage: '',
                          onReportPressed: () {},
                          useHubScrollableFaces: true,
                          flashcardFacePair: DictionaryFlashcardFacePair.testing,
                          autoPlayImmersionFaceAudio: true,
                          enableHorizontalFlipDrag: false,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
