import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth;
import 'package:lfd_feedback/lfd_feedback.dart';
import 'package:lfd_legal/lfd_legal.dart';
import 'package:lfd_settings/lfd_settings.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/course/presentation/widgets/course_reset_row.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/drawers/flashcard_exports_sheet.dart';
import 'package:archipelago/src/features/shared/providers/app_language_provider.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/language_activity_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';
import 'package:archipelago/src/utils/learning_language_ordering.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/common_widgets/language_menu_section_header.dart';

/// App settings tab: appearance, native/learning language (they set the app's
/// language), notifications.
class SettingsAppTab extends StatelessWidget {
  const SettingsAppTab({
    super.key,
    required this.nativeLanguageCode,
    required this.onNativeLanguageChanged,
    required this.learningLanguageCode,
    required this.onLearningLanguageChanged,
  });

  final String? nativeLanguageCode;
  final Future<void> Function(String?) onNativeLanguageChanged;
  final String? learningLanguageCode;
  final Future<void> Function(String?) onLearningLanguageChanged;
  static const int _minuteStep = 15;

  static String formatDailyReminderMinutes(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  static int _snapToStep(int minute) => (minute ~/ _minuteStep) * _minuteStep;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 24),
          _buildAppearanceRow(context),
          const SizedBox(height: 18),
          _buildLanguagesSection(context),
          const SizedBox(height: 18),
          _buildCourseResetRow(context),
          _buildNotificationsSection(context),
          const SizedBox(height: 18),
          _buildExportsRow(context),
          SettingsFormStyles.settingsRow(
            context: context,
            label: 'Feedback',
            description: 'Questions, ideas or a bug? Send us a message.',
            control: Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton(
                onPressed: () => showFeedbackSheet(
                  context,
                  source: 'talivo',
                  email: FirebaseAuth.instance.currentUser?.email,
                ),
                child: const Text('Send'),
              ),
            ),
          ),
          const SizedBox(height: 24),
          const LegalLinks(app: 'talivo', pages: [...kStoreLegalPages, LegalPage.community]),
          SizedBox(height: MediaQuery.of(context).padding.bottom + 24),
        ],
      ),
    );
  }

  Widget _buildAppearanceRow(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AppearanceRow(
      settings: context.read<AppSettings>(),
      label: l10n.settingsAppearance,
      description: l10n.settingsAppearanceDescription,
      light: l10n.settingsAppearanceLight,
      dark: l10n.settingsAppearanceDark,
      device: l10n.settingsAppearanceDevice,
    );
  }

  Widget _buildLanguagesSection(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final outlineBorder = SettingsFormStyles.outlineBorder(context);
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SettingsFormStyles.settingsRow(
          context: context,
          label: l10n.settingsLanguageLabelNative,
          description: l10n.settingsNativeLanguageDescription,
          control: Consumer<LanguagesProvider>(
            builder: (context, langProvider, _) {
              final orderedItems = buildLearningLanguageOrderedItems(
                // Living languages only (and the one set before, if not), and not the
                // learning language nor a variant of it.
                languages: [
                  for (final l in languagesPairableWith(
                    langProvider.languages,
                    learningLanguageCode,
                    keep: nativeLanguageCode,
                  ))
                    if (l.canBeNative || l.code == nativeLanguageCode) l,
                ],
                displayName: (l) => getLanguageDisplayName(context, l),
              );
              final orderedLanguages =
                  orderedItems.whereType<Language>().toList();
              final idx =
                  nativeLanguageCode != null && nativeLanguageCode!.isNotEmpty
                      ? orderedLanguages
                          .indexWhere((l) => l.code == nativeLanguageCode)
                      : -1;
              final value = idx >= 0 ? orderedLanguages[idx] : null;
              return SettingsFormStyles.densePopupField<Language>(
                context: context,
                outlineBorder: outlineBorder,
                enabled: !langProvider.isLoading,
                selectedChild: value == null
                    ? Text(
                        '—',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurface.withValues(alpha: 0.5),
                        ),
                      )
                    : Row(
                        children: [
                          LanguageFlagWidget(
                            languageCode: value.code,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              getLanguageDisplayName(context, value),
                              style: theme.textTheme.bodyMedium,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                entries: [
                  DensePopupEntry<Language>(
                    value: null,
                    child: Text(
                      '—',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                  ),
                  ..._languageMenuEntries(context, orderedItems),
                ],
                onSelected: (Language? lang) async {
                  await onNativeLanguageChanged(lang?.code);
                },
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        SettingsFormStyles.settingsRow(
          context: context,
          label: l10n.settingsLanguageLabelLearning,
          description: l10n.settingsLearningLanguageDescription,
          control: Consumer2<LanguagesProvider, LanguageActivityProvider>(
            builder: (context, langProvider, activityProvider, _) {
              final orderedItems = buildLearningLanguageOrderedItems(
                // Not the native language, nor a variant of it.
                languages: languagesPairableWith(
                  langProvider.languages,
                  nativeLanguageCode,
                  keep: learningLanguageCode,
                ),
                sortMetrics: activityProvider.sortMetrics,
                displayName: (l) => getLanguageDisplayName(context, l),
              );
              final orderedLanguages =
                  orderedItems.whereType<Language>().toList();
              final idx = learningLanguageCode != null &&
                      learningLanguageCode!.isNotEmpty
                  ? orderedLanguages
                      .indexWhere((l) => l.code == learningLanguageCode)
                  : -1;
              final value = idx >= 0 ? orderedLanguages[idx] : null;

              return SettingsFormStyles.densePopupField<Language>(
                context: context,
                outlineBorder: outlineBorder,
                enabled: !langProvider.isLoading,
                selectedChild: value == null
                    ? Text(
                        '—',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurface.withValues(alpha: 0.5),
                        ),
                      )
                    : Row(
                        children: [
                          LanguageFlagWidget(
                            languageCode: value.code,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              getLanguageDisplayName(context, value),
                              style: theme.textTheme.bodyMedium,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                entries: _languageMenuEntries(context, orderedItems),
                onSelected: (Language? lang) async {
                  await onLearningLanguageChanged(lang?.code);
                },
              );
            },
          ),
        ),
        _buildLearningAppLanguageRow(context),
      ],
    );
  }

  /// The app's language is the native one (English when the app has no
  /// translation of it); this switches it to the learning language, when the
  /// app has that.
  Widget _buildLearningAppLanguageRow(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Consumer<AppLanguageProvider>(
      builder: (context, appLanguage, _) {
        if (!appLanguage.canUseLearningLanguage(learningLanguageCode)) {
          return const SizedBox.shrink();
        }
        final value = appLanguage.useLearningLanguage;
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: InkWell(
            onTap: () => appLanguage.setUseLearningLanguage(!value),
            child: Row(
              children: [
                Checkbox(
                  value: value,
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  onChanged: (v) => appLanguage.setUseLearningLanguage(v ?? false),
                ),
                Flexible(
                  child: Text(
                    l10n.settingsAppInLearningLanguage,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Start the Course of the current language pair over.
  Widget _buildCourseResetRow(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, auth, _) {
        final user = auth.currentUser;
        final learning = learningLanguageCode;
        if (user == null || nativeLanguageCode == null || learning == null || learning.isEmpty) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: CourseResetRow(
            userId: user.id,
            nativeLanguageCode: nativeLanguageCode,
            learningLanguageCode: learningLanguageCode,
          ),
        );
      },
    );
  }

  /// Past flashcard exports (PDFs made on the server): open again, follow one being made.
  Widget _buildExportsRow(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Consumer<AuthProvider>(
      builder: (context, auth, _) {
        if (auth.currentUser == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: SettingsFormStyles.settingsRow(
            context: context,
            label: l10n.settingsExportsLabel,
            description: l10n.settingsExportsDescription,
            control: Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton(
                onPressed: () => showFlashcardExportsSheet(context),
                child: Text(l10n.settingsExportsButton),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildNotificationsSection(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final smallLabelStyle = theme.textTheme.bodySmall;
    const checkboxDensity = VisualDensity.compact;
    return Consumer<AuthProvider>(
      builder: (context, auth, _) {
        final user = auth.currentUser;
        if (user == null) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.settingsNotificationsTitle,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: () async {
                    await auth.updatePushPreferences(
                      pushCardsDueEnabled: !user.pushCardsDueEnabled,
                    );
                  },
                  child: Row(
                    children: [
                      Checkbox(
                        value: user.pushCardsDueEnabled,
                        visualDensity: checkboxDensity,
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        onChanged: (value) async {
                          if (value != null) {
                            await auth.updatePushPreferences(
                                pushCardsDueEnabled: value);
                          }
                        },
                      ),
                      Flexible(
                        child: Text(
                          l10n.settingsNotificationsCardsDue,
                          style: smallLabelStyle,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.left,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                InkWell(
                  onTap: () async {
                    await auth.updatePushPreferences(
                      pushDailyReminderEnabled: !user.pushDailyReminderEnabled,
                    );
                  },
                  child: Row(
                    children: [
                      Checkbox(
                        value: user.pushDailyReminderEnabled,
                        visualDensity: checkboxDensity,
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        onChanged: (value) async {
                          if (value != null) {
                            await auth.updatePushPreferences(
                                pushDailyReminderEnabled: value);
                          }
                        },
                      ),
                      Flexible(
                        child: Text(
                          l10n.settingsNotificationsDailyReminder,
                          style: smallLabelStyle,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.left,
                        ),
                      ),
                      if (user.pushDailyReminderEnabled) ...[
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: () async {
                            final initial = TimeOfDay(
                              hour: user.dailyReminderMinutes ~/ 60,
                              minute: user.dailyReminderMinutes % 60,
                            );
                            final picked = await showTimePicker(
                                context: context, initialTime: initial);
                            if (picked != null && context.mounted) {
                              final snapped = TimeOfDay(
                                hour: picked.hour,
                                minute: _snapToStep(picked.minute),
                              );
                              await auth.updatePushPreferences(
                                dailyReminderMinutes:
                                    snapped.hour * 60 + snapped.minute,
                              );
                            }
                          },
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.schedule,
                                  size: 18, color: theme.colorScheme.primary),
                              const SizedBox(width: 4),
                              Text(
                                formatDailyReminderMinutes(
                                    user.dailyReminderMinutes),
                                style: smallLabelStyle?.copyWith(
                                    color: theme.colorScheme.primary),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                InkWell(
                  onTap: () async {
                    await auth.updatePushPreferences(
                      pushTrophyEnabled: !user.pushTrophyEnabled,
                    );
                  },
                  child: Row(
                    children: [
                      Checkbox(
                        value: user.pushTrophyEnabled,
                        visualDensity: checkboxDensity,
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        onChanged: (value) async {
                          if (value != null) {
                            await auth.updatePushPreferences(
                                pushTrophyEnabled: value);
                          }
                        },
                      ),
                      Flexible(
                        child: Text(
                          l10n.settingsNotificationsTrophies,
                          style: smallLabelStyle,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.left,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                InkWell(
                  onTap: () async {
                    await auth.updatePushPreferences(
                      pushSharingEnabled: !user.pushSharingEnabled,
                    );
                  },
                  child: Row(
                    children: [
                      Checkbox(
                        value: user.pushSharingEnabled,
                        visualDensity: checkboxDensity,
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        onChanged: (value) async {
                          if (value != null) {
                            await auth.updatePushPreferences(
                                pushSharingEnabled: value);
                          }
                        },
                      ),
                      Flexible(
                        child: Text(
                          l10n.settingsNotificationsSharing,
                          style: smallLabelStyle,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.left,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                InkWell(
                  onTap: () async {
                    await auth.updatePushPreferences(
                      pushFriendRequestsEnabled:
                          !user.pushFriendRequestsEnabled,
                    );
                  },
                  child: Row(
                    children: [
                      Checkbox(
                        value: user.pushFriendRequestsEnabled,
                        visualDensity: checkboxDensity,
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        onChanged: (value) async {
                          if (value != null) {
                            await auth.updatePushPreferences(
                                pushFriendRequestsEnabled: value);
                          }
                        },
                      ),
                      Flexible(
                        child: Text(
                          l10n.settingsNotificationsFriendRequests,
                          style: smallLabelStyle,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.left,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  static List<DensePopupEntry<Language>> _languageMenuEntries(
    BuildContext context,
    List<LearningLanguageOrderedItem> orderedItems,
  ) {
    final l10n = AppLocalizations.of(context)!;
    return orderedItems.map((item) {
      if (item is LearningLanguageSectionHeader) {
        return DensePopupEntry<Language>(
          enabled: false,
          height: item.showDividerAbove ? 40 : 32,
          child: LanguageMenuSectionHeaderTile(
            header: item,
            label: languageMenuSectionLabel(l10n, item),
          ),
        );
      }
      final lang = item as Language;
      return DensePopupEntry<Language>(
        value: lang,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            LanguageFlagWidget(
              languageCode: lang.code,
              size: 18,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                getLanguageDisplayName(context, lang),
                style: Theme.of(context).textTheme.bodyMedium,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
    }).toList();
  }
}
