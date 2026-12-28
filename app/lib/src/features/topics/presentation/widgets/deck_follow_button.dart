import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/membership/domain/premium_focus.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs_store.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// A community deck's follow toggle with its follower count: "+ 12" outlined
/// when not followed, "✓ 13" filled when followed.
///
/// One tap flips it (count included) and the server follows; a failure flips it
/// back with a message. A locked (premium) pack not followed shows a lock and
/// opens the Premium comparison.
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

  /// Same width on every row, so the toggles line up in a column.
  static const double width = 64;
  static const double height = 32;

  @override
  State<DeckFollowButton> createState() => _DeckFollowButtonState();
}

/// A follower count in at most four characters: 999, 1.2k, 12k.
String compactCount(int n) {
  if (n < 1000) return '$n';
  if (n < 10000) {
    final k = (n / 100).floor() / 10;
    return k == k.roundToDouble() ? '${k.toInt()}k' : '${k}k';
  }
  return '${(n / 1000).floor()}k';
}

class _DeckFollowButtonState extends State<DeckFollowButton> {
  /// The state shown while the server catches up; null: [widget.isFollowing].
  bool? _pending;
  bool _busy = false;

  bool get _following => _pending ?? widget.isFollowing;

  int get _followers {
    final base = widget.topic.subscribedCount;
    if (!_busy || _pending == null) return base;
    return (base + (_pending! ? 1 : -1)).clamp(0, 1 << 30);
  }

  @override
  void didUpdateWidget(DeckFollowButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_busy && widget.isFollowing != oldWidget.isFollowing) _pending = null;
  }

  Future<void> _toggle() async {
    if (_busy) return;
    if (widget.topic.locked && !_following) {
      showPremiumComparisonDrawer(context, source: 'locked_pack', focus: PremiumFocus.ofPack(widget.topic.packCode));
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final user = Provider.of<AuthProvider>(context, listen: false).currentUser;
    HapticFeedback.lightImpact();
    setState(() {
      _pending = !_following;
      _busy = true;
    });
    try {
      final result = await TopicService.subscribeTopic(widget.topic.id);
      if (!mounted) return;
      if (result['success'] == true) {
        final updated = result['topic'] as Topic;
        setState(() {
          _busy = false;
          _pending = updated.userSubscribed == true;
        });
        widget.onTopicUpdated(updated);
        final lang = user?.langLearning;
        if (updated.userSubscribed == true && user != null && lang != null) {
          await selectFollowedDeckInSavedFilters(
            userId: user.id,
            learningLanguageCode: lang,
            topicId: updated.id,
            kind: updated.kind,
          );
        }
        await topicsProvider.refresh();
        return;
      }
      setState(() {
        _busy = false;
        _pending = null;
      });
      if (result['error'] == 'premium_required') {
        showPremiumComparisonDrawer(context, source: 'locked_pack', focus: PremiumFocus.ofPack(widget.topic.packCode));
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
    final foreground = following ? scheme.onPrimary : scheme.onSurface;
    final icon = following
        ? Icons.check_rounded
        : (locked ? Icons.lock_outline_rounded : Icons.add_rounded);
    final radius = BorderRadius.circular(DeckFollowButton.height / 2);

    return Semantics(
      button: true,
      toggled: following,
      label:
          '${following ? l10n.topicsUnfollowLabel : l10n.topicsFollowLabel}, $_followers',
      excludeSemantics: true,
      child: Tooltip(
        message: following ? l10n.topicsFollowingLabel : l10n.topicsFollowLabel,
        child: InkWell(
          key: ValueKey('deck_follow_${widget.topic.id}'),
          onTap: _toggle,
          customBorder: RoundedRectangleBorder(borderRadius: radius),
          // A taller tap target than the pill itself.
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              width: DeckFollowButton.width,
              height: DeckFollowButton.height,
              decoration: BoxDecoration(
                color: following ? scheme.primary : Colors.transparent,
                borderRadius: radius,
                border: Border.all(
                  color: following
                      ? scheme.primary
                      : scheme.onSurface.withValues(alpha: 0.22),
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      transitionBuilder: (child, animation) => ScaleTransition(
                        scale: animation,
                        child: FadeTransition(opacity: animation, child: child),
                      ),
                      child: Icon(
                        icon,
                        key: ValueKey(icon),
                        size: 16,
                        color: following ? foreground : scheme.primary,
                      ),
                    ),
                    const SizedBox(width: 4),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: Text(
                        compactCount(_followers),
                        key: ValueKey(_followers),
                        style:
                            Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: foreground,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
