part of 'info_drawer.dart';

const String _kIpaChartAsset = 'assets/images/IPA_chart_2020.png';
const String _kIpaChartUrl =
    'https://www.internationalphoneticassociation.org/content/full-ipa-chart';

/// A paragraph of the drawer's body text.
Widget _body(BuildContext context, String text) {
  final theme = Theme.of(context);
  return Text(
    text,
    style: theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
      height: 1.6,
    ),
  );
}

Widget _buildIntroBullet(
  BuildContext context, {
  required String title,
  required String body,
}) {
  final theme = Theme.of(context);
  final bulletColor = theme.colorScheme.primary;
  final textColor = theme.colorScheme.onSurface.withValues(alpha: 0.8);
  return Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 6, right: 12),
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: bulletColor,
              shape: BoxShape.circle,
            ),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                body,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: textColor,
                  height: 1.6,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

Widget _buildMissionAndUseCasesContent(BuildContext context) {
  final bodyStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
    height: 1.6,
  );
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        AppLocalizations.of(context)!.aboutMissionIntro,
        style: bodyStyle,
      ),
      const SizedBox(height: 16),
      _buildIntroBullet(
        context,
        title: AppLocalizations.of(context)!.aboutEffectiveLearningMethod,
        body: AppLocalizations.of(context)!.aboutEffectiveLearningMethodBody,
      ),
      _buildIntroBullet(
        context,
        title: AppLocalizations.of(context)!.aboutFunFactor,
        body: AppLocalizations.of(context)!.aboutFunFactorBody,
      ),
    ],
  );
}

Widget _buildDictionaryContent(BuildContext context) {
  final bodyStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
    height: 1.6,
  );
  final l10n = AppLocalizations.of(context)!;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        l10n.aboutDictionaryDrawerIntro,
        style: bodyStyle,
      ),
      const SizedBox(height: 16),
      _buildIntroBullet(
        context,
        title: l10n.aboutDictionaryDrawerFilterButton,
        body: l10n.aboutDictionaryDrawerFilterButtonBody,
      ),
      _buildIntroBullet(
        context,
        title: l10n.aboutDictionaryDrawerModeButton,
        body: l10n.aboutDictionaryDrawerModeButtonBody,
      ),
      _buildIntroBullet(
        context,
        title: l10n.aboutDictionaryDrawerCreateButton,
        body: l10n.aboutDictionaryDrawerCreateButtonBody,
      ),
    ],
  );
}

Widget _buildScienceContent(BuildContext context) {
  final bodyStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
    height: 1.6,
  );
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        AppLocalizations.of(context)!.aboutScienceIntro,
        style: bodyStyle,
      ),
      const SizedBox(height: 16),
      _buildIntroBullet(
        context,
        title: AppLocalizations.of(context)!.aboutPronunciationFirst,
        body: AppLocalizations.of(context)!.aboutPronunciationFirstBody,
      ),
      _buildIntroBullet(
        context,
        title: AppLocalizations.of(context)!.aboutPersonalConnection,
        body: AppLocalizations.of(context)!.aboutPersonalConnectionBody,
      ),
      _buildIntroBullet(
        context,
        title: AppLocalizations.of(context)!.aboutTopicIslandsScience,
        body: AppLocalizations.of(context)!.aboutTopicIslandsScienceBody,
      ),
      _buildIntroBullet(
        context,
        title: AppLocalizations.of(context)!.aboutSpacedRepetition,
        body: AppLocalizations.of(context)!.aboutSpacedRepetitionBody,
      ),
    ],
  );
}

Widget _buildIpaContent(BuildContext context) {
  final bodyStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
    height: 1.6,
  );
  final l10n = AppLocalizations.of(context)!;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(l10n.aboutIpaWhatIs, style: bodyStyle),
      const SizedBox(height: 12),
      Text(l10n.aboutIpaWhyEssential, style: bodyStyle),
      const SizedBox(height: 16),
      GestureDetector(
        onTap: () => _showIpaChartZoom(context),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
              width: 1,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: Image.asset(
              _kIpaChartAsset,
              fit: BoxFit.contain,
              width: double.infinity,
            ),
          ),
        ),
      ),
      const SizedBox(height: 16),
      MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => launchUrl(
            Uri.parse(_kIpaChartUrl),
            mode: LaunchMode.externalApplication,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.aboutIpaMoreInfo,
                style: bodyStyle?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                  decoration: TextDecoration.underline,
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.open_in_new,
                size: 16,
                color: Theme.of(context).colorScheme.primary,
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

void _showIpaChartZoom(BuildContext context) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (context) => Scaffold(
        backgroundColor: Theme.of(context).colorScheme.surface,
        appBar: AppBar(
          title: Text(AppLocalizations.of(context)!.aboutIpaTitle),
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        body: InteractiveViewer(
          minScale: 0.5,
          maxScale: 4,
          child: Center(
            child: Image.asset(
              _kIpaChartAsset,
              fit: BoxFit.contain,
            ),
          ),
        ),
      ),
    ),
  );
}

Widget _buildLearnContent(BuildContext context) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        AppLocalizations.of(context)!.aboutLearnIntro,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
          height: 1.6,
        ),
      ),
      const SizedBox(height: 20),
      Text(
        AppLocalizations.of(context)!.aboutWhatIsLeitner,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.bold,
        ),
      ),
      const SizedBox(height: 6),
      Text(
        AppLocalizations.of(context)!.aboutLeitnerDescription,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
          height: 1.6,
        ),
      ),
      const SizedBox(height: 16),
      Text(
        AppLocalizations.of(context)!.aboutHowItWorks,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.bold,
        ),
      ),
      const SizedBox(height: 6),
      Text(
        AppLocalizations.of(context)!.aboutHowItWorksBullets,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
          height: 1.6,
        ),
      ),
      const SizedBox(height: 16),
      Text(
        AppLocalizations.of(context)!.aboutReviewIntervalsBins,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.bold,
        ),
      ),
      const SizedBox(height: 8),
      ...List.generate(15, (index) {
        final binNumber = index + 1;
        final intervalHours = _hardcodedReviewIntervalHoursForBin(binNumber);
        final l10n = AppLocalizations.of(context)!;
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                l10n.aboutBinLabel(binNumber.toString()),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: 12),
              // A long interval wraps instead of running off a narrow screen.
              Flexible(
                child: Text(
                  l10n.aboutAfterInterval(_formatInterval(context, intervalHours)),
                  textAlign: TextAlign.end,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
                    height: 1.6,
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    ],
  );
}

int _hardcodedReviewIntervalHoursForBin(int binNumber) {
  const bins1to7 = [3, 12, 24, 48, 96, 168, 336];
  const bin8PlusHours = 672;
  if (binNumber <= 1) return bins1to7.first;
  if (binNumber <= bins1to7.length) return bins1to7[binNumber - 1];
  final stepHours = bin8PlusHours - bins1to7.last;
  final extraBins = binNumber - bins1to7.length;
  return bin8PlusHours + (extraBins - 1) * stepHours;
}

String _formatInterval(BuildContext context, int hours) {
  final l10n = AppLocalizations.of(context)!;
  final parts = <String>[];
  final totalMonths = hours ~/ 672;
  final remainingAfterMonths = hours % 672;
  final totalWeeks = remainingAfterMonths ~/ 168;
  final remainingAfterWeeks = remainingAfterMonths % 168;
  final totalDays = remainingAfterWeeks ~/ 24;
  final remainingHours = remainingAfterWeeks % 24;
  if (totalMonths > 0) {
    parts.add('$totalMonths ${totalMonths == 1 ? l10n.aboutTimeUnitMonth : l10n.aboutTimeUnitMonths}');
    if (parts.length < 2 && totalWeeks > 0) {
      parts.add('$totalWeeks ${totalWeeks == 1 ? l10n.aboutTimeUnitWeek : l10n.aboutTimeUnitWeeks}');
    } else if (parts.length < 2 && totalDays > 0) {
      parts.add('$totalDays ${totalDays == 1 ? l10n.aboutTimeUnitDay : l10n.aboutTimeUnitDays}');
    } else if (parts.length < 2 && remainingHours > 0) {
      parts.add('$remainingHours ${remainingHours == 1 ? l10n.aboutTimeUnitHour : l10n.aboutTimeUnitHours}');
    }
  } else if (totalWeeks > 0) {
    parts.add('$totalWeeks ${totalWeeks == 1 ? l10n.aboutTimeUnitWeek : l10n.aboutTimeUnitWeeks}');
    if (parts.length < 2 && totalDays > 0) {
      parts.add('$totalDays ${totalDays == 1 ? l10n.aboutTimeUnitDay : l10n.aboutTimeUnitDays}');
    } else if (parts.length < 2 && remainingHours > 0) {
      parts.add('$remainingHours ${remainingHours == 1 ? l10n.aboutTimeUnitHour : l10n.aboutTimeUnitHours}');
    }
  } else if (totalDays > 0) {
    parts.add('$totalDays ${totalDays == 1 ? l10n.aboutTimeUnitDay : l10n.aboutTimeUnitDays}');
    if (parts.length < 2 && remainingHours > 0) {
      parts.add('$remainingHours ${remainingHours == 1 ? l10n.aboutTimeUnitHour : l10n.aboutTimeUnitHours}');
    }
  } else {
    parts.add('$remainingHours ${remainingHours == 1 ? l10n.aboutTimeUnitHour : l10n.aboutTimeUnitHours}');
  }
  return parts.join(' ');
}
