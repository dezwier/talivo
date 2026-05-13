part of 'info_drawer.dart';

const String _kIpaChartAsset = 'assets/images/IPA_chart_2020.png';
const String _kIpaChartUrl =
    'https://www.internationalphoneticassociation.org/content/full-ipa-chart';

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
        title: l10n.aboutDictionaryDrawerExportButton,
        body: l10n.aboutDictionaryDrawerExportButtonBody,
      ),
      _buildIntroBullet(
        context,
        title: l10n.aboutDictionaryDrawerGenerateButton,
        body: l10n.aboutDictionaryDrawerGenerateButtonBody,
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

Widget _buildPrivacyPolicyContent(BuildContext context) {
  return _buildMarkdownPolicyContent(context, _kPrivacyPolicyAsset);
}

Widget _buildDataPolicyContent(BuildContext context) {
  return _buildMarkdownPolicyContent(context, _kDataDeletionPolicyAsset);
}

Widget _buildTermsAndConditionsContent(BuildContext context) {
  return _buildMarkdownPolicyContent(context, _kTermsPolicyAsset);
}

Widget _buildCommunityGuidelinesContent(BuildContext context) {
  return _buildMarkdownPolicyContent(context, _kCommunityGuidelinesAsset);
}

Future<String> _loadPolicyMarkdown(String assetPath) {
  return rootBundle.loadString(assetPath);
}

Widget _buildMarkdownPolicyContent(BuildContext context, String assetPath) {
  final theme = Theme.of(context);
  return FutureBuilder<String>(
    future: _loadPolicyMarkdown(assetPath),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        );
      }
      if (snapshot.hasError || !snapshot.hasData || snapshot.data!.trim().isEmpty) {
        return Text(
          'Policy content is currently unavailable.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.75),
          ),
        );
      }
      return MarkdownBody(
        data: snapshot.data!,
        selectable: true,
        styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
          p: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.85),
            height: 1.55,
          ),
          h1: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
          ),
          h2: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          h3: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    },
  );
}

Widget _buildLearnContent(BuildContext context, int intervalStartHours) {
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
        final intervalHours = _calculateFibonacciInterval(binNumber, intervalStartHours);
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
              Text(
                l10n.aboutAfterInterval(_formatInterval(context, intervalHours)),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
                  height: 1.6,
                ),
              ),
            ],
          ),
        );
      }),
    ],
  );
}

int _calculateFibonacciInterval(int binNumber, int intervalStartHours) {
  if (binNumber <= 0) return intervalStartHours;
  if (binNumber == 1) return intervalStartHours;
  if (binNumber == 2) return intervalStartHours;
  int fibPrev = intervalStartHours;
  int fibCurr = intervalStartHours;
  for (int i = 3; i <= binNumber; i++) {
    final fibNext = fibPrev + fibCurr;
    fibPrev = fibCurr;
    fibCurr = fibNext;
  }
  return fibCurr;
}

String _formatInterval(BuildContext context, int hours) {
  final l10n = AppLocalizations.of(context)!;
  final parts = <String>[];
  final totalMonths = hours ~/ 720;
  final remainingAfterMonths = hours % 720;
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
