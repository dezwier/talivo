import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Tappable login prompt banner. When [message] is set, that text is shown;
/// otherwise uses [learnLogInToSeeProgress]. When [onTap] is non-null, tapping navigates to profile.
class LoginPromptBanner extends StatelessWidget {
  final VoidCallback? onTap;
  final String? message;

  const LoginPromptBanner({super.key, this.onTap, this.message});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final message = this.message ?? l10n.learnLogInToSeeProgress;
    final child = Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.login_rounded,
            size: 20,
            color: Theme.of(context).colorScheme.onSurface,
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return child;

    return Tooltip(
      message: message,
      waitDuration: Duration.zero,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: child,
        ),
      ),
    );
  }
}
