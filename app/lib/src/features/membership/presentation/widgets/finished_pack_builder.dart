import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/features/membership/data/finished_pack_service.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/pack_finished_sheet.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

/// Knows when a free learner has finished the free vocab packs: [builder] gets the pack (and the
/// one to unlock) and the way to Premium, null before that and for Premium. Asks the API when no
/// new card is left and after a lesson; the message about it ([PackFinishedSheet]) shows once.
class FinishedPackBuilder extends StatefulWidget {
  const FinishedPackBuilder({super.key, required this.newCount, required this.refreshing, required this.builder});

  /// New cards a lesson can still bring; null while not known.
  final int? newCount;

  /// The hub reloads after a lesson.
  final bool refreshing;

  final Widget Function(BuildContext context, FinishedPack? pack, VoidCallback onUnlock) builder;

  @override
  State<FinishedPackBuilder> createState() => _FinishedPackBuilderState();
}

class _FinishedPackBuilderState extends State<FinishedPackBuilder> {
  FinishedPack? _pack;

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
    if (widget.newCount == 0) unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant FinishedPackBuilder oldWidget) {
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
    final pack = await FinishedPackService.load(native: user.langNative, learning: learning);
    if (!mounted || ticket != _ticket) return;
    setState(() => _pack = pack);
    if (!tell || pack == null) return;
    final first = await FinishedPackService.firstTime(
      userId: user.id,
      learning: learning,
      what: 'vocab-${pack.finished}',
    );
    if (!first || !mounted || ticket != _ticket) return;
    final wanted = await showPackFinishedSheet(context, finished: pack.finished, next: pack.next, theory: false);
    if (wanted && mounted) _unlock();
  }

  void _unlock() => unawaited(showPremiumComparisonDrawer(context, source: 'pack_finished'));

  @override
  Widget build(BuildContext context) => widget.builder(context, _pack, _unlock);
}
