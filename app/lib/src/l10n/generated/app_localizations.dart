import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_lt.dart';
import 'app_localizations_nl.dart';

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
    Locale('en'),
    Locale('lt'),
    Locale('nl')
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

  /// No description provided for @aboutDictionaryDrawerDescription.
  ///
  /// In en, this message translates to:
  /// **'This is where you can browse and manage your cards.'**
  String get aboutDictionaryDrawerDescription;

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

  /// No description provided for @aboutDictionaryDrawerGenerateButton.
  ///
  /// In en, this message translates to:
  /// **'Generate button'**
  String get aboutDictionaryDrawerGenerateButton;

  /// No description provided for @aboutDictionaryDrawerGenerateButtonBody.
  ///
  /// In en, this message translates to:
  /// **'When cards don\'t have translations yet in visible languages, this button will appear. This lets you generate translations in visible languages in all visible cards.'**
  String get aboutDictionaryDrawerGenerateButtonBody;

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

  /// No description provided for @aboutHowItWorks.
  ///
  /// In en, this message translates to:
  /// **'How It Works'**
  String get aboutHowItWorks;

  /// No description provided for @aboutHowItWorksBullets.
  ///
  /// In en, this message translates to:
  /// **'• Newly learned cards start in bin 1\n• Correct cards move to the next bin\n• Incorrect cards move down 2 bins (or bin 1)\n• Reaching bin 10 graduates the card\n• Cards in higher bins are reviewed less often'**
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

  /// No description provided for @aboutLearnDrawerDescription.
  ///
  /// In en, this message translates to:
  /// **'Topic Decks are collections of cards that let you talk comfortably about a particular subject in your target language. Your topics are personal to you. You can also follow prebuilt topic decks from Talivo. Topics you create or follow appear in your dictionary and in your lessons by default.'**
  String get aboutLearnDrawerDescription;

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

  /// No description provided for @aboutTopicIslandsDrawerDescription.
  ///
  /// In en, this message translates to:
  /// **'This is where you group your cards into topic decks.\n\nTopic Decks are collections of cards that allow you to bundle related cards together into specific topics. They allow you to focus your learning to specific contexts, and enable you to speak comfortably about specific topics.\n\nThink of typical interactions at a restaurant, at work, or when travelling. Or topics with specific vocabulary, like sports, culture, hobbies, etc. Famous quotes, haikus, book titles, etc. Basically anything. Your topic decks are personal to you: create as many as you want and add your own cards to them.\n\nOn top of the Topic deck screen you\'ll see your own topic decks. Create new ones by tapping on the \'+\' sign. Choose name, description, and a single emoji. You can add cards to any topic deck that you create via the edit button on cards in your dictionary.\n\nIn addition, Talivo offers prebuilt community decks. Following them will automatically add their cards to your dictionary and lessons so you can learn from ready-made content.'**
  String get aboutTopicIslandsDrawerDescription;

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

  /// No description provided for @authCreatePasswordHint.
  ///
  /// In en, this message translates to:
  /// **'Create a password'**
  String get authCreatePasswordHint;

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

  /// No description provided for @authPleaseFillAllFields.
  ///
  /// In en, this message translates to:
  /// **'Please fill in all fields'**
  String get authPleaseFillAllFields;

  /// No description provided for @authPleaseSelectNativeLanguage.
  ///
  /// In en, this message translates to:
  /// **'Please select a native language'**
  String get authPleaseSelectNativeLanguage;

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

  /// No description provided for @authUsernameOrEmail.
  ///
  /// In en, this message translates to:
  /// **'Username or Email'**
  String get authUsernameOrEmail;

  /// No description provided for @authUsernameOrEmailHint.
  ///
  /// In en, this message translates to:
  /// **'Enter your username or email'**
  String get authUsernameOrEmailHint;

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

  /// No description provided for @commonEmptyLabel.
  ///
  /// In en, this message translates to:
  /// **'Empty'**
  String get commonEmptyLabel;

  /// No description provided for @commonLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get commonLoading;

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

  /// No description provided for @commonTutorialTapToContinue.
  ///
  /// In en, this message translates to:
  /// **'Tap anywhere to continue.'**
  String get commonTutorialTapToContinue;

  /// No description provided for @lemmaActionEditLemma.
  ///
  /// In en, this message translates to:
  /// **'Edit translation'**
  String get lemmaActionEditLemma;

  /// No description provided for @lemmaActionEditHint.
  ///
  /// In en, this message translates to:
  /// **'Edit phrase, IPA and description.'**
  String get lemmaActionEditHint;

  /// No description provided for @lemmaActionRegenerateAi.
  ///
  /// In en, this message translates to:
  /// **'Regenerate with AI'**
  String get lemmaActionRegenerateAi;

  /// No description provided for @lemmaActionRegenerateAiHint.
  ///
  /// In en, this message translates to:
  /// **'Uses 1 daily quota.'**
  String get lemmaActionRegenerateAiHint;

  /// No description provided for @lemmaActionRegenerateSound.
  ///
  /// In en, this message translates to:
  /// **'Regenerate sound'**
  String get lemmaActionRegenerateSound;

  /// No description provided for @lemmaActionRegenerateSoundHint.
  ///
  /// In en, this message translates to:
  /// **'Re-record audio for this card.'**
  String get lemmaActionRegenerateSoundHint;

  /// No description provided for @lemmaActionRegenerateLabel.
  ///
  /// In en, this message translates to:
  /// **'Regenerate'**
  String get lemmaActionRegenerateLabel;

  /// No description provided for @lemmaActionSoundLabel.
  ///
  /// In en, this message translates to:
  /// **'Sound'**
  String get lemmaActionSoundLabel;

  /// No description provided for @lemmaActionGrammarLabel.
  ///
  /// In en, this message translates to:
  /// **'Micro Articles'**
  String get lemmaActionGrammarLabel;

  /// No description provided for @learnHubOtherSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Other content'**
  String get learnHubOtherSectionTitle;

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

  /// No description provided for @commonClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get commonClose;

  /// No description provided for @lemmaEditPhraseLabel.
  ///
  /// In en, this message translates to:
  /// **'Phrase'**
  String get lemmaEditPhraseLabel;

  /// No description provided for @lemmaEditIpaLabel.
  ///
  /// In en, this message translates to:
  /// **'IPA'**
  String get lemmaEditIpaLabel;

  /// No description provided for @lemmaEditDescriptionLabel.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get lemmaEditDescriptionLabel;

  /// No description provided for @lemmaGenerateIpaTooltip.
  ///
  /// In en, this message translates to:
  /// **'Generate IPA from phrase'**
  String get lemmaGenerateIpaTooltip;

  /// No description provided for @lemmaGenerateDescriptionTooltip.
  ///
  /// In en, this message translates to:
  /// **'Generate description from phrase'**
  String get lemmaGenerateDescriptionTooltip;

  /// No description provided for @lemmaGenerateIpaSuccess.
  ///
  /// In en, this message translates to:
  /// **'IPA generated.'**
  String get lemmaGenerateIpaSuccess;

  /// No description provided for @lemmaGenerateDescriptionSuccess.
  ///
  /// In en, this message translates to:
  /// **'Description generated.'**
  String get lemmaGenerateDescriptionSuccess;

  /// No description provided for @lemmaGenerateIpaErrorUnknown.
  ///
  /// In en, this message translates to:
  /// **'Failed to generate IPA.'**
  String get lemmaGenerateIpaErrorUnknown;

  /// No description provided for @lemmaGenerateDescriptionErrorUnknown.
  ///
  /// In en, this message translates to:
  /// **'Failed to generate description.'**
  String get lemmaGenerateDescriptionErrorUnknown;

  /// No description provided for @lemmaEditSaved.
  ///
  /// In en, this message translates to:
  /// **'Translation updated.'**
  String get lemmaEditSaved;

  /// No description provided for @lemmaRegenerateAiSuccess.
  ///
  /// In en, this message translates to:
  /// **'Translation regenerated.'**
  String get lemmaRegenerateAiSuccess;

  /// No description provided for @lemmaRegenerateSoundSuccess.
  ///
  /// In en, this message translates to:
  /// **'Audio regenerated.'**
  String get lemmaRegenerateSoundSuccess;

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

  /// No description provided for @lemmaRegenerateSoundError.
  ///
  /// In en, this message translates to:
  /// **'Failed to regenerate audio: {error}'**
  String lemmaRegenerateSoundError(Object error);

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

  /// No description provided for @createCardAvailableInDictionarySoon.
  ///
  /// In en, this message translates to:
  /// **'Your card will be available in the dictionary soon.'**
  String get createCardAvailableInDictionarySoon;

  /// No description provided for @createCardButton.
  ///
  /// In en, this message translates to:
  /// **'Create Card'**
  String get createCardButton;

  /// No description provided for @createCardCreatedInMultiple.
  ///
  /// In en, this message translates to:
  /// **'This card will be created in {languages}. Update your languages in Profile > Settings.'**
  String createCardCreatedInMultiple(Object languages);

  /// No description provided for @createCardCreatedInConnector.
  ///
  /// In en, this message translates to:
  /// **'and '**
  String get createCardCreatedInConnector;

  /// No description provided for @createCardCreatedInPrefix.
  ///
  /// In en, this message translates to:
  /// **'This card will be created in '**
  String get createCardCreatedInPrefix;

  /// No description provided for @createCardsCreatedInPrefix.
  ///
  /// In en, this message translates to:
  /// **'These cards will be created in '**
  String get createCardsCreatedInPrefix;

  /// No description provided for @createCardCreatedInSingle.
  ///
  /// In en, this message translates to:
  /// **'This card will be created in {language}. Update your languages in Profile > Settings.'**
  String createCardCreatedInSingle(Object language);

  /// No description provided for @createCardCreatedInSuffix.
  ///
  /// In en, this message translates to:
  /// **' Update your languages in Profile > Settings.'**
  String get createCardCreatedInSuffix;

  /// No description provided for @createCardTitle.
  ///
  /// In en, this message translates to:
  /// **'Create cards'**
  String get createCardTitle;

  /// No description provided for @createCardsRemainingToday.
  ///
  /// In en, this message translates to:
  /// **'You can create {count} more cards today.'**
  String createCardsRemainingToday(Object count);

  /// No description provided for @createCardsButton.
  ///
  /// In en, this message translates to:
  /// **'Create Cards'**
  String get createCardsButton;

  /// No description provided for @createDrawerTitle.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get createDrawerTitle;

  /// No description provided for @createDrawerCardsForTopics.
  ///
  /// In en, this message translates to:
  /// **'{count} card(s) for topic(s)'**
  String createDrawerCardsForTopics(Object count);

  /// No description provided for @createDrawerNoTopics.
  ///
  /// In en, this message translates to:
  /// **'{count} card(s) (no topic selected)'**
  String createDrawerNoTopics(Object count);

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

  /// No description provided for @createCardsCreated.
  ///
  /// In en, this message translates to:
  /// **'{count} card(s) created. '**
  String createCardsCreated(Object count);

  /// No description provided for @createAddAnotherCard.
  ///
  /// In en, this message translates to:
  /// **'Add another card'**
  String get createAddAnotherCard;

  /// No description provided for @createMaxCardsPerBatchHint.
  ///
  /// In en, this message translates to:
  /// **'You can only create 20 cards at a time.'**
  String get createMaxCardsPerBatchHint;

  /// No description provided for @createImageLimitReachedFree.
  ///
  /// In en, this message translates to:
  /// **'Card limit reached. Get Premium to create more.'**
  String get createImageLimitReachedFree;

  /// No description provided for @createChangesSaved.
  ///
  /// In en, this message translates to:
  /// **'Changes saved.'**
  String get createChangesSaved;

  /// No description provided for @createConceptButton.
  ///
  /// In en, this message translates to:
  /// **'Create Concept'**
  String get createConceptButton;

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

  /// No description provided for @createNotifiedWhenCardUpdated.
  ///
  /// In en, this message translates to:
  /// **'You\'ll be notified when the card is updated.'**
  String get createNotifiedWhenCardUpdated;

  /// No description provided for @createNotifyWhenCardReady.
  ///
  /// In en, this message translates to:
  /// **'You\'ll be notified when your card is ready.'**
  String get createNotifyWhenCardReady;

  /// No description provided for @createPhotoDateAndTimeLabel.
  ///
  /// In en, this message translates to:
  /// **'Photo date & time'**
  String get createPhotoDateAndTimeLabel;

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

  /// No description provided for @dictionaryCardsLeftForGenerationToday.
  ///
  /// In en, this message translates to:
  /// **'You have {count} card(s) left for generation today'**
  String dictionaryCardsLeftForGenerationToday(Object count);

  /// No description provided for @dictionaryConceptCardBeingUpdated.
  ///
  /// In en, this message translates to:
  /// **'Card is being updated…'**
  String get dictionaryConceptCardBeingUpdated;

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

  /// No description provided for @dictionaryCardsSnackbarComprehensionMode.
  ///
  /// In en, this message translates to:
  /// **'Learning'**
  String get dictionaryCardsSnackbarComprehensionMode;

  /// No description provided for @dictionaryCardsSnackbarReproductionMode.
  ///
  /// In en, this message translates to:
  /// **'Testing'**
  String get dictionaryCardsSnackbarReproductionMode;

  /// No description provided for @dictionaryConceptCardDeletedHint.
  ///
  /// In en, this message translates to:
  /// **'It may have been deleted.'**
  String get dictionaryConceptCardDeletedHint;

  /// No description provided for @dictionaryConceptCardNotFound.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t find this card'**
  String get dictionaryConceptCardNotFound;

  /// No description provided for @dictionaryConceptNotFound.
  ///
  /// In en, this message translates to:
  /// **'Concept not found'**
  String get dictionaryConceptNotFound;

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

  /// No description provided for @dictionaryExporting.
  ///
  /// In en, this message translates to:
  /// **'Exporting…'**
  String get dictionaryExporting;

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

  /// No description provided for @dictionaryLongPressLearnAlreadyLearning.
  ///
  /// In en, this message translates to:
  /// **'This card is already in your learning progress.'**
  String get dictionaryLongPressLearnAlreadyLearning;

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

  /// No description provided for @dictionaryGenerateError.
  ///
  /// In en, this message translates to:
  /// **'Error: {error}'**
  String dictionaryGenerateError(Object error);

  /// No description provided for @dictionaryGenerateLemmasButton.
  ///
  /// In en, this message translates to:
  /// **'Generate card'**
  String get dictionaryGenerateLemmasButton;

  /// No description provided for @dictionaryGenerateOnlyOwnCardsHint.
  ///
  /// In en, this message translates to:
  /// **'Only your own cards with current filters are considered'**
  String get dictionaryGenerateOnlyOwnCardsHint;

  /// No description provided for @dictionaryGenerateStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting…'**
  String get dictionaryGenerateStarting;

  /// No description provided for @dictionaryGenerateWithAITitle.
  ///
  /// In en, this message translates to:
  /// **'Generate with AI'**
  String get dictionaryGenerateWithAITitle;

  /// No description provided for @dictionaryGenerationRequestedForCards.
  ///
  /// In en, this message translates to:
  /// **'Generation requested for {count} card(s)'**
  String dictionaryGenerationRequestedForCards(Object count);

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

  /// No description provided for @dictionaryCancelling.
  ///
  /// In en, this message translates to:
  /// **'Cancelling…'**
  String get dictionaryCancelling;

  /// No description provided for @dictionaryGenerationCancelled.
  ///
  /// In en, this message translates to:
  /// **'Generation Cancelled'**
  String get dictionaryGenerationCancelled;

  /// No description provided for @dictionaryGenerationComplete.
  ///
  /// In en, this message translates to:
  /// **'Generation Complete'**
  String get dictionaryGenerationComplete;

  /// No description provided for @dictionaryFinishingCurrentCard.
  ///
  /// In en, this message translates to:
  /// **'Finishing current card: {term}'**
  String dictionaryFinishingCurrentCard(Object term);

  /// No description provided for @dictionaryFinishingCurrentCardShort.
  ///
  /// In en, this message translates to:
  /// **'Finishing current card…'**
  String get dictionaryFinishingCurrentCardShort;

  /// No description provided for @dictionaryLastCard.
  ///
  /// In en, this message translates to:
  /// **'Last card: {term}'**
  String dictionaryLastCard(Object term);

  /// No description provided for @dictionaryNotifiedWhenReady.
  ///
  /// In en, this message translates to:
  /// **'You\'ll be notified when ready.'**
  String get dictionaryNotifiedWhenReady;

  /// No description provided for @dictionaryWaitingForCurrentCard.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the current card to finish, then generation will stop.'**
  String get dictionaryWaitingForCurrentCard;

  /// No description provided for @dictionaryProcessingOf.
  ///
  /// In en, this message translates to:
  /// **'Processing {current} of {total}'**
  String dictionaryProcessingOf(Object current, Object total);

  /// No description provided for @dictionaryCardsGeneratedOf.
  ///
  /// In en, this message translates to:
  /// **'{processed} of {total} cards generated'**
  String dictionaryCardsGeneratedOf(Object processed, Object total);

  /// No description provided for @dictionaryDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get dictionaryDismiss;

  /// No description provided for @dictionaryHowToUseDictionary.
  ///
  /// In en, this message translates to:
  /// **'How to use the Dictionary'**
  String get dictionaryHowToUseDictionary;

  /// No description provided for @dictionaryLemmaGeneratedWithRemaining.
  ///
  /// In en, this message translates to:
  /// **'Generated {count} card(s). {remaining} cards left today.'**
  String dictionaryLemmaGeneratedWithRemaining(Object count, Object remaining);

  /// No description provided for @dictionaryNoConceptsToExport.
  ///
  /// In en, this message translates to:
  /// **'No concepts found to export with current filters'**
  String get dictionaryNoConceptsToExport;

  /// No description provided for @dictionaryNoLanguagesAvailable.
  ///
  /// In en, this message translates to:
  /// **'No languages available'**
  String get dictionaryNoLanguagesAvailable;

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

  /// No description provided for @dictionaryTutorialExport.
  ///
  /// In en, this message translates to:
  /// **'Export the visible cards to a nice PDF format for printing!'**
  String get dictionaryTutorialExport;

  /// No description provided for @dictionaryTutorialFilter.
  ///
  /// In en, this message translates to:
  /// **'Filter which cards are shown by topic, learning status, and search.'**
  String get dictionaryTutorialFilter;

  /// No description provided for @dictionaryTutorialGenerate.
  ///
  /// In en, this message translates to:
  /// **'Generate cards for new languages here!'**
  String get dictionaryTutorialGenerate;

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

  /// No description provided for @dictionaryVisibilityLanguageLabel.
  ///
  /// In en, this message translates to:
  /// **'LANGUAGE'**
  String get dictionaryVisibilityLanguageLabel;

  /// No description provided for @dictionaryVisibilitySortLabel.
  ///
  /// In en, this message translates to:
  /// **'SORT'**
  String get dictionaryVisibilitySortLabel;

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

  /// No description provided for @filterCardFiltersSubtitle.
  ///
  /// In en, this message translates to:
  /// **'These filters apply on both your card overview and lessons'**
  String get filterCardFiltersSubtitle;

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

  /// No description provided for @filterSearchSectionLabel.
  ///
  /// In en, this message translates to:
  /// **'SEARCH'**
  String get filterSearchSectionLabel;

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

  /// No description provided for @filterTopicsSectionLabel.
  ///
  /// In en, this message translates to:
  /// **'TOPICS'**
  String get filterTopicsSectionLabel;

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

  /// No description provided for @leaderboardLeaderboardWords.
  ///
  /// In en, this message translates to:
  /// **'Words'**
  String get leaderboardLeaderboardWords;

  /// No description provided for @leaderboardPleaseLogInToViewProfiles.
  ///
  /// In en, this message translates to:
  /// **'Please log in to view user profiles'**
  String get leaderboardPleaseLogInToViewProfiles;

  /// No description provided for @leaderboardRankingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Leaderboards'**
  String get leaderboardRankingsTitle;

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

  /// No description provided for @leaderboardNextWeek.
  ///
  /// In en, this message translates to:
  /// **'Next week'**
  String get leaderboardNextWeek;

  /// No description provided for @leaderboardNextMonth.
  ///
  /// In en, this message translates to:
  /// **'Next month'**
  String get leaderboardNextMonth;

  /// No description provided for @leaderboardNextYear.
  ///
  /// In en, this message translates to:
  /// **'Next year'**
  String get leaderboardNextYear;

  /// No description provided for @leaderboardPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get leaderboardPrevious;

  /// No description provided for @leaderboardPreviousWeek.
  ///
  /// In en, this message translates to:
  /// **'Previous week'**
  String get leaderboardPreviousWeek;

  /// No description provided for @leaderboardPreviousMonth.
  ///
  /// In en, this message translates to:
  /// **'Previous month'**
  String get leaderboardPreviousMonth;

  /// No description provided for @leaderboardPreviousYear.
  ///
  /// In en, this message translates to:
  /// **'Previous year'**
  String get leaderboardPreviousYear;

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

  /// No description provided for @learnDueForReviewNextIn.
  ///
  /// In en, this message translates to:
  /// **'Due for review (next {time})'**
  String learnDueForReviewNextIn(Object time);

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

  /// No description provided for @learnHowToUseGrammarCatalog.
  ///
  /// In en, this message translates to:
  /// **'How the language features catalog works'**
  String get learnHowToUseGrammarCatalog;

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

  /// No description provided for @learnNextReviewAt.
  ///
  /// In en, this message translates to:
  /// **'Next review: {time}'**
  String learnNextReviewAt(Object time);

  /// No description provided for @learnReadyToLearn.
  ///
  /// In en, this message translates to:
  /// **'Ready to Learn'**
  String get learnReadyToLearn;

  /// No description provided for @learnCardsPerBinTitle.
  ///
  /// In en, this message translates to:
  /// **'Card and Bins'**
  String get learnCardsPerBinTitle;

  /// No description provided for @learnReviewBins.
  ///
  /// In en, this message translates to:
  /// **'Review Bins'**
  String get learnReviewBins;

  /// No description provided for @learnCardsPerLeitnerBin.
  ///
  /// In en, this message translates to:
  /// **'Cards per Leitner Bin'**
  String get learnCardsPerLeitnerBin;

  /// No description provided for @learnScreenDescription.
  ///
  /// In en, this message translates to:
  /// **'Practice your flashcards using spaced repetition. Start a lesson to review new cards or reinforce what you\'ve already learned.'**
  String get learnScreenDescription;

  /// No description provided for @learnShowAllBins.
  ///
  /// In en, this message translates to:
  /// **'Show all bins'**
  String get learnShowAllBins;

  /// No description provided for @learnStartLesson.
  ///
  /// In en, this message translates to:
  /// **'Learn Cards'**
  String get learnStartLesson;

  /// No description provided for @learnStartReview.
  ///
  /// In en, this message translates to:
  /// **'Learn Cards'**
  String get learnStartReview;

  /// No description provided for @learnStartNewCards.
  ///
  /// In en, this message translates to:
  /// **'Learn New Cards'**
  String get learnStartNewCards;

  /// No description provided for @learnStartPracticeLearnedCards.
  ///
  /// In en, this message translates to:
  /// **'Practice Learned Cards'**
  String get learnStartPracticeLearnedCards;

  /// No description provided for @learnStartReviewDueCards.
  ///
  /// In en, this message translates to:
  /// **'Review Due Cards'**
  String get learnStartReviewDueCards;

  /// No description provided for @learnStartNewCardsSmallPrint.
  ///
  /// In en, this message translates to:
  /// **'Tailored lesson of {cardsToLearn} green cards'**
  String learnStartNewCardsSmallPrint(int cardsToLearn);

  /// No description provided for @learnStartPracticeLearnedCardsSmallPrint.
  ///
  /// In en, this message translates to:
  /// **'Free practice run of {count} blue cards'**
  String learnStartPracticeLearnedCardsSmallPrint(int count);

  /// No description provided for @learnStartReviewDueCardsSmallPrint.
  ///
  /// In en, this message translates to:
  /// **'Retention test at specific review times'**
  String get learnStartReviewDueCardsSmallPrint;

  /// No description provided for @learnStartReviewDueCardsNextIn.
  ///
  /// In en, this message translates to:
  /// **'Review {time}'**
  String learnStartReviewDueCardsNextIn(Object time);

  /// No description provided for @learnFinishLesson.
  ///
  /// In en, this message translates to:
  /// **'Finish lesson'**
  String get learnFinishLesson;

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
  /// **'These are your Leitner bins. Your cards start out in the new bin, and gradually move their way up as you learn them. Each bin has a longer review time. Reach bin 10 for a card to graduate it!'**
  String get learnTutorialBins;

  /// No description provided for @learnTutorialCounters.
  ///
  /// In en, this message translates to:
  /// **'This gives you an overview of how many cards are new, how many you are learning, graduated and due for review.'**
  String get learnTutorialCounters;

  /// No description provided for @learnTutorialFilters.
  ///
  /// In en, this message translates to:
  /// **'Filter your cards to focus your learning on a particular topic or cards with a specific status.'**
  String get learnTutorialFilters;

  /// No description provided for @learnTutorialIntro.
  ///
  /// In en, this message translates to:
  /// **'This is your learning hub. Learn your cards and move them up your Leitner bins by doing exercises.'**
  String get learnTutorialIntro;

  /// No description provided for @learnTutorialStart.
  ///
  /// In en, this message translates to:
  /// **'Tap here to start lessons. Lessons are always either 1. learning new cards, 2. review cards that are due for learning or 3. practice other cards. The lesson type is selected automatically.'**
  String get learnTutorialStart;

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

  /// No description provided for @learnTutorialLanguageFeatures.
  ///
  /// In en, this message translates to:
  /// **'Tap here to learn various language features such as grammar and pronunciation tips. Per language there is a series of articles that accompany your cards.'**
  String get learnTutorialLanguageFeatures;

  /// No description provided for @learnZoomToLearningBins.
  ///
  /// In en, this message translates to:
  /// **'Zoom to learning bins (1–9)'**
  String get learnZoomToLearningBins;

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

  /// No description provided for @learnClozeFreeInputHintWord.
  ///
  /// In en, this message translates to:
  /// **'Type the word in {language}'**
  String learnClozeFreeInputHintWord(String language);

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

  /// No description provided for @notificationCardReady.
  ///
  /// In en, this message translates to:
  /// **'Your card is ready'**
  String get notificationCardReady;

  /// No description provided for @notificationCardUpdated.
  ///
  /// In en, this message translates to:
  /// **'Your card is edited'**
  String get notificationCardUpdated;

  /// No description provided for @notificationFollowedTopic.
  ///
  /// In en, this message translates to:
  /// **'{username} followed your topic \"{topicName}\"'**
  String notificationFollowedTopic(Object username, Object topicName);

  /// No description provided for @notificationLemmaDone.
  ///
  /// In en, this message translates to:
  /// **'Card generation done'**
  String get notificationLemmaDone;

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

  /// No description provided for @notificationSharedTopic.
  ///
  /// In en, this message translates to:
  /// **'{username} shared \"{topicName}\" with you'**
  String notificationSharedTopic(Object username, Object topicName);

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

  /// No description provided for @notificationTapToGoToDictionary.
  ///
  /// In en, this message translates to:
  /// **'Tap to go to Dictionary'**
  String get notificationTapToGoToDictionary;

  /// No description provided for @notificationTapToOpenCard.
  ///
  /// In en, this message translates to:
  /// **'Tap to open card'**
  String get notificationTapToOpenCard;

  /// No description provided for @notificationTapToOpenTopic.
  ///
  /// In en, this message translates to:
  /// **'Tap to open topic'**
  String get notificationTapToOpenTopic;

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

  /// No description provided for @notificationTapToViewTrophy.
  ///
  /// In en, this message translates to:
  /// **'Tap to view trophy'**
  String get notificationTapToViewTrophy;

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

  /// No description provided for @profileAppleAccountLinked.
  ///
  /// In en, this message translates to:
  /// **'Apple account linked'**
  String get profileAppleAccountLinked;

  /// No description provided for @profileCannotUnlink.
  ///
  /// In en, this message translates to:
  /// **'Cannot unlink'**
  String get profileCannotUnlink;

  /// No description provided for @profileCardsMade.
  ///
  /// In en, this message translates to:
  /// **'Cards Made'**
  String get profileCardsMade;

  /// No description provided for @profileCardsPerDayLimit.
  ///
  /// In en, this message translates to:
  /// **'Up to {count} cards per day.'**
  String profileCardsPerDayLimit(Object count);

  /// No description provided for @profileCardsTodayQuota.
  ///
  /// In en, this message translates to:
  /// **'You can still create {remaining} out of {limit} cards today.'**
  String profileCardsTodayQuota(Object remaining, Object limit);

  /// No description provided for @profileExportQuotaResetsOn.
  ///
  /// In en, this message translates to:
  /// **'Resets on {date}.'**
  String profileExportQuotaResetsOn(Object date);

  /// No description provided for @profileExportQuotaUnlimited.
  ///
  /// In en, this message translates to:
  /// **'Unlimited exports.'**
  String get profileExportQuotaUnlimited;

  /// No description provided for @profileExportsPerWeekLimit.
  ///
  /// In en, this message translates to:
  /// **'Up to {count} exports per week.'**
  String profileExportsPerWeekLimit(Object count);

  /// No description provided for @profileExportsThisWeekQuota.
  ///
  /// In en, this message translates to:
  /// **'You have {remaining} of {limit} exports left this week.'**
  String profileExportsThisWeekQuota(Object remaining, Object limit);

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

  /// No description provided for @profileTrophies.
  ///
  /// In en, this message translates to:
  /// **'Trophies'**
  String get profileTrophies;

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

  /// No description provided for @profileGoogleAccountLinked.
  ///
  /// In en, this message translates to:
  /// **'Google account linked'**
  String get profileGoogleAccountLinked;

  /// No description provided for @profileJoin.
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get profileJoin;

  /// No description provided for @profileLeaderboards.
  ///
  /// In en, this message translates to:
  /// **'Leaderboards'**
  String get profileLeaderboards;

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

  /// No description provided for @profileLinked.
  ///
  /// In en, this message translates to:
  /// **'Linked'**
  String get profileLinked;

  /// No description provided for @profileLogout.
  ///
  /// In en, this message translates to:
  /// **'Logout'**
  String get profileLogout;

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

  /// No description provided for @profileUnlinked.
  ///
  /// In en, this message translates to:
  /// **'Unlinked'**
  String get profileUnlinked;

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

  /// No description provided for @settingsAppAndProfileTab.
  ///
  /// In en, this message translates to:
  /// **'App & Profile'**
  String get settingsAppAndProfileTab;

  /// No description provided for @settingsAppLanguage.
  ///
  /// In en, this message translates to:
  /// **'App language'**
  String get settingsAppLanguage;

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

  /// No description provided for @settingsDarkTheme.
  ///
  /// In en, this message translates to:
  /// **'Dark Theme'**
  String get settingsDarkTheme;

  /// No description provided for @settingsLearningLanguage.
  ///
  /// In en, this message translates to:
  /// **'Learning Language'**
  String get settingsLearningLanguage;

  /// No description provided for @settingsNativeLanguage.
  ///
  /// In en, this message translates to:
  /// **'Native Language'**
  String get settingsNativeLanguage;

  /// No description provided for @settingsLanguagesHeader.
  ///
  /// In en, this message translates to:
  /// **'Languages'**
  String get settingsLanguagesHeader;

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
  /// **'Push notifications'**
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

  /// No description provided for @settingsNotificationsDailyReminderMessage.
  ///
  /// In en, this message translates to:
  /// **'Get your daily dose of language learning!'**
  String get settingsNotificationsDailyReminderMessage;

  /// No description provided for @settingsNotificationsDailyReminderTime.
  ///
  /// In en, this message translates to:
  /// **'Daily reminder time'**
  String get settingsNotificationsDailyReminderTime;

  /// No description provided for @settingsNotificationsTrophies.
  ///
  /// In en, this message translates to:
  /// **'Trophies and awards'**
  String get settingsNotificationsTrophies;

  /// No description provided for @settingsNotificationsTrophiesMessage.
  ///
  /// In en, this message translates to:
  /// **'When you earn a weekly, monthly or yearly trophy'**
  String get settingsNotificationsTrophiesMessage;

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

  /// No description provided for @topicsCouldNotLoadTopic.
  ///
  /// In en, this message translates to:
  /// **'Could not load topic'**
  String get topicsCouldNotLoadTopic;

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

  /// No description provided for @topicsEditTopicIslandTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Topic Deck'**
  String get topicsEditTopicIslandTitle;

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

  /// No description provided for @topicsMakeTopicPublicMessage.
  ///
  /// In en, this message translates to:
  /// **'This topic is shared with {count} user(s). Making it public will remove all sharing. Continue?'**
  String topicsMakeTopicPublicMessage(Object count);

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

  /// No description provided for @topicsNoOtherUsersToShareWith.
  ///
  /// In en, this message translates to:
  /// **'No other users to share with.'**
  String get topicsNoOtherUsersToShareWith;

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

  /// No description provided for @topicsPleaseLogInToViewTopic.
  ///
  /// In en, this message translates to:
  /// **'Please log in to view topic details'**
  String get topicsPleaseLogInToViewTopic;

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

  /// No description provided for @topicsTopicDecks.
  ///
  /// In en, this message translates to:
  /// **'Topic Decks'**
  String get topicsTopicDecks;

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

  /// No description provided for @topicsScreenDescription.
  ///
  /// In en, this message translates to:
  /// **'Manage your personal topic decks and explore prebuilt topic decks from Talivo.'**
  String get topicsScreenDescription;

  /// No description provided for @topicsSearchByNameOrUsername.
  ///
  /// In en, this message translates to:
  /// **'Search by name or username'**
  String get topicsSearchByNameOrUsername;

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

  /// No description provided for @communityFriendsSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search friends by name or username'**
  String get communityFriendsSearchHint;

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

  /// No description provided for @communityLanguageLearnersSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search language learners by name or username'**
  String get communityLanguageLearnersSearchHint;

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

  /// No description provided for @topicsShareTopicTooltip.
  ///
  /// In en, this message translates to:
  /// **'Share topic'**
  String get topicsShareTopicTooltip;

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

  /// No description provided for @topicsShareCoOwnerIconTooltip.
  ///
  /// In en, this message translates to:
  /// **'Co-owner'**
  String get topicsShareCoOwnerIconTooltip;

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

  /// No description provided for @topicsShowAll.
  ///
  /// In en, this message translates to:
  /// **'Show all'**
  String get topicsShowAll;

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

  /// No description provided for @topicsYourTopicsEmptyDescription.
  ///
  /// In en, this message translates to:
  /// **'These are your topic decks: ones you created or prebuilt by Talivo that you follow. They show up in dictionary and lessons.'**
  String get topicsYourTopicsEmptyDescription;

  /// No description provided for @settingsDeleteAllDataSection.
  ///
  /// In en, this message translates to:
  /// **'Delete all data'**
  String get settingsDeleteAllDataSection;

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

  /// No description provided for @settingsDeleteAccountSection.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get settingsDeleteAccountSection;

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

  /// No description provided for @premiumUnlimitedCards.
  ///
  /// In en, this message translates to:
  /// **'Unlimited ownership'**
  String get premiumUnlimitedCards;

  /// No description provided for @premiumCreationLimit.
  ///
  /// In en, this message translates to:
  /// **'Card creation per day'**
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

  /// No description provided for @premiumGrammaticalBreakdowns.
  ///
  /// In en, this message translates to:
  /// **'Grammatical breakdown'**
  String get premiumGrammaticalBreakdowns;

  /// No description provided for @premiumGrammaticalBreakdownsFree.
  ///
  /// In en, this message translates to:
  /// **'{count} per day'**
  String premiumGrammaticalBreakdownsFree(int count);

  /// No description provided for @premiumGrammaticalBreakdownsMember.
  ///
  /// In en, this message translates to:
  /// **'{count} per day'**
  String premiumGrammaticalBreakdownsMember(int count);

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

  /// No description provided for @premiumSubscribeComingSoon.
  ///
  /// In en, this message translates to:
  /// **'Premium features will be opened up later'**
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

  /// No description provided for @premiumSectionTopics.
  ///
  /// In en, this message translates to:
  /// **'Topic Decks'**
  String get premiumSectionTopics;

  /// No description provided for @premiumSectionProfile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get premiumSectionProfile;

  /// No description provided for @premiumInfoTranslateLanguages.
  ///
  /// In en, this message translates to:
  /// **'We have over 100 languages available to create cards in, many spoken languages but also Latin and Esperanto!'**
  String get premiumInfoTranslateLanguages;

  /// No description provided for @premiumInfoUnlimitedCards.
  ///
  /// In en, this message translates to:
  /// **'There is no limit in how many cards you can have.'**
  String get premiumInfoUnlimitedCards;

  /// No description provided for @premiumInfoLessons.
  ///
  /// In en, this message translates to:
  /// **'Take as many lessons as you want to practise your cards.'**
  String get premiumInfoLessons;

  /// No description provided for @premiumInfoCreationLimit.
  ///
  /// In en, this message translates to:
  /// **'For Premium users, there is practically no limit in how many cards you can create per day.'**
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

  /// No description provided for @premiumInfoGrammaticalBreakdowns.
  ///
  /// In en, this message translates to:
  /// **'See word-by-word grammatical breakdown of phrases in your native language.'**
  String get premiumInfoGrammaticalBreakdowns;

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

  /// No description provided for @grammarArticleFavoriteStarTooltip.
  ///
  /// In en, this message translates to:
  /// **'Favorite'**
  String get grammarArticleFavoriteStarTooltip;

  /// No description provided for @grammarArticleFavoriteFabShowFavorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites only'**
  String get grammarArticleFavoriteFabShowFavorites;

  /// No description provided for @grammarArticleFavoriteFabShowAll.
  ///
  /// In en, this message translates to:
  /// **'All features'**
  String get grammarArticleFavoriteFabShowAll;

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

  /// No description provided for @offlineYouAreOffline.
  ///
  /// In en, this message translates to:
  /// **'You are offline'**
  String get offlineYouAreOffline;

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

  /// No description provided for @offlineActionUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Unavailable while offline'**
  String get offlineActionUnavailable;

  /// No description provided for @offlinePlaceholderTitle.
  ///
  /// In en, this message translates to:
  /// **'No connection'**
  String get offlinePlaceholderTitle;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'lt', 'nl'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'lt':
      return AppLocalizationsLt();
    case 'nl':
      return AppLocalizationsNl();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
