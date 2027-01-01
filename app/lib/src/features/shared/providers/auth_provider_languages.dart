part of 'auth_provider.dart';

/// The language pair of the account, which changes on the device when the API cannot be reached
/// and is sent later. One request about it at a time, so the change made last is the last to
/// arrive.
extension AuthProviderLanguages on AuthProvider {
  Future<Map<String, dynamic>> updateUserLanguages(
    String? langNative,
    String? langLearning,
  ) async {
    final userId = _currentUser?.id;
    // Do not flip global [_isLoading] — language switches already freeze Cards/Learn
    // and a global spinner churns unrelated listeners for the whole PATCH.
    try {
      return await _oneLanguageRequest(() => _changeLanguages(userId, langNative, langLearning));
    } catch (e) {
      return {
        'success': false,
        'message': 'Error updating languages: ${e.toString()}',
      };
    }
  }

  /// For [userId] alone: who signed out while this waited for another request changes nothing.
  Future<Map<String, dynamic>> _changeLanguages(int? userId, String? langNative, String? langLearning) async {
    final user = _currentUser;
    if (user == null || user.id != userId) return _noUser;
    final native = langNative ?? user.langNative;
    final learning = langLearning ?? user.langLearning;
    try {
      // While a change waits the API has another pair: then it gets the whole one.
      final result = await AuthProfileApi.updateUserLanguages(
        user.id,
        languageChangeWaiting ? native : langNative,
        languageChangeWaiting ? learning : langLearning,
      );
      if (result['success'] == true && _currentUser?.id == user.id) {
        await _takeServerPair(result['user'] as User);
      }
      return result;
    } on NetworkException catch (e) {
      // A first pair (onboarding) is for the API to take.
      if (_currentUser?.id != user.id || user.needsLanguageSetup) {
        return {
          'success': false,
          'message': e.message,
        };
      }
      return _changeLanguagesOnDevice(user, native, learning);
    }
  }

  /// The pair is [native]-[learning] on the device from now on, and waits to be sent, unless the
  /// API has that pair.
  Future<Map<String, dynamic>> _changeLanguagesOnDevice(User user, String native, String? learning) async {
    final waiting = _languageChange;
    final change = (
      native: native,
      learning: learning,
      serverNative: waiting == null ? user.langNative : waiting.serverNative,
      serverLearning: waiting == null ? user.langLearning : waiting.serverLearning,
    );
    final isServers = native == change.serverNative && learning == change.serverLearning;
    // Kept before anyone is told: who then asks whether a change waits reads it from the device.
    if (isServers) {
      await LanguageChangeStore.clear(user.id);
    } else {
      await _holdBackKept(user.id, native, learning);
      await LanguageChangeStore.write(
        user.id,
        native: change.native,
        learning: change.learning,
        serverNative: change.serverNative,
        serverLearning: change.serverLearning,
      );
    }
    if (_currentUser?.id != user.id) {
      await LanguageChangeStore.clear(user.id); // signed out meanwhile
      return _noUser;
    }
    final changed = _currentUser!.withLanguages(langNative: native, langLearning: learning);
    _mutateAuthState(() {
      _currentUser = changed;
      _languageChange = isServers ? null : change;
      _pairChanges++;
    });
    await _saveUser(changed);
    return {'success': true, 'user': changed, 'offline': true};
  }

  /// Sends the change of languages that waits, once: nothing when none does or one is on its way.
  /// Without an answer, or with a server error, it goes on waiting. Refused, the pair the API has
  /// is back; the answer is then the message that says why, also for
  /// [takeLanguageChangeRefusal]. Never throws.
  Future<String?> sendLanguageChange() {
    final running = _languageRequest;
    if (running != null) return running.then((_) => null);
    if (!languageChangeWaiting) return Future.value();
    final sent = _oneLanguageRequest(_sendWaitingChange);
    LanguageChangeStore.sending = sent;
    return sent.whenComplete(() {
      if (identical(LanguageChangeStore.sending, sent)) LanguageChangeStore.sending = null;
    });
  }

  Future<String?> _sendWaitingChange() async {
    final user = _currentUser!;
    final change = _languageChange!;
    try {
      final result = await AuthProfileApi.updateUserLanguages(user.id, change.native, change.learning ?? '');
      if (_currentUser?.id != user.id || _languageChange != change) return null; // signed out meanwhile
      if (result['success'] == true) {
        await _takeServerPair(result['user'] as User);
        return null;
      }
      // A sign-in, a time-out and a limit are no answer to the change, as for a lesson
      // (LessonService).
      final status = result['statusCode'] as int? ?? 0;
      if (status < 400 || status >= 500 || const {401, 408, 429}.contains(status)) return null;
      final refusal = result['message'] as String;
      await _takeServerPair(
        _currentUser!.withLanguages(langNative: change.serverNative, langLearning: change.serverLearning),
        refusal: refusal,
      );
      return refusal;
    } catch (_) {
      return null; // not reached: it goes on waiting
    }
  }

  /// Why the API refused a change that waited, once: whoever sent it (the start of the app, a
  /// refresh of the account) may have nobody to tell.
  String? takeLanguageChangeRefusal() {
    final refusal = _languageChangeRefusal;
    _languageChangeRefusal = null;
    return refusal;
  }

  /// The user is [user], with the pair the API has: nothing waits any more, once everyone is told.
  Future<void> _takeServerPair(User user, {String? refusal}) async {
    await _saveUser(user);
    await LanguageChangeStore.clear(user.id);
    if (_currentUser?.id != user.id) return; // signed out meanwhile
    final sent = _languageChange;
    _mutateAuthState(() {
      _currentUser = user;
      _languageChange = null;
      _languageChangeRefusal = refusal;
      _pairChanges++;
    });
    if (sent != null && sent.native == user.langNative && sent.learning == user.langLearning) {
      languageChangesSent.value++;
    }
  }

  /// New and Review of the pair do not start from what is on the device now: each waits for what the
  /// API sends in its place once it took the change. Switching back leaves it so until that pair is
  /// loaded again.
  Future<void> _holdBackKept(int userId, String native, String? learning) async {
    if (learning == null) return;
    await LessonPackStore.holdBack(userId, native, learning);
    await CourseService.holdBackKeptBoard(userId, native, learning);
    await SymbolsService.holdBackKeptBoard(userId, native, learning);
  }

  /// What a write answers without the user it is for.
  Map<String, dynamic> get _noUser => {'success': false, 'message': 'No user logged in'};

  /// Before a request that answers with the user: the change that waits goes first. Gives what
  /// [_fromServer] needs to know of when it was asked; null when the user signed out meanwhile:
  /// the request would go out in the session of the next one, so it is not to be made.
  Future<int?> _sendLanguageChangeFirst() async {
    final userId = _currentUser?.id;
    await sendLanguageChange();
    return userId == null || _currentUser?.id != userId ? null : _pairChanges;
  }

  /// [user] as the API answered to a request made at [askedAt]. While a change waits, or when the
  /// pair changed since, the pair stays the device's.
  User _fromServer(User user, int askedAt) {
    final current = _currentUser;
    if (current == null || current.id != user.id) return user;
    if (!languageChangeWaiting && askedAt == _pairChanges) return user;
    return user.withLanguages(langNative: current.langNative, langLearning: current.langLearning);
  }

  /// [change] is the one the signed-in user left waiting: its pair is the one in use.
  void _takeWaitingChange(LanguageChange? change) {
    _languageChange = change;
    if (change == null) return;
    _currentUser = _currentUser!.withLanguages(langNative: change.native, langLearning: change.learning);
  }

  void _forgetLanguageChange() {
    _languageChange = null;
    _languageChangeRefusal = null;
    _languageRequest = null; // one on its way is no longer about anyone signed in
  }

  Future<T> _oneLanguageRequest<T>(Future<T> Function() request) async {
    while (_languageRequest != null) {
      await _languageRequest;
    }
    final done = Completer<void>();
    _languageRequest = done.future;
    try {
      return await request();
    } finally {
      if (identical(_languageRequest, done.future)) _languageRequest = null;
      done.complete();
    }
  }
}
