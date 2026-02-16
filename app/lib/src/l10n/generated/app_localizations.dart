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

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// No description provided for @dictionary.
  ///
  /// In en, this message translates to:
  /// **'Dictionary'**
  String get dictionary;

  /// No description provided for @learn.
  ///
  /// In en, this message translates to:
  /// **'Learn'**
  String get learn;

  /// No description provided for @topicIslands.
  ///
  /// In en, this message translates to:
  /// **'Topic Islands'**
  String get topicIslands;

  /// No description provided for @profile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profile;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @nativeLanguage.
  ///
  /// In en, this message translates to:
  /// **'Native Language'**
  String get nativeLanguage;

  /// No description provided for @learningLanguage.
  ///
  /// In en, this message translates to:
  /// **'Learning Language'**
  String get learningLanguage;

  /// No description provided for @appLanguage.
  ///
  /// In en, this message translates to:
  /// **'App language'**
  String get appLanguage;

  /// No description provided for @settingsSavedSuccessfully.
  ///
  /// In en, this message translates to:
  /// **'Settings saved successfully'**
  String get settingsSavedSuccessfully;

  /// No description provided for @appLanguageChanged.
  ///
  /// In en, this message translates to:
  /// **'App language changed'**
  String get appLanguageChanged;

  /// No description provided for @appLanguageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get appLanguageEnglish;

  /// No description provided for @appLanguageDutch.
  ///
  /// In en, this message translates to:
  /// **'Dutch'**
  String get appLanguageDutch;

  /// No description provided for @appLanguageLithuanian.
  ///
  /// In en, this message translates to:
  /// **'Lithuanian'**
  String get appLanguageLithuanian;

  /// No description provided for @languageNameEs.
  ///
  /// In en, this message translates to:
  /// **'Spanish'**
  String get languageNameEs;

  /// No description provided for @languageNameIt.
  ///
  /// In en, this message translates to:
  /// **'Italian'**
  String get languageNameIt;

  /// No description provided for @languageNameFr.
  ///
  /// In en, this message translates to:
  /// **'French'**
  String get languageNameFr;

  /// No description provided for @languageNameDe.
  ///
  /// In en, this message translates to:
  /// **'German'**
  String get languageNameDe;

  /// No description provided for @languageNameJa.
  ///
  /// In en, this message translates to:
  /// **'Japanese'**
  String get languageNameJa;

  /// No description provided for @languageNamePt.
  ///
  /// In en, this message translates to:
  /// **'Portuguese'**
  String get languageNamePt;

  /// No description provided for @languageNameAr.
  ///
  /// In en, this message translates to:
  /// **'Arabic'**
  String get languageNameAr;

  /// No description provided for @aboutTalivo.
  ///
  /// In en, this message translates to:
  /// **'About Talivo'**
  String get aboutTalivo;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @versionLabel.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String versionLabel(Object version);

  /// No description provided for @welcomeToTalivo.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Talivo'**
  String get welcomeToTalivo;

  /// No description provided for @welcomeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your learning companion that applies the science behind language acquisition in a fun, effective and personal way.'**
  String get welcomeSubtitle;

  /// No description provided for @introduction.
  ///
  /// In en, this message translates to:
  /// **'Introduction'**
  String get introduction;

  /// No description provided for @structure.
  ///
  /// In en, this message translates to:
  /// **'Structure'**
  String get structure;

  /// No description provided for @reasonOfExistence.
  ///
  /// In en, this message translates to:
  /// **'Reason of existence'**
  String get reasonOfExistence;

  /// No description provided for @scienceBehindLanguageAcquisition.
  ///
  /// In en, this message translates to:
  /// **'Science behind language acquisition'**
  String get scienceBehindLanguageAcquisition;

  /// No description provided for @createDrawerDescription.
  ///
  /// In en, this message translates to:
  /// **'Create your own flashcards! Choose an image and caption. Choose the languages the flashcard should be created for, and an optional topic island it should be part of.'**
  String get createDrawerDescription;

  /// No description provided for @dictionaryDrawerDescription.
  ///
  /// In en, this message translates to:
  /// **'Created cards are added to your dictionary and can be used for learning. Here you can browse, consult, manage, filter or export your flashcards.'**
  String get dictionaryDrawerDescription;

  /// No description provided for @learnDrawerDescription.
  ///
  /// In en, this message translates to:
  /// **'Topic islands are collections of cards that let you talk comfortably about a particular subject in your target language. Create your own topics, follow public ones from the community, or share private topics with others. Topics you create, follow, or have shared with you appear in your dictionary and in your lessons by default.'**
  String get learnDrawerDescription;

  /// No description provided for @topicIslandsDrawerDescription.
  ///
  /// In en, this message translates to:
  /// **'Topic islands are collections of cards that let you talk comfortably about a particular subject in your target language. Create your own topics, follow public ones from the community, or share private topics with others. Topics you create, follow, or have shared with you appear in your dictionary and in your lessons by default.'**
  String get topicIslandsDrawerDescription;

  /// No description provided for @profileDrawerDescription.
  ///
  /// In en, this message translates to:
  /// **'Manage your account settings, view your learning statistics, and customize your experience. Track your progress, set preferences, and access your personal learning dashboard.'**
  String get profileDrawerDescription;

  /// No description provided for @missionIntro.
  ///
  /// In en, this message translates to:
  /// **'We want to help people learn a language in a fun and effective way. Here is how we do it.'**
  String get missionIntro;

  /// No description provided for @effectiveLearningMethod.
  ///
  /// In en, this message translates to:
  /// **'Effective learning method'**
  String get effectiveLearningMethod;

  /// No description provided for @effectiveLearningMethodBody.
  ///
  /// In en, this message translates to:
  /// **'As explained in the next part on the science behind language acquisition, our exercises are designed to help you retain words and phrases, with a focus on pronunciation and personal connection. The human brain is capable of retaining a great deal - we want to put that potential to real use.'**
  String get effectiveLearningMethodBody;

  /// No description provided for @funFactor.
  ///
  /// In en, this message translates to:
  /// **'Fun factor'**
  String get funFactor;

  /// No description provided for @funFactorBody.
  ///
  /// In en, this message translates to:
  /// **'Using your own images and phrases makes learning a lot more engaging. Many people have hundreds of photos on their phones that rarely see the light of day. Talivo puts them to good use. Think of it as your own deck of personal memory cards; a photo album helping you build relevant vocabulary.'**
  String get funFactorBody;

  /// No description provided for @scienceIntro.
  ///
  /// In en, this message translates to:
  /// **'Talivo is built on 4 principles that research shows make language learning more effective.'**
  String get scienceIntro;

  /// No description provided for @pronunciationFirst.
  ///
  /// In en, this message translates to:
  /// **'Pronunciation first'**
  String get pronunciationFirst;

  /// No description provided for @pronunciationFirstBody.
  ///
  /// In en, this message translates to:
  /// **'Understanding the sound system of your target language is critical to sound like a native. That\'s why every card comes with audio recording and IPA pronunciation symbols. We also strongly recommend using your keyboard microphone to record your input in the free-cloze exercises.'**
  String get pronunciationFirstBody;

  /// No description provided for @personalConnection.
  ///
  /// In en, this message translates to:
  /// **'Personal Connection'**
  String get personalConnection;

  /// No description provided for @personalConnectionBody.
  ///
  /// In en, this message translates to:
  /// **'Create your own flashcards! As you use your own photos and captions, you build stronger connections and retain longer. Where other apps often show words only, we think it is vital to enrich them with images, sound and memory. Also using phrases rather than words introduces real-life context and fires more connections.'**
  String get personalConnectionBody;

  /// No description provided for @topicIslandsScience.
  ///
  /// In en, this message translates to:
  /// **'Topic Islands'**
  String get topicIslandsScience;

  /// No description provided for @topicIslandsScienceBody.
  ///
  /// In en, this message translates to:
  /// **'Build small islands of vocabulary and phrases around topics that matter to you - introducing yourself, work interactions, travel interactions, famous quotes, or any scenario you want to master. Each topic island keeps related language in one place so you can practice in context.'**
  String get topicIslandsScienceBody;

  /// No description provided for @spacedRepetition.
  ///
  /// In en, this message translates to:
  /// **'Spaced Repetition'**
  String get spacedRepetition;

  /// No description provided for @spacedRepetitionBody.
  ///
  /// In en, this message translates to:
  /// **'Reviews are scheduled using the Leitner system so you see cards when you\'re about to forget them. This strengthens long-term retention without wasting time on material you already know. Complete exercises to move cards up bins and graduate them.'**
  String get spacedRepetitionBody;

  /// No description provided for @learnIntro.
  ///
  /// In en, this message translates to:
  /// **'Learn your cards using a spaced repetition system. Completing exercises correctly moves cards up to higher bins. The goal is to \'graduate\' your cards by moving them all the way to the last bin!'**
  String get learnIntro;

  /// No description provided for @whatIsLeitner.
  ///
  /// In en, this message translates to:
  /// **'What is the Leitner System?'**
  String get whatIsLeitner;

  /// No description provided for @leitnerDescription.
  ///
  /// In en, this message translates to:
  /// **'The Leitner System is a spaced repetition learning method. Cards are organized into bins based on how well you know them. When you answer correctly, cards move to higher bins with longer review times. When you answer incorrectly, cards move to lower bins for more frequent review.'**
  String get leitnerDescription;

  /// No description provided for @howItWorks.
  ///
  /// In en, this message translates to:
  /// **'How It Works'**
  String get howItWorks;

  /// No description provided for @howItWorksBullets.
  ///
  /// In en, this message translates to:
  /// **'• Newly learned cards start in bin 1\n• Correct cards move to the next bin\n• Incorrect cards move down 2 bins (or bin 1)\n• Reaching bin 10 graduates the card\n• Cards in higher bins are reviewed less often'**
  String get howItWorksBullets;

  /// No description provided for @reviewIntervalsBins.
  ///
  /// In en, this message translates to:
  /// **'Review Intervals (bins 1–10)'**
  String get reviewIntervalsBins;

  /// No description provided for @binLabel.
  ///
  /// In en, this message translates to:
  /// **'Bin {number}'**
  String binLabel(Object number);

  /// No description provided for @afterInterval.
  ///
  /// In en, this message translates to:
  /// **'After {interval}'**
  String afterInterval(Object interval);

  /// No description provided for @timeUnitMonth.
  ///
  /// In en, this message translates to:
  /// **'month'**
  String get timeUnitMonth;

  /// No description provided for @timeUnitMonths.
  ///
  /// In en, this message translates to:
  /// **'months'**
  String get timeUnitMonths;

  /// No description provided for @timeUnitWeek.
  ///
  /// In en, this message translates to:
  /// **'week'**
  String get timeUnitWeek;

  /// No description provided for @timeUnitWeeks.
  ///
  /// In en, this message translates to:
  /// **'weeks'**
  String get timeUnitWeeks;

  /// No description provided for @timeUnitDay.
  ///
  /// In en, this message translates to:
  /// **'day'**
  String get timeUnitDay;

  /// No description provided for @timeUnitDays.
  ///
  /// In en, this message translates to:
  /// **'days'**
  String get timeUnitDays;

  /// No description provided for @timeUnitHour.
  ///
  /// In en, this message translates to:
  /// **'hour'**
  String get timeUnitHour;

  /// No description provided for @timeUnitHours.
  ///
  /// In en, this message translates to:
  /// **'hours'**
  String get timeUnitHours;

  /// No description provided for @profileScreenDescription.
  ///
  /// In en, this message translates to:
  /// **'Track your learning progress and statistics. View your daily practice, calendar, and manage your account settings.'**
  String get profileScreenDescription;

  /// No description provided for @leaderboards.
  ///
  /// In en, this message translates to:
  /// **'Leaderboards'**
  String get leaderboards;

  /// No description provided for @logout.
  ///
  /// In en, this message translates to:
  /// **'Logout'**
  String get logout;

  /// No description provided for @cardsMade.
  ///
  /// In en, this message translates to:
  /// **'Cards Made'**
  String get cardsMade;

  /// No description provided for @timePerDay.
  ///
  /// In en, this message translates to:
  /// **'Time per Day'**
  String get timePerDay;

  /// No description provided for @exerciseCalendar.
  ///
  /// In en, this message translates to:
  /// **'Exercise Calendar'**
  String get exerciseCalendar;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @minutesShort.
  ///
  /// In en, this message translates to:
  /// **'{count} min'**
  String minutesShort(Object count);

  /// No description provided for @summaryCreated.
  ///
  /// In en, this message translates to:
  /// **'Created'**
  String get summaryCreated;

  /// No description provided for @summaryLearning.
  ///
  /// In en, this message translates to:
  /// **'Learning'**
  String get summaryLearning;

  /// No description provided for @summaryGraduated.
  ///
  /// In en, this message translates to:
  /// **'Graduated'**
  String get summaryGraduated;

  /// No description provided for @summaryWords.
  ///
  /// In en, this message translates to:
  /// **'Words'**
  String get summaryWords;

  /// No description provided for @tutorialTapToContinue.
  ///
  /// In en, this message translates to:
  /// **'Tap anywhere to continue.'**
  String get tutorialTapToContinue;

  /// No description provided for @tutorialPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get tutorialPrevious;

  /// No description provided for @tutorialNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get tutorialNext;

  /// No description provided for @tutorialDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get tutorialDone;

  /// No description provided for @tutorialTopicsIntro.
  ///
  /// In en, this message translates to:
  /// **'Topic Islands\n\nThis is your Topics Island screen. A topic island is a collection of cards that lets you talk comfortably about a particular topic in your language.\n\nHere you can manage your topics: create your own, follow topics others created, share private ones with others and see public community topics.'**
  String get tutorialTopicsIntro;

  /// No description provided for @tutorialTopicsYourIslands.
  ///
  /// In en, this message translates to:
  /// **'These are your topic islands. These are topics you created, you followed, or topics that someone shared with you. All of these will show up by default in your dictionary and your lessons.'**
  String get tutorialTopicsYourIslands;

  /// No description provided for @tutorialTopicsAddButton.
  ///
  /// In en, this message translates to:
  /// **'Create new topic islands here! You can add existing or new cards to them.'**
  String get tutorialTopicsAddButton;

  /// No description provided for @tutorialTopicsPublic.
  ///
  /// In en, this message translates to:
  /// **'These are public topic islands made by the community. Following them will automatically add their cards to your dictionary and lessons.'**
  String get tutorialTopicsPublic;

  /// No description provided for @tutorialCreateIntro.
  ///
  /// In en, this message translates to:
  /// **'Create a card\n\nThis is where you create new flashcards. Add an image, write a caption in any language, and optionally assign topic islands.\n\nYour card will be generated with translations, IPA symbols, descriptions, and audio.'**
  String get tutorialCreateIntro;

  /// No description provided for @tutorialCreateImage.
  ///
  /// In en, this message translates to:
  /// **'Tap the image preview to select an image from your gallery.'**
  String get tutorialCreateImage;

  /// No description provided for @tutorialCreateCaption.
  ///
  /// In en, this message translates to:
  /// **'Enter a caption in any language. This will be translated to make a card.'**
  String get tutorialCreateCaption;

  /// No description provided for @tutorialCreateTopics.
  ///
  /// In en, this message translates to:
  /// **'Optionally, create topic islands to categorize your cards.'**
  String get tutorialCreateTopics;

  /// No description provided for @tutorialCreateButton.
  ///
  /// In en, this message translates to:
  /// **'Tap here to create your card. It will be available in the dictionary soon.'**
  String get tutorialCreateButton;

  /// No description provided for @tutorialLearnIntro.
  ///
  /// In en, this message translates to:
  /// **'Ready to Learn\n\nThis is your Learning center. Cards are placed into bins based on how well you know them. Keep track here, and start your lessons and reviews.'**
  String get tutorialLearnIntro;

  /// No description provided for @tutorialLearnBins.
  ///
  /// In en, this message translates to:
  /// **'These are your learning bins.\n\nAs you learn and review cards, they move up to the next bin. Each next bin requires less frequent review. Move them all the way to bin 10 to graduate them 🎓'**
  String get tutorialLearnBins;

  /// No description provided for @tutorialLearnCounters.
  ///
  /// In en, this message translates to:
  /// **'These counters keep track of how many cards you have per learning status.'**
  String get tutorialLearnCounters;

  /// No description provided for @tutorialLearnFilters.
  ///
  /// In en, this message translates to:
  /// **'Filter your cards to focus your learning on a particular topic or cards with a specific status.'**
  String get tutorialLearnFilters;

  /// No description provided for @tutorialLearnStart.
  ///
  /// In en, this message translates to:
  /// **'Review cards when cards are due for review, or start a lesson of new cards.'**
  String get tutorialLearnStart;

  /// No description provided for @tutorialDictionaryIntro.
  ///
  /// In en, this message translates to:
  /// **'Dictionary\n\nThis is your Dictionary—all the cards you\'re learning in one place.\n\nBrowse and search your cards, filter by topic or status, and generate or export content.'**
  String get tutorialDictionaryIntro;

  /// No description provided for @tutorialDictionaryImageCaption.
  ///
  /// In en, this message translates to:
  /// **'This is the image and caption you (or somebody else) provided.'**
  String get tutorialDictionaryImageCaption;

  /// No description provided for @tutorialDictionaryGenerated.
  ///
  /// In en, this message translates to:
  /// **'This is the generated part: the translation, IPA pronunciation symbols, and a description, by default in both your native and learning language.'**
  String get tutorialDictionaryGenerated;

  /// No description provided for @tutorialDictionaryGenerate.
  ///
  /// In en, this message translates to:
  /// **'Generate lemmas for new languages here!'**
  String get tutorialDictionaryGenerate;

  /// No description provided for @tutorialDictionaryExport.
  ///
  /// In en, this message translates to:
  /// **'Export the visible cards to a nice PDF format for printing!'**
  String get tutorialDictionaryExport;

  /// No description provided for @tutorialDictionaryFilter.
  ///
  /// In en, this message translates to:
  /// **'Filter which cards are shown as well as what information is being displayed.'**
  String get tutorialDictionaryFilter;

  /// No description provided for @createScreenTitle.
  ///
  /// In en, this message translates to:
  /// **'Create Flashcards'**
  String get createScreenTitle;

  /// No description provided for @createScreenDescription.
  ///
  /// In en, this message translates to:
  /// **'Generate new flashcards by creating concepts with lemmas and phrases. Add images and audio to enhance your learning experience.'**
  String get createScreenDescription;

  /// No description provided for @dictionaryScreenDescription.
  ///
  /// In en, this message translates to:
  /// **'Browse and manage your vocabulary. Search, filter, and organize your flashcards by topic, language, and more.'**
  String get dictionaryScreenDescription;

  /// No description provided for @learnScreenDescription.
  ///
  /// In en, this message translates to:
  /// **'Practice your flashcards using spaced repetition. Start a lesson to review new cards or reinforce what you\'ve already learned.'**
  String get learnScreenDescription;

  /// No description provided for @topicsScreenDescription.
  ///
  /// In en, this message translates to:
  /// **'Manage your topic islands and explore topics shared by the community.'**
  String get topicsScreenDescription;

  /// No description provided for @createCardTitle.
  ///
  /// In en, this message translates to:
  /// **'Create a card'**
  String get createCardTitle;

  /// No description provided for @howToCreateCard.
  ///
  /// In en, this message translates to:
  /// **'How to create a card'**
  String get howToCreateCard;

  /// No description provided for @captionLabel.
  ///
  /// In en, this message translates to:
  /// **'Caption'**
  String get captionLabel;

  /// No description provided for @captionHint.
  ///
  /// In en, this message translates to:
  /// **'Enter a phrase in any language'**
  String get captionHint;

  /// No description provided for @captionRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter a caption'**
  String get captionRequired;

  /// No description provided for @advancedLabel.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get advancedLabel;

  /// No description provided for @descriptionLabel.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get descriptionLabel;

  /// No description provided for @descriptionHint.
  ///
  /// In en, this message translates to:
  /// **'Optional concept description'**
  String get descriptionHint;

  /// No description provided for @attributionLabel.
  ///
  /// In en, this message translates to:
  /// **'Attribution'**
  String get attributionLabel;

  /// No description provided for @attributionHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. photo credit'**
  String get attributionHint;

  /// No description provided for @createConceptButton.
  ///
  /// In en, this message translates to:
  /// **'Create Concept'**
  String get createConceptButton;

  /// No description provided for @createCardButton.
  ///
  /// In en, this message translates to:
  /// **'Create Card'**
  String get createCardButton;

  /// No description provided for @readyToLearn.
  ///
  /// In en, this message translates to:
  /// **'Ready to Learn'**
  String get readyToLearn;

  /// No description provided for @howToUseLearn.
  ///
  /// In en, this message translates to:
  /// **'How to use the Learn screen'**
  String get howToUseLearn;

  /// No description provided for @newCards.
  ///
  /// In en, this message translates to:
  /// **'New cards'**
  String get newCards;

  /// No description provided for @learningCards.
  ///
  /// In en, this message translates to:
  /// **'Learning cards'**
  String get learningCards;

  /// No description provided for @graduatedCards.
  ///
  /// In en, this message translates to:
  /// **'Graduated cards'**
  String get graduatedCards;

  /// No description provided for @dueForReview.
  ///
  /// In en, this message translates to:
  /// **'Due for review'**
  String get dueForReview;

  /// No description provided for @totalLabel.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get totalLabel;

  /// No description provided for @reviewBins.
  ///
  /// In en, this message translates to:
  /// **'Review Bins'**
  String get reviewBins;

  /// No description provided for @showAllBins.
  ///
  /// In en, this message translates to:
  /// **'Show all bins'**
  String get showAllBins;

  /// No description provided for @zoomToLearningBins.
  ///
  /// In en, this message translates to:
  /// **'Zoom to learning bins (1–9)'**
  String get zoomToLearningBins;

  /// No description provided for @startLesson.
  ///
  /// In en, this message translates to:
  /// **'Start Lesson'**
  String get startLesson;

  /// No description provided for @startReview.
  ///
  /// In en, this message translates to:
  /// **'Start Review'**
  String get startReview;

  /// No description provided for @nextReviewAt.
  ///
  /// In en, this message translates to:
  /// **'Next review: {time}'**
  String nextReviewAt(Object time);

  /// No description provided for @yourTopicIslands.
  ///
  /// In en, this message translates to:
  /// **'Your Topic Islands'**
  String get yourTopicIslands;

  /// No description provided for @publicTopicIslands.
  ///
  /// In en, this message translates to:
  /// **'Public Topic Islands'**
  String get publicTopicIslands;

  /// No description provided for @showAll.
  ///
  /// In en, this message translates to:
  /// **'Show all'**
  String get showAll;

  /// No description provided for @showLess.
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get showLess;

  /// No description provided for @noPublicTopicsAvailable.
  ///
  /// In en, this message translates to:
  /// **'No public topics available'**
  String get noPublicTopicsAvailable;

  /// No description provided for @yourTopicsEmptyDescription.
  ///
  /// In en, this message translates to:
  /// **'These are your owned topics: created, shared with you, and followed by you. They show up in dictionary and lessons.'**
  String get yourTopicsEmptyDescription;

  /// No description provided for @emptyLabel.
  ///
  /// In en, this message translates to:
  /// **'Empty'**
  String get emptyLabel;

  /// No description provided for @howToUseDictionary.
  ///
  /// In en, this message translates to:
  /// **'How to use the Dictionary'**
  String get howToUseDictionary;

  /// No description provided for @conceptCardNotFound.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t find this card'**
  String get conceptCardNotFound;

  /// No description provided for @conceptCardDeletedHint.
  ///
  /// In en, this message translates to:
  /// **'It may have been deleted.'**
  String get conceptCardDeletedHint;

  /// No description provided for @conceptNotFound.
  ///
  /// In en, this message translates to:
  /// **'Concept not found'**
  String get conceptNotFound;

  /// No description provided for @conceptCardBeingUpdated.
  ///
  /// In en, this message translates to:
  /// **'Card is being updated…'**
  String get conceptCardBeingUpdated;

  /// No description provided for @conceptDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete Concept'**
  String get conceptDeleteTitle;

  /// No description provided for @conceptDeleteMessage.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete this concept? This will delete all lemmas and the related concept.'**
  String get conceptDeleteMessage;

  /// No description provided for @saveButton.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get saveButton;

  /// No description provided for @cancelButton.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancelButton;

  /// No description provided for @editButton.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get editButton;

  /// No description provided for @deleteButton.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get deleteButton;

  /// No description provided for @imageUploadSuccess.
  ///
  /// In en, this message translates to:
  /// **'Image uploaded successfully'**
  String get imageUploadSuccess;

  /// No description provided for @imageUploadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to upload image'**
  String get imageUploadFailed;

  /// No description provided for @imagePickError.
  ///
  /// In en, this message translates to:
  /// **'Error picking/uploading image'**
  String get imagePickError;

  /// No description provided for @copiedToClipboard.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get copiedToClipboard;

  /// No description provided for @createTopicIslandTitle.
  ///
  /// In en, this message translates to:
  /// **'Create Topic Island'**
  String get createTopicIslandTitle;

  /// No description provided for @editTopicIslandTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Topic Island'**
  String get editTopicIslandTitle;

  /// No description provided for @topicTitleLabel.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get topicTitleLabel;

  /// No description provided for @topicTitleHint.
  ///
  /// In en, this message translates to:
  /// **'Enter topic title'**
  String get topicTitleHint;

  /// No description provided for @topicIconLabel.
  ///
  /// In en, this message translates to:
  /// **'Icon'**
  String get topicIconLabel;

  /// No description provided for @topicIconHint.
  ///
  /// In en, this message translates to:
  /// **'Enter a single emoji'**
  String get topicIconHint;

  /// No description provided for @topicDescriptionLabel.
  ///
  /// In en, this message translates to:
  /// **'Description (optional)'**
  String get topicDescriptionLabel;

  /// No description provided for @topicDescriptionHint.
  ///
  /// In en, this message translates to:
  /// **'Enter topic description'**
  String get topicDescriptionHint;

  /// No description provided for @visibilityLabel.
  ///
  /// In en, this message translates to:
  /// **'Visibility'**
  String get visibilityLabel;

  /// No description provided for @privateLabel.
  ///
  /// In en, this message translates to:
  /// **'Private'**
  String get privateLabel;

  /// No description provided for @publicLabel.
  ///
  /// In en, this message translates to:
  /// **'Public'**
  String get publicLabel;

  /// No description provided for @createButton.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get createButton;

  /// No description provided for @pleaseEnterTitle.
  ///
  /// In en, this message translates to:
  /// **'Please enter a title'**
  String get pleaseEnterTitle;

  /// No description provided for @topicCreatedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Topic created successfully!'**
  String get topicCreatedSuccess;

  /// No description provided for @topicCreateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to create topic'**
  String get topicCreateFailed;

  /// No description provided for @pleaseLogInToCreateTopics.
  ///
  /// In en, this message translates to:
  /// **'Please log in to create topics'**
  String get pleaseLogInToCreateTopics;

  /// No description provided for @deleteTopicButton.
  ///
  /// In en, this message translates to:
  /// **'Delete Topic'**
  String get deleteTopicButton;

  /// No description provided for @deleteTopicConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete Topic'**
  String get deleteTopicConfirmTitle;

  /// No description provided for @deleteTopicConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete this topic? This action cannot be undone.'**
  String get deleteTopicConfirmMessage;

  /// No description provided for @topicDeletedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Topic deleted successfully'**
  String get topicDeletedSuccess;

  /// No description provided for @topicDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to delete topic'**
  String get topicDeleteFailed;

  /// No description provided for @topicUpdatedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Topic updated'**
  String get topicUpdatedSuccess;

  /// No description provided for @topicUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to update topic'**
  String get topicUpdateFailed;

  /// No description provided for @makeTopicPublicTitle.
  ///
  /// In en, this message translates to:
  /// **'Make topic public?'**
  String get makeTopicPublicTitle;

  /// No description provided for @makeTopicPublicMessage.
  ///
  /// In en, this message translates to:
  /// **'This topic is shared with {count} user(s). Making it public will remove all sharing. Continue?'**
  String makeTopicPublicMessage(Object count);

  /// No description provided for @makeTopicPrivateTitle.
  ///
  /// In en, this message translates to:
  /// **'Make topic private?'**
  String get makeTopicPrivateTitle;

  /// No description provided for @makeTopicPrivateMessage.
  ///
  /// In en, this message translates to:
  /// **'This topic has {count} follower(s). Making it private will remove all followers. Continue?'**
  String makeTopicPrivateMessage(Object count);

  /// No description provided for @continueButton.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueButton;

  /// No description provided for @translationDeletedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Translation deleted successfully'**
  String get translationDeletedSuccess;

  /// No description provided for @translationDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to delete translation'**
  String get translationDeleteFailed;

  /// No description provided for @pleaseLogInToViewTopic.
  ///
  /// In en, this message translates to:
  /// **'Please log in to view topic details'**
  String get pleaseLogInToViewTopic;

  /// No description provided for @couldNotLoadTopic.
  ///
  /// In en, this message translates to:
  /// **'Could not load topic'**
  String get couldNotLoadTopic;

  /// No description provided for @shareTopicTooltip.
  ///
  /// In en, this message translates to:
  /// **'Share topic'**
  String get shareTopicTooltip;

  /// No description provided for @topicSettingsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Topic settings'**
  String get topicSettingsTooltip;

  /// No description provided for @unfollowLabel.
  ///
  /// In en, this message translates to:
  /// **'Unfollow'**
  String get unfollowLabel;

  /// No description provided for @followLabel.
  ///
  /// In en, this message translates to:
  /// **'Follow'**
  String get followLabel;

  /// No description provided for @errorLoadingItems.
  ///
  /// In en, this message translates to:
  /// **'Error loading items'**
  String get errorLoadingItems;

  /// No description provided for @noItemsInTopic.
  ///
  /// In en, this message translates to:
  /// **'No items in this topic'**
  String get noItemsInTopic;

  /// No description provided for @addPhrasesToTopicHint.
  ///
  /// In en, this message translates to:
  /// **'Add phrases to this topic to see them here'**
  String get addPhrasesToTopicHint;

  /// No description provided for @followUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to update follow state'**
  String get followUpdateFailed;

  /// No description provided for @editConceptTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Concept'**
  String get editConceptTitle;

  /// No description provided for @editConceptCaptionHint.
  ///
  /// In en, this message translates to:
  /// **'Enter concept phrase'**
  String get editConceptCaptionHint;

  /// No description provided for @editConceptDescriptionHint.
  ///
  /// In en, this message translates to:
  /// **'Enter concept description'**
  String get editConceptDescriptionHint;

  /// No description provided for @photoDateAndTimeLabel.
  ///
  /// In en, this message translates to:
  /// **'Photo date & time'**
  String get photoDateAndTimeLabel;

  /// No description provided for @setPhotoDateAndTime.
  ///
  /// In en, this message translates to:
  /// **'Set photo date & time'**
  String get setPhotoDateAndTime;

  /// No description provided for @clearTooltip.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clearTooltip;

  /// No description provided for @checkingQuota.
  ///
  /// In en, this message translates to:
  /// **'Checking quota…'**
  String get checkingQuota;

  /// No description provided for @editQuotaExceededMessage.
  ///
  /// In en, this message translates to:
  /// **'You have no cards left today. Changing the phrase would generate new lemmas but your daily limit is reached. Try again tomorrow.'**
  String get editQuotaExceededMessage;

  /// No description provided for @editQuotaInfoWithLimit.
  ///
  /// In en, this message translates to:
  /// **'Proceeding with this edit will generate new lemmas and use 1 of your daily limit. You have {remaining} of {limit} left today.'**
  String editQuotaInfoWithLimit(Object remaining, Object limit);

  /// No description provided for @editQuotaInfoNoLimit.
  ///
  /// In en, this message translates to:
  /// **'Proceeding with this edit will generate new lemmas and use 1 of your daily limit. You have {remaining} left today.'**
  String editQuotaInfoNoLimit(Object remaining);

  /// No description provided for @shareTopicIslandTitle.
  ///
  /// In en, this message translates to:
  /// **'Share Topic Island'**
  String get shareTopicIslandTitle;

  /// No description provided for @sharedWith.
  ///
  /// In en, this message translates to:
  /// **'Shared with'**
  String get sharedWith;

  /// No description provided for @notSharedWithAnyone.
  ///
  /// In en, this message translates to:
  /// **'Not shared with anyone yet.'**
  String get notSharedWithAnyone;

  /// No description provided for @shareWith.
  ///
  /// In en, this message translates to:
  /// **'Share with'**
  String get shareWith;

  /// No description provided for @searchByNameOrUsername.
  ///
  /// In en, this message translates to:
  /// **'Search by name or username'**
  String get searchByNameOrUsername;

  /// No description provided for @removeAccessTooltip.
  ///
  /// In en, this message translates to:
  /// **'Remove access'**
  String get removeAccessTooltip;

  /// No description provided for @shareTooltip.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get shareTooltip;

  /// No description provided for @noOtherUsersToShareWith.
  ///
  /// In en, this message translates to:
  /// **'No other users to share with.'**
  String get noOtherUsersToShareWith;

  /// No description provided for @noUsersMatchSearch.
  ///
  /// In en, this message translates to:
  /// **'No users match your search.'**
  String get noUsersMatchSearch;

  /// No description provided for @accessRemovedFor.
  ///
  /// In en, this message translates to:
  /// **'Access removed for {name}'**
  String accessRemovedFor(Object name);

  /// No description provided for @failedToUnshare.
  ///
  /// In en, this message translates to:
  /// **'Failed to unshare'**
  String get failedToUnshare;

  /// No description provided for @sharedWithUser.
  ///
  /// In en, this message translates to:
  /// **'Shared with {username}'**
  String sharedWithUser(Object username);

  /// No description provided for @failedToShare.
  ///
  /// In en, this message translates to:
  /// **'Failed to share'**
  String get failedToShare;

  /// No description provided for @filtersTitle.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get filtersTitle;

  /// No description provided for @searchSectionLabel.
  ///
  /// In en, this message translates to:
  /// **'SEARCH'**
  String get searchSectionLabel;

  /// No description provided for @searchHint.
  ///
  /// In en, this message translates to:
  /// **'Search...'**
  String get searchHint;

  /// No description provided for @topicsSectionLabel.
  ///
  /// In en, this message translates to:
  /// **'TOPICS'**
  String get topicsSectionLabel;

  /// No description provided for @noTopicsAvailable.
  ///
  /// In en, this message translates to:
  /// **'No topics available'**
  String get noTopicsAvailable;

  /// No description provided for @statusSectionLabel.
  ///
  /// In en, this message translates to:
  /// **'STATUS'**
  String get statusSectionLabel;

  /// No description provided for @filterStatusNew.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get filterStatusNew;

  /// No description provided for @filterStatusLearning.
  ///
  /// In en, this message translates to:
  /// **'Learning'**
  String get filterStatusLearning;

  /// No description provided for @filterStatusGraduated.
  ///
  /// In en, this message translates to:
  /// **'Graduated'**
  String get filterStatusGraduated;

  /// No description provided for @filterStatusDue.
  ///
  /// In en, this message translates to:
  /// **'Due'**
  String get filterStatusDue;

  /// No description provided for @allOn.
  ///
  /// In en, this message translates to:
  /// **'All On'**
  String get allOn;

  /// No description provided for @allOff.
  ///
  /// In en, this message translates to:
  /// **'All Off'**
  String get allOff;

  /// No description provided for @rankingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Rankings'**
  String get rankingsTitle;

  /// No description provided for @leaderboardCreated.
  ///
  /// In en, this message translates to:
  /// **'Created'**
  String get leaderboardCreated;

  /// No description provided for @leaderboardLearning.
  ///
  /// In en, this message translates to:
  /// **'Learning'**
  String get leaderboardLearning;

  /// No description provided for @leaderboardGraduated.
  ///
  /// In en, this message translates to:
  /// **'Graduated'**
  String get leaderboardGraduated;

  /// No description provided for @leaderboardWords.
  ///
  /// In en, this message translates to:
  /// **'Words'**
  String get leaderboardWords;

  /// No description provided for @languageLearnersTitle.
  ///
  /// In en, this message translates to:
  /// **'Language Learners'**
  String get languageLearnersTitle;

  /// No description provided for @countLabelCards.
  ///
  /// In en, this message translates to:
  /// **'cards'**
  String get countLabelCards;

  /// No description provided for @countLabelWords.
  ///
  /// In en, this message translates to:
  /// **'words'**
  String get countLabelWords;

  /// No description provided for @errorLoadingLeaderboards.
  ///
  /// In en, this message translates to:
  /// **'Error loading leaderboards'**
  String get errorLoadingLeaderboards;

  /// No description provided for @unknownError.
  ///
  /// In en, this message translates to:
  /// **'Unknown error'**
  String get unknownError;

  /// No description provided for @leaderboardLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load leaderboard'**
  String get leaderboardLoadFailed;

  /// No description provided for @pleaseLogInToViewProfiles.
  ///
  /// In en, this message translates to:
  /// **'Please log in to view user profiles'**
  String get pleaseLogInToViewProfiles;

  /// No description provided for @filterTooltip.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get filterTooltip;

  /// No description provided for @timeFrameThisWeek.
  ///
  /// In en, this message translates to:
  /// **'This Week'**
  String get timeFrameThisWeek;

  /// No description provided for @timeFrameThisMonth.
  ///
  /// In en, this message translates to:
  /// **'This Month'**
  String get timeFrameThisMonth;

  /// No description provided for @timeFrameAllTime.
  ///
  /// In en, this message translates to:
  /// **'All Time'**
  String get timeFrameAllTime;

  /// No description provided for @noNotificationsYet.
  ///
  /// In en, this message translates to:
  /// **'No notifications yet'**
  String get noNotificationsYet;

  /// No description provided for @notificationFollowedTopic.
  ///
  /// In en, this message translates to:
  /// **'{username} followed your topic \"{topicName}\"'**
  String notificationFollowedTopic(Object username, Object topicName);

  /// No description provided for @notificationSharedTopic.
  ///
  /// In en, this message translates to:
  /// **'{username} shared \"{topicName}\" with you'**
  String notificationSharedTopic(Object username, Object topicName);

  /// No description provided for @tapToOpenTopic.
  ///
  /// In en, this message translates to:
  /// **'Tap to open topic'**
  String get tapToOpenTopic;

  /// No description provided for @tapToOpenCard.
  ///
  /// In en, this message translates to:
  /// **'Tap to open card'**
  String get tapToOpenCard;

  /// No description provided for @tapToGoToDictionary.
  ///
  /// In en, this message translates to:
  /// **'Tap to go to Dictionary'**
  String get tapToGoToDictionary;

  /// No description provided for @notificationCardReady.
  ///
  /// In en, this message translates to:
  /// **'Card ready'**
  String get notificationCardReady;

  /// No description provided for @notificationCardUpdated.
  ///
  /// In en, this message translates to:
  /// **'Card updated'**
  String get notificationCardUpdated;

  /// No description provided for @notificationLemmaDone.
  ///
  /// In en, this message translates to:
  /// **'Card generation done'**
  String get notificationLemmaDone;

  /// No description provided for @lemmaGeneratedWithRemaining.
  ///
  /// In en, this message translates to:
  /// **'Generated {count} card(s). {remaining} cards left today.'**
  String lemmaGeneratedWithRemaining(Object count, Object remaining);

  /// No description provided for @visibilitySortLabel.
  ///
  /// In en, this message translates to:
  /// **'SORT'**
  String get visibilitySortLabel;

  /// No description provided for @visibilityLanguageLabel.
  ///
  /// In en, this message translates to:
  /// **'LANGUAGE'**
  String get visibilityLanguageLabel;

  /// No description provided for @visibilityDisplayLabel.
  ///
  /// In en, this message translates to:
  /// **'DISPLAY'**
  String get visibilityDisplayLabel;

  /// No description provided for @noLanguagesAvailable.
  ///
  /// In en, this message translates to:
  /// **'No languages available'**
  String get noLanguagesAvailable;

  /// No description provided for @displayConceptInfo.
  ///
  /// In en, this message translates to:
  /// **'Concept info'**
  String get displayConceptInfo;

  /// No description provided for @displayExtraInfo.
  ///
  /// In en, this message translates to:
  /// **'Extra info'**
  String get displayExtraInfo;

  /// No description provided for @displayDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get displayDescription;

  /// No description provided for @createCardCreatedInSingle.
  ///
  /// In en, this message translates to:
  /// **'This card will be created in {language}.\nUpdate your languages in Profile > Settings.'**
  String createCardCreatedInSingle(Object language);

  /// No description provided for @createCardCreatedInMultiple.
  ///
  /// In en, this message translates to:
  /// **'This card will be created in {languages}.\nUpdate your languages in Profile > Settings.'**
  String createCardCreatedInMultiple(Object languages);

  /// No description provided for @notifyWhenCardReady.
  ///
  /// In en, this message translates to:
  /// **'You\'ll be notified when your card is ready.'**
  String get notifyWhenCardReady;

  /// No description provided for @cardAvailableInDictionarySoon.
  ///
  /// In en, this message translates to:
  /// **'Your card will be available in the dictionary soon.'**
  String get cardAvailableInDictionarySoon;

  /// No description provided for @createCardsRemainingToday.
  ///
  /// In en, this message translates to:
  /// **'You can create {count} more cards today.'**
  String createCardsRemainingToday(Object count);

  /// No description provided for @failedToCreateConcept.
  ///
  /// In en, this message translates to:
  /// **'Failed to create concept'**
  String get failedToCreateConcept;

  /// No description provided for @conceptDeletedSuccessfully.
  ///
  /// In en, this message translates to:
  /// **'Concept deleted successfully'**
  String get conceptDeletedSuccessfully;

  /// No description provided for @failedToDeleteConcept.
  ///
  /// In en, this message translates to:
  /// **'Failed to delete concept: {error}'**
  String failedToDeleteConcept(Object error);

  /// No description provided for @notifiedWhenCardUpdated.
  ///
  /// In en, this message translates to:
  /// **'You\'ll be notified when the card is updated.'**
  String get notifiedWhenCardUpdated;

  /// No description provided for @changesSaved.
  ///
  /// In en, this message translates to:
  /// **'Changes saved.'**
  String get changesSaved;

  /// No description provided for @conceptSingular.
  ///
  /// In en, this message translates to:
  /// **'concept'**
  String get conceptSingular;

  /// No description provided for @conceptPlural.
  ///
  /// In en, this message translates to:
  /// **'concepts'**
  String get conceptPlural;

  /// No description provided for @filteredLabel.
  ///
  /// In en, this message translates to:
  /// **'filtered'**
  String get filteredLabel;

  /// No description provided for @exportFlashcardsTitle.
  ///
  /// In en, this message translates to:
  /// **'Export Flashcards'**
  String get exportFlashcardsTitle;

  /// No description provided for @setNativeAndLearningLanguageToExport.
  ///
  /// In en, this message translates to:
  /// **'Set your native and learning language in Profile to export.'**
  String get setNativeAndLearningLanguageToExport;

  /// No description provided for @noConceptsToExport.
  ///
  /// In en, this message translates to:
  /// **'No concepts found to export with current filters'**
  String get noConceptsToExport;

  /// No description provided for @exporting.
  ///
  /// In en, this message translates to:
  /// **'Exporting…'**
  String get exporting;

  /// No description provided for @flashcardsExportedSuccessfully.
  ///
  /// In en, this message translates to:
  /// **'Flashcards exported successfully'**
  String get flashcardsExportedSuccessfully;

  /// No description provided for @failedToExportFlashcards.
  ///
  /// In en, this message translates to:
  /// **'Failed to export flashcards'**
  String get failedToExportFlashcards;

  /// No description provided for @exportError.
  ///
  /// In en, this message translates to:
  /// **'Error: {error}'**
  String exportError(Object error);

  /// No description provided for @exportWhatWillBeExported.
  ///
  /// In en, this message translates to:
  /// **'What will be exported?'**
  String get exportWhatWillBeExported;

  /// No description provided for @exportDescription.
  ///
  /// In en, this message translates to:
  /// **'Concepts matching your current filters will be exported as A7 cards. Native language on front, learning language on back.'**
  String get exportDescription;

  /// No description provided for @exportFrontLabel.
  ///
  /// In en, this message translates to:
  /// **'Front:'**
  String get exportFrontLabel;

  /// No description provided for @exportBackLabel.
  ///
  /// In en, this message translates to:
  /// **'Back:'**
  String get exportBackLabel;

  /// No description provided for @exportButton.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get exportButton;

  /// No description provided for @generateWithAITitle.
  ///
  /// In en, this message translates to:
  /// **'Generate with AI'**
  String get generateWithAITitle;

  /// No description provided for @generationRequestedForCards.
  ///
  /// In en, this message translates to:
  /// **'Generation requested for {count} card(s)'**
  String generationRequestedForCards(Object count);

  /// No description provided for @generateOnlyOwnCardsHint.
  ///
  /// In en, this message translates to:
  /// **'Only your own cards with current filters are considered'**
  String get generateOnlyOwnCardsHint;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get loading;

  /// No description provided for @generateLemmasButton.
  ///
  /// In en, this message translates to:
  /// **'Generate Lemmas'**
  String get generateLemmasButton;

  /// No description provided for @generateStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting…'**
  String get generateStarting;

  /// No description provided for @cardsLeftForGenerationToday.
  ///
  /// In en, this message translates to:
  /// **'You have {count} card(s) left for generation today'**
  String cardsLeftForGenerationToday(Object count);

  /// No description provided for @generateError.
  ///
  /// In en, this message translates to:
  /// **'Error: {error}'**
  String generateError(Object error);

  /// No description provided for @signIn.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get signIn;

  /// No description provided for @signUp.
  ///
  /// In en, this message translates to:
  /// **'Sign Up'**
  String get signUp;

  /// No description provided for @usernameOrEmail.
  ///
  /// In en, this message translates to:
  /// **'Username or Email'**
  String get usernameOrEmail;

  /// No description provided for @usernameOrEmailHint.
  ///
  /// In en, this message translates to:
  /// **'Enter your username or email'**
  String get usernameOrEmailHint;

  /// No description provided for @passwordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get passwordLabel;

  /// No description provided for @passwordHint.
  ///
  /// In en, this message translates to:
  /// **'Enter your password'**
  String get passwordHint;

  /// No description provided for @welcomeBack.
  ///
  /// In en, this message translates to:
  /// **'Welcome back'**
  String get welcomeBack;

  /// No description provided for @orContinueWith.
  ///
  /// In en, this message translates to:
  /// **'or continue with'**
  String get orContinueWith;

  /// No description provided for @selectNativeAndLearningLanguage.
  ///
  /// In en, this message translates to:
  /// **'Please select native and learning language'**
  String get selectNativeAndLearningLanguage;

  /// No description provided for @createAnAccount.
  ///
  /// In en, this message translates to:
  /// **'Create an account'**
  String get createAnAccount;

  /// No description provided for @usernameLabel.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get usernameLabel;

  /// No description provided for @chooseUsername.
  ///
  /// In en, this message translates to:
  /// **'Choose a username'**
  String get chooseUsername;

  /// No description provided for @emailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get emailLabel;

  /// No description provided for @enterEmail.
  ///
  /// In en, this message translates to:
  /// **'Enter your email address'**
  String get enterEmail;

  /// No description provided for @passwordCreateHint.
  ///
  /// In en, this message translates to:
  /// **'Create a password (min 6 characters)'**
  String get passwordCreateHint;

  /// No description provided for @createAccountButton.
  ///
  /// In en, this message translates to:
  /// **'Create Account'**
  String get createAccountButton;

  /// No description provided for @selectNativeLanguage.
  ///
  /// In en, this message translates to:
  /// **'Select native language'**
  String get selectNativeLanguage;

  /// No description provided for @selectLearningLanguage.
  ///
  /// In en, this message translates to:
  /// **'Select learning language'**
  String get selectLearningLanguage;

  /// No description provided for @debugQuickLogin.
  ///
  /// In en, this message translates to:
  /// **'Debug: Quick Login'**
  String get debugQuickLogin;

  /// No description provided for @pleaseFillAllFields.
  ///
  /// In en, this message translates to:
  /// **'Please fill in all fields'**
  String get pleaseFillAllFields;

  /// No description provided for @passwordMin6Characters.
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 6 characters'**
  String get passwordMin6Characters;

  /// No description provided for @pleaseSelectNativeLanguage.
  ///
  /// In en, this message translates to:
  /// **'Please select a native language'**
  String get pleaseSelectNativeLanguage;

  /// No description provided for @createPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'Create a password'**
  String get createPasswordHint;

  /// No description provided for @accountTab.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get accountTab;

  /// No description provided for @subscriptionStatus.
  ///
  /// In en, this message translates to:
  /// **'Subscription Status'**
  String get subscriptionStatus;

  /// No description provided for @free.
  ///
  /// In en, this message translates to:
  /// **'Free'**
  String get free;

  /// No description provided for @subscribed.
  ///
  /// In en, this message translates to:
  /// **'Subscribed'**
  String get subscribed;

  /// No description provided for @cardsTodayQuota.
  ///
  /// In en, this message translates to:
  /// **'You can still create {remaining} out of {limit} cards today.'**
  String cardsTodayQuota(Object remaining, Object limit);

  /// No description provided for @cardsPerDayLimit.
  ///
  /// In en, this message translates to:
  /// **'Up to {count} cards per day.'**
  String cardsPerDayLimit(Object count);

  /// No description provided for @emailAndPassword.
  ///
  /// In en, this message translates to:
  /// **'E-mail and password'**
  String get emailAndPassword;

  /// No description provided for @currentPassword.
  ///
  /// In en, this message translates to:
  /// **'Current Password'**
  String get currentPassword;

  /// No description provided for @newPassword.
  ///
  /// In en, this message translates to:
  /// **'New Password'**
  String get newPassword;

  /// No description provided for @confirmNewPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm New Password'**
  String get confirmNewPassword;

  /// No description provided for @emailRequired.
  ///
  /// In en, this message translates to:
  /// **'Email is required'**
  String get emailRequired;

  /// No description provided for @validEmail.
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid email'**
  String get validEmail;

  /// No description provided for @passwordsDoNotMatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get passwordsDoNotMatch;

  /// No description provided for @signInMethods.
  ///
  /// In en, this message translates to:
  /// **'Sign-in methods'**
  String get signInMethods;

  /// No description provided for @linked.
  ///
  /// In en, this message translates to:
  /// **'Linked'**
  String get linked;

  /// No description provided for @link.
  ///
  /// In en, this message translates to:
  /// **'Link'**
  String get link;

  /// No description provided for @unlink.
  ///
  /// In en, this message translates to:
  /// **'Unlink'**
  String get unlink;

  /// No description provided for @googleAccountLinked.
  ///
  /// In en, this message translates to:
  /// **'Google account linked'**
  String get googleAccountLinked;

  /// No description provided for @appleAccountLinked.
  ///
  /// In en, this message translates to:
  /// **'Apple account linked'**
  String get appleAccountLinked;

  /// No description provided for @failedToLink.
  ///
  /// In en, this message translates to:
  /// **'Failed to link'**
  String get failedToLink;

  /// No description provided for @unlinkAccountTitle.
  ///
  /// In en, this message translates to:
  /// **'Unlink account'**
  String get unlinkAccountTitle;

  /// No description provided for @unlinkAccountMessage.
  ///
  /// In en, this message translates to:
  /// **'Remove {provider} as a sign-in method? You will need at least one method to sign in.'**
  String unlinkAccountMessage(Object provider);

  /// No description provided for @unlinked.
  ///
  /// In en, this message translates to:
  /// **'Unlinked'**
  String get unlinked;

  /// No description provided for @cannotUnlink.
  ///
  /// In en, this message translates to:
  /// **'Cannot unlink'**
  String get cannotUnlink;

  /// No description provided for @currentPasswordRequired.
  ///
  /// In en, this message translates to:
  /// **'Current password is required to change password'**
  String get currentPasswordRequired;

  /// No description provided for @pleaseWaitUsernameCheck.
  ///
  /// In en, this message translates to:
  /// **'Please wait for username availability check'**
  String get pleaseWaitUsernameCheck;

  /// No description provided for @failedToUpdateProfile.
  ///
  /// In en, this message translates to:
  /// **'Failed to update profile'**
  String get failedToUpdateProfile;

  /// No description provided for @failedToUpdateLanguages.
  ///
  /// In en, this message translates to:
  /// **'Failed to update languages'**
  String get failedToUpdateLanguages;

  /// No description provided for @usernameRequired.
  ///
  /// In en, this message translates to:
  /// **'Username is required'**
  String get usernameRequired;

  /// No description provided for @usernameMin3.
  ///
  /// In en, this message translates to:
  /// **'Username must be at least 3 characters'**
  String get usernameMin3;

  /// No description provided for @usernameMax50.
  ///
  /// In en, this message translates to:
  /// **'Username must be at most 50 characters'**
  String get usernameMax50;

  /// No description provided for @usernameNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Username is not available'**
  String get usernameNotAvailable;

  /// No description provided for @fullNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Full Name'**
  String get fullNameLabel;

  /// No description provided for @darkTheme.
  ///
  /// In en, this message translates to:
  /// **'Dark Theme'**
  String get darkTheme;

  /// No description provided for @accountError.
  ///
  /// In en, this message translates to:
  /// **'Error: {error}'**
  String accountError(Object error);

  /// No description provided for @errorCheckingUsername.
  ///
  /// In en, this message translates to:
  /// **'Error checking username'**
  String get errorCheckingUsername;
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
