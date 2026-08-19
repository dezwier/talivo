import 'package:flutter/material.dart';

import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Guide tile grid shown while the catalog loads. Soft shared pulse, no spinner.
class LearnMicroArticlesLoadingPlaceholder extends StatefulWidget {
  const LearnMicroArticlesLoadingPlaceholder({super.key});

  @override
  State<LearnMicroArticlesLoadingPlaceholder> createState() =>
      _LearnMicroArticlesLoadingPlaceholderState();
}

class _LearnMicroArticlesLoadingPlaceholderState
    extends State<LearnMicroArticlesLoadingPlaceholder>
    with TickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final AnimationController _appearController;
  late final Animation<double> _pulse;
  late final Animation<double> _appear;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _appearController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    )..forward();
    _pulse = CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut);
    _appear = CurvedAnimation(
      parent: _appearController,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _appearController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return FadeTransition(
      opacity: _appear,
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (context, _) {
            final fill = colorScheme.onSurface.withValues(
              alpha: 0.055 + (_pulse.value * 0.07),
            );
            return ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _tileRow(
                    left: _tile(colorScheme, fill, showProgress: false),
                    right: _tile(colorScheme, fill, showProgress: false),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 10, 8, 18),
                    child: Divider(
                      height: 1,
                      thickness: 1,
                      color: colorScheme.outline.withValues(alpha: 0.22),
                    ),
                  ),
                  Row(
                    children: [
                      Icon(
                        Icons.grid_view_outlined,
                        size: 20,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        l10n.guideCatalogSectionTitle,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      _bone(fill, width: 56, height: 10),
                      const SizedBox(width: 10),
                      _bone(fill, width: 34, height: 20, radius: 10),
                      const SizedBox(width: 10),
                      _bone(fill, width: 36, height: 10),
                    ],
                  ),
                  const SizedBox(height: 10),
                  for (int i = 0; i < 3; i++)
                    _tileRow(
                      left: _tile(colorScheme, fill, showProgress: true),
                      right: _tile(colorScheme, fill, showProgress: true),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _tileRow({required Widget left, required Widget right}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: left),
            const SizedBox(width: 10),
            Expanded(child: right),
          ],
        ),
      ),
    );
  }

  Widget _tile(
    ColorScheme colorScheme,
    Color fill, {
    required bool showProgress,
  }) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colorScheme.outline.withValues(alpha: 0.2),
              width: 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _bone(fill, width: 32, height: 32, radius: 10),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: 0.72,
                              child: _bone(
                                fill,
                                width: double.infinity,
                                height: 12,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _bone(fill, width: double.infinity, height: 9),
                    const SizedBox(height: 6),
                    _bone(fill, width: 72, height: 9),
                    if (showProgress) const SizedBox(height: 14),
                  ],
                ),
              ),
              if (showProgress)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1),
                  child: _bone(fill, width: double.infinity, height: 4, radius: 0),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bone(
    Color fill, {
    double? width,
    required double height,
    double? radius,
  }) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(radius ?? height / 2),
      ),
    );
  }
}
