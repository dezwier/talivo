import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/providers/app_locale_provider.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';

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
  // Flutter asserts Dropdown itemHeight must be >= kMinInteractiveDimension (48).
  static const double _dropdownItemHeight = 48;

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
      dropdown: DropdownButtonFormField<ThemeMode>(
        value: themeMode,
        itemHeight: _dropdownItemHeight,
        decoration: InputDecoration(
          border: outlineBorder,
          enabledBorder: outlineBorder,
          focusedBorder: outlineBorder,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 6,
          ),
          isDense: true,
        ),
        isExpanded: true,
        isDense: true,
        items: [
          DropdownMenuItem(
            value: ThemeMode.light,
            child: Text(l10n.settingsAppearanceLight, style: theme.textTheme.bodyMedium),
          ),
          DropdownMenuItem(
            value: ThemeMode.dark,
            child: Text(l10n.settingsAppearanceDark, style: theme.textTheme.bodyMedium),
          ),
          DropdownMenuItem(
            value: ThemeMode.system,
            child: Text(l10n.settingsAppearanceDevice, style: theme.textTheme.bodyMedium),
          ),
        ],
        onChanged: (ThemeMode? value) {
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
              final currentCode = appLanguageCode ??
                  appLocale.locale?.languageCode ??
                  'en';
              final appLanguages = [
                Language(
                  code: 'en',
                  name: l10n.settingsAppLanguageEnglish,
                  hasGender: false,
                  hasMultipleArticles: false,
                ),
                Language(
                  code: 'nl',
                  name: l10n.settingsAppLanguageDutch,
                  hasGender: false,
                  hasMultipleArticles: false,
                ),
                Language(
                  code: 'lt',
                  name: l10n.settingsAppLanguageLithuanian,
                  hasGender: false,
                  hasMultipleArticles: false,
                ),
              ]..sort((a, b) => a.name.compareTo(b.name));
              return DropdownButtonFormField<String>(
                value: currentCode,
                itemHeight: _dropdownItemHeight,
                decoration: InputDecoration(
                  border: outlineBorder,
                  enabledBorder: outlineBorder,
                  focusedBorder: outlineBorder,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  isDense: true,
                ),
                isExpanded: true,
                isDense: true,
                items: appLanguages
                    .map(
                      (lang) => DropdownMenuItem<String>(
                        value: lang.code,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            LanguageFlagWidget(
                              languageCode: lang.code,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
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
                onChanged: (String? code) async {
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
              final languages = List<Language>.from(langProvider.languages)
                ..sort((a, b) =>
                    getLanguageDisplayName(context, a)
                        .compareTo(getLanguageDisplayName(context, b)));
              final idx = nativeLanguageCode != null && nativeLanguageCode!.isNotEmpty
                  ? languages.indexWhere((l) => l.code == nativeLanguageCode)
                  : -1;
              final value = idx >= 0 ? languages[idx] : null;
              return DropdownButtonFormField<Language?>(
                value: value,
                itemHeight: _dropdownItemHeight,
                decoration: InputDecoration(
                  border: outlineBorder,
                  enabledBorder: outlineBorder,
                  focusedBorder: outlineBorder,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  isDense: true,
                ),
                isExpanded: true,
                isDense: true,
                hint: Text(
                  '—',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
                items: [
                  DropdownMenuItem<Language?>(
                    value: null,
                    child: Text(
                      '—',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                  ),
                  ...languages.map(
                    (lang) => DropdownMenuItem<Language?>(
                      value: lang,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          LanguageFlagWidget(
                            languageCode: lang.code,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              getLanguageDisplayName(context, lang),
                              style: theme.textTheme.bodyMedium,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                onChanged: langProvider.isLoading
                    ? null
                    : (Language? lang) async {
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
          dropdown: Consumer<LanguagesProvider>(
            builder: (context, langProvider, _) {
              final languages = List<Language>.from(langProvider.languages)
                ..sort((a, b) =>
                    getLanguageDisplayName(context, a)
                        .compareTo(getLanguageDisplayName(context, b)));
              final idx = learningLanguageCode != null && learningLanguageCode!.isNotEmpty
                  ? languages.indexWhere((l) => l.code == learningLanguageCode)
                  : -1;
              final value = idx >= 0 ? languages[idx] : null;
              return DropdownButtonFormField<Language?>(
                value: value,
                itemHeight: _dropdownItemHeight,
                decoration: InputDecoration(
                  border: outlineBorder,
                  enabledBorder: outlineBorder,
                  focusedBorder: outlineBorder,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  isDense: true,
                ),
                isExpanded: true,
                isDense: true,
                hint: Text(
                  '—',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
                items: [
                  DropdownMenuItem<Language?>(
                    value: null,
                    child: Text(
                      '—',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                  ),
                  ...languages.map(
                    (lang) => DropdownMenuItem<Language?>(
                      value: lang,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          LanguageFlagWidget(
                            languageCode: lang.code,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              getLanguageDisplayName(context, lang),
                              style: theme.textTheme.bodyMedium,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                onChanged: langProvider.isLoading
                    ? null
                    : (Language? lang) async {
                        await onLearningLanguageChanged(lang?.code);
                      },
              );
            },
          ),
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
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: () async {
                    await auth.updatePushPreferences(
                      pushCardCreationEnabled: !user.pushCardCreationEnabled,
                    );
                  },
                  child: Row(
                    children: [
                      Checkbox(
                        value: user.pushCardCreationEnabled,
                        visualDensity: checkboxDensity,
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        onChanged: (value) async {
                          if (value != null) await auth.updatePushPreferences(pushCardCreationEnabled: value);
                        },
                      ),
                      Flexible(
                        child: Text(
                          l10n.settingsNotificationsCardCreation,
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
                          if (value != null) await auth.updatePushPreferences(pushCardsDueEnabled: value);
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
                          if (value != null) await auth.updatePushPreferences(pushDailyReminderEnabled: value);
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
                            final picked = await showTimePicker(context: context, initialTime: initial);
                            if (picked != null && context.mounted) {
                              final snapped = TimeOfDay(
                                hour: picked.hour,
                                minute: _snapToStep(picked.minute),
                              );
                              await auth.updatePushPreferences(
                                dailyReminderMinutes: snapped.hour * 60 + snapped.minute,
                              );
                            }
                          },
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.schedule, size: 18, color: theme.colorScheme.primary),
                              const SizedBox(width: 4),
                              Text(
                                formatDailyReminderMinutes(user.dailyReminderMinutes),
                                style: smallLabelStyle?.copyWith(color: theme.colorScheme.primary),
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
                          if (value != null) await auth.updatePushPreferences(pushTrophyEnabled: value);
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
                            await auth.updatePushPreferences(pushSharingEnabled: value);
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
                      pushFriendRequestsEnabled: !user.pushFriendRequestsEnabled,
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
                            await auth.updatePushPreferences(pushFriendRequestsEnabled: value);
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
