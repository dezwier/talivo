// One-off script to rename ARB keys per the strict naming convention.
// Run from app dir: dart run tool/arb_rename_keys.dart
// Pass --dart to also update Dart references in lib/.

import 'dart:convert';
import 'dart:io';

void main(List<String> args) {
  final mapping = _buildMapping();

  if (args.contains('--dart')) {
    _updateDartFiles(mapping);
  } else {
    final l10nDir = Directory('lib/src/l10n');
    for (final f in l10nDir.listSync()) {
      if (f is File && f.path.endsWith('.arb')) {
        _processFile(f as File, mapping);
      }
    }
  }
}

void _updateDartFiles(Map<String, String> mapping) {
  // Only keys that changed (old != new); sort by oldKey length descending
  // so "createCardTitle" is replaced before "create".
  final entries = mapping.entries
      .where((e) => !e.key.startsWith('@') && e.key != e.value)
      .toList()
    ..sort((a, b) => b.key.length.compareTo(a.key.length));

  final libDir = Directory('lib');
  for (final entity in libDir.listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    var content = entity.readAsStringSync();
    var changed = false;
    for (final e in entries) {
      final oldKey = e.key;
      final newKey = e.value;
      // Replace l10n.oldKey and AppLocalizations.of(context)!.oldKey only when
      // oldKey is not followed by more identifier characters (word boundary).
      final l10nPattern = RegExp('l10n\\.${RegExp.escape(oldKey)}(?![a-zA-Z0-9_])');
      final appPattern = RegExp('AppLocalizations\\.of\\(context\\)!\\.${RegExp.escape(oldKey)}(?![a-zA-Z0-9_])');
      final before = content;
      content = content
          .replaceAllMapped(l10nPattern, (_) => 'l10n.$newKey')
          .replaceAllMapped(appPattern, (_) => 'AppLocalizations.of(context)!.$newKey');
      if (content != before) changed = true;
    }
    if (changed) {
      entity.writeAsStringSync(content);
      print('Updated ${entity.path}');
    }
  }
}

Map<String, String> _buildMapping() {
  return {
    // nav
    'create': 'navCreate',
    'dictionary': 'navDictionary',
    'learn': 'navLearn',
    'topicIslands': 'navTopicIslands',
    'profile': 'navProfile',
    // settings
    'settings': 'settingsTitle',
    'nativeLanguage': 'settingsNativeLanguage',
    'learningLanguage': 'settingsLearningLanguage',
    'appLanguage': 'settingsAppLanguage',
    'settingsSavedSuccessfully': 'settingsSavedSuccessfully',
    'appLanguageChanged': 'settingsAppLanguageChanged',
    'appLanguageEnglish': 'settingsAppLanguageEnglish',
    'appLanguageDutch': 'settingsAppLanguageDutch',
    'appLanguageLithuanian': 'settingsAppLanguageLithuanian',
    'darkTheme': 'settingsDarkTheme',
    // lang
    'languageNameEs': 'langEs',
    'languageNameIt': 'langIt',
    'languageNameFr': 'langFr',
    'languageNameDe': 'langDe',
    'languageNameJa': 'langJa',
    'languageNamePt': 'langPt',
    'languageNameAr': 'langAr',
    // about
    'close': 'aboutClose',
    'versionLabel': 'aboutVersionLabel',
    '@versionLabel': '@aboutVersionLabel',
    'welcomeToTalivo': 'aboutWelcomeToTalivo',
    'welcomeSubtitle': 'aboutWelcomeSubtitle',
    'introduction': 'aboutIntroduction',
    'structure': 'aboutStructure',
    'reasonOfExistence': 'aboutReasonOfExistence',
    'scienceBehindLanguageAcquisition': 'aboutScienceBehindLanguageAcquisition',
    'createDrawerDescription': 'aboutCreateDrawerDescription',
    'dictionaryDrawerDescription': 'aboutDictionaryDrawerDescription',
    'learnDrawerDescription': 'aboutLearnDrawerDescription',
    'topicIslandsDrawerDescription': 'aboutTopicIslandsDrawerDescription',
    'profileDrawerDescription': 'aboutProfileDrawerDescription',
    'missionIntro': 'aboutMissionIntro',
    'effectiveLearningMethod': 'aboutEffectiveLearningMethod',
    'effectiveLearningMethodBody': 'aboutEffectiveLearningMethodBody',
    'funFactor': 'aboutFunFactor',
    'funFactorBody': 'aboutFunFactorBody',
    'scienceIntro': 'aboutScienceIntro',
    'pronunciationFirst': 'aboutPronunciationFirst',
    'pronunciationFirstBody': 'aboutPronunciationFirstBody',
    'personalConnection': 'aboutPersonalConnection',
    'personalConnectionBody': 'aboutPersonalConnectionBody',
    'topicIslandsScience': 'aboutTopicIslandsScience',
    'topicIslandsScienceBody': 'aboutTopicIslandsScienceBody',
    'spacedRepetition': 'aboutSpacedRepetition',
    'spacedRepetitionBody': 'aboutSpacedRepetitionBody',
    'learnIntro': 'aboutLearnIntro',
    'whatIsLeitner': 'aboutWhatIsLeitner',
    'leitnerDescription': 'aboutLeitnerDescription',
    'howItWorks': 'aboutHowItWorks',
    'howItWorksBullets': 'aboutHowItWorksBullets',
    'reviewIntervalsBins': 'aboutReviewIntervalsBins',
    'binLabel': 'aboutBinLabel',
    '@binLabel': '@aboutBinLabel',
    'afterInterval': 'aboutAfterInterval',
    '@afterInterval': '@aboutAfterInterval',
    'timeUnitMonth': 'aboutTimeUnitMonth',
    'timeUnitMonths': 'aboutTimeUnitMonths',
    'timeUnitWeek': 'aboutTimeUnitWeek',
    'timeUnitWeeks': 'aboutTimeUnitWeeks',
    'timeUnitDay': 'aboutTimeUnitDay',
    'timeUnitDays': 'aboutTimeUnitDays',
    'timeUnitHour': 'aboutTimeUnitHour',
    'timeUnitHours': 'aboutTimeUnitHours',
    // profile
    'leaderboards': 'profileLeaderboards',
    'logout': 'profileLogout',
    'cardsMade': 'profileCardsMade',
    'timePerDay': 'profileTimePerDay',
    'exerciseCalendar': 'profileExerciseCalendar',
    'accountTab': 'profileAccountTab',
    'subscriptionStatus': 'profileSubscriptionStatus',
    'free': 'profileFree',
    'subscribed': 'profileSubscribed',
    'cardsTodayQuota': 'profileCardsTodayQuota',
    '@cardsTodayQuota': '@profileCardsTodayQuota',
    'cardsPerDayLimit': 'profileCardsPerDayLimit',
    '@cardsPerDayLimit': '@profileCardsPerDayLimit',
    'emailAndPassword': 'profileEmailAndPassword',
    'currentPassword': 'profileCurrentPassword',
    'newPassword': 'profileNewPassword',
    'confirmNewPassword': 'profileConfirmNewPassword',
    'signInMethods': 'profileSignInMethods',
    'linked': 'profileLinked',
    'link': 'profileLink',
    'unlink': 'profileUnlink',
    'fullNameLabel': 'profileFullNameLabel',
    'usernameLabel': 'profileUsernameLabel',
    'googleAccountLinked': 'profileGoogleAccountLinked',
    'appleAccountLinked': 'profileAppleAccountLinked',
    'failedToLink': 'profileFailedToLink',
    'unlinkAccountTitle': 'profileUnlinkAccountTitle',
    'unlinkAccountMessage': 'profileUnlinkAccountMessage',
    '@unlinkAccountMessage': '@profileUnlinkAccountMessage',
    'unlinked': 'profileUnlinked',
    'cannotUnlink': 'profileCannotUnlink',
    'currentPasswordRequired': 'profileCurrentPasswordRequired',
    'pleaseWaitUsernameCheck': 'profilePleaseWaitUsernameCheck',
    'failedToUpdateProfile': 'profileFailedToUpdateProfile',
    'failedToUpdateLanguages': 'profileFailedToUpdateLanguages',
    'usernameRequired': 'profileUsernameRequired',
    'usernameMin3': 'profileUsernameMin3',
    'usernameMax50': 'profileUsernameMax50',
    'usernameNotAvailable': 'profileUsernameNotAvailable',
    'accountError': 'profileAccountError',
    '@accountError': '@profileAccountError',
    'errorCheckingUsername': 'profileErrorCheckingUsername',
    // auth
    'signIn': 'authSignIn',
    'signUp': 'authSignUp',
    'usernameOrEmail': 'authUsernameOrEmail',
    'usernameOrEmailHint': 'authUsernameOrEmailHint',
    'passwordLabel': 'authPasswordLabel',
    'passwordHint': 'authPasswordHint',
    'welcomeBack': 'authWelcomeBack',
    'orContinueWith': 'authOrContinueWith',
    'selectNativeAndLearningLanguage': 'authSelectNativeAndLearningLanguage',
    'createAnAccount': 'authCreateAnAccount',
    'chooseUsername': 'authChooseUsername',
    'enterEmail': 'authEnterEmail',
    'emailLabel': 'authEmailLabel',
    'passwordCreateHint': 'authPasswordCreateHint',
    'createAccountButton': 'authCreateAccountButton',
    'selectNativeLanguage': 'authSelectNativeLanguage',
    'selectLearningLanguage': 'authSelectLearningLanguage',
    'debugQuickLogin': 'authDebugQuickLogin',
    'pleaseFillAllFields': 'authPleaseFillAllFields',
    'passwordMin6Characters': 'authPasswordMin6Characters',
    'pleaseSelectNativeLanguage': 'authPleaseSelectNativeLanguage',
    'createPasswordHint': 'authCreatePasswordHint',
    'emailRequired': 'authEmailRequired',
    'validEmail': 'authValidEmail',
    'passwordsDoNotMatch': 'authPasswordsDoNotMatch',
    // common
    'retry': 'commonRetry',
    'minutesShort': 'commonMinutesShort',
    '@minutesShort': '@commonMinutesShort',
    'summaryCreated': 'commonSummaryCreated',
    'summaryLearning': 'commonSummaryLearning',
    'summaryGraduated': 'commonSummaryGraduated',
    'summaryWords': 'commonSummaryWords',
    'tutorialTapToContinue': 'commonTutorialTapToContinue',
    'tutorialPrevious': 'commonTutorialPrevious',
    'tutorialNext': 'commonTutorialNext',
    'tutorialDone': 'commonTutorialDone',
    'saveButton': 'commonSaveButton',
    'cancelButton': 'commonCancelButton',
    'editButton': 'commonEditButton',
    'deleteButton': 'commonDeleteButton',
    'continueButton': 'commonContinueButton',
    'loading': 'commonLoading',
    'emptyLabel': 'commonEmptyLabel',
    'clearTooltip': 'commonClearTooltip',
    'checkingQuota': 'commonCheckingQuota',
    'copiedToClipboard': 'commonCopiedToClipboard',
    'pleaseEnterTitle': 'commonPleaseEnterTitle',
    // learn
    'readyToLearn': 'learnReadyToLearn',
    'howToUseLearn': 'learnHowToUseLearn',
    'newCards': 'learnNewCards',
    'learningCards': 'learnLearningCards',
    'graduatedCards': 'learnGraduatedCards',
    'dueForReview': 'learnDueForReview',
    'totalLabel': 'learnTotalLabel',
    'reviewBins': 'learnReviewBins',
    'showAllBins': 'learnShowAllBins',
    'zoomToLearningBins': 'learnZoomToLearningBins',
    'startLesson': 'learnStartLesson',
    'startReview': 'learnStartReview',
    'nextReviewAt': 'learnNextReviewAt',
    '@nextReviewAt': '@learnNextReviewAt',
    'learnScreenDescription': 'learnScreenDescription',
    'tutorialLearnIntro': 'learnTutorialIntro',
    'tutorialLearnBins': 'learnTutorialBins',
    'tutorialLearnCounters': 'learnTutorialCounters',
    'tutorialLearnFilters': 'learnTutorialFilters',
    'tutorialLearnStart': 'learnTutorialStart',
    // create
    'createScreenTitle': 'createScreenTitle',
    'createScreenDescription': 'createScreenDescription',
    'createCardTitle': 'createCardTitle',
    'howToCreateCard': 'createHowToCreateCard',
    'captionLabel': 'createCaptionLabel',
    'captionHint': 'createCaptionHint',
    'captionRequired': 'createCaptionRequired',
    'advancedLabel': 'createAdvancedLabel',
    'descriptionLabel': 'createDescriptionLabel',
    'descriptionHint': 'createDescriptionHint',
    'attributionLabel': 'createAttributionLabel',
    'attributionHint': 'createAttributionHint',
    'createConceptButton': 'createConceptButton',
    'createCardButton': 'createCardButton',
    'tutorialCreateIntro': 'createTutorialIntro',
    'tutorialCreateImage': 'createTutorialImage',
    'tutorialCreateCaption': 'createTutorialCaption',
    'tutorialCreateTopics': 'createTutorialTopics',
    'tutorialCreateButton': 'createTutorialButton',
    'createCardCreatedInSingle': 'createCardCreatedInSingle',
    '@createCardCreatedInSingle': '@createCardCreatedInSingle',
    'createCardCreatedInMultiple': 'createCardCreatedInMultiple',
    '@createCardCreatedInMultiple': '@createCardCreatedInMultiple',
    'notifyWhenCardReady': 'createNotifyWhenCardReady',
    'cardAvailableInDictionarySoon': 'createCardAvailableInDictionarySoon',
    'createCardsRemainingToday': 'createCardsRemainingToday',
    '@createCardsRemainingToday': '@createCardsRemainingToday',
    'failedToCreateConcept': 'createFailedToCreateConcept',
    'createTopicIslandTitle': 'createCreateTopicIslandTitle',
    'createButton': 'createCreateButton',
    'editConceptTitle': 'createEditConceptTitle',
    'editConceptCaptionHint': 'createEditConceptCaptionHint',
    'editConceptDescriptionHint': 'createEditConceptDescriptionHint',
    'conceptDeletedSuccessfully': 'createConceptDeletedSuccessfully',
    'failedToDeleteConcept': 'createFailedToDeleteConcept',
    '@failedToDeleteConcept': '@createFailedToDeleteConcept',
    'notifiedWhenCardUpdated': 'createNotifiedWhenCardUpdated',
    'changesSaved': 'createChangesSaved',
    'photoDateAndTimeLabel': 'createPhotoDateAndTimeLabel',
    'setPhotoDateAndTime': 'createSetPhotoDateAndTime',
    'conceptDeleteTitle': 'createConceptDeleteTitle',
    'conceptDeleteMessage': 'createConceptDeleteMessage',
    'editQuotaExceededMessage': 'createEditQuotaExceededMessage',
    'editQuotaInfoWithLimit': 'createEditQuotaInfoWithLimit',
    '@editQuotaInfoWithLimit': '@createEditQuotaInfoWithLimit',
    'editQuotaInfoNoLimit': 'createEditQuotaInfoNoLimit',
    '@editQuotaInfoNoLimit': '@createEditQuotaInfoNoLimit',
    'imageUploadSuccess': 'createImageUploadSuccess',
    'imageUploadFailed': 'createImageUploadFailed',
    'imagePickError': 'createImagePickError',
    // dictionary
    'dictionaryScreenDescription': 'dictionaryScreenDescription',
    'howToUseDictionary': 'dictionaryHowToUseDictionary',
    'conceptCardNotFound': 'dictionaryConceptCardNotFound',
    'conceptCardDeletedHint': 'dictionaryConceptCardDeletedHint',
    'conceptNotFound': 'dictionaryConceptNotFound',
    'conceptCardBeingUpdated': 'dictionaryConceptCardBeingUpdated',
    'conceptSingular': 'dictionaryConceptSingular',
    'conceptPlural': 'dictionaryConceptPlural',
    'filteredLabel': 'dictionaryFilteredLabel',
    'tutorialDictionaryIntro': 'dictionaryTutorialIntro',
    'tutorialDictionaryImageCaption': 'dictionaryTutorialImageCaption',
    'tutorialDictionaryGenerated': 'dictionaryTutorialGenerated',
    'tutorialDictionaryGenerate': 'dictionaryTutorialGenerate',
    'tutorialDictionaryExport': 'dictionaryTutorialExport',
    'tutorialDictionaryFilter': 'dictionaryTutorialFilter',
    'exportFlashcardsTitle': 'dictionaryExportFlashcardsTitle',
    'setNativeAndLearningLanguageToExport': 'dictionarySetNativeAndLearningLanguageToExport',
    'noConceptsToExport': 'dictionaryNoConceptsToExport',
    'exporting': 'dictionaryExporting',
    'flashcardsExportedSuccessfully': 'dictionaryFlashcardsExportedSuccessfully',
    'failedToExportFlashcards': 'dictionaryFailedToExportFlashcards',
    'exportError': 'dictionaryExportError',
    '@exportError': '@dictionaryExportError',
    'exportWhatWillBeExported': 'dictionaryExportWhatWillBeExported',
    'exportDescription': 'dictionaryExportDescription',
    'exportFrontLabel': 'dictionaryExportFrontLabel',
    'exportBackLabel': 'dictionaryExportBackLabel',
    'exportButton': 'dictionaryExportButton',
    'generateWithAITitle': 'dictionaryGenerateWithAITitle',
    'generationRequestedForCards': 'dictionaryGenerationRequestedForCards',
    '@generationRequestedForCards': '@dictionaryGenerationRequestedForCards',
    'generateOnlyOwnCardsHint': 'dictionaryGenerateOnlyOwnCardsHint',
    'generateLemmasButton': 'dictionaryGenerateLemmasButton',
    'generateStarting': 'dictionaryGenerateStarting',
    'cardsLeftForGenerationToday': 'dictionaryCardsLeftForGenerationToday',
    '@cardsLeftForGenerationToday': '@dictionaryCardsLeftForGenerationToday',
    'generateError': 'dictionaryGenerateError',
    '@generateError': '@dictionaryGenerateError',
    'lemmaGeneratedWithRemaining': 'dictionaryLemmaGeneratedWithRemaining',
    '@lemmaGeneratedWithRemaining': '@dictionaryLemmaGeneratedWithRemaining',
    'visibilitySortLabel': 'dictionaryVisibilitySortLabel',
    'visibilityLanguageLabel': 'dictionaryVisibilityLanguageLabel',
    'visibilityDisplayLabel': 'dictionaryVisibilityDisplayLabel',
    'noLanguagesAvailable': 'dictionaryNoLanguagesAvailable',
    'displayConceptInfo': 'dictionaryDisplayConceptInfo',
    'displayExtraInfo': 'dictionaryDisplayExtraInfo',
    'displayDescription': 'dictionaryDisplayDescription',
    'visibilityLabel': 'dictionaryVisibilityLabel',
    // topics
    'yourTopicIslands': 'topicsYourTopicIslands',
    'publicTopicIslands': 'topicsPublicTopicIslands',
    'showAll': 'topicsShowAll',
    'showLess': 'topicsShowLess',
    'noPublicTopicsAvailable': 'topicsNoPublicTopicsAvailable',
    'yourTopicsEmptyDescription': 'topicsYourTopicsEmptyDescription',
    'editTopicIslandTitle': 'topicsEditTopicIslandTitle',
    'topicTitleLabel': 'topicsTopicTitleLabel',
    'topicTitleHint': 'topicsTopicTitleHint',
    'topicIconLabel': 'topicsTopicIconLabel',
    'topicIconHint': 'topicsTopicIconHint',
    'topicDescriptionLabel': 'topicsTopicDescriptionLabel',
    'topicDescriptionHint': 'topicsTopicDescriptionHint',
    'privateLabel': 'topicsPrivateLabel',
    'publicLabel': 'topicsPublicLabel',
    'topicCreatedSuccess': 'topicsTopicCreatedSuccess',
    'topicCreateFailed': 'topicsTopicCreateFailed',
    'pleaseLogInToCreateTopics': 'topicsPleaseLogInToCreateTopics',
    'deleteTopicButton': 'topicsDeleteTopicButton',
    'deleteTopicConfirmTitle': 'topicsDeleteTopicConfirmTitle',
    'deleteTopicConfirmMessage': 'topicsDeleteTopicConfirmMessage',
    'topicDeletedSuccess': 'topicsTopicDeletedSuccess',
    'topicDeleteFailed': 'topicsTopicDeleteFailed',
    'topicUpdatedSuccess': 'topicsTopicUpdatedSuccess',
    'topicUpdateFailed': 'topicsTopicUpdateFailed',
    'makeTopicPublicTitle': 'topicsMakeTopicPublicTitle',
    'makeTopicPublicMessage': 'topicsMakeTopicPublicMessage',
    '@makeTopicPublicMessage': '@topicsMakeTopicPublicMessage',
    'makeTopicPrivateTitle': 'topicsMakeTopicPrivateTitle',
    'makeTopicPrivateMessage': 'topicsMakeTopicPrivateMessage',
    '@makeTopicPrivateMessage': '@topicsMakeTopicPrivateMessage',
    'shareTopicIslandTitle': 'topicsShareTopicIslandTitle',
    'sharedWith': 'topicsSharedWith',
    'notSharedWithAnyone': 'topicsNotSharedWithAnyone',
    'shareWith': 'topicsShareWith',
    'searchByNameOrUsername': 'topicsSearchByNameOrUsername',
    'removeAccessTooltip': 'topicsRemoveAccessTooltip',
    'shareTooltip': 'topicsShareTooltip',
    'noOtherUsersToShareWith': 'topicsNoOtherUsersToShareWith',
    'noUsersMatchSearch': 'topicsNoUsersMatchSearch',
    'accessRemovedFor': 'topicsAccessRemovedFor',
    '@accessRemovedFor': '@topicsAccessRemovedFor',
    'failedToUnshare': 'topicsFailedToUnshare',
    'sharedWithUser': 'topicsSharedWithUser',
    '@sharedWithUser': '@topicsSharedWithUser',
    'failedToShare': 'topicsFailedToShare',
    'pleaseLogInToViewTopic': 'topicsPleaseLogInToViewTopic',
    'couldNotLoadTopic': 'topicsCouldNotLoadTopic',
    'shareTopicTooltip': 'topicsShareTopicTooltip',
    'topicSettingsTooltip': 'topicsTopicSettingsTooltip',
    'unfollowLabel': 'topicsUnfollowLabel',
    'followLabel': 'topicsFollowLabel',
    'errorLoadingItems': 'topicsErrorLoadingItems',
    'noItemsInTopic': 'topicsNoItemsInTopic',
    'addPhrasesToTopicHint': 'topicsAddPhrasesToTopicHint',
    'followUpdateFailed': 'topicsFollowUpdateFailed',
    'translationDeletedSuccess': 'topicsTranslationDeletedSuccess',
    'translationDeleteFailed': 'topicsTranslationDeleteFailed',
    'topicsScreenDescription': 'topicsScreenDescription',
    // filter
    'filtersTitle': 'filterFiltersTitle',
    'searchSectionLabel': 'filterSearchSectionLabel',
    'searchHint': 'filterSearchHint',
    'topicsSectionLabel': 'filterTopicsSectionLabel',
    'noTopicsAvailable': 'filterNoTopicsAvailable',
    'statusSectionLabel': 'filterStatusSectionLabel',
    'filterStatusNew': 'filterStatusNew',
    'filterStatusLearning': 'filterStatusLearning',
    'filterStatusGraduated': 'filterStatusGraduated',
    'filterStatusDue': 'filterStatusDue',
    'allOn': 'filterAllOn',
    'allOff': 'filterAllOff',
    // leaderboard
    'rankingsTitle': 'leaderboardRankingsTitle',
    'leaderboardCreated': 'leaderboardLeaderboardCreated',
    'leaderboardLearning': 'leaderboardLeaderboardLearning',
    'leaderboardGraduated': 'leaderboardLeaderboardGraduated',
    'leaderboardWords': 'leaderboardLeaderboardWords',
    'languageLearnersTitle': 'leaderboardLanguageLearnersTitle',
    'countLabelCards': 'leaderboardCountLabelCards',
    'countLabelWords': 'leaderboardCountLabelWords',
    'errorLoadingLeaderboards': 'leaderboardErrorLoadingLeaderboards',
    'unknownError': 'leaderboardUnknownError',
    'leaderboardLoadFailed': 'leaderboardLeaderboardLoadFailed',
    'pleaseLogInToViewProfiles': 'leaderboardPleaseLogInToViewProfiles',
    'filterTooltip': 'leaderboardFilterTooltip',
    'timeFrameThisWeek': 'leaderboardTimeFrameThisWeek',
    'timeFrameThisMonth': 'leaderboardTimeFrameThisMonth',
    'timeFrameAllTime': 'leaderboardTimeFrameAllTime',
    // notification
    'noNotificationsYet': 'notificationNoNotificationsYet',
    'tapToOpenTopic': 'notificationTapToOpenTopic',
    'tapToOpenCard': 'notificationTapToOpenCard',
    'tapToGoToDictionary': 'notificationTapToGoToDictionary',
    // aboutTalivo stays
  };
}

void _processFile(File file, Map<String, String> mapping) {
  final content = file.readAsStringSync();
  final map = jsonDecode(content) as Map<String, dynamic>;
  final newMap = <String, dynamic>{};
  for (final e in map.entries) {
    final newKey = mapping[e.key] ?? e.key;
    newMap[newKey] = e.value;
  }
  // Sort keys: @@locale first, then alphabetical for grouping
  final keys = newMap.keys.toList()
    ..sort((a, b) {
      if (a == '@@locale') return -1;
      if (b == '@@locale') return 1;
      return a.compareTo(b);
    });
  final sorted = <String, dynamic>{};
  for (final k in keys) {
    sorted[k] = newMap[k];
  }
  const encoder = JsonEncoder.withIndent('  ');
  file.writeAsStringSync(encoder.convert(sorted) + '\n');
  print('Updated ${file.path}');
}
