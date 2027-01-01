part of 'learn_controller.dart';

/// Whose packs: the user (again after "Delete my data") and the language pair.
typedef _PackPlace = ({(int, int) user, String native, String learning});

const _cardModes = ['learned', 'new', 'practice'];

/// The lesson packs kept on the device ([LessonPack]): every lesson of the hub starts from one.
extension LearnControllerPacks on LearnController {
  _PackPlace? _packPlace() {
    final user = _authProvider.currentUser;
    final key = _authProvider.userDataKey;
    final learning = user?.langLearning;
    if (user == null || key == null || learning == null || learning.isEmpty) return null;
    return (user: key, native: user.langNative, learning: learning);
  }

  /// The filters in use: a pack fetched for others is not offered.
  String _packScope() {
    String csv<T extends Comparable<dynamic>>(Iterable<T> values) => (values.toList()..sort()).join(',');
    return [
      _searchQuery.trim(),
      csv(getEffectiveTopicIds()),
      _filterController.showLemmasWithoutTopic ? '1' : '0',
      getEffectiveHasImages()?.toString() ?? '',
      getEffectiveHasAudio()?.toString() ?? '',
      getEffectiveIsComplete()?.toString() ?? '',
      getEffectiveLeitnerBinsForUser() ?? '',
      csv(getEffectiveLearningScriptCodes() ?? const <String>[]),
      getEffectiveWordTypes() ?? '',
      getEffectiveCardKinds(),
    ].join('|');
  }

  /// Reads the three packs of the current user, subject and language pair from the device; once
  /// for each: from then on the ones in memory are the newest.
  Future<void> loadPacks() {
    final place = _packPlace();
    if (place == _packsPlace) return _packsLoaded;
    _packsPlace = place;
    _packs.clear();
    _searchPack = null;
    return _packsLoaded = _readPacks(place);
  }

  Future<void> _readPacks(_PackPlace? place) async {
    if (place == null) return;
    for (final cardMode in _cardModes) {
      final pack = await LessonPackStore.read(
        userId: place.user.$1,
        kind: kind,
        cardMode: cardMode,
        native: place.native,
        learning: place.learning,
      );
      if (place != _packsPlace) return;
      if (pack != null) _packs[cardMode] = pack;
    }
  }

  /// [pack] is the one of its mode from now on, also on the device.
  void _keepPack(LessonPack pack) {
    _packs[pack.cardMode] = pack;
    final place = _packsPlace;
    if (place == null) return;
    unawaited(LessonPackStore.write(
      userId: place.user.$1,
      kind: kind,
      native: place.native,
      learning: place.learning,
      pack: pack,
    ));
  }

  bool get _isSearching => _searchQuery.trim().isNotEmpty;

  /// The [cardMode] pack lessons start from: during a search its own, never a kept one.
  LessonPack? _packOf(String cardMode) {
    if (!_isSearching) return _packs[cardMode];
    return _searchPack?.cardMode == cardMode ? _searchPack : null;
  }

  /// [pack] is what [_packOf] answers from now on.
  void _setPack(LessonPack pack) => _isSearching ? _searchPack = pack : _keepPack(pack);

  /// The [cardMode] pack, when it was fetched for the filters in use (or [filtersUnknown]).
  LessonPack? _packInUse(String cardMode) {
    final pack = _packOf(cardMode);
    return filtersUnknown || pack?.scope == _packScope() ? pack : null;
  }

  /// How many cards the lessons of the [cardMode] pack have: 0 when no lesson can start from it.
  int keptCards(String cardMode) =>
      _packInUse(cardMode)?.lessons.fold<int>(0, (sum, lesson) => sum + lesson.concepts.length) ?? 0;

  /// The due cards left by the Review pack, once a lesson of it was done: bins loaded before that
  /// still count its cards. Null: none was.
  int? get keptDueCards {
    final pack = _packInUse('learned');
    return pack != null && pack.usedCards > 0 ? pack.dueCardsLeft : null;
  }

  /// Puts the next lesson of [pack] on the hub (none left: its counts only). True when there is
  /// something to start. A pack whose exercises cannot be read is dropped: no pack.
  bool _putOnHub(LessonPack pack) {
    final cardMode = pack.cardMode;
    final lesson = pack.next();
    final LoadedWorkout workout;
    try {
      workout = LoadedWorkout.fromResponse(
        pack.counts,
        concepts: lesson?.concepts ?? const [],
        exercises: LearnControllerAudioHelper.playable(lesson?.exercises, audible: _deviceAudible),
      );
    } catch (_) {
      _isSearching ? _searchPack = null : _packs.remove(cardMode);
      return false;
    }
    _hubLesson = lesson;
    _stateController.setCardMode(cardMode);
    _stateController.setCardsToLearn(LessonPackSize.of(cardMode).lesson);
    _stateController.setConcepts(workout.concepts);
    _stateController.setExercises(workout.exercises);
    _stateController.setNativeLanguage(workout.nativeLanguage);
    _stateController.setCountsFrom(workout);
    _stateController.setActiveLessonScenario(switch (cardMode) {
      'new' => LessonScenario.newCards,
      'practice' => LessonScenario.practiceCards,
      _ => LessonScenario.reviewCards,
    });
    _stateController.setErrorMessage(null);
    _stateController.resetLessonState();
    _lessonController.clearPerformance();
    return workout.exercises.isNotEmpty;
  }

  /// Reads the device's volume when the [cardMode] pack has a lesson to leave listening
  /// exercises out of.
  Future<void> _checkVolume(String cardMode) async {
    if (_packInUse(cardMode)?.hasLesson ?? false) {
      _deviceAudible = await LearnControllerAudioHelper.hasAudibleDeviceVolume();
    }
  }

  /// The hub at rest shows the Review pack: its counts, and its next lesson with the audio on
  /// its way. Not under a lesson or its report.
  Future<void> _showReviewOnHub() async {
    await _checkVolume('learned');
    final pack = _packInUse('learned');
    if (_disposed || pack == null || _stateController.lessonInProgress) return;
    if (!_putOnHub(pack)) return;
    LearnControllerAudioHelper.prefetchLessonAudioFrom(
      exercises: _stateController.exercises,
      fromIndex: 0,
      onBackfill: backfillLemmaAudioInLesson,
    );
  }

  /// No [cardMode] lesson starts: a language switch made without a connection waits to be sent
  /// ([newAndReviewWait]), or was and the pack is still the one from before it.
  bool isHeldBack(String cardMode) =>
      cardMode != 'practice' && (newAndReviewWait || (_packInUse(cardMode)?.heldBack ?? false));

  /// True when the [cardMode] pack has a lesson for the filters in use; puts it on the hub.
  /// False, and nothing changed, under a running lesson or its report.
  bool canStartLessonFromCurrentWorkout(String cardMode) {
    if (isHeldBack(cardMode)) return false;
    final pack = _packInUse(cardMode);
    if (pack == null || !pack.hasLesson || _stateController.lessonInProgress) return false;
    return _putOnHub(pack);
  }

  /// Puts the [cardMode] pack's lesson on the hub; without one, a lesson fetched on its own, so
  /// the start does not wait for a whole pack (the next top-up fetches that). True when it is
  /// there, so a lesson may start from it.
  Future<bool> generateWorkout(String cardMode) async {
    if (_stateController.lessonInProgress || isHeldBack(cardMode)) return false;
    if (_packPlace() == null) {
      _stateController.setNoLearningLanguageError();
      return false;
    }
    _stateController.setErrorMessage(null);

    Future<bool> offer() async {
      await _checkVolume(cardMode);
      return canStartLessonFromCurrentWorkout(cardMode);
    }

    await loadPacks();
    if (await offer()) return true;

    final place = _packPlace();
    if (place == null) return false; // signed out meanwhile
    final scope = _packScope();
    final before = _packOf(cardMode);
    _stateController.setRefreshing(true);
    try {
      if (await _outboxSent() && place == _packPlace()) {
        await _fetchPack(place, scope, cardMode, cards: LessonPackSize.of(cardMode).lesson);
      }
    } finally {
      _stateController.setRefreshing(false);
    }
    if (await offer()) return true;
    // Nothing new came for what was asked: the fetch failed.
    final sameAsk = place == _packPlace() && scope == _packScope();
    if (sameAsk && identical(before, _packOf(cardMode)) && !_stateController.lessonInProgress) {
      _stateController.setErrorMessage('Failed to load new cards');
    }
    return false;
  }

  /// [LessonService.mayFetch] for the signed-in user; a no is remembered ([_topUpHeldBack]).
  Future<bool> _outboxSent() async {
    final user = _authProvider.currentUser;
    if (user == null) return false;
    _outboxChecks++;
    try {
      final sent = await LessonService.mayFetch(user.id);
      if (!sent && user.id == _authProvider.currentUser?.id) _topUpHeldBack = true;
      return sent;
    } finally {
      _outboxChecks--;
    }
  }

  /// Fetches the packs of [cardModes] that need it ([force]: all of them, and one that cannot be
  /// fetched now is out of date until it is), one after another: a burst of lessons to make would
  /// hold up the API. Nothing while a lesson waits to be sent,
  /// before the filters are in ([filtersReady]), or during a search: the kept packs are not for
  /// it. The Review pack then shows on the hub. When lessons held back an earlier top-up, the
  /// modes not looked after here follow.
  Future<void> topUpPacks({
    Iterable<String> cardModes = _cardModes,
    bool force = false,
  }) async {
    final asked = ++_topUpsAsked;
    final held = {..._cardModes};
    var sent = false;
    for (final cardMode in cardModes) {
      // A fetch that ran before this was asked may miss what it was asked for: look after it.
      final running = _fetchesInFlight[(_packPlace(), _packScope(), cardMode, null)];
      if (running != null && running.asked < asked) await running.done;

      sent = await _outboxSent(); // again for each mode: a lesson may have ended meanwhile
      await loadPacks();
      final place = _packPlace();
      if (place == null || _disposed || !filtersReady || _isSearching) return;
      final scope = _packScope();
      if (sent) held.remove(cardMode);
      if (force) _markOutdated(cardMode);
      final pack = _packs[cardMode];
      final needed = pack == null || pack.needsTopUp(scope: scope, now: DateTime.now());
      if (sent && needed && !_isOnScreen(cardMode)) {
        await _fetchPack(place, scope, cardMode);
      }
      if (cardMode == 'learned') await _showReviewOnHub();
    }
    if (!_topUpHeldBack || !sent) return; // none, or it still is
    _topUpHeldBack = false;
    if (held.isNotEmpty) await topUpPacks(cardModes: held);
  }

  /// Fetches the packs whose lessons are held back ([isHeldBack]), whatever is due, and with
  /// [cardsDue] the Review pack when it needs it.
  Future<void> topUpHeldBackPacks({bool cardsDue = false}) => topUpPacks(cardModes: [
        for (final cardMode in _cardModes)
          if (isHeldBack(cardMode) || (cardsDue && cardMode == 'learned')) cardMode,
      ]);

  /// The user made, changed or deleted cards: the next top-up replaces the packs, which
  /// may have those cards. Until then their lessons can still be started. Nothing is fetched here; the total of
  /// the filter sheet is asked for again when that opens.
  Future<void> markCardsChanged() async {
    _accessibleCardCount = null;
    await loadPacks();
    _cardModes.forEach(_markOutdated);
  }

  /// One that is already is replaced too, in memory only: a fetch that runs now may have missed
  /// why, and then leaves it alone.
  void _markOutdated(String cardMode) {
    final pack = _packs[cardMode];
    if (pack == null) return;
    pack.partial ? _packs[cardMode] = pack.outdated() : _keepPack(pack.outdated());
  }

  /// A lesson of [cardMode], or its report, is on screen.
  bool _isOnScreen(String cardMode) =>
      _stateController.lessonInProgress && _stateController.cardMode == cardMode;

  /// Fetches and keeps a [cardMode] pack, whole or of [cards] cards; joins the same fetch when
  /// it runs already.
  Future<void> _fetchPack(_PackPlace place, String scope, String cardMode, {int? cards}) {
    final key = (place, scope, cardMode, cards);
    final running = _fetchesInFlight[key];
    if (running != null) return running.done;
    final done = _fetchAndKeepPack(place, scope, cardMode, cards).whenComplete(() {
      _fetchesInFlight.remove(key);
    });
    _fetchesInFlight[key] = (asked: _topUpsAsked, done: done);
    return done;
  }

  Future<void> _fetchAndKeepPack(_PackPlace place, String scope, String cardMode, int? cards) async {
    final old = _packOf(cardMode);
    final fetched = await LessonPackService.fetch(
      cardMode: cardMode,
      scope: scope,
      request: _requestPackCards,
      cards: cards,
    );
    if (fetched == null || place != _packPlace() || scope != _packScope()) return;
    // A lesson of the old pack was started meanwhile: the new one has its cards again.
    final now = _packOf(cardMode);
    if (_isOnScreen(cardMode) || (now != null && !identical(now, old))) return;
    // Cut short, it does not take the place of more lessons for the same filters (a pool of
    // Practice is cut in lessons too); the next top-up tries again.
    if (fetched.partial && now?.scope == scope && !now!.heldBack && now.lessons.length > fetched.lessons.length) {
      return _markOutdated(cardMode);
    }
    _setPack(fetched);
    if (now?.heldBack ?? false) _notify(); // its lessons may start: the hub shows that
    // A kept pack is for use without a connection: so are its audio and images. Not awaited: a
    // lesson start waits on this fetch.
    if (!_isSearching) {
      unawaited(LearnControllerAudioHelper.keepPackAudio(fetched));
      unawaited(_keepPackImages(fetched));
    }
  }

  /// Puts the image of every card of [pack] on the device, one after another.
  Future<void> _keepPackImages(LessonPack pack) async {
    for (final lesson in pack.lessons) {
      for (final concept in lesson.concepts) {
        if (concept['image_url'] case final String url) await ConceptImageCache.keep(url);
      }
    }
  }

  /// The cards of a pack, for the filters in use.
  Future<Map<String, dynamic>> _requestPackCards({required String cardMode, required int maxN}) {
    final user = _authProvider.currentUser!;
    final search = _searchQuery.trim();
    return LearnService.getNewCards(
      userId: user.id,
      language: user.langLearning!,
      nativeLanguage: user.langNative,
      maxN: maxN,
      search: search.isEmpty ? null : search,
      topicIds: getEffectiveTopicIds(),
      includeWithoutTopic: _filterController.showLemmasWithoutTopic,
      hasImages: getEffectiveHasImages(),
      hasAudio: getEffectiveHasAudio(),
      isComplete: getEffectiveIsComplete(),
      includeWithUserLemma: cardMode != 'new',
      includeWithoutUserLemma: cardMode == 'new',
      leitnerBins: getEffectiveLeitnerBinsForUser(),
      learningScriptCodes: getEffectiveLearningScriptCodes(),
      cardKinds: getEffectiveCardKinds(),
      wordTypes: getEffectiveWordTypes(),
      cardMode: cardMode,
    );
  }

  /// The lesson on screen has an answer, safe in the outbox: a Review or New lesson leaves its
  /// pack, so it is not offered again, also not after the app was closed. Practice stays. A lesson
  /// from outside the kept packs takes its answered cards out of them.
  void _useUpHubLesson() {
    final cardMode = _stateController.cardMode;
    if (cardMode != 'practice' && (_hubLesson == null || _isSearching)) _dropAnsweredCards(cardMode);
    if (_hubLesson == null) return;
    final pack = _packOf(cardMode);
    if (pack == null || !pack.hasLesson || !identical(pack.lessons.first, _hubLesson)) return;
    _setPack(pack.afterLessonUsed());
  }

  /// Takes the cards answered in the lesson on screen out of the kept [cardMode] pack, so they
  /// are not offered and counted a second time.
  void _dropAnsweredCards(String cardMode) {
    final pack = _packs[cardMode];
    if (pack == null) return;
    var left = pack;
    for (final answer in _lessonController.exercisePerformances) {
      final cardId = answer.conceptId;
      if (cardId is! int || LessonService.exercisesPayload([answer]).isEmpty) continue;
      left = left.withoutCard(cardId, used: cardMode == 'learned');
    }
    if (!identical(left, pack)) _keepPack(left);
  }
}
