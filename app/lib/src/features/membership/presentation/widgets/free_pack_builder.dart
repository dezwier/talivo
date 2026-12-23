import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/features/membership/data/free_pack_service.dart';
import 'package:archipelago/src/features/membership/domain/premium_focus.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/pack_finished_sheet.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/premium_next_line.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

/// Knows how far a free learner is in the free vocab pack. Finished: [builder] gets the pack (and
/// the one to unlock) and the way to Premium, null before that and for Premium. Near its end: what
/// comes next, in a line under it ([PremiumNextLine]). Asks the API at first, after a lesson and
/// when no new card is left; the message about a finished pack ([PackFinishedSheet]) shows once.
class FreePackBuilder extends StatefulWidget {
  const FreePackBuilder({super.key, required this.newCount, required this.refreshing, required this.builder});

  /// New cards a lesson can still bring; null while not known.
  final int? newCount;

  /// The hub reloads after a lesson.
  final bool refreshing;

  final Widget Function(BuildContext context, FreePackProgress? finished, VoidCallback onUnlock) builder;

  @override
  State<FreePackBuilder> createState() => _FreePackBuilderState();
}

class _FreePackBuilderState extends State<FreePackBuilder> {
  FreePackProgress? _pack;

  /// Whose [_pack] it is: `user|native|learning`; null for no free learner.
  String? _owner;
  int _ticket = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final user = Provider.of<AuthProvider?>(context)?.currentUser;
    final free = user != null && !user.isSubscriber && (user.langLearning ?? '').isNotEmpty;
    final owner = free ? '${user.id}|${user.langNative}|${user.langLearning}' : null;
    if (owner == _owner) return;
    _owner = owner;
    _pack = null;
    _ticket++;
    if (owner != null) unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant FreePackBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    final lessonDone = oldWidget.refreshing && !widget.refreshing;
    final ranOut = widget.newCount == 0 && oldWidget.newCount != 0;
    if (lessonDone || (ranOut && !widget.refreshing)) unawaited(_load(tell: lessonDone));
  }

  Future<void> _load({bool tell = false}) async {
    final user = Provider.of<AuthProvider?>(context, listen: false)?.currentUser;
    if (_owner == null || user == null) return;
    final learning = user.langLearning!;
    final ticket = ++_ticket;
    final pack = await FreePackService.load(native: user.langNative, learning: learning);
    if (!mounted || ticket != _ticket) return;
    setState(() => _pack = pack);
    if (!tell || pack == null || !pack.isFinished) return;
    final first = await FreePackService.firstTime(
      userId: user.id,
      learning: learning,
      what: 'vocab-${pack.pack}',
    );
    if (!first || !mounted || ticket != _ticket) return;
    final wanted = await showPackFinishedSheet(context, finished: pack.pack, next: pack.next, theory: false);
    if (wanted && mounted) _unlock();
  }

  void _open(String source, {PremiumFocus? focus}) =>
      unawaited(showPremiumComparisonDrawer(context, source: source, focus: focus));

  void _unlock() {
    final pack = _pack;
    _open('pack_finished', focus: pack == null ? null : PremiumFocus.pack(pack.next, finished: pack.pack));
  }

  @override
  Widget build(BuildContext context) {
    final pack = _pack;
    return PremiumNextLine.under(
      widget.builder(context, pack != null && pack.isFinished ? pack : null, _unlock),
      done: pack?.started ?? 0,
      total: pack?.total ?? 0,
      pack: pack?.pack ?? '',
      next: pack?.next ?? '',
      onTap: () => _open('pack_next'),
    );
  }
}
