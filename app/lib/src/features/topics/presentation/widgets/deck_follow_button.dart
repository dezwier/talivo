import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// One-tap follow / unfollow pill for a community deck row.
///
/// The pill flips at once and the server follows; a failure flips it back with
/// a message. A locked (premium) pack the user does not follow opens the
/// Premium comparison instead.
class DeckFollowButton extends StatefulWidget {
  const DeckFollowButton({
    super.key,
    required this.topic,
    required this.isFollowing,
    required this.onTopicUpdated,
  });

  final Topic topic;
  final bool isFollowing;
  final ValueChanged<Topic> onTopicUpdated;

  @override
  State<DeckFollowButton> createState() => _DeckFollowButtonState();
}

class _DeckFollowButtonState extends State<DeckFollowButton> {
  /// The state shown while the server catches up; null: [widget.isFollowing].
  bool? _pending;
  bool _busy = false;

  bool get _following => _pending ?? widget.isFollowing;

  @override
  void didUpdateWidget(DeckFollowButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_busy && widget.isFollowing != oldWidget.isFollowing) _pending = null;
  }

  Future<void> _toggle() async {
    if (_busy) return;
    if (widget.topic.locked && !_following) {
      showPremiumComparisonDrawer(context);
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final target = !_following;
    HapticFeedback.lightImpact();
    setState(() {
      _pending = target;
      _busy = true;
    });
    try {
      final result = await TopicService.subscribeTopic(widget.topic.id);
      if (!mounted) return;
      if (result['success'] == true) {
        final updated = result['topic'] as Topic;
        widget.onTopicUpdated(updated);
        await topicsProvider.refresh();
        if (!mounted) return;
        setState(() {
          _busy = false;
          _pending = updated.userSubscribed == true;
        });
        return;
      }
      setState(() {
        _busy = false;
        _pending = null;
      });
      if (result['error'] == 'premium_required') {
        showPremiumComparisonDrawer(context);
      } else {
        AppSnackbar.showError(
          context,
          result['error'] as String? ?? l10n.topicsFollowUpdateFailed,
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _pending = null;
      });
      AppSnackbar.showError(context, l10n.topicsFollowUpdateFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final following = _following;
    final locked = widget.topic.locked && !following;
    final background = following ? scheme.secondaryContainer : scheme.primary;
    final foreground =
        following ? scheme.onSecondaryContainer : scheme.onPrimary;
    final label =
        following ? l10n.topicsFollowingLabel : l10n.topicsFollowLabel;
    final icon = following
        ? Icons.check_rounded
        : (locked ? Icons.lock_outline_rounded : Icons.add_rounded);

    return Semantics(
      button: true,
      toggled: following,
      label: following ? l10n.topicsUnfollowLabel : l10n.topicsFollowLabel,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: ValueKey('deck_follow_${widget.topic.id}'),
            borderRadius: BorderRadius.circular(999),
            onTap: _toggle,
            child: AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale:
                          Tween<double>(begin: 0.85, end: 1).animate(animation),
                      child: child,
                    ),
                  ),
                  child: Row(
                    key: ValueKey(following),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 16, color: foreground),
                      const SizedBox(width: 4),
                      Text(
                        label,
                        style:
                            Theme.of(context).textTheme.labelMedium?.copyWith(
                                  color: foreground,
                                  fontWeight: FontWeight.w600,
                                ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
