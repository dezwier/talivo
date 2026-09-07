import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';
import 'app_localizations_es.dart';
import 'app_localizations_it.dart';
import 'app_localizations_lt.dart';
import 'app_localizations_nl.dart';
import 'app_localizations_pt.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('de'),
    Locale('en'),
    Locale('es'),
    Locale('it'),
    Locale('lt'),
    Locale('nl'),
    Locale('pt')
  ];

  /// No description provided for @aboutAfterInterval.
  ///
  /// In en, this message translates to:
  /// **'After {interval}'**
  String aboutAfterInterval(Object interval);

  /// No description provided for @aboutBinLabel.
  ///
  /// In en, this message translates to:
  /// **'Bin {number}'**
  String aboutBinLabel(Object number);

  /// No description provided for @aboutClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get aboutClose;

  /// No description provided for @aboutCreateDrawerDescription.
  ///
  /// In en, this message translates to:
  /// **'This is where you create your cards.\n\nPick any image from your gallery and add a caption in any language of your choice. We recommend starting with short phrases and introducing new vocabulary as you go. There are hardly any limits, so let your creativity flow.\n\nCards can be enriched with topic decks, optional context (for more accurate translations), and an optional source (e.g. author, shown on the card).\n\nOnce ready, hit the \'Create\' button and your card will be generated in a few seconds. Head to Cards to see it.'**
  String get aboutCreateDrawerDescription;

  /// No description provided for @aboutDictionaryDrawerIntro.
  ///
  /// In en, this message translates to:
  /// **'This is where you can browse and manage your cards.\n\nHere you\'ll find cards you created yourself, cards in your own topic decks, and cards from community decks you follow. Tap any card for a closer view, then edit or delete where needed.\n\nBy default, cards are shown in your native and learning languages from your settings. Tap the speaker icon to hear pronunciation. You can also view IPA (International Phonetic Alphabet) symbols and optional descriptions for extra context.\n\nOn the lower right, you will find up to 3 buttons.'**
  String get aboutDictionaryDrawerIntro;

  /// No description provided for @aboutDictionaryDrawerFilterButton.
  ///
  /// In en, this message translates to:
  /// **'Filter button'**
  String get aboutDictionaryDrawerFilterButton;

  /// No description provided for @aboutDictionaryDrawerFilterButtonBody.
  ///
  /// In en, this message translates to:
  /// **'Use this to control which cards are visible and which parts or languages are shown per card. This is also where topic decks are managed: include your own islands, follow public ones, and share your islands with others.'**
  String get aboutDictionaryDrawerFilterButtonBody;

  /// No description provided for @aboutDictionaryDrawerModeButton.
  ///
  /// In en, this message translates to:
  /// **'Learning / Testing button'**
  String get aboutDictionaryDrawerModeButton;

  /// No description provided for @aboutDictionaryDrawerModeButtonBody.
  ///
  /// In en, this message translates to:
  /// **'Switches how card faces are laid out. In Learning mode, the front shows your learning language with full detail and the back shows your native language with grammar breakdown. In Testing mode, the front shows only the native phrase (like a physical flashcard) and the back reveals the full translation — so you can self-test before flipping.'**
  String get aboutDictionaryDrawerModeButtonBody;

  /// No description provided for @aboutDictionaryDrawerExportButton.
  ///
  /// In en, this message translates to:
  /// **'Export button'**
  String get aboutDictionaryDrawerExportButton;

  /// No description provided for @aboutDictionaryDrawerExportButtonBody.
  ///
  /// In en, this message translates to:
  /// **'Lets you export the visible - according to your filter settings - cards to a styled PDF in A7 format, which is suitable for printing to a physical card deck.'**
  String get aboutDictionaryDrawerExportButtonBody;

  /// No description provided for @aboutEffectiveLearningMethod.
  ///
  /// In en, this message translates to:
  /// **'Effective learning method'**
  String get aboutEffectiveLearningMethod;

  /// No description provided for @aboutEffectiveLearningMethodBody.
  ///
  /// In en, this message translates to:
  /// **'As explained in the next part on the science behind language acquisition, our exercises are designed to help you retain words and phrases, with a focus on pronunciation and personal connection. The human brain is capable of retaining a great deal - we want to put that potential to real use.'**
  String get aboutEffectiveLearningMethodBody;

  /// No description provided for @aboutFunFactor.
  ///
  /// In en, this message translates to:
  /// **'Fun factor'**
  String get aboutFunFactor;

  /// No description provided for @aboutFunFactorBody.
  ///
  /// In en, this message translates to:
  /// **'Using your own images and phrases makes learning a lot more engaging. Many people have hundreds of photos on their phones that rarely see the light of day. Talivo puts them to good use. Think of it as your own deck of personal memory cards; a photo album helping you build relevant vocabulary.'**
  String get aboutFunFactorBody;

  /// No description provided for @aboutGuideDrawerDescription.
  ///
  /// In en, this message translates to:
  /// **'Course is a CEFR path of short articles on pronunciation, writing, grammar, meaning, and usage. Finish a level to unlock the next. Open the catalog anytime to browse by topic or CEFR.'**
  String get aboutGuideDrawerDescription;

  /// No description provided for @aboutHowItWorks.
  ///
  /// In en, this message translates to:
  /// **'How It Works'**
  String get aboutHowItWorks;

  /// No description provided for @aboutHowItWorksBullets.
  ///
  /// In en, this message translates to:
  /// **'• Newly learned cards start in bin 1\n• Correct cards move to the next bin\n• Incorrect cards move down 2 bins (or bin 1)\n• Reaching bin 8 graduates the card\n• Cards in higher bins are reviewed less often'**
  String get aboutHowItWorksBullets;

  /// No description provided for @aboutIntroduction.
  ///
  /// In en, this message translates to:
  /// **'Introduction'**
  String get aboutIntroduction;

  /// No description provided for @aboutIpaMoreInfo.
  ///
  /// In en, this message translates to:
  /// **'More information'**
  String get aboutIpaMoreInfo;

  /// No description provided for @aboutIpaTitle.
  ///
  /// In en, this message translates to:
  /// **'International Phonetic Alphabet (IPA)'**
  String get aboutIpaTitle;

  /// No description provided for @aboutIpaWhatIs.
  ///
  /// In en, this message translates to:
  /// **'The International Phonetic Alphabet (IPA) is a standardized system of phonetic notation: one symbol per distinct sound. It is maintained by the International Phonetic Association and used worldwide for transcribing the sounds of any language. Learning IPA gives you a precise, unambiguous way to read and produce pronunciation.'**
  String get aboutIpaWhatIs;

  /// No description provided for @aboutIpaWhyEssential.
  ///
  /// In en, this message translates to:
  /// **'In language acquisition, IPA is essential because it gives you a consistent target for pronunciation across accents and languages, bridges the gap between spelling and sound (especially in irregular orthographies), supports self-correction and listening practice, and aligns with a pronunciation-first approach—like the one Talivo uses on every card.'**
  String get aboutIpaWhyEssential;

  /// No description provided for @aboutLearnIntro.
  ///
  /// In en, this message translates to:
  /// **'This is where you learn your cards, with all their vocabulary and language features.\n\nLessons and reviews are designed to get you acquainted with new translations, and to retain them in long term memory. Cards are placed into bins, so-called Leitner bins and the goal is to move up your cards to \'graduate\' them.'**
  String get aboutLearnIntro;

  /// No description provided for @aboutLeitnerDescription.
  ///
  /// In en, this message translates to:
  /// **'The Leitner System is a spaced repetition learning method. Cards are organized into bins based on how well you know them. When you answer correctly, cards move to higher bins with longer review times. When you answer incorrectly, cards move to lower bins for more frequent review.'**
  String get aboutLeitnerDescription;

  /// No description provided for @aboutMissionIntro.
  ///
  /// In en, this message translates to:
  /// **'We want to help people learn a language in a fun and effective way. Here is how we do that.'**
  String get aboutMissionIntro;

  /// No description provided for @aboutPersonalConnection.
  ///
  /// In en, this message translates to:
  /// **'Personal Connection'**
  String get aboutPersonalConnection;

  /// No description provided for @aboutPersonalConnectionBody.
  ///
  /// In en, this message translates to:
  /// **'Create your own flashcards. As you use your own photos and captions, you build stronger connections and retain longer. Where other apps may show words only, we think it is vital to enrich them with images, sound and memory. Also using phrases rather than words introduces real-life context and fires more connections.'**
  String get aboutPersonalConnectionBody;

  /// No description provided for @aboutProfileDrawerDescription.
  ///
  /// In en, this message translates to:
  /// **'This is where you find your profile, leaderboards, and account settings.'**
  String get aboutProfileDrawerDescription;

  /// No description provided for @aboutPronunciationFirst.
  ///
  /// In en, this message translates to:
  /// **'Pronunciation first'**
  String get aboutPronunciationFirst;

  /// No description provided for @aboutPronunciationFirstBody.
  ///
  /// In en, this message translates to:
  /// **'Understanding the sound system of your target language is critical to sound like a native. That\'s why every card comes with audio recording and IPA pronunciation symbols. We also strongly recommend using your keyboard microphone to record your input in the free-cloze exercises.'**
  String get aboutPronunciationFirstBody;

  /// No description provided for @aboutReasonOfExistence.
  ///
  /// In en, this message translates to:
  /// **'Reason of existence'**
  String get aboutReasonOfExistence;

  /// No description provided for @aboutReviewIntervalsBins.
  ///
  /// In en, this message translates to:
  /// **'Review Intervals (bins 1–15)'**
  String get aboutReviewIntervalsBins;

  /// No description provided for @aboutScienceBehindLanguageAcquisition.
  ///
  /// In en, this message translates to:
  /// **'Science behind language acquisition'**
  String get aboutScienceBehindLanguageAcquisition;

  /// No description provided for @aboutScienceIntro.
  ///
  /// In en, this message translates to:
  /// **'Talivo is built on 4 principles that make language learning more effective.'**
  String get aboutScienceIntro;

  /// No description provided for @aboutSpacedRepetition.
  ///
  /// In en, this message translates to:
  /// **'Spaced Repetition'**
  String get aboutSpacedRepetition;

  /// No description provided for @aboutSpacedRepetitionBody.
  ///
  /// In en, this message translates to:
  /// **'Reviews are scheduled using the Leitner system so you see cards when you\'re about to forget them. This strengthens long-term retention without wasting time on material you already know. Complete exercises to move cards up bins and graduate them.'**
  String get aboutSpacedRepetitionBody;

  /// No description provided for @aboutStructure.
  ///
  /// In en, this message translates to:
  /// **'Structure'**
  String get aboutStructure;

  /// No description provided for @aboutPolicies.
  ///
  /// In en, this message translates to:
  /// **'Policies'**
  String get aboutPolicies;

  /// No description provided for @aboutTalivo.
  ///
  /// In en, this message translates to:
  /// **'About Talivo'**
  String get aboutTalivo;

  /// No description provided for @aboutTimeUnitDay.
  ///
  /// In en, this message translates to:
  /// **'day'**
  String get aboutTimeUnitDay;

  /// No description provided for @aboutTimeUnitDays.
  ///
  /// In en, this message translates to:
  /// **'days'**
  String get aboutTimeUnitDays;

  /// No description provided for @aboutTimeUnitHour.
  ///
  /// In en, this message translates to:
  /// **'hour'**
  String get aboutTimeUnitHour;

  /// No description provided for @aboutTimeUnitHours.
  ///
  /// In en, this message translates to:
  /// **'hours'**
  String get aboutTimeUnitHours;

  /// No description provided for @aboutTimeUnitMonth.
  ///
  /// In en, this message translates to:
  /// **'month'**
  String get aboutTimeUnitMonth;

  /// No description provided for @aboutTimeUnitMonths.
  ///
  /// In en, this message translates to:
  /// **'months'**
  String get aboutTimeUnitMonths;

  /// No description provided for @aboutTimeUnitWeek.
  ///
  /// In en, this message translates to:
  /// **'week'**
  String get aboutTimeUnitWeek;

  /// No description provided for @aboutTimeUnitWeeks.
  ///
  /// In en, this message translates to:
  /// **'weeks'**
  String get aboutTimeUnitWeeks;

  /// No description provided for @aboutTopicIslandsScience.
  ///
  /// In en, this message translates to:
  /// **'Topic Decks'**
  String get aboutTopicIslandsScience;

  /// No description provided for @aboutTopicIslandsScienceBody.
  ///
  /// In en, this message translates to:
  /// **'Build small islands of vocabulary and phrases around topics that matter to you - introducing yourself, work interactions, travel interactions, famous quotes, or any scenario you want to master. Each topic deck keeps related language in one place so you can practice in context.'**
  String get aboutTopicIslandsScienceBody;

  /// No description provided for @aboutVersionLabel.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String aboutVersionLabel(Object version);

  /// No description provided for @aboutWelcomeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your learning companion that applies the science behind language acquisition in a fun, effective and personal way.'**
  String get aboutWelcomeSubtitle;

  /// No description provided for @aboutWelcomeToTalivo.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Talivo'**
  String get aboutWelcomeToTalivo;

  /// No description provided for @aboutWhatIsLeitner.
  ///
  /// In en, this message translates to:
  /// **'What is the Leitner System?'**
  String get aboutWhatIsLeitner;

  /// No description provided for @authChooseUsername.
  ///
  /// In en, this message translates to:
  /// **'Choose a username'**
  String get authChooseUsername;

  /// No description provided for @authCreateAccountButton.
  ///
  /// In en, this message translates to:
  /// **'Create Account'**
  String get authCreateAccountButton;

  /// No description provided for @authCreateAnAccount.
  ///
  /// In en, this message translates to:
  /// **'Create an account'**
  String get authCreateAnAccount;

  /// No description provided for @authDebugQuickLogin.
  ///
  /// In en, this message translates to:
  /// **'Debug: Quick Login'**
  String get authDebugQuickLogin;

  /// No description provided for @authEmailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get authEmailLabel;

  /// No description provided for @authEmailRequired.
  ///
  /// In en, this message translates to:
  /// **'Email is required'**
  String get authEmailRequired;

  /// No description provided for @authEnterEmail.
  ///
  /// In en, this message translates to:
  /// **'Enter your email address'**
  String get authEnterEmail;

  /// No description provided for @authOrContinueWith.
  ///
  /// In en, this message translates to:
  /// **'or continue with'**
  String get authOrContinueWith;

  /// No description provided for @authPasswordCreateHint.
  ///
  /// In en, this message translates to:
  /// **'Create a password (min 6 characters)'**
  String get authPasswordCreateHint;

  /// No description provided for @authPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'Enter your password'**
  String get authPasswordHint;

  /// No description provided for @authPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get authPasswordLabel;

  /// No description provided for @authPasswordMin6Characters.
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 6 characters'**
  String get authPasswordMin6Characters;

  /// No description provided for @authPasswordsDoNotMatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get authPasswordsDoNotMatch;

  /// No description provided for @authSelectLearningLanguage.
  ///
  /// In en, this message translates to:
  /// **'Select learning language'**
  String get authSelectLearningLanguage;

  /// No description provided for @authSelectNativeAndLearningLanguage.
  ///
  /// In en, this message translates to:
  /// **'Please select native and learning language'**
  String get authSelectNativeAndLearningLanguage;

  /// No description provided for @authSelectNativeLanguage.
  ///
  /// In en, this message translates to:
  /// **'Select native language'**
  String get authSelectNativeLanguage;

  /// No description provided for @authSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get authSignIn;

  /// No description provided for @authSignUp.
  ///
  /// In en, this message translates to:
  /// **'Sign Up'**
  String get authSignUp;

  /// No description provided for @authAccountNotFoundGoToSignUp.
  ///
  /// In en, this message translates to:
  /// **'This email is not registered. Please go to the Sign up tab to create an account.'**
  String get authAccountNotFoundGoToSignUp;

  /// No description provided for @authGoToSignUpButton.
  ///
  /// In en, this message translates to:
  /// **'Go to Sign up'**
  String get authGoToSignUpButton;

  /// No description provided for @authEmailHint.
  ///
  /// In en, this message translates to:
  /// **'Enter your email'**
  String get authEmailHint;

  /// No description provided for @authForgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get authForgotPassword;

  /// No description provided for @authForgotPasswordDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset password'**
  String get authForgotPasswordDialogTitle;

  /// No description provided for @authForgotPasswordDialogMessage.
  ///
  /// In en, this message translates to:
  /// **'Enter your email and we\'ll send you a link to reset your password.'**
  String get authForgotPasswordDialogMessage;

  /// No description provided for @authSendResetLink.
  ///
  /// In en, this message translates to:
  /// **'Send reset link'**
  String get authSendResetLink;

  /// No description provided for @authResetEmailSent.
  ///
  /// In en, this message translates to:
  /// **'Check your email for a link to reset your password.'**
  String get authResetEmailSent;

  /// No description provided for @authValidEmail.
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid email'**
  String get authValidEmail;

  /// No description provided for @authWelcomeBack.
  ///
  /// In en, this message translates to:
  /// **'Welcome back'**
  String get authWelcomeBack;

  /// No description provided for @authSessionExpired.
  ///
  /// In en, this message translates to:
  /// **'Session expired. Please log in again.'**
  String get authSessionExpired;

  /// No description provided for @authDontHaveAccountHeadToSignUp.
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account? Sign up!'**
  String get authDontHaveAccountHeadToSignUp;

  /// No description provided for @authAlreadyHaveAccountHeadToSignIn.
  ///
  /// In en, this message translates to:
  /// **'Already have an account? Sign in!'**
  String get authAlreadyHaveAccountHeadToSignIn;

  /// No description provided for @authLanguageOnboardingTitle.
  ///
  /// In en, this message translates to:
  /// **'Your languages'**
  String get authLanguageOnboardingTitle;

  /// No description provided for @authLanguageOnboardingNativeQuestion.
  ///
  /// In en, this message translates to:
  /// **'What is your native language?'**
  String get authLanguageOnboardingNativeQuestion;

  /// No description provided for @authLanguageOnboardingLearningQuestion.
  ///
  /// In en, this message translates to:
  /// **'Which language do you want to learn?'**
  String get authLanguageOnboardingLearningQuestion;

  /// No description provided for @commonCancelButton.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get commonCancelButton;

  /// No description provided for @commonCheckingQuota.
  ///
  /// In en, this message translates to:
  /// **'Checking quota…'**
  String get commonCheckingQuota;

  /// No description provided for @commonClearTooltip.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get commonClearTooltip;

  /// No description provided for @commonContinueButton.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get commonContinueButton;

  /// No description provided for @commonCopiedToClipboard.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get commonCopiedToClipboard;

  /// No description provided for @commonDeleteButton.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get commonDeleteButton;

  /// No description provided for @commonEditButton.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get commonEditButton;

  /// No description provided for @commonManageButton.
  ///
  /// In en, this message translates to:
  /// **'Manage'**
  String get commonManageButton;

  /// No description provided for @commonMinutesShort.
  ///
  /// In en, this message translates to:
  /// **'{count} min'**
  String commonMinutesShort(Object count);

  /// No description provided for @commonPleaseEnterTitle.
  ///
  /// In en, this message translates to:
  /// **'Please enter a title'**
  String get commonPleaseEnterTitle;

  /// No description provided for @commonRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get commonRetry;

  /// No description provided for @commonSaveButton.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get commonSaveButton;

  /// No description provided for @commonSummaryCreated.
  ///
  /// In en, this message translates to:
  /// **'Created'**
  String get commonSummaryCreated;

  /// No description provided for @commonSummaryGraduated.
  ///
  /// In en, this message translates to:
  /// **'Graduated'**
  String get commonSummaryGraduated;

  /// No description provided for @commonSummaryLearning.
  ///
  /// In en, this message translates to:
  /// **'Learning'**
  String get commonSummaryLearning;

  /// No description provided for @commonSummaryWords.
  ///
  /// In en, this message translates to:
  /// **'Words'**
  String get commonSummaryWords;

  /// No description provided for @commonTips.
  ///
  /// In en, this message translates to:
  /// **'Tips'**
  String get commonTips;

  /// No description provided for @commonTutorialDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get commonTutorialDone;

  /// No description provided for @commonTutorialNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get commonTutorialNext;

  /// No description provided for @commonTutorialPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get commonTutorialPrevious;

  /// No description provided for @lemmaActionGrammarLabel.
  ///
  /// In en, this message translates to:
  /// **'Micro Articles'**
  String get lemmaActionGrammarLabel;

  /// No description provided for @grammarBreakdownTitle.
  ///
  /// In en, this message translates to:
  /// **'Grammar breakdown'**
  String get grammarBreakdownTitle;

  /// No description provided for @grammarBreakdownTooltip.
  ///
  /// In en, this message translates to:
  /// **'Grammar breakdown'**
  String get grammarBreakdownTooltip;

  /// No description provided for @grammarBreakdownSignInRequired.
  ///
  /// In en, this message translates to:
  /// **'Sign in to see language feature breakdown'**
  String get grammarBreakdownSignInRequired;

  /// No description provided for @grammarBreakdownLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load language feature breakdown'**
  String get grammarBreakdownLoadError;

  /// No description provided for @grammarBreakdownPhraseLanguageMismatch.
  ///
  /// In en, this message translates to:
  /// **'Add a translation in your learning language so explanations can stay in your native language.'**
  String get grammarBreakdownPhraseLanguageMismatch;

  /// No description provided for @grammarBreakdownDailyLimitReached.
  ///
  /// In en, this message translates to:
  /// **'Daily limit reached. Resets at midnight in your timezone.'**
  String get grammarBreakdownDailyLimitReached;

  /// No description provided for @grammarBreakdownAdminRegenerateSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Regenerate breakdown'**
  String get grammarBreakdownAdminRegenerateSheetTitle;

  /// No description provided for @grammarBreakdownAdminRegenerateSheetBody.
  ///
  /// In en, this message translates to:
  /// **'Fetches a new breakdown from the server. Admin accounts are not limited by the daily quota.'**
  String get grammarBreakdownAdminRegenerateSheetBody;

  /// No description provided for @grammarBreakdownAdminRegenerateButton.
  ///
  /// In en, this message translates to:
  /// **'Regenerate'**
  String get grammarBreakdownAdminRegenerateButton;

  /// No description provided for @lemmaRegenerateQuotaExceeded.
  ///
  /// In en, this message translates to:
  /// **'No cards left today. Try again tomorrow.'**
  String get lemmaRegenerateQuotaExceeded;

  /// No description provided for @lemmaRegenerateError.
  ///
  /// In en, this message translates to:
  /// **'Failed to regenerate card: {error}'**
  String lemmaRegenerateError(Object error);

  /// No description provided for @createAdvancedLabel.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get createAdvancedLabel;

  /// No description provided for @createAttributionHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. author or photo credit'**
  String get createAttributionHint;

  /// No description provided for @createAttributionLabel.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get createAttributionLabel;

  /// No description provided for @createContextTooltip.
  ///
  /// In en, this message translates to:
  /// **'Provide some context to make more accurate translations. This can include gender, formality, register, etc.'**
  String get createContextTooltip;

  /// No description provided for @createSourceTooltip.
  ///
  /// In en, this message translates to:
  /// **'Provide a source when applicable, such as an author. This will show on the card and is only decorative.'**
  String get createSourceTooltip;

  /// No description provided for @createCaptionHint.
  ///
  /// In en, this message translates to:
  /// **'Enter in any language'**
  String get createCaptionHint;

  /// No description provided for @createCaptionLabel.
  ///
  /// In en, this message translates to:
  /// **'Word or sentence'**
  String get createCaptionLabel;

  /// No description provided for @createConceptPhraseTooltip.
  ///
  /// In en, this message translates to:
  /// **'Provide a word or sentence to make a card. This can be in any language and will be translated to your learning language.'**
  String get createConceptPhraseTooltip;

  /// No description provided for @createCaptionRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter a caption'**
  String get createCaptionRequired;

  /// No description provided for @createLoggedOutCaption.
  ///
  /// In en, this message translates to:
  /// **'Login to create your cards'**
  String get createLoggedOutCaption;

  /// No description provided for @createLoggedOutCaptionPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Create your own cards'**
  String get createLoggedOutCaptionPlaceholder;

  /// No description provided for @createCardButton.
  ///
  /// In en, this message translates to:
  /// **'Create Card'**
  String get createCardButton;

  /// No description provided for @createCardTitle.
  ///
  /// In en, this message translates to:
  /// **'Create cards'**
  String get createCardTitle;

  /// No description provided for @createCardsButton.
  ///
  /// In en, this message translates to:
  /// **'Create Cards'**
  String get createCardsButton;

  /// No description provided for @createDrawerIncompleteSlot.
  ///
  /// In en, this message translates to:
  /// **'1 card needs an image and/or caption.'**
  String get createDrawerIncompleteSlot;

  /// No description provided for @createDrawerIncompleteSlots.
  ///
  /// In en, this message translates to:
  /// **'{count} cards need an image and/or caption.'**
  String createDrawerIncompleteSlots(Object count);

  /// No description provided for @createGenerateCaptions.
  ///
  /// In en, this message translates to:
  /// **'Generate captions'**
  String get createGenerateCaptions;

  /// No description provided for @createGenerateButtonLabel.
  ///
  /// In en, this message translates to:
  /// **'Generate'**
  String get createGenerateButtonLabel;

  /// No description provided for @createGenerateCaptionsNoImages.
  ///
  /// In en, this message translates to:
  /// **'No images without caption to generate.'**
  String get createGenerateCaptionsNoImages;

  /// No description provided for @createGenerateCaptionDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Generate caption'**
  String get createGenerateCaptionDialogTitle;

  /// No description provided for @createGenerateCaptionThisImageOnly.
  ///
  /// In en, this message translates to:
  /// **'Only this image'**
  String get createGenerateCaptionThisImageOnly;

  /// No description provided for @createGenerateCaptionAllWithoutCaption.
  ///
  /// In en, this message translates to:
  /// **'All images without caption'**
  String get createGenerateCaptionAllWithoutCaption;

  /// No description provided for @createGenerateCaptionAddImageFirst.
  ///
  /// In en, this message translates to:
  /// **'Add an image first.'**
  String get createGenerateCaptionAddImageFirst;

  /// No description provided for @createMaxCardsPerBatchHint.
  ///
  /// In en, this message translates to:
  /// **'You can only create 20 cards at a time.'**
  String get createMaxCardsPerBatchHint;

  /// No description provided for @createConceptDeleteMessage.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete this card? This will delete all related learning process.'**
  String get createConceptDeleteMessage;

  /// No description provided for @createConceptDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete Card'**
  String get createConceptDeleteTitle;

  /// No description provided for @createConceptDeletedSuccessfully.
  ///
  /// In en, this message translates to:
  /// **'Concept deleted successfully'**
  String get createConceptDeletedSuccessfully;

  /// No description provided for @createCreateButton.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get createCreateButton;

  /// No description provided for @createCreateTopicIslandTitle.
  ///
  /// In en, this message translates to:
  /// **'Create Topic Deck'**
  String get createCreateTopicIslandTitle;

  /// No description provided for @createNewDeck.
  ///
  /// In en, this message translates to:
  /// **'New Deck'**
  String get createNewDeck;

  /// No description provided for @createAddOwnTopicDeckSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Create your own topic deck'**
  String get createAddOwnTopicDeckSubtitle;

  /// No description provided for @createAddCommunityDeckSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Add an existing community deck'**
  String get createAddCommunityDeckSubtitle;

  /// No description provided for @createTopicIslandsLimitReached.
  ///
  /// In en, this message translates to:
  /// **'As a free user you reached the maximum of owning {limit} topic decks. Get premium for unlimited topic decks.'**
  String createTopicIslandsLimitReached(int limit);

  /// No description provided for @createDescriptionHint.
  ///
  /// In en, this message translates to:
  /// **'Optional: gender, formality, register, etc.'**
  String get createDescriptionHint;

  /// No description provided for @createDescriptionLabel.
  ///
  /// In en, this message translates to:
  /// **'Context'**
  String get createDescriptionLabel;

  /// No description provided for @createEditConceptCaptionHint.
  ///
  /// In en, this message translates to:
  /// **'Enter concept phrase'**
  String get createEditConceptCaptionHint;

  /// No description provided for @createEditConceptDescriptionHint.
  ///
  /// In en, this message translates to:
  /// **'Gender, formality, register, etc.'**
  String get createEditConceptDescriptionHint;

  /// No description provided for @createEditConceptTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Card'**
  String get createEditConceptTitle;

  /// No description provided for @createEditQuotaExceededMessage.
  ///
  /// In en, this message translates to:
  /// **'You have no cards left today. Changing the phrase would generate a new card but your daily limit is reached. Try again tomorrow.'**
  String get createEditQuotaExceededMessage;

  /// No description provided for @createEditQuotaInfoNoLimit.
  ///
  /// In en, this message translates to:
  /// **'Proceeding with this edit will generate a new card and use 1 of your daily limit. You have {remaining} left today.'**
  String createEditQuotaInfoNoLimit(Object remaining);

  /// No description provided for @createEditQuotaInfoWithLimit.
  ///
  /// In en, this message translates to:
  /// **'Proceeding with this edit will generate a new card and use 1 of your daily limit. You have {remaining} of {limit} left today.'**
  String createEditQuotaInfoWithLimit(Object remaining, Object limit);

  /// No description provided for @createFailedToCreateConcept.
  ///
  /// In en, this message translates to:
  /// **'Failed to create concept'**
  String get createFailedToCreateConcept;

  /// No description provided for @createFailedToDeleteConcept.
  ///
  /// In en, this message translates to:
  /// **'Failed to delete concept: {error}'**
  String createFailedToDeleteConcept(Object error);

  /// No description provided for @createHowToCreateCard.
  ///
  /// In en, this message translates to:
  /// **'How to create a card'**
  String get createHowToCreateCard;

  /// No description provided for @createImagePickError.
  ///
  /// In en, this message translates to:
  /// **'Error picking/uploading image'**
  String get createImagePickError;

  /// No description provided for @createImageUploadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to upload image'**
  String get createImageUploadFailed;

  /// No description provided for @createImageUploadSuccess.
  ///
  /// In en, this message translates to:
  /// **'Image uploaded successfully'**
  String get createImageUploadSuccess;

  /// No description provided for @createScreenDescription.
  ///
  /// In en, this message translates to:
  /// **'Generate new flashcards by creating concepts with phrases in each language. Add images and audio to enhance your learning experience.'**
  String get createScreenDescription;

  /// No description provided for @createScreenTitle.
  ///
  /// In en, this message translates to:
  /// **'Create Flashcards'**
  String get createScreenTitle;

  /// No description provided for @createSetPhotoDateAndTime.
  ///
  /// In en, this message translates to:
  /// **'Set photo date & time'**
  String get createSetPhotoDateAndTime;

  /// No description provided for @createTutorialButton.
  ///
  /// In en, this message translates to:
  /// **'Tap here to create your card. It will be available in the dictionary soon.'**
  String get createTutorialButton;

  /// No description provided for @createTutorialCaption.
  ///
  /// In en, this message translates to:
  /// **'Enter or generate a caption in any language. This will be translated to make a card.'**
  String get createTutorialCaption;

  /// No description provided for @createTutorialImage.
  ///
  /// In en, this message translates to:
  /// **'Tap the image preview to select up to 20 images from your gallery.'**
  String get createTutorialImage;

  /// No description provided for @createTutorialIntro.
  ///
  /// In en, this message translates to:
  /// **'Create a card\n\nThis is where you create new cards. Add any number of images, write or generate captions in any language, and optionally assign topic decks.\n\nYour card will be generated with translations, IPA symbols, descriptions, and audio. Once ready, they will show in your dictionary.'**
  String get createTutorialIntro;

  /// No description provided for @createTutorialTopics.
  ///
  /// In en, this message translates to:
  /// **'Optionally, create topic decks to categorize your cards.'**
  String get createTutorialTopics;

  /// No description provided for @dictionaryCardShowMore.
  ///
  /// In en, this message translates to:
  /// **'Show more'**
  String get dictionaryCardShowMore;

  /// No description provided for @dictionaryCardShowLess.
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get dictionaryCardShowLess;

  /// No description provided for @dictionaryCardsFabLearningMode.
  ///
  /// In en, this message translates to:
  /// **'Learning'**
  String get dictionaryCardsFabLearningMode;

  /// No description provided for @dictionaryCardsFabTestingMode.
  ///
  /// In en, this message translates to:
  /// **'Testing'**
  String get dictionaryCardsFabTestingMode;

  /// No description provided for @dictionaryConceptPlural.
  ///
  /// In en, this message translates to:
  /// **'concepts'**
  String get dictionaryConceptPlural;

  /// No description provided for @dictionaryConceptSingular.
  ///
  /// In en, this message translates to:
  /// **'concept'**
  String get dictionaryConceptSingular;

  /// No description provided for @dictionaryExportBackLabel.
  ///
  /// In en, this message translates to:
  /// **'Back:'**
  String get dictionaryExportBackLabel;

  /// No description provided for @dictionaryExportButton.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get dictionaryExportButton;

  /// No description provided for @dictionaryExportDescription.
  ///
  /// In en, this message translates to:
  /// **'Concepts matching your current filters will be exported as A7 cards.'**
  String get dictionaryExportDescription;

  /// No description provided for @dictionaryExportError.
  ///
  /// In en, this message translates to:
  /// **'Error: {error}'**
  String dictionaryExportError(Object error);

  /// No description provided for @dictionaryExportFlashcardsTitle.
  ///
  /// In en, this message translates to:
  /// **'Export Cards'**
  String get dictionaryExportFlashcardsTitle;

  /// No description provided for @dictionaryExportFrontLabel.
  ///
  /// In en, this message translates to:
  /// **'Front:'**
  String get dictionaryExportFrontLabel;

  /// No description provided for @dictionaryExportWhatWillBeExported.
  ///
  /// In en, this message translates to:
  /// **'What will be exported?'**
  String get dictionaryExportWhatWillBeExported;

  /// No description provided for @dictionaryExportPreparingHint.
  ///
  /// In en, this message translates to:
  /// **'Export is prepared. You will be notified when available. You can close this drawer.'**
  String get dictionaryExportPreparingHint;

  /// No description provided for @dictionaryExportWeeklyLimitReached.
  ///
  /// In en, this message translates to:
  /// **'As a free user you can export up to {limit} per week. Get premium for unlimited exports and custom card design.'**
  String dictionaryExportWeeklyLimitReached(int limit);

  /// No description provided for @dictionaryExportArrangeForA4.
  ///
  /// In en, this message translates to:
  /// **'Arrange for A4 printing'**
  String get dictionaryExportArrangeForA4;

  /// No description provided for @dictionaryExportArrangeForA4Description.
  ///
  /// In en, this message translates to:
  /// **'8 A7 cards per A4 sheet (4×2, landscape), backs on the reverse—aligned for double-sided printing.'**
  String get dictionaryExportArrangeForA4Description;

  /// No description provided for @dictionaryExportAddTitleCard.
  ///
  /// In en, this message translates to:
  /// **'Add title card'**
  String get dictionaryExportAddTitleCard;

  /// No description provided for @dictionaryExportAddTitleCardDescription.
  ///
  /// In en, this message translates to:
  /// **'First card is a cover with a grid of card images.'**
  String get dictionaryExportAddTitleCardDescription;

  /// No description provided for @dictionaryExportAddTitleCardNeedSix.
  ///
  /// In en, this message translates to:
  /// **'Need at least 6 cards'**
  String get dictionaryExportAddTitleCardNeedSix;

  /// No description provided for @dictionaryFailedToExportFlashcards.
  ///
  /// In en, this message translates to:
  /// **'Failed to export flashcards'**
  String get dictionaryFailedToExportFlashcards;

  /// No description provided for @dictionaryFilteredLabel.
  ///
  /// In en, this message translates to:
  /// **'filtered'**
  String get dictionaryFilteredLabel;

  /// No description provided for @dictionaryLongPressEditDisabled.
  ///
  /// In en, this message translates to:
  /// **'You can only edit cards you created or cards of topics shared with you as co-owner.'**
  String get dictionaryLongPressEditDisabled;

  /// No description provided for @dictionaryLongPressLearnSetLanguage.
  ///
  /// In en, this message translates to:
  /// **'Set your learning language in Profile to learn this card.'**
  String get dictionaryLongPressLearnSetLanguage;

  /// No description provided for @dictionaryLongPressLearnNoLemma.
  ///
  /// In en, this message translates to:
  /// **'Add a translation in your learning language first.'**
  String get dictionaryLongPressLearnNoLemma;

  /// No description provided for @dictionaryLogInToBrowseCards.
  ///
  /// In en, this message translates to:
  /// **'Log in to browse your cards'**
  String get dictionaryLogInToBrowseCards;

  /// No description provided for @dictionaryFlashcardsExportedSuccessfully.
  ///
  /// In en, this message translates to:
  /// **'Flashcards exported successfully'**
  String get dictionaryFlashcardsExportedSuccessfully;

  /// No description provided for @dictionaryGeneratingLemmas.
  ///
  /// In en, this message translates to:
  /// **'Generating card'**
  String get dictionaryGeneratingLemmas;

  /// No description provided for @dictionaryCardContentPending.
  ///
  /// In en, this message translates to:
  /// **'Translation pending'**
  String get dictionaryCardContentPending;

  /// No description provided for @dictionaryHowToUseDictionary.
  ///
  /// In en, this message translates to:
  /// **'How to use the Dictionary'**
  String get dictionaryHowToUseDictionary;

  /// No description provided for @dictionaryNoConceptsToExport.
  ///
  /// In en, this message translates to:
  /// **'No concepts found to export with current filters'**
  String get dictionaryNoConceptsToExport;

  /// No description provided for @dictionaryScreenDescription.
  ///
  /// In en, this message translates to:
  /// **'Browse and manage your vocabulary. Search, filter, and organize your flashcards by topic, language, and more.'**
  String get dictionaryScreenDescription;

  /// No description provided for @dictionarySetNativeAndLearningLanguageToExport.
  ///
  /// In en, this message translates to:
  /// **'Enable at least two languages in the filter\'s visibility settings to export.'**
  String get dictionarySetNativeAndLearningLanguageToExport;

  /// No description provided for @dictionaryTutorialFilter.
  ///
  /// In en, this message translates to:
  /// **'Filter which cards are shown by topic, learning status, and search.'**
  String get dictionaryTutorialFilter;

  /// No description provided for @dictionaryTutorialCard.
  ///
  /// In en, this message translates to:
  /// **'This card is an example. Tap it to turn it over, or long-press for more actions.'**
  String get dictionaryTutorialCard;

  /// No description provided for @dictionaryTutorialLearnTest.
  ///
  /// In en, this message translates to:
  /// **'Switch between Learning and Testing. Testing hides the answer so you can quiz yourself before flipping.'**
  String get dictionaryTutorialLearnTest;

  /// No description provided for @dictionaryTutorialCreate.
  ///
  /// In en, this message translates to:
  /// **'Create new flashcards from a photo or text.'**
  String get dictionaryTutorialCreate;

  /// No description provided for @dictionaryTutorialGenerated.
  ///
  /// In en, this message translates to:
  /// **'This is the generated part: the translation, IPA pronunciation symbols, and a description, by default in both your native and learning language.'**
  String get dictionaryTutorialGenerated;

  /// No description provided for @dictionaryTutorialImageCaption.
  ///
  /// In en, this message translates to:
  /// **'This is the image and caption you (or somebody else) provided.'**
  String get dictionaryTutorialImageCaption;

  /// No description provided for @dictionaryTutorialIntro.
  ///
  /// In en, this message translates to:
  /// **'Dictionary\n\nThis is your Dictionary—all the cards you\'re learning in one place.\n\nBrowse and search your cards, filter by topic or status, and generate or export content.'**
  String get dictionaryTutorialIntro;

  /// No description provided for @dictionaryVisibilityLabel.
  ///
  /// In en, this message translates to:
  /// **'Visibility'**
  String get dictionaryVisibilityLabel;

  /// No description provided for @dictionaryVisibilitySortLabel.
  ///
  /// In en, this message translates to:
  /// **'SORT'**
  String get dictionaryVisibilitySortLabel;

  /// No description provided for @dictionarySortRandom.
  ///
  /// In en, this message translates to:
  /// **'Random'**
  String get dictionarySortRandom;

  /// No description provided for @dictionarySortAlphabetical.
  ///
  /// In en, this message translates to:
  /// **'Alfa'**
  String get dictionarySortAlphabetical;

  /// No description provided for @dictionarySortRecent.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get dictionarySortRecent;

  /// No description provided for @dictionarySortOldest.
  ///
  /// In en, this message translates to:
  /// **'Oldest'**
  String get dictionarySortOldest;

  /// No description provided for @filterAllOff.
  ///
  /// In en, this message translates to:
  /// **'All Off'**
  String get filterAllOff;

  /// No description provided for @filterAllOn.
  ///
  /// In en, this message translates to:
  /// **'All On'**
  String get filterAllOn;

  /// No description provided for @filterCardFiltersTitle.
  ///
  /// In en, this message translates to:
  /// **'Card Filters'**
  String get filterCardFiltersTitle;

  /// No description provided for @filterFiltersTitle.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get filterFiltersTitle;

  /// No description provided for @filterSheetCountPair.
  ///
  /// In en, this message translates to:
  /// **'{filtered} from {total}'**
  String filterSheetCountPair(int filtered, int total);

  /// No description provided for @filterNoTopicsAvailable.
  ///
  /// In en, this message translates to:
  /// **'No topics available'**
  String get filterNoTopicsAvailable;

  /// No description provided for @filterNoTopicChip.
  ///
  /// In en, this message translates to:
  /// **'No topic'**
  String get filterNoTopicChip;

  /// No description provided for @filterNoTopicDescription.
  ///
  /// In en, this message translates to:
  /// **'Cards not belonging to any topic deck'**
  String get filterNoTopicDescription;

  /// No description provided for @filterSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search...'**
  String get filterSearchHint;

  /// No description provided for @filterStatusDue.
  ///
  /// In en, this message translates to:
  /// **'Due'**
  String get filterStatusDue;

  /// No description provided for @filterStatusGraduated.
  ///
  /// In en, this message translates to:
  /// **'Graduated'**
  String get filterStatusGraduated;

  /// No description provided for @filterStatusLearning.
  ///
  /// In en, this message translates to:
  /// **'Learning'**
  String get filterStatusLearning;

  /// No description provided for @filterStatusNew.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get filterStatusNew;

  /// No description provided for @filterStatusSectionLabel.
  ///
  /// In en, this message translates to:
  /// **'STATUS'**
  String get filterStatusSectionLabel;

  /// No description provided for @filterTypeSectionLabel.
  ///
  /// In en, this message translates to:
  /// **'TYPE'**
  String get filterTypeSectionLabel;

  /// No description provided for @filterTypeWords.
  ///
  /// In en, this message translates to:
  /// **'Words'**
  String get filterTypeWords;

  /// No description provided for @filterTypeSentences.
  ///
  /// In en, this message translates to:
  /// **'Sentences'**
  String get filterTypeSentences;

  /// No description provided for @langAr.
  ///
  /// In en, this message translates to:
  /// **'Arabic (MSA)'**
  String get langAr;

  /// No description provided for @langEg.
  ///
  /// In en, this message translates to:
  /// **'Arabic (Egyptian)'**
  String get langEg;

  /// No description provided for @langPd.
  ///
  /// In en, this message translates to:
  /// **'Arabic (Palestinian)'**
  String get langPd;

  /// No description provided for @langSh.
  ///
  /// In en, this message translates to:
  /// **'Arabic (Levantine)'**
  String get langSh;

  /// No description provided for @langMa.
  ///
  /// In en, this message translates to:
  /// **'Arabic (Maghrebi)'**
  String get langMa;

  /// No description provided for @langAe.
  ///
  /// In en, this message translates to:
  /// **'Arabic (Gulf)'**
  String get langAe;

  /// No description provided for @langDe.
  ///
  /// In en, this message translates to:
  /// **'German'**
  String get langDe;

  /// No description provided for @langEs.
  ///
  /// In en, this message translates to:
  /// **'Spanish (Spain)'**
  String get langEs;

  /// No description provided for @langXl.
  ///
  /// In en, this message translates to:
  /// **'Spanish (Latin America)'**
  String get langXl;

  /// No description provided for @langFr.
  ///
  /// In en, this message translates to:
  /// **'French'**
  String get langFr;

  /// No description provided for @langIt.
  ///
  /// In en, this message translates to:
  /// **'Italian'**
  String get langIt;

  /// No description provided for @langJa.
  ///
  /// In en, this message translates to:
  /// **'Japanese'**
  String get langJa;

  /// No description provided for @langPt.
  ///
  /// In en, this message translates to:
  /// **'Portuguese (Portugal)'**
  String get langPt;

  /// No description provided for @langBr.
  ///
  /// In en, this message translates to:
  /// **'Portuguese (Brazil)'**
  String get langBr;

  /// No description provided for @langJv.
  ///
  /// In en, this message translates to:
  /// **'Javanese'**
  String get langJv;

  /// No description provided for @langMn.
  ///
  /// In en, this message translates to:
  /// **'Mongolian'**
  String get langMn;

  /// No description provided for @langSr.
  ///
  /// In en, this message translates to:
  /// **'Serbian'**
  String get langSr;

  /// No description provided for @langBs.
  ///
  /// In en, this message translates to:
  /// **'Bosnian'**
  String get langBs;

  /// No description provided for @langGa.
  ///
  /// In en, this message translates to:
  /// **'Irish (Gaelic)'**
  String get langGa;

  /// No description provided for @langTr.
  ///
  /// In en, this message translates to:
  /// **'Turkish'**
  String get langTr;

  /// No description provided for @langHi.
  ///
  /// In en, this message translates to:
  /// **'Hindi'**
  String get langHi;

  /// No description provided for @langNo.
  ///
  /// In en, this message translates to:
  /// **'Norwegian'**
  String get langNo;

  /// No description provided for @langSv.
  ///
  /// In en, this message translates to:
  /// **'Swedish'**
  String get langSv;

  /// No description provided for @langFi.
  ///
  /// In en, this message translates to:
  /// **'Finnish'**
  String get langFi;

  /// No description provided for @langIs.
  ///
  /// In en, this message translates to:
  /// **'Icelandic'**
  String get langIs;

  /// No description provided for @langZh.
  ///
  /// In en, this message translates to:
  /// **'Mandarin Chinese'**
  String get langZh;

  /// No description provided for @langTh.
  ///
  /// In en, this message translates to:
  /// **'Thai'**
  String get langTh;

  /// No description provided for @langDa.
  ///
  /// In en, this message translates to:
  /// **'Danish'**
  String get langDa;

  /// No description provided for @langEl.
  ///
  /// In en, this message translates to:
  /// **'Greek'**
  String get langEl;

  /// No description provided for @langPl.
  ///
  /// In en, this message translates to:
  /// **'Polish'**
  String get langPl;

  /// No description provided for @langUk.
  ///
  /// In en, this message translates to:
  /// **'Ukrainian'**
  String get langUk;

  /// No description provided for @langRu.
  ///
  /// In en, this message translates to:
  /// **'Russian'**
  String get langRu;

  /// No description provided for @langHe.
  ///
  /// In en, this message translates to:
  /// **'Hebrew'**
  String get langHe;

  /// No description provided for @langRo.
  ///
  /// In en, this message translates to:
  /// **'Romanian'**
  String get langRo;

  /// No description provided for @langEv.
  ///
  /// In en, this message translates to:
  /// **'Elvish (Sindarin)'**
  String get langEv;

  /// No description provided for @langEo.
  ///
  /// In en, this message translates to:
  /// **'Esperanto'**
  String get langEo;

  /// No description provided for @langEe.
  ///
  /// In en, this message translates to:
  /// **'Estonian'**
  String get langEe;

  /// No description provided for @langLv.
  ///
  /// In en, this message translates to:
  /// **'Latvian'**
  String get langLv;

  /// No description provided for @langBn.
  ///
  /// In en, this message translates to:
  /// **'Bengali'**
  String get langBn;

  /// No description provided for @langCa.
  ///
  /// In en, this message translates to:
  /// **'Catalan'**
  String get langCa;

  /// No description provided for @langCs.
  ///
  /// In en, this message translates to:
  /// **'Czech'**
  String get langCs;

  /// No description provided for @langFa.
  ///
  /// In en, this message translates to:
  /// **'Persian'**
  String get langFa;

  /// No description provided for @langGu.
  ///
  /// In en, this message translates to:
  /// **'Gujarati'**
  String get langGu;

  /// No description provided for @langHu.
  ///
  /// In en, this message translates to:
  /// **'Hungarian'**
  String get langHu;

  /// No description provided for @langHk.
  ///
  /// In en, this message translates to:
  /// **'Cantonese'**
  String get langHk;

  /// No description provided for @langId.
  ///
  /// In en, this message translates to:
  /// **'Indonesian'**
  String get langId;

  /// No description provided for @langKo.
  ///
  /// In en, this message translates to:
  /// **'Korean'**
  String get langKo;

  /// No description provided for @langMr.
  ///
  /// In en, this message translates to:
  /// **'Marathi'**
  String get langMr;

  /// No description provided for @langMs.
  ///
  /// In en, this message translates to:
  /// **'Malay'**
  String get langMs;

  /// No description provided for @langSw.
  ///
  /// In en, this message translates to:
  /// **'Swahili'**
  String get langSw;

  /// No description provided for @langTa.
  ///
  /// In en, this message translates to:
  /// **'Tamil'**
  String get langTa;

  /// No description provided for @langTe.
  ///
  /// In en, this message translates to:
  /// **'Telugu'**
  String get langTe;

  /// No description provided for @langTl.
  ///
  /// In en, this message translates to:
  /// **'Filipino'**
  String get langTl;

  /// No description provided for @langUr.
  ///
  /// In en, this message translates to:
  /// **'Urdu'**
  String get langUr;

  /// No description provided for @langVi.
  ///
  /// In en, this message translates to:
  /// **'Vietnamese'**
  String get langVi;

  /// No description provided for @langWu.
  ///
  /// In en, this message translates to:
  /// **'Wu (Shanghainese)'**
  String get langWu;

  /// No description provided for @langPa.
  ///
  /// In en, this message translates to:
  /// **'Punjabi'**
  String get langPa;

  /// No description provided for @langMy.
  ///
  /// In en, this message translates to:
  /// **'Burmese'**
  String get langMy;

  /// No description provided for @langKm.
  ///
  /// In en, this message translates to:
  /// **'Khmer'**
  String get langKm;

  /// No description provided for @langNe.
  ///
  /// In en, this message translates to:
  /// **'Nepali'**
  String get langNe;

  /// No description provided for @langAf.
  ///
  /// In en, this message translates to:
  /// **'Afrikaans'**
  String get langAf;

  /// No description provided for @langSi.
  ///
  /// In en, this message translates to:
  /// **'Sinhala'**
  String get langSi;

  /// No description provided for @langHr.
  ///
  /// In en, this message translates to:
  /// **'Croatian'**
  String get langHr;

  /// No description provided for @langBg.
  ///
  /// In en, this message translates to:
  /// **'Bulgarian'**
  String get langBg;

  /// No description provided for @langSk.
  ///
  /// In en, this message translates to:
  /// **'Slovak'**
  String get langSk;

  /// No description provided for @langSl.
  ///
  /// In en, this message translates to:
  /// **'Slovenian'**
  String get langSl;

  /// No description provided for @langSq.
  ///
  /// In en, this message translates to:
  /// **'Albanian'**
  String get langSq;

  /// No description provided for @langAm.
  ///
  /// In en, this message translates to:
  /// **'Amharic'**
  String get langAm;

  /// No description provided for @langHa.
  ///
  /// In en, this message translates to:
  /// **'Hausa'**
  String get langHa;

  /// No description provided for @langYo.
  ///
  /// In en, this message translates to:
  /// **'Yoruba'**
  String get langYo;

  /// No description provided for @langIg.
  ///
  /// In en, this message translates to:
  /// **'Igbo'**
  String get langIg;

  /// No description provided for @langOm.
  ///
  /// In en, this message translates to:
  /// **'Oromo'**
  String get langOm;

  /// No description provided for @langSo.
  ///
  /// In en, this message translates to:
  /// **'Somali'**
  String get langSo;

  /// No description provided for @langMg.
  ///
  /// In en, this message translates to:
  /// **'Malagasy'**
  String get langMg;

  /// No description provided for @langZu.
  ///
  /// In en, this message translates to:
  /// **'Zulu'**
  String get langZu;

  /// No description provided for @langXh.
  ///
  /// In en, this message translates to:
  /// **'Xhosa'**
  String get langXh;

  /// No description provided for @langTi.
  ///
  /// In en, this message translates to:
  /// **'Tigrinya'**
  String get langTi;

  /// No description provided for @langKn.
  ///
  /// In en, this message translates to:
  /// **'Kannada'**
  String get langKn;

  /// No description provided for @langMl.
  ///
  /// In en, this message translates to:
  /// **'Malayalam'**
  String get langMl;

  /// No description provided for @langOr.
  ///
  /// In en, this message translates to:
  /// **'Odia'**
  String get langOr;

  /// No description provided for @langLo.
  ///
  /// In en, this message translates to:
  /// **'Lao'**
  String get langLo;

  /// No description provided for @langPs.
  ///
  /// In en, this message translates to:
  /// **'Pashto'**
  String get langPs;

  /// No description provided for @langSd.
  ///
  /// In en, this message translates to:
  /// **'Sindhi'**
  String get langSd;

  /// No description provided for @langKk.
  ///
  /// In en, this message translates to:
  /// **'Kazakh'**
  String get langKk;

  /// No description provided for @langUz.
  ///
  /// In en, this message translates to:
  /// **'Uzbek'**
  String get langUz;

  /// No description provided for @langAz.
  ///
  /// In en, this message translates to:
  /// **'Azerbaijani'**
  String get langAz;

  /// No description provided for @langKu.
  ///
  /// In en, this message translates to:
  /// **'Kurdish'**
  String get langKu;

  /// No description provided for @langMk.
  ///
  /// In en, this message translates to:
  /// **'Macedonian'**
  String get langMk;

  /// No description provided for @langBe.
  ///
  /// In en, this message translates to:
  /// **'Belarusian'**
  String get langBe;

  /// No description provided for @langMt.
  ///
  /// In en, this message translates to:
  /// **'Maltese'**
  String get langMt;

  /// No description provided for @langGd.
  ///
  /// In en, this message translates to:
  /// **'Scottish Gaelic'**
  String get langGd;

  /// No description provided for @langCy.
  ///
  /// In en, this message translates to:
  /// **'Welsh'**
  String get langCy;

  /// No description provided for @langHy.
  ///
  /// In en, this message translates to:
  /// **'Armenian'**
  String get langHy;

  /// No description provided for @langKa.
  ///
  /// In en, this message translates to:
  /// **'Georgian'**
  String get langKa;

  /// No description provided for @langEu.
  ///
  /// In en, this message translates to:
  /// **'Basque'**
  String get langEu;

  /// No description provided for @langTg.
  ///
  /// In en, this message translates to:
  /// **'Tajik'**
  String get langTg;

  /// No description provided for @langKy.
  ///
  /// In en, this message translates to:
  /// **'Kyrgyz'**
  String get langKy;

  /// No description provided for @langTk.
  ///
  /// In en, this message translates to:
  /// **'Turkmen'**
  String get langTk;

  /// No description provided for @langBo.
  ///
  /// In en, this message translates to:
  /// **'Tibetan'**
  String get langBo;

  /// No description provided for @langIa.
  ///
  /// In en, this message translates to:
  /// **'Interlingua'**
  String get langIa;

  /// No description provided for @langLa.
  ///
  /// In en, this message translates to:
  /// **'Latin'**
  String get langLa;

  /// No description provided for @langUs.
  ///
  /// In en, this message translates to:
  /// **'English (American)'**
  String get langUs;

  /// No description provided for @langNd.
  ///
  /// In en, this message translates to:
  /// **'Dutch (Netherlands)'**
  String get langNd;

  /// No description provided for @langSa.
  ///
  /// In en, this message translates to:
  /// **'Sanskrit'**
  String get langSa;

  /// No description provided for @langAg.
  ///
  /// In en, this message translates to:
  /// **'Ancient Greek'**
  String get langAg;

  /// No description provided for @langOn.
  ///
  /// In en, this message translates to:
  /// **'Old Norse'**
  String get langOn;

  /// No description provided for @langMi.
  ///
  /// In en, this message translates to:
  /// **'Māori'**
  String get langMi;

  /// No description provided for @langDt.
  ///
  /// In en, this message translates to:
  /// **'Dothraki'**
  String get langDt;

  /// No description provided for @langHv.
  ///
  /// In en, this message translates to:
  /// **'High Valyrian'**
  String get langHv;

  /// No description provided for @langPi.
  ///
  /// In en, this message translates to:
  /// **'Pali'**
  String get langPi;

  /// No description provided for @langOe.
  ///
  /// In en, this message translates to:
  /// **'Old English'**
  String get langOe;

  /// No description provided for @langWy.
  ///
  /// In en, this message translates to:
  /// **'Literary Chinese'**
  String get langWy;

  /// No description provided for @langBh.
  ///
  /// In en, this message translates to:
  /// **'Biblical Hebrew'**
  String get langBh;

  /// No description provided for @langCu.
  ///
  /// In en, this message translates to:
  /// **'Old Church Slavonic'**
  String get langCu;

  /// No description provided for @langSectionLearning.
  ///
  /// In en, this message translates to:
  /// **'Your learning language'**
  String get langSectionLearning;

  /// No description provided for @langSectionLearningPlural.
  ///
  /// In en, this message translates to:
  /// **'Your learning languages'**
  String get langSectionLearningPlural;

  /// No description provided for @langSectionLiving.
  ///
  /// In en, this message translates to:
  /// **'Living languages'**
  String get langSectionLiving;

  /// No description provided for @langSectionAncient.
  ///
  /// In en, this message translates to:
  /// **'Ancient languages'**
  String get langSectionAncient;

  /// No description provided for @langSectionFantasy.
  ///
  /// In en, this message translates to:
  /// **'Fantasy languages'**
  String get langSectionFantasy;

  /// No description provided for @leaderboardCountLabelCards.
  ///
  /// In en, this message translates to:
  /// **'cards'**
  String get leaderboardCountLabelCards;

  /// No description provided for @leaderboardCountLabelWords.
  ///
  /// In en, this message translates to:
  /// **'words'**
  String get leaderboardCountLabelWords;

  /// No description provided for @leaderboardErrorLoadingLeaderboards.
  ///
  /// In en, this message translates to:
  /// **'Error loading leaderboards'**
  String get leaderboardErrorLoadingLeaderboards;

  /// No description provided for @leaderboardFilterAllLanguages.
  ///
  /// In en, this message translates to:
  /// **'All languages'**
  String get leaderboardFilterAllLanguages;

  /// No description provided for @leaderboardFilterTooltip.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get leaderboardFilterTooltip;

  /// No description provided for @leaderboardLanguageLearnersTitle.
  ///
  /// In en, this message translates to:
  /// **'Language Learners'**
  String get leaderboardLanguageLearnersTitle;

  /// No description provided for @leaderboardLeaderboardCreated.
  ///
  /// In en, this message translates to:
  /// **'Created'**
  String get leaderboardLeaderboardCreated;

  /// No description provided for @leaderboardLeaderboardGraduated.
  ///
  /// In en, this message translates to:
  /// **'Graduated'**
  String get leaderboardLeaderboardGraduated;

  /// No description provided for @leaderboardLeaderboardLearning.
  ///
  /// In en, this message translates to:
  /// **'Learning'**
  String get leaderboardLeaderboardLearning;

  /// No description provided for @leaderboardLeaderboardLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load leaderboard'**
  String get leaderboardLeaderboardLoadFailed;

  /// No description provided for @leaderboardPleaseLogInToViewProfiles.
  ///
  /// In en, this message translates to:
  /// **'Please log in to view user profiles'**
  String get leaderboardPleaseLogInToViewProfiles;

  /// No description provided for @leaderboardTimeFrameThisYear.
  ///
  /// In en, this message translates to:
  /// **'Year'**
  String get leaderboardTimeFrameThisYear;

  /// No description provided for @leaderboardTimeFrameThisMonth.
  ///
  /// In en, this message translates to:
  /// **'Month'**
  String get leaderboardTimeFrameThisMonth;

  /// No description provided for @leaderboardTimeFrameThisWeek.
  ///
  /// In en, this message translates to:
  /// **'Week'**
  String get leaderboardTimeFrameThisWeek;

  /// No description provided for @leaderboardNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get leaderboardNext;

  /// No description provided for @leaderboardPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get leaderboardPrevious;

  /// No description provided for @leaderboardUnknownError.
  ///
  /// In en, this message translates to:
  /// **'Unknown error'**
  String get leaderboardUnknownError;

  /// No description provided for @leaderboardPremiumTrophiesMessage.
  ///
  /// In en, this message translates to:
  /// **'Anyone can compete in the leaderboards. Premium users have their trophies shown on the profile page.'**
  String get leaderboardPremiumTrophiesMessage;

  /// No description provided for @learnDueForReview.
  ///
  /// In en, this message translates to:
  /// **'Due'**
  String get learnDueForReview;

  /// No description provided for @learnBinWithNewCards.
  ///
  /// In en, this message translates to:
  /// **'New cards'**
  String get learnBinWithNewCards;

  /// No description provided for @learnBinDrawerEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No cards in this bin'**
  String get learnBinDrawerEmptyTitle;

  /// No description provided for @learnBinDrawerEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Review cards from the previous bin to see them here'**
  String get learnBinDrawerEmptyHint;

  /// No description provided for @learnReviewInTime.
  ///
  /// In en, this message translates to:
  /// **'Review time: {time}'**
  String learnReviewInTime(Object time);

  /// No description provided for @learnGraduatedCards.
  ///
  /// In en, this message translates to:
  /// **'Graduated'**
  String get learnGraduatedCards;

  /// No description provided for @learnHowToUseLearn.
  ///
  /// In en, this message translates to:
  /// **'How to use the Learn screen'**
  String get learnHowToUseLearn;

  /// No description provided for @learnLearningCards.
  ///
  /// In en, this message translates to:
  /// **'Learning'**
  String get learnLearningCards;

  /// No description provided for @learnNewCards.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get learnNewCards;

  /// No description provided for @learnCardsPerBinTitle.
  ///
  /// In en, this message translates to:
  /// **'Card and Bins'**
  String get learnCardsPerBinTitle;

  /// No description provided for @learnScreenDescription.
  ///
  /// In en, this message translates to:
  /// **'Practice your flashcards using spaced repetition. Start a lesson to review new cards or reinforce what you\'ve already learned.'**
  String get learnScreenDescription;

  /// No description provided for @guideScreenDescription.
  ///
  /// In en, this message translates to:
  /// **'Short articles on sounds, writing, grammar, meaning, and how the language is used.'**
  String get guideScreenDescription;

  /// No description provided for @courseScreenDescription.
  ///
  /// In en, this message translates to:
  /// **'Follow the CEFR path and read articles one step at a time. Open the catalog anytime to browse freely.'**
  String get courseScreenDescription;

  /// No description provided for @courseOpenCatalog.
  ///
  /// In en, this message translates to:
  /// **'Catalog'**
  String get courseOpenCatalog;

  /// Tooltip for the Course-tab icon that onboards a newer grammar catalog generation
  ///
  /// In en, this message translates to:
  /// **'Update course catalog'**
  String get courseCatalogUpdateTooltip;

  /// No description provided for @courseCatalogUpdateTitle.
  ///
  /// In en, this message translates to:
  /// **'Update course catalog?'**
  String get courseCatalogUpdateTitle;

  /// No description provided for @courseCatalogUpdateMessage.
  ///
  /// In en, this message translates to:
  /// **'A newer catalog is available. Your favorites and reading progress will carry over.'**
  String get courseCatalogUpdateMessage;

  /// No description provided for @courseCatalogUpdateConfirm.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get courseCatalogUpdateConfirm;

  /// No description provided for @courseContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get courseContinue;

  /// No description provided for @courseCategoryBasics.
  ///
  /// In en, this message translates to:
  /// **'Basics'**
  String get courseCategoryBasics;

  /// No description provided for @courseCategoryLetters.
  ///
  /// In en, this message translates to:
  /// **'Letters'**
  String get courseCategoryLetters;

  /// No description provided for @courseCategorySounds.
  ///
  /// In en, this message translates to:
  /// **'Sounds'**
  String get courseCategorySounds;

  /// No description provided for @courseCategoryWords.
  ///
  /// In en, this message translates to:
  /// **'Words'**
  String get courseCategoryWords;

  /// No description provided for @courseCategorySentences.
  ///
  /// In en, this message translates to:
  /// **'Sentences'**
  String get courseCategorySentences;

  /// No description provided for @courseCategoryMeaning.
  ///
  /// In en, this message translates to:
  /// **'Meaning'**
  String get courseCategoryMeaning;

  /// No description provided for @courseCategoryContext.
  ///
  /// In en, this message translates to:
  /// **'Context'**
  String get courseCategoryContext;

  /// No description provided for @courseCategoryConversations.
  ///
  /// In en, this message translates to:
  /// **'Conversation'**
  String get courseCategoryConversations;

  /// No description provided for @courseCategoryPractice.
  ///
  /// In en, this message translates to:
  /// **'Practice'**
  String get courseCategoryPractice;

  /// No description provided for @coursePracticeEmpty.
  ///
  /// In en, this message translates to:
  /// **'No questions yet for this practice.'**
  String get coursePracticeEmpty;

  /// No description provided for @courseNextLesson.
  ///
  /// In en, this message translates to:
  /// **'Next lesson'**
  String get courseNextLesson;

  /// No description provided for @coursePracticeSmallPrint.
  ///
  /// In en, this message translates to:
  /// **'Review everything so far'**
  String get coursePracticeSmallPrint;

  /// No description provided for @coursePracticeStart.
  ///
  /// In en, this message translates to:
  /// **'Start practice'**
  String get coursePracticeStart;

  /// No description provided for @courseContinueLesson.
  ///
  /// In en, this message translates to:
  /// **'Continue lesson'**
  String get courseContinueLesson;

  /// No description provided for @coursePracticeWhatYouKnow.
  ///
  /// In en, this message translates to:
  /// **'Practice what you know'**
  String get coursePracticeWhatYouKnow;

  /// No description provided for @coursePracticeReadyCount.
  ///
  /// In en, this message translates to:
  /// **'{count} completed lessons ready to practise'**
  String coursePracticeReadyCount(int count);

  /// No description provided for @courseFullCatalogTitle.
  ///
  /// In en, this message translates to:
  /// **'Full catalog'**
  String get courseFullCatalogTitle;

  /// No description provided for @courseFullCatalogSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Browse all lessons'**
  String get courseFullCatalogSubtitle;

  /// No description provided for @courseFavoritesSavedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} saved'**
  String courseFavoritesSavedCount(int count);

  /// No description provided for @coursePathTitle.
  ///
  /// In en, this message translates to:
  /// **'Course path'**
  String get coursePathTitle;

  /// No description provided for @courseLessonBadge.
  ///
  /// In en, this message translates to:
  /// **'{cefr} · LESSON {number}'**
  String courseLessonBadge(String cefr, int number);

  /// No description provided for @coursePracticeBadge.
  ///
  /// In en, this message translates to:
  /// **'{cefr} · PRACTICE'**
  String coursePracticeBadge(String cefr);

  /// No description provided for @courseLevelProgressLabel.
  ///
  /// In en, this message translates to:
  /// **'{cefr} progress'**
  String courseLevelProgressLabel(String cefr);

  /// No description provided for @courseLessonMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String courseLessonMinutes(int minutes);

  /// No description provided for @courseCompleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Course complete'**
  String get courseCompleteTitle;

  /// No description provided for @courseCompleteSubtitle.
  ///
  /// In en, this message translates to:
  /// **'You\'ve finished every lesson'**
  String get courseCompleteSubtitle;

  /// No description provided for @courseHowToUseCourse.
  ///
  /// In en, this message translates to:
  /// **'How to use the Course screen'**
  String get courseHowToUseCourse;

  /// No description provided for @courseTutorialIntro.
  ///
  /// In en, this message translates to:
  /// **'This is your course. Follow the CEFR path one lesson at a time, then practise what you already know.'**
  String get courseTutorialIntro;

  /// No description provided for @courseTutorialNextStep.
  ///
  /// In en, this message translates to:
  /// **'Your next lesson is here. Continue picks up exactly where you left off on the path.'**
  String get courseTutorialNextStep;

  /// No description provided for @courseTutorialPractice.
  ///
  /// In en, this message translates to:
  /// **'Practise what you already studied. Filter which lessons to include, then start a mixed review.'**
  String get courseTutorialPractice;

  /// No description provided for @courseTutorialCatalog.
  ///
  /// In en, this message translates to:
  /// **'Open the full catalog to browse every lesson freely, without following the path.'**
  String get courseTutorialCatalog;

  /// No description provided for @courseTutorialFavorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites keeps the lessons you starred, so you can reopen them anytime.'**
  String get courseTutorialFavorites;

  /// No description provided for @courseTutorialPath.
  ///
  /// In en, this message translates to:
  /// **'The course path shows every CEFR level. Complete lessons and practices to unlock the next level.'**
  String get courseTutorialPath;

  /// No description provided for @coursePracticeArticleCount.
  ///
  /// In en, this message translates to:
  /// **'{count} lessons'**
  String coursePracticeArticleCount(int count);

  /// No description provided for @coursePracticeFilterTitle.
  ///
  /// In en, this message translates to:
  /// **'Practice filter'**
  String get coursePracticeFilterTitle;

  /// No description provided for @coursePracticeFilterTooltip.
  ///
  /// In en, this message translates to:
  /// **'Filter practice lessons'**
  String get coursePracticeFilterTooltip;

  /// No description provided for @coursePracticeFilterCefr.
  ///
  /// In en, this message translates to:
  /// **'Level'**
  String get coursePracticeFilterCefr;

  /// No description provided for @coursePracticeFilterFavorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get coursePracticeFilterFavorites;

  /// No description provided for @coursePracticeFilterFavoritesHint.
  ///
  /// In en, this message translates to:
  /// **'Select only favorited lessons'**
  String get coursePracticeFilterFavoritesHint;

  /// No description provided for @coursePracticeFilterSelectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get coursePracticeFilterSelectAll;

  /// No description provided for @coursePracticeFilterDeselectAll.
  ///
  /// In en, this message translates to:
  /// **'Deselect all'**
  String get coursePracticeFilterDeselectAll;

  /// No description provided for @coursePracticeFilterSelectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String coursePracticeFilterSelectedCount(int count);

  /// No description provided for @coursePracticeFilterArticles.
  ///
  /// In en, this message translates to:
  /// **'Done lessons'**
  String get coursePracticeFilterArticles;

  /// No description provided for @coursePracticeFilterEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching lessons'**
  String get coursePracticeFilterEmpty;

  /// No description provided for @courseLocked.
  ///
  /// In en, this message translates to:
  /// **'Locked'**
  String get courseLocked;

  /// No description provided for @courseLevelProgress.
  ///
  /// In en, this message translates to:
  /// **'{read}/{total}'**
  String courseLevelProgress(int read, int total);

  /// No description provided for @guideCatalogEmpty.
  ///
  /// In en, this message translates to:
  /// **'No articles for this language yet.'**
  String get guideCatalogEmpty;

  /// No description provided for @guideCatalogLoadError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load articles.'**
  String get guideCatalogLoadError;

  /// No description provided for @guidePersonalSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Personal'**
  String get guidePersonalSectionTitle;

  /// No description provided for @guideCatalogSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Catalog'**
  String get guideCatalogSectionTitle;

  /// No description provided for @guideHowToUseGuide.
  ///
  /// In en, this message translates to:
  /// **'How to use the Guide'**
  String get guideHowToUseGuide;

  /// No description provided for @guideTutorialIntro.
  ///
  /// In en, this message translates to:
  /// **'This is your language guide. Read short articles on sounds, writing, grammar, meaning, and how the language is used.'**
  String get guideTutorialIntro;

  /// No description provided for @guideTutorialPersonal.
  ///
  /// In en, this message translates to:
  /// **'Continue learning opens your next article. Favorites keeps the articles you starred.'**
  String get guideTutorialPersonal;

  /// No description provided for @guideTutorialCatalog.
  ///
  /// In en, this message translates to:
  /// **'Browse the catalog by topic or CEFR level. Tap a card to read its articles.'**
  String get guideTutorialCatalog;

  /// No description provided for @learnStartLesson.
  ///
  /// In en, this message translates to:
  /// **'Learn Cards'**
  String get learnStartLesson;

  /// No description provided for @learnStartNewCards.
  ///
  /// In en, this message translates to:
  /// **'Learn'**
  String get learnStartNewCards;

  /// No description provided for @learnStartPracticeLearnedCards.
  ///
  /// In en, this message translates to:
  /// **'Practice'**
  String get learnStartPracticeLearnedCards;

  /// No description provided for @learnStartReviewDueCards.
  ///
  /// In en, this message translates to:
  /// **'Review'**
  String get learnStartReviewDueCards;

  /// No description provided for @learnStartNewCardsSmallPrint.
  ///
  /// In en, this message translates to:
  /// **'{count} new cards'**
  String learnStartNewCardsSmallPrint(int count);

  /// No description provided for @learnStartPracticeLearnedCardsSmallPrint.
  ///
  /// In en, this message translates to:
  /// **'Free practice run'**
  String get learnStartPracticeLearnedCardsSmallPrint;

  /// No description provided for @learnStartReviewDueCardsSmallPrint.
  ///
  /// In en, this message translates to:
  /// **'Retention test'**
  String get learnStartReviewDueCardsSmallPrint;

  /// No description provided for @learnStartCreateCardsSmallPrint.
  ///
  /// In en, this message translates to:
  /// **'Custom flashcards'**
  String get learnStartCreateCardsSmallPrint;

  /// No description provided for @learnHubReviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Review {count} cards'**
  String learnHubReviewTitle(int count);

  /// No description provided for @learnHubReviewDueToday.
  ///
  /// In en, this message translates to:
  /// **'Due today'**
  String get learnHubReviewDueToday;

  /// No description provided for @learnHubReviewAboutMinutes.
  ///
  /// In en, this message translates to:
  /// **'about {minutes} min'**
  String learnHubReviewAboutMinutes(int minutes);

  /// No description provided for @learnHubStartReview.
  ///
  /// In en, this message translates to:
  /// **'Start review'**
  String get learnHubStartReview;

  /// No description provided for @learnHubStartLearn.
  ///
  /// In en, this message translates to:
  /// **'Start learning'**
  String get learnHubStartLearn;

  /// No description provided for @learnHubNothingDue.
  ///
  /// In en, this message translates to:
  /// **'Nothing due'**
  String get learnHubNothingDue;

  /// No description provided for @learnHubLearnNewTitle.
  ///
  /// In en, this message translates to:
  /// **'Learn {count} new'**
  String learnHubLearnNewTitle(int count);

  /// No description provided for @learnHubLearnNewAvailable.
  ///
  /// In en, this message translates to:
  /// **'{count} available'**
  String learnHubLearnNewAvailable(int count);

  /// No description provided for @learnHubPracticeChooseAny.
  ///
  /// In en, this message translates to:
  /// **'Choose any cards'**
  String get learnHubPracticeChooseAny;

  /// No description provided for @learnHubLearningBins.
  ///
  /// In en, this message translates to:
  /// **'Learning Bins'**
  String get learnHubLearningBins;

  /// No description provided for @learnBinGroupNew.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get learnBinGroupNew;

  /// No description provided for @learnBinGroupLearning.
  ///
  /// In en, this message translates to:
  /// **'Learning'**
  String get learnBinGroupLearning;

  /// No description provided for @learnBinGroupFamiliar.
  ///
  /// In en, this message translates to:
  /// **'Familiar'**
  String get learnBinGroupFamiliar;

  /// No description provided for @learnBinGroupStrong.
  ///
  /// In en, this message translates to:
  /// **'Strong'**
  String get learnBinGroupStrong;

  /// No description provided for @learnBinGroupMastered.
  ///
  /// In en, this message translates to:
  /// **'Mastered'**
  String get learnBinGroupMastered;

  /// No description provided for @learnFinishLesson.
  ///
  /// In en, this message translates to:
  /// **'Finish lesson'**
  String get learnFinishLesson;

  /// No description provided for @learnSwipeForgot.
  ///
  /// In en, this message translates to:
  /// **'I forgot'**
  String get learnSwipeForgot;

  /// No description provided for @learnSwipeKnow.
  ///
  /// In en, this message translates to:
  /// **'I know'**
  String get learnSwipeKnow;

  /// No description provided for @learnReportPerfectLessonMessage.
  ///
  /// In en, this message translates to:
  /// **'Perfect lesson. You completed every card without hints or mistakes.'**
  String get learnReportPerfectLessonMessage;

  /// No description provided for @learnTotalLabel.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get learnTotalLabel;

  /// No description provided for @learnTutorialBins.
  ///
  /// In en, this message translates to:
  /// **'These are your Leitner bins. Your cards start out in the new bin, and gradually move their way up as you learn them. Each bin has a longer review time. Reach bin 8 for a card to graduate it!'**
  String get learnTutorialBins;

  /// No description provided for @learnTutorialCounters.
  ///
  /// In en, this message translates to:
  /// **'This gives you an overview of how many cards are new, how many you are learning, graduated and due for review.'**
  String get learnTutorialCounters;

  /// No description provided for @learnTutorialIntro.
  ///
  /// In en, this message translates to:
  /// **'This is your learning hub. Learn your cards and move them up your Leitner bins by doing exercises.'**
  String get learnTutorialIntro;

  /// No description provided for @learnTutorialLearnBinButton.
  ///
  /// In en, this message translates to:
  /// **'Learn 4 new cards in a tailored lesson that maximises retention.'**
  String get learnTutorialLearnBinButton;

  /// No description provided for @learnTutorialPracticeButton.
  ///
  /// In en, this message translates to:
  /// **'Practice freely your learned cards, without tracking results.'**
  String get learnTutorialPracticeButton;

  /// No description provided for @learnTutorialDueButton.
  ///
  /// In en, this message translates to:
  /// **'Test your retention by reviewing due cards at specific time intervals. Succeeding reviews move your cards to the next bins.'**
  String get learnTutorialDueButton;

  /// No description provided for @learnTutorialFilterButton.
  ///
  /// In en, this message translates to:
  /// **'Filter your lessons to focus learning on specific cards or topics.'**
  String get learnTutorialFilterButton;

  /// No description provided for @learnLogInToSeeProgress.
  ///
  /// In en, this message translates to:
  /// **'Log in to start your learning'**
  String get learnLogInToSeeProgress;

  /// No description provided for @learnClozeFreeInputHintFullSentence.
  ///
  /// In en, this message translates to:
  /// **'Type the full sentence in {language}'**
  String learnClozeFreeInputHintFullSentence(String language);

  /// No description provided for @learnClozeFreeInputHintScript.
  ///
  /// In en, this message translates to:
  /// **'Type {script}'**
  String learnClozeFreeInputHintScript(String script);

  /// No description provided for @navCreate.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get navCreate;

  /// No description provided for @navCards.
  ///
  /// In en, this message translates to:
  /// **'Cards'**
  String get navCards;

  /// No description provided for @cardsAllDecks.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get cardsAllDecks;

  /// No description provided for @cardsMyCards.
  ///
  /// In en, this message translates to:
  /// **'My cards'**
  String get cardsMyCards;

  /// No description provided for @cardsMyCardsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Browse, filter, and export your flashcards'**
  String get cardsMyCardsSubtitle;

  /// No description provided for @cardsMyCardsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} flashcards'**
  String cardsMyCardsCount(int count);

  /// No description provided for @cardsShowCards.
  ///
  /// In en, this message translates to:
  /// **'Show cards'**
  String get cardsShowCards;

  /// No description provided for @cardsGreetingMorning.
  ///
  /// In en, this message translates to:
  /// **'Good morning'**
  String get cardsGreetingMorning;

  /// No description provided for @cardsGreetingAfternoon.
  ///
  /// In en, this message translates to:
  /// **'Good afternoon'**
  String get cardsGreetingAfternoon;

  /// No description provided for @cardsGreetingEvening.
  ///
  /// In en, this message translates to:
  /// **'Good evening'**
  String get cardsGreetingEvening;

  /// No description provided for @cardsHubIntro.
  ///
  /// In en, this message translates to:
  /// **'Build your {language} vocabulary'**
  String cardsHubIntro(String language);

  /// No description provided for @cardsHubIntroGeneric.
  ///
  /// In en, this message translates to:
  /// **'Build your vocabulary'**
  String get cardsHubIntroGeneric;

  /// No description provided for @courseHubIntro.
  ///
  /// In en, this message translates to:
  /// **'Learn the {language} foundations needed for fluency'**
  String courseHubIntro(String language);

  /// No description provided for @courseHubIntroGeneric.
  ///
  /// In en, this message translates to:
  /// **'Learn the foundations needed for fluency'**
  String get courseHubIntroGeneric;

  /// No description provided for @talksHubIntro.
  ///
  /// In en, this message translates to:
  /// **'Practice your {language} conversation skills'**
  String talksHubIntro(String language);

  /// No description provided for @talksHubIntroGeneric.
  ///
  /// In en, this message translates to:
  /// **'Practice your conversation skills'**
  String get talksHubIntroGeneric;

  /// No description provided for @cardsScreenDescription.
  ///
  /// In en, this message translates to:
  /// **'Browse and manage your flashcards, filter and export, and organize topic decks for your learning.'**
  String get cardsScreenDescription;

  /// No description provided for @navDictionary.
  ///
  /// In en, this message translates to:
  /// **'Dictionary'**
  String get navDictionary;

  /// No description provided for @navLearn.
  ///
  /// In en, this message translates to:
  /// **'Learn'**
  String get navLearn;

  /// No description provided for @navGuide.
  ///
  /// In en, this message translates to:
  /// **'Guide'**
  String get navGuide;

  /// No description provided for @navCourse.
  ///
  /// In en, this message translates to:
  /// **'Course'**
  String get navCourse;

  /// No description provided for @navChat.
  ///
  /// In en, this message translates to:
  /// **'Talks'**
  String get navChat;

  /// No description provided for @chatStartPrompt.
  ///
  /// In en, this message translates to:
  /// **'Start a conversation'**
  String get chatStartPrompt;

  /// No description provided for @chatLevelHint.
  ///
  /// In en, this message translates to:
  /// **'A1 is very easy. C2 is fluent.'**
  String get chatLevelHint;

  /// No description provided for @chatOpenerAgent.
  ///
  /// In en, this message translates to:
  /// **'Let AI choose a topic'**
  String get chatOpenerAgent;

  /// No description provided for @chatSpeak.
  ///
  /// In en, this message translates to:
  /// **'Speak'**
  String get chatSpeak;

  /// No description provided for @chatWrite.
  ///
  /// In en, this message translates to:
  /// **'Write'**
  String get chatWrite;

  /// No description provided for @chatWriteHint.
  ///
  /// In en, this message translates to:
  /// **'Type a message'**
  String get chatWriteHint;

  /// No description provided for @chatRecording.
  ///
  /// In en, this message translates to:
  /// **'Recording…'**
  String get chatRecording;

  /// No description provided for @chatHistory.
  ///
  /// In en, this message translates to:
  /// **'Chat history'**
  String get chatHistory;

  /// No description provided for @chatNewConversation.
  ///
  /// In en, this message translates to:
  /// **'New conversation'**
  String get chatNewConversation;

  /// No description provided for @chatNoConversations.
  ///
  /// In en, this message translates to:
  /// **'No conversations yet'**
  String get chatNoConversations;

  /// No description provided for @chatUntitled.
  ///
  /// In en, this message translates to:
  /// **'Conversation'**
  String get chatUntitled;

  /// No description provided for @chatPickLanguage.
  ///
  /// In en, this message translates to:
  /// **'Choose a learning language to chat.'**
  String get chatPickLanguage;

  /// No description provided for @chatMicUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Voice chat is not available here. Use Write instead.'**
  String get chatMicUnavailable;

  /// No description provided for @chatMicDenied.
  ///
  /// In en, this message translates to:
  /// **'Microphone access is needed to speak.'**
  String get chatMicDenied;

  /// No description provided for @chatNothingRecorded.
  ///
  /// In en, this message translates to:
  /// **'Nothing recorded'**
  String get chatNothingRecorded;

  /// No description provided for @talksTabForYou.
  ///
  /// In en, this message translates to:
  /// **'For you'**
  String get talksTabForYou;

  /// No description provided for @talksTabExplore.
  ///
  /// In en, this message translates to:
  /// **'Explore'**
  String get talksTabExplore;

  /// No description provided for @talksTabHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get talksTabHistory;

  /// No description provided for @talksFreeTalkTitle.
  ///
  /// In en, this message translates to:
  /// **'What do you want to talk about?'**
  String get talksFreeTalkTitle;

  /// No description provided for @talksSpeakFreely.
  ///
  /// In en, this message translates to:
  /// **'Speak freely in {language}.'**
  String talksSpeakFreely(String language);

  /// No description provided for @talksSpeakFreelyGeneric.
  ///
  /// In en, this message translates to:
  /// **'Speak freely.'**
  String get talksSpeakFreelyGeneric;

  /// No description provided for @talksTopicHint.
  ///
  /// In en, this message translates to:
  /// **'Talk or start speaking...'**
  String get talksTopicHint;

  /// No description provided for @talksSurpriseMe.
  ///
  /// In en, this message translates to:
  /// **'Surprise me'**
  String get talksSurpriseMe;

  /// No description provided for @talksRecommended.
  ///
  /// In en, this message translates to:
  /// **'Recommended'**
  String get talksRecommended;

  /// No description provided for @talksSeeAll.
  ///
  /// In en, this message translates to:
  /// **'See all'**
  String get talksSeeAll;

  /// No description provided for @talksArticlesYouRead.
  ///
  /// In en, this message translates to:
  /// **'Articles you read'**
  String get talksArticlesYouRead;

  /// No description provided for @talksLetAiPick.
  ///
  /// In en, this message translates to:
  /// **'Let AI pick'**
  String get talksLetAiPick;

  /// No description provided for @talksArticlesEmpty.
  ///
  /// In en, this message translates to:
  /// **'Read a lesson in Course, then talk about it here.'**
  String get talksArticlesEmpty;

  /// No description provided for @talksContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get talksContinue;

  /// No description provided for @talksLastChat.
  ///
  /// In en, this message translates to:
  /// **'Last chat'**
  String get talksLastChat;

  /// No description provided for @talksHistorySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Past conversations'**
  String get talksHistorySubtitle;

  /// No description provided for @talksHowToUseTalks.
  ///
  /// In en, this message translates to:
  /// **'How to use the Talks screen'**
  String get talksHowToUseTalks;

  /// No description provided for @talksTutorialIntro.
  ///
  /// In en, this message translates to:
  /// **'Talks\n\nPractice real conversations in your learning language. Start freely, continue a recent chat, pick a role-play, or talk about a lesson you read.'**
  String get talksTutorialIntro;

  /// No description provided for @talksTutorialFreeTalk.
  ///
  /// In en, this message translates to:
  /// **'Type a topic or speak into the mic to start a free conversation. Surprise me picks a topic for you.'**
  String get talksTutorialFreeTalk;

  /// No description provided for @talksTutorialContinue.
  ///
  /// In en, this message translates to:
  /// **'Jump back into your last chat, or open History to browse past conversations with level and timing.'**
  String get talksTutorialContinue;

  /// No description provided for @talksTutorialRecommended.
  ///
  /// In en, this message translates to:
  /// **'Recommended role-plays to practise everyday situations. See all opens the full catalog.'**
  String get talksTutorialRecommended;

  /// No description provided for @talksTutorialArticles.
  ///
  /// In en, this message translates to:
  /// **'Talk about grammar articles you already read in Course. Let AI pick chooses one for you.'**
  String get talksTutorialArticles;

  /// No description provided for @talksLastTalkedToday.
  ///
  /// In en, this message translates to:
  /// **'Last talked today'**
  String get talksLastTalkedToday;

  /// No description provided for @talksLastTalkedYesterday.
  ///
  /// In en, this message translates to:
  /// **'Last talked yesterday'**
  String get talksLastTalkedYesterday;

  /// No description provided for @talksCategoryRolePlay.
  ///
  /// In en, this message translates to:
  /// **'Role-play'**
  String get talksCategoryRolePlay;

  /// No description provided for @talksCategoryDailyLife.
  ///
  /// In en, this message translates to:
  /// **'Daily life'**
  String get talksCategoryDailyLife;

  /// No description provided for @talksCategoryTravel.
  ///
  /// In en, this message translates to:
  /// **'Travel'**
  String get talksCategoryTravel;

  /// No description provided for @talksCategoryCulture.
  ///
  /// In en, this message translates to:
  /// **'Culture'**
  String get talksCategoryCulture;

  /// No description provided for @talksCategoryDebate.
  ///
  /// In en, this message translates to:
  /// **'Debate'**
  String get talksCategoryDebate;

  /// No description provided for @talksTopicOrderCafe.
  ///
  /// In en, this message translates to:
  /// **'Order at a café'**
  String get talksTopicOrderCafe;

  /// No description provided for @talksTopicShopping.
  ///
  /// In en, this message translates to:
  /// **'Go shopping'**
  String get talksTopicShopping;

  /// No description provided for @talksTopicDirections.
  ///
  /// In en, this message translates to:
  /// **'Ask for directions'**
  String get talksTopicDirections;

  /// No description provided for @talksTopicMeetSomeone.
  ///
  /// In en, this message translates to:
  /// **'Meet someone new'**
  String get talksTopicMeetSomeone;

  /// No description provided for @talksTopicIntroduceProfessionally.
  ///
  /// In en, this message translates to:
  /// **'Introduce professionally'**
  String get talksTopicIntroduceProfessionally;

  /// No description provided for @talksTopicDoctor.
  ///
  /// In en, this message translates to:
  /// **'At the doctor'**
  String get talksTopicDoctor;

  /// No description provided for @talksTopicWeekendPlans.
  ///
  /// In en, this message translates to:
  /// **'Weekend plans'**
  String get talksTopicWeekendPlans;

  /// No description provided for @talksTopicFood.
  ///
  /// In en, this message translates to:
  /// **'Food and cooking'**
  String get talksTopicFood;

  /// No description provided for @talksTopicFamily.
  ///
  /// In en, this message translates to:
  /// **'Family and friends'**
  String get talksTopicFamily;

  /// No description provided for @talksTopicWorkSchool.
  ///
  /// In en, this message translates to:
  /// **'Work or school'**
  String get talksTopicWorkSchool;

  /// No description provided for @talksTopicHobbies.
  ///
  /// In en, this message translates to:
  /// **'Hobbies'**
  String get talksTopicHobbies;

  /// No description provided for @talksTopicWeather.
  ///
  /// In en, this message translates to:
  /// **'Weather'**
  String get talksTopicWeather;

  /// No description provided for @talksTopicHome.
  ///
  /// In en, this message translates to:
  /// **'Home and neighborhood'**
  String get talksTopicHome;

  /// No description provided for @talksTopicTrip.
  ///
  /// In en, this message translates to:
  /// **'Plan a trip'**
  String get talksTopicTrip;

  /// No description provided for @talksTopicCulture.
  ///
  /// In en, this message translates to:
  /// **'Local culture'**
  String get talksTopicCulture;

  /// No description provided for @talksTopicOpinion.
  ///
  /// In en, this message translates to:
  /// **'Share an opinion'**
  String get talksTopicOpinion;

  /// No description provided for @navProfile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get navProfile;

  /// No description provided for @navTopicIslands.
  ///
  /// In en, this message translates to:
  /// **'Topic Decks'**
  String get navTopicIslands;

  /// No description provided for @notificationBatchReady.
  ///
  /// In en, this message translates to:
  /// **'Batch ready'**
  String get notificationBatchReady;

  /// No description provided for @notificationBatchCardsUpdated.
  ///
  /// In en, this message translates to:
  /// **'{count} cards updated'**
  String notificationBatchCardsUpdated(int count);

  /// No description provided for @notificationBatchOneCardUpdated.
  ///
  /// In en, this message translates to:
  /// **'1 card updated'**
  String get notificationBatchOneCardUpdated;

  /// No description provided for @notificationNewLanguagesGenerated.
  ///
  /// In en, this message translates to:
  /// **'New languages generated'**
  String get notificationNewLanguagesGenerated;

  /// No description provided for @notificationMarkAllAsRead.
  ///
  /// In en, this message translates to:
  /// **'Mark all as read'**
  String get notificationMarkAllAsRead;

  /// No description provided for @notificationNoNotificationsYet.
  ///
  /// In en, this message translates to:
  /// **'No notifications yet'**
  String get notificationNoNotificationsYet;

  /// No description provided for @notificationTopicShareRequestReceivedTitle.
  ///
  /// In en, this message translates to:
  /// **'{username} shared a topic deck with you'**
  String notificationTopicShareRequestReceivedTitle(Object username);

  /// No description provided for @notificationTopicShareRequestAcceptedTitle.
  ///
  /// In en, this message translates to:
  /// **'{username} accepted your sharing request'**
  String notificationTopicShareRequestAcceptedTitle(Object username);

  /// No description provided for @notificationTopicShareRequestDeclinedTitle.
  ///
  /// In en, this message translates to:
  /// **'{username} declined your sharing request'**
  String notificationTopicShareRequestDeclinedTitle(Object username);

  /// No description provided for @notificationTopicShareAccessRemovedTitle.
  ///
  /// In en, this message translates to:
  /// **'{username} removed your access to a topic deck'**
  String notificationTopicShareAccessRemovedTitle(Object username);

  /// No description provided for @notificationTopicShareMadeCoOwnerTitle.
  ///
  /// In en, this message translates to:
  /// **'{username} made you a co-owner of a topic deck'**
  String notificationTopicShareMadeCoOwnerTitle(Object username);

  /// No description provided for @notificationTopicShareMadeViewerTitle.
  ///
  /// In en, this message translates to:
  /// **'{username} made you a viewer of a topic deck'**
  String notificationTopicShareMadeViewerTitle(Object username);

  /// No description provided for @notificationTapToGoToLearn.
  ///
  /// In en, this message translates to:
  /// **'Tap to go to Learn'**
  String get notificationTapToGoToLearn;

  /// No description provided for @notificationTapToView.
  ///
  /// In en, this message translates to:
  /// **'Tap to view'**
  String get notificationTapToView;

  /// No description provided for @notificationTrophyAllLanguages.
  ///
  /// In en, this message translates to:
  /// **'All languages'**
  String get notificationTrophyAllLanguages;

  /// No description provided for @notificationTrophyEarned.
  ///
  /// In en, this message translates to:
  /// **'You earned a trophy!'**
  String get notificationTrophyEarned;

  /// No description provided for @notificationTrophyPeriodMonth.
  ///
  /// In en, this message translates to:
  /// **'Month'**
  String get notificationTrophyPeriodMonth;

  /// No description provided for @notificationTrophyPeriodWeek.
  ///
  /// In en, this message translates to:
  /// **'Week'**
  String get notificationTrophyPeriodWeek;

  /// No description provided for @notificationTrophyPeriodYear.
  ///
  /// In en, this message translates to:
  /// **'Year'**
  String get notificationTrophyPeriodYear;

  /// No description provided for @profileAccountError.
  ///
  /// In en, this message translates to:
  /// **'Error: {error}'**
  String profileAccountError(Object error);

  /// No description provided for @profileAccountTab.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get profileAccountTab;

  /// No description provided for @profileCannotUnlink.
  ///
  /// In en, this message translates to:
  /// **'Cannot unlink'**
  String get profileCannotUnlink;

  /// No description provided for @profileConfirmNewPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm New Password'**
  String get profileConfirmNewPassword;

  /// No description provided for @profileCurrentPassword.
  ///
  /// In en, this message translates to:
  /// **'Current Password'**
  String get profileCurrentPassword;

  /// No description provided for @profileCurrentPasswordRequired.
  ///
  /// In en, this message translates to:
  /// **'Current password is required to change password'**
  String get profileCurrentPasswordRequired;

  /// No description provided for @profileEmailAndPassword.
  ///
  /// In en, this message translates to:
  /// **'E-mail and password'**
  String get profileEmailAndPassword;

  /// No description provided for @profileErrorCheckingUsername.
  ///
  /// In en, this message translates to:
  /// **'Error checking username'**
  String get profileErrorCheckingUsername;

  /// No description provided for @profileExerciseCalendar.
  ///
  /// In en, this message translates to:
  /// **'Exercise Calendar'**
  String get profileExerciseCalendar;

  /// No description provided for @profileTrophiesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No trophies yet. Top the leaderboards to earn some!'**
  String get profileTrophiesEmpty;

  /// No description provided for @profileFailedToLink.
  ///
  /// In en, this message translates to:
  /// **'Failed to link'**
  String get profileFailedToLink;

  /// No description provided for @profileFailedToUpdateLanguages.
  ///
  /// In en, this message translates to:
  /// **'Failed to update languages'**
  String get profileFailedToUpdateLanguages;

  /// No description provided for @profileFailedToUpdateProfile.
  ///
  /// In en, this message translates to:
  /// **'Failed to update profile'**
  String get profileFailedToUpdateProfile;

  /// No description provided for @profileFree.
  ///
  /// In en, this message translates to:
  /// **'Free'**
  String get profileFree;

  /// No description provided for @profileFullNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Full Name'**
  String get profileFullNameLabel;

  /// No description provided for @profileCommunity.
  ///
  /// In en, this message translates to:
  /// **'Community'**
  String get profileCommunity;

  /// No description provided for @profileLink.
  ///
  /// In en, this message translates to:
  /// **'Link'**
  String get profileLink;

  /// No description provided for @profileLogout.
  ///
  /// In en, this message translates to:
  /// **'Logout'**
  String get profileLogout;

  /// No description provided for @profileDeleteLanguageProgressTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete {language} progress?'**
  String profileDeleteLanguageProgressTitle(Object language);

  /// No description provided for @profileDeleteLanguageProgressBody.
  ///
  /// In en, this message translates to:
  /// **'This will delete your learning records for {language}. Cards you created will not be deleted. This cannot be undone.'**
  String profileDeleteLanguageProgressBody(Object language);

  /// No description provided for @profileDeleteLanguageProgressSuccess.
  ///
  /// In en, this message translates to:
  /// **'Learning progress for {language} deleted'**
  String profileDeleteLanguageProgressSuccess(Object language);

  /// No description provided for @profileDeleteLanguageProgressFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to delete learning progress'**
  String get profileDeleteLanguageProgressFailed;

  /// No description provided for @profileNewPassword.
  ///
  /// In en, this message translates to:
  /// **'New Password'**
  String get profileNewPassword;

  /// No description provided for @profilePleaseWaitUsernameCheck.
  ///
  /// In en, this message translates to:
  /// **'Please wait for username availability check'**
  String get profilePleaseWaitUsernameCheck;

  /// No description provided for @profileScreenDescription.
  ///
  /// In en, this message translates to:
  /// **'Track your learning progress and statistics. View your daily practice, calendar, and manage your account settings.'**
  String get profileScreenDescription;

  /// No description provided for @profileSignInMethods.
  ///
  /// In en, this message translates to:
  /// **'Sign-in methods'**
  String get profileSignInMethods;

  /// No description provided for @profilePremium.
  ///
  /// In en, this message translates to:
  /// **'Premium'**
  String get profilePremium;

  /// No description provided for @profileSubscriptionStatus.
  ///
  /// In en, this message translates to:
  /// **'Subscription Status'**
  String get profileSubscriptionStatus;

  /// No description provided for @profileUnlink.
  ///
  /// In en, this message translates to:
  /// **'Unlink'**
  String get profileUnlink;

  /// No description provided for @profileUnlinkAccountMessage.
  ///
  /// In en, this message translates to:
  /// **'Remove {provider} as a sign-in method? You will need at least one method to sign in.'**
  String profileUnlinkAccountMessage(Object provider);

  /// No description provided for @profileUnlinkAccountTitle.
  ///
  /// In en, this message translates to:
  /// **'Unlink account'**
  String get profileUnlinkAccountTitle;

  /// No description provided for @profileUsernameLabel.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get profileUsernameLabel;

  /// No description provided for @profileUsernameMax50.
  ///
  /// In en, this message translates to:
  /// **'Username must be at most 50 characters'**
  String get profileUsernameMax50;

  /// No description provided for @profileUsernameMin3.
  ///
  /// In en, this message translates to:
  /// **'Username must be at least 3 characters'**
  String get profileUsernameMin3;

  /// No description provided for @profileUsernameNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Username is not available'**
  String get profileUsernameNotAvailable;

  /// No description provided for @profileUsernameRequired.
  ///
  /// In en, this message translates to:
  /// **'Username is required'**
  String get profileUsernameRequired;

  /// No description provided for @settingsAppSettingsTab.
  ///
  /// In en, this message translates to:
  /// **'App'**
  String get settingsAppSettingsTab;

  /// No description provided for @settingsAppLanguageDutch.
  ///
  /// In en, this message translates to:
  /// **'Dutch (Flemish)'**
  String get settingsAppLanguageDutch;

  /// No description provided for @settingsAppLanguageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English (British)'**
  String get settingsAppLanguageEnglish;

  /// No description provided for @settingsAppLanguageLithuanian.
  ///
  /// In en, this message translates to:
  /// **'Lithuanian'**
  String get settingsAppLanguageLithuanian;

  /// No description provided for @settingsAppLanguageGerman.
  ///
  /// In en, this message translates to:
  /// **'German'**
  String get settingsAppLanguageGerman;

  /// No description provided for @settingsAppLanguageSpanish.
  ///
  /// In en, this message translates to:
  /// **'Spanish (Spain)'**
  String get settingsAppLanguageSpanish;

  /// No description provided for @settingsAppLanguageItalian.
  ///
  /// In en, this message translates to:
  /// **'Italian'**
  String get settingsAppLanguageItalian;

  /// No description provided for @settingsAppLanguagePortuguese.
  ///
  /// In en, this message translates to:
  /// **'Portuguese (Portugal)'**
  String get settingsAppLanguagePortuguese;

  /// No description provided for @settingsAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// No description provided for @settingsAppearanceDescription.
  ///
  /// In en, this message translates to:
  /// **'Light, dark, or follow device setting.'**
  String get settingsAppearanceDescription;

  /// No description provided for @settingsAppearanceLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get settingsAppearanceLight;

  /// No description provided for @settingsAppearanceDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get settingsAppearanceDark;

  /// No description provided for @settingsAppearanceDevice.
  ///
  /// In en, this message translates to:
  /// **'Device'**
  String get settingsAppearanceDevice;

  /// No description provided for @settingsLanguageLabelApp.
  ///
  /// In en, this message translates to:
  /// **'App language'**
  String get settingsLanguageLabelApp;

  /// No description provided for @settingsLanguageLabelNative.
  ///
  /// In en, this message translates to:
  /// **'Native language'**
  String get settingsLanguageLabelNative;

  /// No description provided for @settingsLanguageLabelLearning.
  ///
  /// In en, this message translates to:
  /// **'Learning language'**
  String get settingsLanguageLabelLearning;

  /// No description provided for @settingsAppLanguageDescription.
  ///
  /// In en, this message translates to:
  /// **'The language of the app itself, menus and interface.'**
  String get settingsAppLanguageDescription;

  /// No description provided for @settingsNativeLanguageDescription.
  ///
  /// In en, this message translates to:
  /// **'The language to be used as front of cards and for explanations.'**
  String get settingsNativeLanguageDescription;

  /// No description provided for @settingsLearningLanguageDescription.
  ///
  /// In en, this message translates to:
  /// **'The language you aim to learn.'**
  String get settingsLearningLanguageDescription;

  /// No description provided for @settingsCourseModelLabel.
  ///
  /// In en, this message translates to:
  /// **'Course model'**
  String get settingsCourseModelLabel;

  /// No description provided for @settingsCourseModelDescription.
  ///
  /// In en, this message translates to:
  /// **'Which Course catalog generation to follow for this language pair.'**
  String get settingsCourseModelDescription;

  /// No description provided for @settingsSavedSuccessfully.
  ///
  /// In en, this message translates to:
  /// **'Settings saved successfully'**
  String get settingsSavedSuccessfully;

  /// No description provided for @settingsProfileDescription.
  ///
  /// In en, this message translates to:
  /// **'Tap to change your profile photo.'**
  String get settingsProfileDescription;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsNotificationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get settingsNotificationsTitle;

  /// No description provided for @settingsNotificationsCardsDue.
  ///
  /// In en, this message translates to:
  /// **'Cards due for review'**
  String get settingsNotificationsCardsDue;

  /// No description provided for @settingsNotificationsCardsDueMessage.
  ///
  /// In en, this message translates to:
  /// **'Cards are due for review in {language}'**
  String settingsNotificationsCardsDueMessage(String language);

  /// No description provided for @settingsNotificationsCardsDueMessageFallback.
  ///
  /// In en, this message translates to:
  /// **'A review is waiting for you!'**
  String get settingsNotificationsCardsDueMessageFallback;

  /// No description provided for @settingsNotificationsDailyReminder.
  ///
  /// In en, this message translates to:
  /// **'Daily reminder'**
  String get settingsNotificationsDailyReminder;

  /// No description provided for @settingsNotificationsTrophies.
  ///
  /// In en, this message translates to:
  /// **'Trophies and awards'**
  String get settingsNotificationsTrophies;

  /// No description provided for @settingsNotificationsSharing.
  ///
  /// In en, this message translates to:
  /// **'Topic sharing'**
  String get settingsNotificationsSharing;

  /// No description provided for @settingsNotificationsFriendRequests.
  ///
  /// In en, this message translates to:
  /// **'Friend requests'**
  String get settingsNotificationsFriendRequests;

  /// No description provided for @topicsAccessRemovedFor.
  ///
  /// In en, this message translates to:
  /// **'Access removed for {name}'**
  String topicsAccessRemovedFor(Object name);

  /// No description provided for @topicsAddPhrasesToTopicHint.
  ///
  /// In en, this message translates to:
  /// **'Add phrases to this topic to see them here'**
  String get topicsAddPhrasesToTopicHint;

  /// No description provided for @topicsDeleteTopicButton.
  ///
  /// In en, this message translates to:
  /// **'Delete Topic'**
  String get topicsDeleteTopicButton;

  /// No description provided for @topicsDeleteCardsInTopicQuestion.
  ///
  /// In en, this message translates to:
  /// **'Do you want to delete the cards in this topic as well?'**
  String get topicsDeleteCardsInTopicQuestion;

  /// No description provided for @topicsDeleteTopicConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete this topic? This action cannot be undone.'**
  String get topicsDeleteTopicConfirmMessage;

  /// No description provided for @topicsDeleteTopicConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete Topic'**
  String get topicsDeleteTopicConfirmTitle;

  /// No description provided for @topicsRemoveFromCardsConfirmButton.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get topicsRemoveFromCardsConfirmButton;

  /// No description provided for @topicsRemovePublicTopicConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'You are about to remove this public topic deck from your cards, just as any learning progress in those cards. Follow it again to get back the cards and your learning progress.'**
  String get topicsRemovePublicTopicConfirmMessage;

  /// No description provided for @topicsRemoveSharedTopicConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'You are about to remove this topic deck from {userName} from your cards, just as any learning progress in those cards.'**
  String topicsRemoveSharedTopicConfirmMessage(String userName);

  /// No description provided for @topicsRemoveTopicIslandConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove topic deck?'**
  String get topicsRemoveTopicIslandConfirmTitle;

  /// No description provided for @topicsUnshareUserConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'You are about to revoke {userName}\'s access to this topic deck. They will lose these cards and their learning progress for this topic in their deck.'**
  String topicsUnshareUserConfirmMessage(String userName);

  /// No description provided for @topicsUnshareUserConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove access?'**
  String get topicsUnshareUserConfirmTitle;

  /// No description provided for @topicsAccessSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Access settings'**
  String get topicsAccessSettingsTitle;

  /// No description provided for @topicsCancelShareRequestConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Cancel sharing request?'**
  String get topicsCancelShareRequestConfirmTitle;

  /// No description provided for @topicsCancelShareRequestConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'You are about to cancel the sharing request for {userName}.'**
  String topicsCancelShareRequestConfirmMessage(String userName);

  /// No description provided for @topicsCancelShareRequestButton.
  ///
  /// In en, this message translates to:
  /// **'Cancel request'**
  String get topicsCancelShareRequestButton;

  /// No description provided for @topicsErrorLoadingItems.
  ///
  /// In en, this message translates to:
  /// **'Error loading items'**
  String get topicsErrorLoadingItems;

  /// No description provided for @topicsFailedToShare.
  ///
  /// In en, this message translates to:
  /// **'Failed to share'**
  String get topicsFailedToShare;

  /// No description provided for @topicsFailedToUnshare.
  ///
  /// In en, this message translates to:
  /// **'Failed to unshare'**
  String get topicsFailedToUnshare;

  /// No description provided for @topicsFollowLabel.
  ///
  /// In en, this message translates to:
  /// **'Follow'**
  String get topicsFollowLabel;

  /// No description provided for @topicsFollowUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to update follow state'**
  String get topicsFollowUpdateFailed;

  /// No description provided for @topicsMakeTopicPrivateMessage.
  ///
  /// In en, this message translates to:
  /// **'This topic has {count} follower(s). Making it private will remove all followers. Continue?'**
  String topicsMakeTopicPrivateMessage(Object count);

  /// No description provided for @topicsMakeTopicPrivateTitle.
  ///
  /// In en, this message translates to:
  /// **'Make topic private?'**
  String get topicsMakeTopicPrivateTitle;

  /// No description provided for @topicsMakeTopicPublicConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Making it public will remove all sharing. Continue?'**
  String get topicsMakeTopicPublicConfirmMessage;

  /// No description provided for @topicsMakeTopicPublicTitle.
  ///
  /// In en, this message translates to:
  /// **'Make topic public?'**
  String get topicsMakeTopicPublicTitle;

  /// No description provided for @topicsNoItemsInTopic.
  ///
  /// In en, this message translates to:
  /// **'No items in this topic'**
  String get topicsNoItemsInTopic;

  /// No description provided for @topicsNoCommunityDecksAvailable.
  ///
  /// In en, this message translates to:
  /// **'No community decks available'**
  String get topicsNoCommunityDecksAvailable;

  /// No description provided for @topicsNoUsersMatchSearch.
  ///
  /// In en, this message translates to:
  /// **'No users match your search.'**
  String get topicsNoUsersMatchSearch;

  /// No description provided for @topicsNotSharedWithAnyone.
  ///
  /// In en, this message translates to:
  /// **'Not shared with anyone yet.'**
  String get topicsNotSharedWithAnyone;

  /// No description provided for @topicsPleaseLogInToCreateTopics.
  ///
  /// In en, this message translates to:
  /// **'Please log in to create topics'**
  String get topicsPleaseLogInToCreateTopics;

  /// No description provided for @topicsPrivateLabel.
  ///
  /// In en, this message translates to:
  /// **'Private'**
  String get topicsPrivateLabel;

  /// No description provided for @topicsPublicLabel.
  ///
  /// In en, this message translates to:
  /// **'Public'**
  String get topicsPublicLabel;

  /// No description provided for @topicsPrivateSharedDecks.
  ///
  /// In en, this message translates to:
  /// **'Private & Shared Decks'**
  String get topicsPrivateSharedDecks;

  /// No description provided for @topicsCommunityDecks.
  ///
  /// In en, this message translates to:
  /// **'Community decks'**
  String get topicsCommunityDecks;

  /// No description provided for @topicsPublicDeckSentences.
  ///
  /// In en, this message translates to:
  /// **'Sentences'**
  String get topicsPublicDeckSentences;

  /// No description provided for @topicsPublicDeckWords.
  ///
  /// In en, this message translates to:
  /// **'Words'**
  String get topicsPublicDeckWords;

  /// No description provided for @topicsNoTopicDecksAvailable.
  ///
  /// In en, this message translates to:
  /// **'No topic decks available'**
  String get topicsNoTopicDecksAvailable;

  /// No description provided for @topicsRemoveAccessTooltip.
  ///
  /// In en, this message translates to:
  /// **'Remove access'**
  String get topicsRemoveAccessTooltip;

  /// No description provided for @communityLeaderboardsTab.
  ///
  /// In en, this message translates to:
  /// **'Leaderboards'**
  String get communityLeaderboardsTab;

  /// No description provided for @communityFriendsTitle.
  ///
  /// In en, this message translates to:
  /// **'Friends'**
  String get communityFriendsTitle;

  /// No description provided for @communityNoFriendsYet.
  ///
  /// In en, this message translates to:
  /// **'No friends yet.'**
  String get communityNoFriendsYet;

  /// No description provided for @communityNoFriendsMatchSearch.
  ///
  /// In en, this message translates to:
  /// **'No friends match your search.'**
  String get communityNoFriendsMatchSearch;

  /// No description provided for @communityNoLanguageLearnersYet.
  ///
  /// In en, this message translates to:
  /// **'No language learners found.'**
  String get communityNoLanguageLearnersYet;

  /// No description provided for @communityNoLanguageLearnersMatchSearch.
  ///
  /// In en, this message translates to:
  /// **'No language learners match your search.'**
  String get communityNoLanguageLearnersMatchSearch;

  /// No description provided for @topicsShareTooltip.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get topicsShareTooltip;

  /// No description provided for @topicsShareTopicIslandTitle.
  ///
  /// In en, this message translates to:
  /// **'Share Topic'**
  String get topicsShareTopicIslandTitle;

  /// No description provided for @topicsShareWith.
  ///
  /// In en, this message translates to:
  /// **'Share with'**
  String get topicsShareWith;

  /// No description provided for @topicsSharedWith.
  ///
  /// In en, this message translates to:
  /// **'Shared with'**
  String get topicsSharedWith;

  /// No description provided for @topicsSharedWithUser.
  ///
  /// In en, this message translates to:
  /// **'Shared with {username}'**
  String topicsSharedWithUser(Object username);

  /// No description provided for @topicsShareConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Share topic deck'**
  String get topicsShareConfirmTitle;

  /// No description provided for @topicsShareConfirmSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Share with {displayName}'**
  String topicsShareConfirmSubtitle(String displayName);

  /// No description provided for @topicsShareCoOwnerLabel.
  ///
  /// In en, this message translates to:
  /// **'Co-owner'**
  String get topicsShareCoOwnerLabel;

  /// No description provided for @topicsShareCoOwnerDescription.
  ///
  /// In en, this message translates to:
  /// **'They can add, edit and delete cards in this topic deck.'**
  String get topicsShareCoOwnerDescription;

  /// No description provided for @topicsShareViewerDescription.
  ///
  /// In en, this message translates to:
  /// **'They can view and learn cards, but not add, edit or delete them.'**
  String get topicsShareViewerDescription;

  /// No description provided for @topicsShareChangeRoleIconTooltip.
  ///
  /// In en, this message translates to:
  /// **'Change access'**
  String get topicsShareChangeRoleIconTooltip;

  /// No description provided for @topicsShareConfirmButton.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get topicsShareConfirmButton;

  /// No description provided for @topicsShowLess.
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get topicsShowLess;

  /// No description provided for @topicsShowMore.
  ///
  /// In en, this message translates to:
  /// **'Show more'**
  String get topicsShowMore;

  /// No description provided for @topicsTopicCreateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to create topic'**
  String get topicsTopicCreateFailed;

  /// No description provided for @topicsTopicCreatedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Topic created successfully!'**
  String get topicsTopicCreatedSuccess;

  /// No description provided for @topicsTopicDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to delete topic'**
  String get topicsTopicDeleteFailed;

  /// No description provided for @topicsTopicDeletedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Topic deleted successfully'**
  String get topicsTopicDeletedSuccess;

  /// No description provided for @topicsTopicDescriptionHint.
  ///
  /// In en, this message translates to:
  /// **'Enter topic description'**
  String get topicsTopicDescriptionHint;

  /// No description provided for @topicsTopicDescriptionLabel.
  ///
  /// In en, this message translates to:
  /// **'Description (optional)'**
  String get topicsTopicDescriptionLabel;

  /// No description provided for @topicsTopicIconHint.
  ///
  /// In en, this message translates to:
  /// **'Enter a single emoji'**
  String get topicsTopicIconHint;

  /// No description provided for @topicsTopicIconLabel.
  ///
  /// In en, this message translates to:
  /// **'Icon'**
  String get topicsTopicIconLabel;

  /// No description provided for @topicsTopicSettingsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Topic settings'**
  String get topicsTopicSettingsTooltip;

  /// No description provided for @topicsTopicTitleHint.
  ///
  /// In en, this message translates to:
  /// **'Enter topic title'**
  String get topicsTopicTitleHint;

  /// No description provided for @topicsTopicTitleLabel.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get topicsTopicTitleLabel;

  /// No description provided for @topicsTopicUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to update topic'**
  String get topicsTopicUpdateFailed;

  /// No description provided for @topicsTopicUpdatedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Topic updated'**
  String get topicsTopicUpdatedSuccess;

  /// No description provided for @topicsTranslationDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to delete translation'**
  String get topicsTranslationDeleteFailed;

  /// No description provided for @topicsTranslationDeletedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Card deleted successfully'**
  String get topicsTranslationDeletedSuccess;

  /// No description provided for @topicsUnfollowLabel.
  ///
  /// In en, this message translates to:
  /// **'Unfollow'**
  String get topicsUnfollowLabel;

  /// No description provided for @settingsDeleteAllDataButton.
  ///
  /// In en, this message translates to:
  /// **'Delete all my data (keep account)'**
  String get settingsDeleteAllDataButton;

  /// No description provided for @settingsDeleteAllDataDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete all data?'**
  String get settingsDeleteAllDataDialogTitle;

  /// No description provided for @settingsDeleteAllDataDialogBody.
  ///
  /// In en, this message translates to:
  /// **'This will permanently delete all your content but keep your account. Your cards, concepts, topics, photos, profile picture and name will be removed. You can keep using the app and log in as usual. This cannot be undone.'**
  String get settingsDeleteAllDataDialogBody;

  /// No description provided for @settingsDeleteAllDataConfirmPrompt.
  ///
  /// In en, this message translates to:
  /// **'Type DELETE DATA to confirm'**
  String get settingsDeleteAllDataConfirmPrompt;

  /// No description provided for @settingsDeleteAllDataConfirmHint.
  ///
  /// In en, this message translates to:
  /// **'DELETE DATA'**
  String get settingsDeleteAllDataConfirmHint;

  /// No description provided for @settingsDeleteAllDataSuccess.
  ///
  /// In en, this message translates to:
  /// **'All your data has been deleted.'**
  String get settingsDeleteAllDataSuccess;

  /// No description provided for @settingsDeleteAllDataFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to delete all data'**
  String get settingsDeleteAllDataFailed;

  /// No description provided for @settingsDeleteAccountButton.
  ///
  /// In en, this message translates to:
  /// **'Delete my account'**
  String get settingsDeleteAccountButton;

  /// No description provided for @settingsDeleteAccountDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete account?'**
  String get settingsDeleteAccountDialogTitle;

  /// No description provided for @settingsDeleteAccountDialogBody.
  ///
  /// In en, this message translates to:
  /// **'This will permanently delete your account and all your data: profile, topic subscriptions, lessons, exercises, cards, and concepts you created (where no one else has cards). This cannot be undone.'**
  String get settingsDeleteAccountDialogBody;

  /// No description provided for @settingsDeleteAccountConfirmPrompt.
  ///
  /// In en, this message translates to:
  /// **'Type DELETE to confirm'**
  String get settingsDeleteAccountConfirmPrompt;

  /// No description provided for @settingsDeleteAccountConfirmHint.
  ///
  /// In en, this message translates to:
  /// **'DELETE'**
  String get settingsDeleteAccountConfirmHint;

  /// No description provided for @settingsDeleteAccountSuccess.
  ///
  /// In en, this message translates to:
  /// **'Your account has been deleted.'**
  String get settingsDeleteAccountSuccess;

  /// No description provided for @settingsDeleteAccountFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to delete account'**
  String get settingsDeleteAccountFailed;

  /// No description provided for @aboutDataAndAccountDeletion.
  ///
  /// In en, this message translates to:
  /// **'Data and account deletion'**
  String get aboutDataAndAccountDeletion;

  /// No description provided for @privacyPolicy.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get privacyPolicy;

  /// No description provided for @premiumTitle.
  ///
  /// In en, this message translates to:
  /// **'Premium'**
  String get premiumTitle;

  /// No description provided for @premiumFree.
  ///
  /// In en, this message translates to:
  /// **'Free'**
  String get premiumFree;

  /// No description provided for @premiumMember.
  ///
  /// In en, this message translates to:
  /// **'Premium'**
  String get premiumMember;

  /// No description provided for @premiumTranslateLanguages.
  ///
  /// In en, this message translates to:
  /// **'100+ languages'**
  String get premiumTranslateLanguages;

  /// No description provided for @premiumCreationLimit.
  ///
  /// In en, this message translates to:
  /// **'Daily AI generations'**
  String get premiumCreationLimit;

  /// No description provided for @premiumCreationLimitFree.
  ///
  /// In en, this message translates to:
  /// **'{count} per day'**
  String premiumCreationLimitFree(int count);

  /// No description provided for @premiumCreationLimitMember.
  ///
  /// In en, this message translates to:
  /// **'{count} per day'**
  String premiumCreationLimitMember(int count);

  /// No description provided for @premiumAiImageCaption.
  ///
  /// In en, this message translates to:
  /// **'AI image & caption'**
  String get premiumAiImageCaption;

  /// No description provided for @premiumAiImageCaptionFree.
  ///
  /// In en, this message translates to:
  /// **'{count} per day'**
  String premiumAiImageCaptionFree(int count);

  /// No description provided for @premiumAiImageCaptionMember.
  ///
  /// In en, this message translates to:
  /// **'{count} per day'**
  String premiumAiImageCaptionMember(int count);

  /// No description provided for @premiumExportPrint.
  ///
  /// In en, this message translates to:
  /// **'Export and print A7 cards'**
  String get premiumExportPrint;

  /// No description provided for @premiumExportPrintFree.
  ///
  /// In en, this message translates to:
  /// **'{count} per week'**
  String premiumExportPrintFree(int count);

  /// No description provided for @premiumExportPrintMember.
  ///
  /// In en, this message translates to:
  /// **'Unlimited'**
  String get premiumExportPrintMember;

  /// No description provided for @premiumCustomizePrinting.
  ///
  /// In en, this message translates to:
  /// **'Custom card design'**
  String get premiumCustomizePrinting;

  /// No description provided for @premiumLessons.
  ///
  /// In en, this message translates to:
  /// **'Unlimited lessons'**
  String get premiumLessons;

  /// No description provided for @premiumCustomizedLessons.
  ///
  /// In en, this message translates to:
  /// **'Customized lessons'**
  String get premiumCustomizedLessons;

  /// No description provided for @premiumTopicIslands.
  ///
  /// In en, this message translates to:
  /// **'Topic Decks'**
  String get premiumTopicIslands;

  /// No description provided for @premiumTopicIslandsFree.
  ///
  /// In en, this message translates to:
  /// **'Up to {count}'**
  String premiumTopicIslandsFree(int count);

  /// No description provided for @premiumTopicIslandsMember.
  ///
  /// In en, this message translates to:
  /// **'Unlimited'**
  String get premiumTopicIslandsMember;

  /// No description provided for @premiumRowStatistics.
  ///
  /// In en, this message translates to:
  /// **'Statistics & Trophies'**
  String get premiumRowStatistics;

  /// No description provided for @premiumStatistics.
  ///
  /// In en, this message translates to:
  /// **'Basic'**
  String get premiumStatistics;

  /// No description provided for @premiumStatisticsMember.
  ///
  /// In en, this message translates to:
  /// **'Expanded'**
  String get premiumStatisticsMember;

  /// No description provided for @premiumTrophies.
  ///
  /// In en, this message translates to:
  /// **'Compete with community'**
  String get premiumTrophies;

  /// No description provided for @premiumCta.
  ///
  /// In en, this message translates to:
  /// **'Get Premium'**
  String get premiumCta;

  /// No description provided for @premiumPlanMonthly.
  ///
  /// In en, this message translates to:
  /// **'Monthly'**
  String get premiumPlanMonthly;

  /// No description provided for @premiumPlanYearly.
  ///
  /// In en, this message translates to:
  /// **'Yearly'**
  String get premiumPlanYearly;

  /// No description provided for @premiumRestorePurchases.
  ///
  /// In en, this message translates to:
  /// **'Restore purchases'**
  String get premiumRestorePurchases;

  /// No description provided for @premiumPrivacyPolicy.
  ///
  /// In en, this message translates to:
  /// **'Privacy Policy'**
  String get premiumPrivacyPolicy;

  /// No description provided for @premiumTermsOfUse.
  ///
  /// In en, this message translates to:
  /// **'Terms of Use'**
  String get premiumTermsOfUse;

  /// No description provided for @premiumAutoRenewDisclosure.
  ///
  /// In en, this message translates to:
  /// **'Payment is charged to your Apple ID or Google Play account at confirmation. The selected plan renews automatically each month or year unless you cancel at least 24 hours before the period ends. Manage or cancel in your store account settings.'**
  String get premiumAutoRenewDisclosure;

  /// No description provided for @premiumSignInToSubscribe.
  ///
  /// In en, this message translates to:
  /// **'Please sign in to subscribe.'**
  String get premiumSignInToSubscribe;

  /// No description provided for @premiumStoreUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Subscriptions are available when the app is installed from the App Store or Play Store.'**
  String get premiumStoreUnavailable;

  /// No description provided for @premiumPurchaseSuccess.
  ///
  /// In en, this message translates to:
  /// **'You now have Premium!'**
  String get premiumPurchaseSuccess;

  /// No description provided for @premiumProductsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading prices…'**
  String get premiumProductsLoading;

  /// No description provided for @premiumProductsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Subscription prices are unavailable right now. Try again later.'**
  String get premiumProductsUnavailable;

  /// No description provided for @premiumPleaseWait.
  ///
  /// In en, this message translates to:
  /// **'Please wait…'**
  String get premiumPleaseWait;

  /// No description provided for @premiumPurchaseTimedOut.
  ///
  /// In en, this message translates to:
  /// **'Purchase timed out or cancelled. You can try again.'**
  String get premiumPurchaseTimedOut;

  /// No description provided for @premiumRestoreNoneFound.
  ///
  /// In en, this message translates to:
  /// **'No subscription to restore was found for this store account.'**
  String get premiumRestoreNoneFound;

  /// No description provided for @premiumRestoreSuccess.
  ///
  /// In en, this message translates to:
  /// **'Your Premium subscription was restored.'**
  String get premiumRestoreSuccess;

  /// No description provided for @premiumSubscribeComingSoon.
  ///
  /// In en, this message translates to:
  /// **'The app launched in spring 2026. Premium features will be opened up in summer 2026.'**
  String get premiumSubscribeComingSoon;

  /// No description provided for @premiumSectionCards.
  ///
  /// In en, this message translates to:
  /// **'Card creation'**
  String get premiumSectionCards;

  /// No description provided for @premiumSectionPhysical.
  ///
  /// In en, this message translates to:
  /// **'Physical Cards'**
  String get premiumSectionPhysical;

  /// No description provided for @premiumSectionLessonsReviews.
  ///
  /// In en, this message translates to:
  /// **'Lessons & Reviews'**
  String get premiumSectionLessonsReviews;

  /// No description provided for @premiumSectionTracking.
  ///
  /// In en, this message translates to:
  /// **'Tracking'**
  String get premiumSectionTracking;

  /// No description provided for @premiumInfoTranslateLanguages.
  ///
  /// In en, this message translates to:
  /// **'We have over 100 languages available to create cards in, many spoken languages but also Latin and Esperanto!'**
  String get premiumInfoTranslateLanguages;

  /// No description provided for @premiumInfoLessons.
  ///
  /// In en, this message translates to:
  /// **'Take as many lessons as you want to practise your cards.'**
  String get premiumInfoLessons;

  /// No description provided for @premiumInfoCreationLimit.
  ///
  /// In en, this message translates to:
  /// **'Each new card, lemma regeneration, or grammar breakdown counts as one generation. Premium includes a much higher daily limit.'**
  String get premiumInfoCreationLimit;

  /// No description provided for @premiumInfoExportPrint.
  ///
  /// In en, this message translates to:
  /// **'Export and print physical flashcards! With options to design cards the way you want them.'**
  String get premiumInfoExportPrint;

  /// No description provided for @premiumInfoTopicIslands.
  ///
  /// In en, this message translates to:
  /// **'Topic Decks bundle related cards together and let you become fluent in particular topics.'**
  String get premiumInfoTopicIslands;

  /// No description provided for @premiumInfoStatistics.
  ///
  /// In en, this message translates to:
  /// **'Dive in useful learning statistics, such as the number of words mastered, giving an estimate of CEFR level. Earch trophies and compete with the community.'**
  String get premiumInfoStatistics;

  /// No description provided for @premiumInfoAiImageCaption.
  ///
  /// In en, this message translates to:
  /// **'Generate images based on a given caption with AI or vice versa to speed up the creation process.'**
  String get premiumInfoAiImageCaption;

  /// No description provided for @premiumInfoCustomizePrinting.
  ///
  /// In en, this message translates to:
  /// **'Customize the way you want cards to be exported to PDF, such as the format (on A4 or A7) or the title card.'**
  String get premiumInfoCustomizePrinting;

  /// No description provided for @premiumInfoCustomizedLessons.
  ///
  /// In en, this message translates to:
  /// **'Tweak your lessons to specific cards and topic decks.'**
  String get premiumInfoCustomizedLessons;

  /// No description provided for @premiumInfoTrophies.
  ///
  /// In en, this message translates to:
  /// **'Earn trophies and compete with the community.'**
  String get premiumInfoTrophies;

  /// No description provided for @reportContentTitle.
  ///
  /// In en, this message translates to:
  /// **'Report content'**
  String get reportContentTitle;

  /// No description provided for @reportReasonLabel.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get reportReasonLabel;

  /// No description provided for @reportReasonSpam.
  ///
  /// In en, this message translates to:
  /// **'Spam or scams'**
  String get reportReasonSpam;

  /// No description provided for @reportReasonHarassment.
  ///
  /// In en, this message translates to:
  /// **'Harassment or abuse'**
  String get reportReasonHarassment;

  /// No description provided for @reportReasonIncorrect.
  ///
  /// In en, this message translates to:
  /// **'Incorrect or misleading'**
  String get reportReasonIncorrect;

  /// No description provided for @reportReasonCopyright.
  ///
  /// In en, this message translates to:
  /// **'Copyright or intellectual property'**
  String get reportReasonCopyright;

  /// No description provided for @reportReasonDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate or low quality'**
  String get reportReasonDuplicate;

  /// No description provided for @reportReasonOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get reportReasonOther;

  /// No description provided for @reportDetailsLabel.
  ///
  /// In en, this message translates to:
  /// **'Details (optional)'**
  String get reportDetailsLabel;

  /// No description provided for @reportAddScreenshot.
  ///
  /// In en, this message translates to:
  /// **'Attach screenshot'**
  String get reportAddScreenshot;

  /// No description provided for @reportRemoveScreenshot.
  ///
  /// In en, this message translates to:
  /// **'Remove image'**
  String get reportRemoveScreenshot;

  /// No description provided for @reportSubmit.
  ///
  /// In en, this message translates to:
  /// **'Submit report'**
  String get reportSubmit;

  /// No description provided for @reportSubmitting.
  ///
  /// In en, this message translates to:
  /// **'Sending…'**
  String get reportSubmitting;

  /// No description provided for @reportSentSuccess.
  ///
  /// In en, this message translates to:
  /// **'Report sent'**
  String get reportSentSuccess;

  /// No description provided for @reportErrorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Could not send the report. Please try again.'**
  String get reportErrorGeneric;

  /// No description provided for @reportLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load report status. Please try again.'**
  String get reportLoadError;

  /// No description provided for @reportRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get reportRetry;

  /// No description provided for @reportPendingIntroTitle.
  ///
  /// In en, this message translates to:
  /// **'We have received your report'**
  String get reportPendingIntroTitle;

  /// No description provided for @reportPendingIntroBody.
  ///
  /// In en, this message translates to:
  /// **'You submitted a report for this content. We take your concerns seriously and our moderation team is reviewing your submission. You can submit another report for this card once the review is complete.'**
  String get reportPendingIntroBody;

  /// No description provided for @reportDetailsSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Report details'**
  String get reportDetailsSectionTitle;

  /// No description provided for @reportSubmittedAtLabel.
  ///
  /// In en, this message translates to:
  /// **'Submitted'**
  String get reportSubmittedAtLabel;

  /// No description provided for @reportStatusLabel.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get reportStatusLabel;

  /// No description provided for @reportStatusValueNew.
  ///
  /// In en, this message translates to:
  /// **'Queued for review'**
  String get reportStatusValueNew;

  /// No description provided for @reportStatusValueInReview.
  ///
  /// In en, this message translates to:
  /// **'Under review'**
  String get reportStatusValueInReview;

  /// No description provided for @reportScreenshotLabel.
  ///
  /// In en, this message translates to:
  /// **'Screenshot'**
  String get reportScreenshotLabel;

  /// No description provided for @reportScreenshotLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load image'**
  String get reportScreenshotLoadFailed;

  /// No description provided for @reportViewNotesLabel.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get reportViewNotesLabel;

  /// No description provided for @reportOutcomeResolved.
  ///
  /// In en, this message translates to:
  /// **'We reviewed your report and took appropriate action.'**
  String get reportOutcomeResolved;

  /// No description provided for @reportOutcomeDismissed.
  ///
  /// In en, this message translates to:
  /// **'We reviewed your report and closed it without a policy violation.'**
  String get reportOutcomeDismissed;

  /// No description provided for @dictionaryLongPressReport.
  ///
  /// In en, this message translates to:
  /// **'Report content'**
  String get dictionaryLongPressReport;

  /// No description provided for @dictionaryLongPressReportDisabled.
  ///
  /// In en, this message translates to:
  /// **'This card needs both language sides to report.'**
  String get dictionaryLongPressReportDisabled;

  /// No description provided for @cardsOrAddFromCommunityDecks.
  ///
  /// In en, this message translates to:
  /// **'Or add cards from community decks'**
  String get cardsOrAddFromCommunityDecks;

  /// No description provided for @cardsAddMoreFromCommunityDecks.
  ///
  /// In en, this message translates to:
  /// **'Add more cards from community decks'**
  String get cardsAddMoreFromCommunityDecks;

  /// No description provided for @grammarCatalogGroupReadProgress.
  ///
  /// In en, this message translates to:
  /// **'{readCount} of {totalCount}'**
  String grammarCatalogGroupReadProgress(int readCount, int totalCount);

  /// No description provided for @grammarCatalogFavoritesSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get grammarCatalogFavoritesSectionTitle;

  /// No description provided for @grammarCatalogFavoritesSectionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Collect your favorite articles here'**
  String get grammarCatalogFavoritesSectionSubtitle;

  /// No description provided for @grammarCatalogResumeLearningSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Continue learning'**
  String get grammarCatalogResumeLearningSectionTitle;

  /// No description provided for @grammarCatalogStartLearningSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Start learning'**
  String get grammarCatalogStartLearningSectionTitle;

  /// No description provided for @grammarArticleButtonsAddToFavorites.
  ///
  /// In en, this message translates to:
  /// **'Add to favorites'**
  String get grammarArticleButtonsAddToFavorites;

  /// No description provided for @grammarArticleButtonsRemoveFromFavorites.
  ///
  /// In en, this message translates to:
  /// **'Remove from favorites'**
  String get grammarArticleButtonsRemoveFromFavorites;

  /// No description provided for @grammarArticleButtonsMarkAsRead.
  ///
  /// In en, this message translates to:
  /// **'Mark as read'**
  String get grammarArticleButtonsMarkAsRead;

  /// No description provided for @grammarArticleButtonsMarkAsUnread.
  ///
  /// In en, this message translates to:
  /// **'Mark as unread'**
  String get grammarArticleButtonsMarkAsUnread;

  /// No description provided for @grammarArticleButtonsNextArticle.
  ///
  /// In en, this message translates to:
  /// **'Next article'**
  String get grammarArticleButtonsNextArticle;

  /// No description provided for @grammarArticleButtonsNextArticleCaption.
  ///
  /// In en, this message translates to:
  /// **'{title}'**
  String grammarArticleButtonsNextArticleCaption(String title);

  /// No description provided for @grammarArticleScheduledNotice.
  ///
  /// In en, this message translates to:
  /// **'This article is scheduled to be written. Come back in a few days.'**
  String get grammarArticleScheduledNotice;

  /// No description provided for @grammarArticleContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get grammarArticleContinue;

  /// No description provided for @grammarArticleFinish.
  ///
  /// In en, this message translates to:
  /// **'Finish'**
  String get grammarArticleFinish;

  /// No description provided for @grammarArticleQuizMatchHint.
  ///
  /// In en, this message translates to:
  /// **'Tap two matching cells.'**
  String get grammarArticleQuizMatchHint;

  /// No description provided for @grammarArticleQuizOrderHint.
  ///
  /// In en, this message translates to:
  /// **'Tap the words in the correct order.'**
  String get grammarArticleQuizOrderHint;

  /// No description provided for @grammarArticlePracticeGenerating.
  ///
  /// In en, this message translates to:
  /// **'A new practice session will be ready soon.'**
  String get grammarArticlePracticeGenerating;

  /// No description provided for @grammarArticlePracticeExhausted.
  ///
  /// In en, this message translates to:
  /// **'You\'ve done all practice for this article today.'**
  String get grammarArticlePracticeExhausted;

  /// No description provided for @grammarArticleAdminRegenerate.
  ///
  /// In en, this message translates to:
  /// **'Regenerate article'**
  String get grammarArticleAdminRegenerate;

  /// No description provided for @grammarArticleAdminMoreQuestions.
  ///
  /// In en, this message translates to:
  /// **'Generate more questions'**
  String get grammarArticleAdminMoreQuestions;

  /// No description provided for @grammarArticleAdminRegenerated.
  ///
  /// In en, this message translates to:
  /// **'Article updated.'**
  String get grammarArticleAdminRegenerated;

  /// No description provided for @grammarArticleAdminQuestionsExhausted.
  ///
  /// In en, this message translates to:
  /// **'This article already has the maximum number of practice questions.'**
  String get grammarArticleAdminQuestionsExhausted;

  /// No description provided for @grammarArticleQuizCloseReveal.
  ///
  /// In en, this message translates to:
  /// **'Reveal'**
  String get grammarArticleQuizCloseReveal;

  /// No description provided for @grammarArticleQuizCloseHint.
  ///
  /// In en, this message translates to:
  /// **'Hint'**
  String get grammarArticleQuizCloseHint;

  /// No description provided for @grammarArticleQuizCloseEnter.
  ///
  /// In en, this message translates to:
  /// **'Enter'**
  String get grammarArticleQuizCloseEnter;

  /// No description provided for @grammarArticleQuizLike.
  ///
  /// In en, this message translates to:
  /// **'This question is helpful'**
  String get grammarArticleQuizLike;

  /// No description provided for @grammarArticleQuizDislike.
  ///
  /// In en, this message translates to:
  /// **'This question is not helpful'**
  String get grammarArticleQuizDislike;

  /// No description provided for @offlineReconnectToContinue.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to continue.'**
  String get offlineReconnectToContinue;

  /// No description provided for @offlineReconnectAndRetry.
  ///
  /// In en, this message translates to:
  /// **'Reconnect and try again.'**
  String get offlineReconnectAndRetry;

  /// No description provided for @offlinePlaceholderTitle.
  ///
  /// In en, this message translates to:
  /// **'No connection'**
  String get offlinePlaceholderTitle;

  /// No description provided for @forceUpdateTitle.
  ///
  /// In en, this message translates to:
  /// **'Update required'**
  String get forceUpdateTitle;

  /// No description provided for @forceUpdateBody.
  ///
  /// In en, this message translates to:
  /// **'This version of Talivo is no longer supported. Please update to continue.'**
  String get forceUpdateBody;

  /// No description provided for @forceUpdateCta.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get forceUpdateCta;

  /// No description provided for @cefrTrackVocabularyTitle.
  ///
  /// In en, this message translates to:
  /// **'Vocabulary'**
  String get cefrTrackVocabularyTitle;

  /// No description provided for @cefrTrackTheoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Linguistics'**
  String get cefrTrackTheoryTitle;

  /// No description provided for @cefrTrackCommunicationTitle.
  ///
  /// In en, this message translates to:
  /// **'Communication'**
  String get cefrTrackCommunicationTitle;

  /// No description provided for @cefrTrackLevel.
  ///
  /// In en, this message translates to:
  /// **'Lvl {level}'**
  String cefrTrackLevel(int level);

  /// No description provided for @cefrTrackXpTowardNext.
  ///
  /// In en, this message translates to:
  /// **'{xp} XP · {remaining} to next'**
  String cefrTrackXpTowardNext(String xp, String remaining);

  /// No description provided for @cefrTrackXpComplete.
  ///
  /// In en, this message translates to:
  /// **'{xp} XP'**
  String cefrTrackXpComplete(String xp);

  /// No description provided for @cefrTrackNoLevel.
  ///
  /// In en, this message translates to:
  /// **'no level yet'**
  String get cefrTrackNoLevel;

  /// No description provided for @cefrTracksSubtitle.
  ///
  /// In en, this message translates to:
  /// **'XP and CEFR'**
  String get cefrTracksSubtitle;

  /// No description provided for @cefrMilestoneInfoLabel.
  ///
  /// In en, this message translates to:
  /// **'What you need for the next CEFR level'**
  String get cefrMilestoneInfoLabel;

  /// No description provided for @cefrReachA1Hint.
  ///
  /// In en, this message translates to:
  /// **'Earn any XP to reach A1'**
  String get cefrReachA1Hint;

  /// No description provided for @cefrMilestoneC2Heading.
  ///
  /// In en, this message translates to:
  /// **'C2 mastery'**
  String get cefrMilestoneC2Heading;

  /// No description provided for @cefrMilestoneNextHeading.
  ///
  /// In en, this message translates to:
  /// **'To reach {level}'**
  String cefrMilestoneNextHeading(String level);

  /// No description provided for @cefrMilestoneCards.
  ///
  /// In en, this message translates to:
  /// **'Cards: {current} / {target} words graduated'**
  String cefrMilestoneCards(String current, String target);

  /// No description provided for @cefrMilestoneLessons.
  ///
  /// In en, this message translates to:
  /// **'Lessons: {current} / {target} read'**
  String cefrMilestoneLessons(String current, String target);

  /// No description provided for @cefrMilestoneExercises.
  ///
  /// In en, this message translates to:
  /// **'Exercises: {current} / {target} correct'**
  String cefrMilestoneExercises(String current, String target);

  /// No description provided for @cefrMilestoneTalks.
  ///
  /// In en, this message translates to:
  /// **'Talks: {current} / {target} words sent'**
  String cefrMilestoneTalks(String current, String target);

  /// No description provided for @cefrXpSourceHeading.
  ///
  /// In en, this message translates to:
  /// **'How you earned this XP'**
  String get cefrXpSourceHeading;

  /// No description provided for @cefrXpSourceNone.
  ///
  /// In en, this message translates to:
  /// **'No XP yet'**
  String get cefrXpSourceNone;

  /// No description provided for @cefrXpSourceLearnWord.
  ///
  /// In en, this message translates to:
  /// **'{count} words learned · {xp} XP'**
  String cefrXpSourceLearnWord(String count, String xp);

  /// No description provided for @cefrXpSourceWordBin.
  ///
  /// In en, this message translates to:
  /// **'{count} word reviews · {xp} XP'**
  String cefrXpSourceWordBin(String count, String xp);

  /// No description provided for @cefrXpSourceGraduateWord.
  ///
  /// In en, this message translates to:
  /// **'{count} words graduated · {xp} XP'**
  String cefrXpSourceGraduateWord(String count, String xp);

  /// No description provided for @cefrXpSourceLearnSentence.
  ///
  /// In en, this message translates to:
  /// **'{count} sentences learned · {xp} XP'**
  String cefrXpSourceLearnSentence(String count, String xp);

  /// No description provided for @cefrXpSourceSentenceBin.
  ///
  /// In en, this message translates to:
  /// **'{count} sentence reviews · {xp} XP'**
  String cefrXpSourceSentenceBin(String count, String xp);

  /// No description provided for @cefrXpSourceGraduateSentence.
  ///
  /// In en, this message translates to:
  /// **'{count} sentences graduated · {xp} XP'**
  String cefrXpSourceGraduateSentence(String count, String xp);

  /// No description provided for @cefrXpSourceLesson.
  ///
  /// In en, this message translates to:
  /// **'{count} lessons read · {xp} XP'**
  String cefrXpSourceLesson(String count, String xp);

  /// No description provided for @cefrXpSourceExercise.
  ///
  /// In en, this message translates to:
  /// **'{count} exercises correct · {xp} XP'**
  String cefrXpSourceExercise(String count, String xp);

  /// No description provided for @cefrXpSourceTalksWord.
  ///
  /// In en, this message translates to:
  /// **'{count} words sent · {xp} XP'**
  String cefrXpSourceTalksWord(String count, String xp);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>[
        'de',
        'en',
        'es',
        'it',
        'lt',
        'nl',
        'pt'
      ].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
    case 'it':
      return AppLocalizationsIt();
    case 'lt':
      return AppLocalizationsLt();
    case 'nl':
      return AppLocalizationsNl();
    case 'pt':
      return AppLocalizationsPt();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
