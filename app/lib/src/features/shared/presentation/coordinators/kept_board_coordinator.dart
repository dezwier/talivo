import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/hub_note.dart';
import 'package:archipelago/src/features/shared/presentation/controllers/kept_board_controller.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// What the hubs of Rules and Symbols share around their kept board: a lesson done goes into it at
/// once and the API's board follows behind, and the board loads again when the connection is back.
mixin KeptBoardCoordinator<W extends StatefulWidget> on State<W> {
  /// The hub's board.
  KeptBoardController<Object?> get keptBoard;

  /// The hub shows, without a lesson over it.
  bool get hubInView;

  /// The hub's tab shows, also under a lesson.
  bool get tabInView => hubInView;

  late final AuthProvider _authProvider;
  late final ConnectivityProvider _connectivity;
  late bool _wasOnline;

  /// Whose change of languages waits, and to which pair; null: none does.
  String? _changeWaits;

  /// The last lesson being written into the kept board.
  Future<void> _lessonKept = Future.value();

  /// Until the board shown has the last lesson in it.
  Completer<void>? _lessonShown;

  /// The last lesson being sent, and the board reloading after it.
  Future<void>? _reload;

  bool get isOnline => _connectivity.isOnline;

  /// A language switch made without a connection waits to be sent, or was and the API's board is not
  /// there yet: what the device has of that pair may be from long ago, so New and Review do not
  /// start. Practice does.
  bool get newAndReviewWait => _authProvider.languageChangeWaiting || keptBoard.heldBack;

  /// What a lesson start waits for, so that it is never built from a board without the last lesson:
  /// the device alone, unless no board is kept there. Null: nothing.
  Future<void>? get beforeStart => _lessonShown?.future;

  /// The API's board after a lesson has not come yet.
  bool get reloadsAfterLesson => _reload != null;

  @override
  void initState() {
    super.initState();
    _connectivity = context.read<ConnectivityProvider>();
    _wasOnline = _connectivity.isOnline;
    _connectivity.addListener(_onConnectivityChanged);
    _authProvider = context.read<AuthProvider>();
    _changeWaits = _waitingPair;
    _authProvider.addListener(_onLanguageChange);
  }

  @override
  void dispose() {
    _connectivity.removeListener(_onConnectivityChanged);
    _authProvider.removeListener(_onLanguageChange);
    super.dispose();
  }

  String? get _waitingPair => _authProvider.languageChangeWaiting ? _pairInUse : null;

  String? get _pairInUse {
    final user = _authProvider.currentUser;
    return user == null ? null : '${user.id}|${user.langNative}|${user.langLearning}';
  }

  /// The API took the change of languages that waited, which held up the board: it loads now. Another
  /// pair (the change was refused) or user loads its own.
  void _onLanguageChange() {
    final waited = _changeWaits;
    _changeWaits = _waitingPair;
    if (waited == null || _changeWaits != null || waited != _pairInUse) return;
    keptBoard.holdBack();
    if (mounted && tabInView) unawaited(keptBoard.refresh());
  }

  /// Connected again: the hub in view loads its board ([KeptBoardController.refresh] sends the
  /// waiting lessons first). Another one does when it is shown.
  void _onConnectivityChanged() {
    final isRestored = isOnline && !_wasOnline;
    _wasOnline = isOnline;
    if (isRestored && mounted && hubInView) unawaited(keptBoard.refresh());
  }

  /// What the hub shows while there is no board to show and none is coming: the board did not load
  /// ([loadFailed]), or it takes a connection. Null otherwise.
  Widget? noBoardNote(BuildContext context, {required Key key, required String loadFailed}) {
    final online = context.watch<ConnectivityProvider>().isOnline;
    if (!(online ? keptBoard.board == null && keptBoard.failed : keptBoard.needsApi)) return null;
    final l10n = AppLocalizations.of(context)!;
    return HubNote(
      key: key,
      icon: Icons.cloud_off_rounded,
      text: online ? loadFailed : l10n.needsConnection,
      // Offline there is nothing to retry: the board loads once the connection is back.
      action: online
          ? OutlinedButton(onPressed: () => unawaited(keptBoard.refresh()), child: Text(l10n.commonRetry))
          : null,
    );
  }

  /// Writes the lesson [lessonUser] did into the kept board of its pair with [patch], for the
  /// signed-in user alone: one who signed out or changed has none to follow.
  Future<void> keepLesson(
    Future<void> Function(int userId, String native, String learning) patch, {
    required int? lessonUser,
    required String? native,
    required String? learning,
  }) async {
    final user = context.read<AuthProvider>().currentUser?.id;
    if (user == null || user != lessonUser || native == null || learning == null) return;
    await (_lessonKept = patch(user, native, learning));
  }

  /// Shows the lesson as the kept board has it, and reloads the board once [recorded] went out (the
  /// bins moved). Another lesson may start, and end, meanwhile: its own reload then does for both.
  Future<void> reloadAfterLesson(Future<bool> recorded) {
    final shown = Completer<void>();
    void lessonIsShown() {
      if (shown.isCompleted) return;
      shown.complete();
      if (identical(_lessonShown, shown)) _lessonShown = null;
      if (mounted) setState(() {});
    }

    late final Future<void> run;
    run = () async {
      try {
        await _lessonKept;
        if (await keptBoard.showKept()) lessonIsShown();
        await recorded;
        if (identical(_reload, run)) await keptBoard.refresh();
      } finally {
        if (identical(_reload, run)) _reload = null;
        lessonIsShown();
        if (mounted) setState(() {});
      }
    }();
    setState(() {
      _lessonShown = shown;
      _reload = run;
    });
    return run;
  }
}
