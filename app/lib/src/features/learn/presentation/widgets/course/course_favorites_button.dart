import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_header_action_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_list_overlay.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class CourseFavoritesButton extends StatefulWidget {
  const CourseFavoritesButton({
    super.key,
    required this.favorites,
    this.selectedFeatureId,
    required this.onOpenFeature,
  });

  final List<GrammarCatalogFeature> favorites;
  final int? selectedFeatureId;
  final ValueChanged<GrammarCatalogFeature> onOpenFeature;

  @override
  State<CourseFavoritesButton> createState() => _CourseFavoritesButtonState();
}

class _CourseFavoritesButtonState extends State<CourseFavoritesButton> {
  final GlobalKey _buttonKey = GlobalKey();
  OverlayEntry? _entry;
  bool _open = false;

  @override
  void didUpdateWidget(CourseFavoritesButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_open) {
      _entry?.markNeedsBuild();
    }
  }

  @override
  void dispose() {
    _removeOverlay();
    super.dispose();
  }

  void _removeOverlay() {
    _entry?.remove();
    _entry = null;
    _open = false;
  }

  void _toggle() {
    if (_open) {
      setState(_removeOverlay);
      return;
    }
    final buttonBox =
        _buttonKey.currentContext?.findRenderObject() as RenderBox?;
    if (buttonBox == null || !buttonBox.hasSize) return;
    final overlay = Overlay.of(context);
    final overlayBox = overlay.context.findRenderObject() as RenderBox?;
    if (overlayBox == null) return;
    final origin = buttonBox.localToGlobal(Offset.zero, ancestor: overlayBox);
    final top = origin.dy + buttonBox.size.height + 6;
    _entry = insertCourseListOverlay(
      context: context,
      top: top,
      onDismiss: () => setState(_removeOverlay),
      child: CourseArticleList(
        features: widget.favorites,
        selectedFeatureId: widget.selectedFeatureId,
        emptyMessage:
            AppLocalizations.of(context)!.grammarCatalogFavoritesSectionSubtitle,
        onSelect: (feature) {
          setState(_removeOverlay);
          widget.onOpenFeature(feature);
        },
      ),
    );
    setState(() => _open = true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return CourseHeaderActionButton(
      key: _buttonKey,
      icon: Icons.star_rounded,
      iconColor: kCourseGooseStarGold,
      label: l10n.grammarCatalogFavoritesSectionTitle,
      onPressed: _toggle,
    );
  }
}
