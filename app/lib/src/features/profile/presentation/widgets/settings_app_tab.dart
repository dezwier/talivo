import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/providers/app_locale_provider.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/language_activity_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';
import 'package:archipelago/src/utils/learning_language_ordering.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/common_widgets/language_menu_section_header.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/settings_app_course_model_section.dart';

/// App settings tab: appearance, app/native/learning language, notifications.
class SettingsAppTab extends StatelessWidget {
  const SettingsAppTab({
    super.key,
    required this.themeMode,
    required this.onThemeModeChanged,
    required this.appLanguageCode,
    required this.onAppLanguageChanged,
    required this.nativeLanguageCode,
    required this.onNativeLanguageChanged,
    required this.learningLanguageCode,
    required this.onLearningLanguageChanged,
  });

  final ThemeMode themeMode;
  final void Function(ThemeMode) onThemeModeChanged;
  final String? appLanguageCode;
  final Future<void> Function(String) onAppLanguageChanged;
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
          _buildNotificationsSection(context),
          SizedBox(height: MediaQuery.of(context).padding.bottom + 24),
        ],
      ),
    );
  }

  Widget _buildAppearanceRow(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final borderSide = BorderSide(
      color: scheme.outline.withValues(alpha: isLight ? 0.3 : 0.5),
    );
    final outlineBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: borderSide,
    );
    final l10n = AppLocalizations.of(context)!;
    final finePrintStyle = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurface.withValues(alpha: 0.7),
    );
    return _buildLanguageRow(
      context: context,
      theme: theme,
      outlineBorder: outlineBorder,
      label: l10n.settingsAppearance,
      description: l10n.settingsAppearanceDescription,
      finePrintStyle: finePrintStyle,
      dropdown: _buildDensePopupField<ThemeMode>(
        context: context,
        outlineBorder: outlineBorder,
        selectedChild: Text(
          switch (themeMode) {
            ThemeMode.light => l10n.settingsAppearanceLight,
            ThemeMode.dark => l10n.settingsAppearanceDark,
            _ => l10n.settingsAppearanceDevice,
          },
          style: theme.textTheme.bodyMedium,
          overflow: TextOverflow.ellipsis,
        ),
        entries: [
          _DensePopupEntry(
            value: ThemeMode.light,
            child: Text(l10n.settingsAppearanceLight,
                style: theme.textTheme.bodyMedium),
          ),
          _DensePopupEntry(
            value: ThemeMode.dark,
            child: Text(l10n.settingsAppearanceDark,
                style: theme.textTheme.bodyMedium),
          ),
          _DensePopupEntry(
            value: ThemeMode.system,
            child: Text(l10n.settingsAppearanceDevice,
                style: theme.textTheme.bodyMedium),
          ),
        ],
        onSelected: (ThemeMode? value) {
          if (value != null) onThemeModeChanged(value);
        },
      ),
    );
  }

  Widget _buildLanguagesSection(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final borderSide = BorderSide(
      color: scheme.outline.withValues(alpha: isLight ? 0.3 : 0.5),
    );
    final outlineBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: borderSide,
    );
    final l10n = AppLocalizations.of(context)!;
    final finePrintStyle = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurface.withValues(alpha: 0.7),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLanguageRow(
          context: context,
          theme: theme,
          outlineBorder: outlineBorder,
          label: l10n.settingsLanguageLabelApp,
          description: l10n.settingsAppLanguageDescription,
          finePrintStyle: finePrintStyle,
          dropdown: Consumer<AppLocaleProvider>(
            builder: (context, appLocale, _) {
              final currentCode =
                  appLanguageCode ?? appLocale.locale?.languageCode ?? 'en';
              final appLanguages = [
                Language(
                  code: 'en',
                  name: l10n.settingsAppLanguageEnglish,
                  hasGender: false,
                  hasMultipleArticles: false,
                  hasTts: true,
                ),
                Language(
                  code: 'nl',
                  name: l10n.settingsAppLanguageDutch,
                  hasGender: false,
                  hasMultipleArticles: false,
                  hasTts: true,
                ),
                Language(
                  code: 'lt',
                  name: l10n.settingsAppLanguageLithuanian,
                  hasGender: false,
                  hasMultipleArticles: false,
                  hasTts: true,
                ),
                Language(
                  code: 'de',
                  name: l10n.settingsAppLanguageGerman,
                  hasGender: false,
                  hasMultipleArticles: false,
                  hasTts: true,
                ),
                Language(
                  code: 'es',
                  name: l10n.settingsAppLanguageSpanish,
                  hasGender: false,
                  hasMultipleArticles: false,
                  hasTts: true,
                ),
                Language(
                  code: 'it',
                  name: l10n.settingsAppLanguageItalian,
                  hasGender: false,
                  hasMultipleArticles: false,
                  hasTts: true,
                ),
                Language(
                  code: 'pt',
                  name: l10n.settingsAppLanguagePortuguese,
                  hasGender: false,
                  hasMultipleArticles: false,
                  hasTts: true,
                ),
              ]..sort((a, b) => a.name.compareTo(b.name));
              final selectedAppLanguage = appLanguages.firstWhere(
                (lang) => lang.code == currentCode,
                orElse: () => appLanguages.first,
              );
              return _buildDensePopupField<String>(
                context: context,
                outlineBorder: outlineBorder,
                selectedChild: Row(
                  children: [
                    LanguageFlagWidget(
                      languageCode: selectedAppLanguage.code,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        selectedAppLanguage.name,
                        style: theme.textTheme.bodyMedium,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                entries: appLanguages
                    .map(
                      (lang) => _DensePopupEntry<String>(
                        value: lang.code,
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
                                lang.name,
                                style: theme.textTheme.bodyMedium,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
                onSelected: (String? code) async {
                  if (code == null) return;
                  await onAppLanguageChanged(code);
                },
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        _buildLanguageRow(
          context: context,
          theme: theme,
          outlineBorder: outlineBorder,
          label: l10n.settingsLanguageLabelNative,
          description: l10n.settingsNativeLanguageDescription,
          finePrintStyle: finePrintStyle,
          dropdown: Consumer<LanguagesProvider>(
            builder: (context, langProvider, _) {
              final orderedItems = buildLearningLanguageOrderedItems(
                languages: langProvider.languages,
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
              return _buildDensePopupField<Language>(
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
                  _DensePopupEntry<Language>(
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
        _buildLanguageRow(
          context: context,
          theme: theme,
          outlineBorder: outlineBorder,
          label: l10n.settingsLanguageLabelLearning,
          description: l10n.settingsLearningLanguageDescription,
          finePrintStyle: finePrintStyle,
          dropdown: Consumer2<LanguagesProvider, LanguageActivityProvider>(
            builder: (context, langProvider, activityProvider, _) {
              final orderedItems = buildLearningLanguageOrderedItems(
                languages: langProvider.languages,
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

              return _buildDensePopupField<Language>(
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
        SettingsAppCourseModelSection(
          nativeLanguageCode: nativeLanguageCode,
          learningLanguageCode: learningLanguageCode,
        ),
      ],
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

  static List<_DensePopupEntry<Language>> _languageMenuEntries(
    BuildContext context,
    List<LearningLanguageOrderedItem> orderedItems,
  ) {
    final l10n = AppLocalizations.of(context)!;
    return orderedItems.map((item) {
      if (item is LearningLanguageSectionHeader) {
        return _DensePopupEntry<Language>(
          enabled: false,
          height: item.showDividerAbove ? 40 : 32,
          child: LanguageMenuSectionHeaderTile(
            header: item,
            label: languageMenuSectionLabel(l10n, item),
          ),
        );
      }
      final lang = item as Language;
      return _DensePopupEntry<Language>(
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

  Widget _buildDensePopupField<T>({
    required BuildContext context,
    required InputBorder outlineBorder,
    required Widget selectedChild,
    required List<_DensePopupEntry<T>> entries,
    required ValueChanged<T?> onSelected,
    bool enabled = true,
  }) {
    return DecoratedBox(
      decoration: ShapeDecoration(shape: outlineBorder),
      child: SizedBox(
        height: 48,
        child: PopupMenuButton<T?>(
          enabled: enabled,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 220),
          offset: const Offset(0, 40),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          onSelected: onSelected,
          itemBuilder: (BuildContext context) => entries
              .map(
                (entry) => PopupMenuItem<T?>(
                  value: entry.value,
                  enabled: entry.enabled,
                  height: entry.height,
                  child: entry.child,
                ),
              )
              .toList(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: [
                Expanded(child: selectedChild),
                Icon(
                  Icons.arrow_drop_down,
                  color: enabled
                      ? IconTheme.of(context).color
                      : Theme.of(context).disabledColor,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Widget _buildLanguageRow({
    required BuildContext context,
    required ThemeData theme,
    required InputBorder outlineBorder,
    required String label,
    required String description,
    required TextStyle? finePrintStyle,
    required Widget dropdown,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: finePrintStyle,
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 160,
          child: dropdown,
        ),
      ],
    );
  }
}

class _DensePopupEntry<T> {
  const _DensePopupEntry({
    this.value,
    required this.child,
    this.enabled = true,
    this.height = 44,
  });

  final T? value;
  final Widget child;
  final bool enabled;
  final double height;
}
