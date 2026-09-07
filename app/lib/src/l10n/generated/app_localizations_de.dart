// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String aboutAfterInterval(Object interval) {
    return 'Nach $interval';
  }

  @override
  String aboutBinLabel(Object number) {
    return 'Kasten $number';
  }

  @override
  String get aboutClose => 'Schließen';

  @override
  String get aboutCreateDrawerDescription =>
      'Hier erstellen Sie Ihre Karten.\n\nWählen Sie ein beliebiges Bild aus Ihrer Galerie aus und fügen Sie eine Beschriftung in einer beliebigen Sprache Ihrer Wahl hinzu. Wir empfehlen, mit kurzen Sätzen zu beginnen und nach und nach neue Vokabeln einzuführen. Es sind kaum Grenzen gesetzt, also lassen Sie Ihrer Kreativität freien Lauf.\n\nKarten können mit Themensätzen, optionalem Kontext (für genauere Übersetzungen) und einer optionalen Quelle (z. B. Autor, angezeigt auf der Karte) angereichert werden.\n\nSobald Sie fertig sind, klicken Sie auf die Schaltfläche „Erstellen“ und Ihre Karte wird in wenigen Sekunden generiert. Gehen Sie zu „Karten“, um es zu sehen.';

  @override
  String get aboutDictionaryDrawerIntro =>
      'Hier können Sie Ihre Karten durchsuchen und verwalten.\n\nHier finden Sie Karten, die Sie selbst erstellt haben, Karten in Ihren eigenen Themendecks und Karten aus Community-Decks, denen Sie folgen. Tippen Sie auf eine beliebige Karte, um sie näher anzuzeigen, und bearbeiten oder löschen Sie sie dann bei Bedarf.\n\nStandardmäßig werden Karten in Ihren Mutter- und Lernsprachen aus Ihren Einstellungen angezeigt. Tippen Sie auf das Lautsprechersymbol, um die Aussprache anzuhören. Sie können auch IPA-Symbole (International Phonetic Alphabet) und optionale Beschreibungen für zusätzlichen Kontext anzeigen.\n\nUnten rechts finden Sie bis zu 3 Schaltflächen.';

  @override
  String get aboutDictionaryDrawerFilterButton => 'Schaltfläche „Filtern“.';

  @override
  String get aboutDictionaryDrawerFilterButtonBody =>
      'Hiermit können Sie steuern, welche Karten sichtbar sind und welche Teile oder Sprachen pro Karte angezeigt werden. Hier werden auch Themendecks verwaltet: Fügen Sie Ihre eigenen Inseln hinzu, folgen Sie öffentlichen und teilen Sie Ihre Inseln mit anderen.';

  @override
  String get aboutDictionaryDrawerModeButton => 'Schaltfläche „Lernen/Testen“.';

  @override
  String get aboutDictionaryDrawerModeButtonBody =>
      'Ändert die Anordnung der Kartenvorderseiten. Im Lernmodus wird auf der Vorderseite Ihre Lernsprache ausführlich und auf der Rückseite Ihre Muttersprache mit Grammatikaufschlüsselung angezeigt. Im Testmodus wird auf der Vorderseite nur die muttersprachliche Phrase angezeigt (wie bei einer physischen Karteikarte) und auf der Rückseite die vollständige Übersetzung – Sie können also vor dem Umblättern einen Selbsttest durchführen.';

  @override
  String get aboutDictionaryDrawerExportButton => 'Schaltfläche „Exportieren“.';

  @override
  String get aboutDictionaryDrawerExportButtonBody =>
      'Ermöglicht Ihnen den Export der sichtbaren – entsprechend Ihren Filtereinstellungen – Karten in ein gestaltetes PDF im A7-Format, das zum Drucken auf einem physischen Kartendeck geeignet ist.';

  @override
  String get aboutEffectiveLearningMethod => 'Effektive Lernmethode';

  @override
  String get aboutEffectiveLearningMethodBody =>
      'Wie im nächsten Teil über die Wissenschaft hinter dem Spracherwerb erläutert, sollen unsere Übungen Ihnen dabei helfen, Wörter und Phrasen zu behalten, wobei der Schwerpunkt auf der Aussprache und der persönlichen Verbindung liegt. Das menschliche Gehirn kann viel behalten – dieses Potenzial wollen wir nutzen.';

  @override
  String get aboutFunFactor => 'Spaßfaktor';

  @override
  String get aboutFunFactorBody =>
      'Durch die Verwendung eigener Bilder und Sätze wird das Lernen viel spannender. Viele Menschen haben Hunderte von Fotos auf ihren Handys, die selten das Licht der Welt erblicken. Talivo nutzt sie sinnvoll. Betrachten Sie es als Ihren eigenen Stapel persönlicher Speicherkarten. Ein Fotoalbum, das Ihnen beim Aufbau relevanter Vokabeln hilft.';

  @override
  String get aboutGuideDrawerDescription =>
      'Course ist ein CEFR-Pfad mit kurzen Artikeln zu Aussprache, Schrift, Grammatik, Bedeutung und Sprachgebrauch. Schließen Sie ein Niveau ab, um das nächste freizuschalten. Öffnen Sie jederzeit den Katalog, um nach Thema oder CEFR zu stöbern.';

  @override
  String get aboutHowItWorks => 'Wie es funktioniert';

  @override
  String get aboutHowItWorksBullets =>
      '• Neu gelernte Karten beginnen in Fach 1\n• Richtige Karten werden in das nächste Fach verschoben\n• Falsche Karten werden um 2 Fächer nach unten (oder Fach 1) verschoben.\n• Beim Erreichen von Fach 8 wird die Karte abgelegt\n• Karten in höheren Fächern werden seltener überprüft';

  @override
  String get aboutIntroduction => 'Einführung';

  @override
  String get aboutIpaMoreInfo => 'Weitere Informationen';

  @override
  String get aboutIpaTitle => 'Internationales Phonetisches Alphabet (IPA)';

  @override
  String get aboutIpaWhatIs =>
      'Das Internationale Phonetische Alphabet (IPA) ist ein standardisiertes System der phonetischen Notation: ein Symbol pro eindeutigem Laut. Es wird von der International Phonetic Association gepflegt und weltweit zum Transkribieren der Laute jeder Sprache verwendet. Das Erlernen von IPA bietet Ihnen eine präzise und eindeutige Möglichkeit, die Aussprache zu lesen und zu produzieren.';

  @override
  String get aboutIpaWhyEssential =>
      'Beim Spracherwerb ist IPA unerlässlich, da es Ihnen ein konsistentes Ziel für die Aussprache über Akzente und Sprachen hinweg bietet, die Lücke zwischen Rechtschreibung und Klang schließt (insbesondere bei unregelmäßigen Orthographien), Selbstkorrektur und Hörübungen unterstützt und sich an einem Ansatz orientiert, bei dem die Aussprache an erster Stelle steht – wie der, den Talivo auf jeder Karte verwendet.';

  @override
  String get aboutLearnIntro =>
      'Hier lernen Sie Ihre Karten mit all ihren Vokabeln und Sprachmerkmalen.\n\nLektionen und Rezensionen dienen dazu, Sie mit neuen Übersetzungen vertraut zu machen und diese im Langzeitgedächtnis zu behalten. Die Karten werden in sogenannte Leitner-Behälter gelegt, und das Ziel besteht darin, die Karten nach oben zu bewegen, um sie zu „graduieren“.';

  @override
  String get aboutLeitnerDescription =>
      'Das Leitner-System ist eine Lernmethode mit räumlicher Wiederholung. Die Karten werden je nachdem, wie gut Sie sie kennen, in Fächer eingeteilt. Wenn Sie richtig antworten, werden die Karten in höhere Fächer mit längeren Überprüfungszeiten verschoben. Wenn Sie falsch antworten, werden die Karten zur häufigeren Überprüfung in die unteren Fächer verschoben.';

  @override
  String get aboutMissionIntro =>
      'Wir möchten Menschen dabei helfen, auf unterhaltsame und effektive Weise eine Sprache zu lernen. So machen wir das.';

  @override
  String get aboutPersonalConnection => 'Persönliche Verbindung';

  @override
  String get aboutPersonalConnectionBody =>
      'Erstellen Sie Ihre eigenen Karteikarten. Wenn Sie Ihre eigenen Fotos und Bildunterschriften verwenden, bauen Sie stärkere Verbindungen auf und bleiben länger im Gedächtnis. Während andere Apps möglicherweise nur Wörter anzeigen, halten wir es für wichtig, diese mit Bildern, Ton und Erinnerungen anzureichern. Auch die Verwendung von Phrasen anstelle von Wörtern führt zu realen Kontexten und schafft mehr Verbindungen.';

  @override
  String get aboutProfileDrawerDescription =>
      'Hier finden Sie Ihr Profil, Bestenlisten und Kontoeinstellungen.';

  @override
  String get aboutPronunciationFirst => 'Zuerst die Aussprache';

  @override
  String get aboutPronunciationFirstBody =>
      'Um wie ein Muttersprachler zu klingen, ist es wichtig, das Lautsystem Ihrer Zielsprache zu verstehen. Aus diesem Grund sind auf jeder Karte Audioaufzeichnungen und IPA-Aussprachesymbole enthalten. Wir empfehlen außerdem dringend, Ihr Tastaturmikrofon zu verwenden, um Ihre Eingaben in den freien Lückentextübungen aufzuzeichnen.';

  @override
  String get aboutReasonOfExistence => 'Grund der Existenz';

  @override
  String get aboutReviewIntervalsBins => 'Überprüfungsintervalle (Bins 1–15)';

  @override
  String get aboutScienceBehindLanguageAcquisition =>
      'Wissenschaft hinter dem Spracherwerb';

  @override
  String get aboutScienceIntro =>
      'Talivo basiert auf 4 Prinzipien, die das Sprachenlernen effektiver machen.';

  @override
  String get aboutSpacedRepetition => 'Abstandswiederholung';

  @override
  String get aboutSpacedRepetitionBody =>
      'Bewertungen werden mit dem Leitner-System geplant, sodass Sie Karten sehen, wenn Sie sie schon vergessen. Dies stärkt die langfristige Bindung, ohne Zeit mit bereits vertrautem Material zu verschwenden. Absolvieren Sie Übungen, um Karten nach oben zu verschieben und sie zu graduieren.';

  @override
  String get aboutStructure => 'Struktur';

  @override
  String get aboutPolicies => 'Richtlinien';

  @override
  String get aboutTalivo => 'Über Talivo';

  @override
  String get aboutTimeUnitDay => 'Tag';

  @override
  String get aboutTimeUnitDays => 'Tage';

  @override
  String get aboutTimeUnitHour => 'Stunde';

  @override
  String get aboutTimeUnitHours => 'Std.';

  @override
  String get aboutTimeUnitMonth => 'Monat';

  @override
  String get aboutTimeUnitMonths => 'Monate';

  @override
  String get aboutTimeUnitWeek => 'Woche';

  @override
  String get aboutTimeUnitWeeks => 'Wochen';

  @override
  String get aboutTopicIslandsScience => 'Themendecks';

  @override
  String get aboutTopicIslandsScienceBody =>
      'Bauen Sie kleine Inseln aus Vokabeln und Phrasen rund um Themen auf, die Ihnen wichtig sind – sich selbst vorstellen, Arbeitsinteraktionen, Reiseinteraktionen, berühmte Zitate oder jedes Szenario, das Sie meistern möchten. In jedem Themendeck werden verwandte Begriffe an einem Ort aufbewahrt, sodass Sie im Kontext üben können.';

  @override
  String aboutVersionLabel(Object version) {
    return 'Version $version';
  }

  @override
  String get aboutWelcomeSubtitle =>
      'Ihr Lernbegleiter, der die Wissenschaft hinter dem Spracherwerb auf unterhaltsame, effektive und persönliche Weise anwendet.';

  @override
  String get aboutWelcomeToTalivo => 'Willkommen bei Talivo';

  @override
  String get aboutWhatIsLeitner => 'Was ist das Leitner-System?';

  @override
  String get authChooseUsername => 'Wählen Sie einen Benutzernamen';

  @override
  String get authCreateAccountButton => 'Benutzerkonto erstellen';

  @override
  String get authCreateAnAccount => 'Ein Konto erstellen';

  @override
  String get authDebugQuickLogin => 'Debug: Schnellanmeldung';

  @override
  String get authEmailLabel => 'E-Mail';

  @override
  String get authEmailRequired => 'E-Mail ist erforderlich';

  @override
  String get authEnterEmail => 'Geben Sie Ihre E-Mail-Adresse ein';

  @override
  String get authOrContinueWith => 'oder weitermachen';

  @override
  String get authPasswordCreateHint =>
      'Erstellen Sie ein Passwort (mindestens 6 Zeichen)';

  @override
  String get authPasswordHint => 'Geben Sie Ihr Passwort ein';

  @override
  String get authPasswordLabel => 'Passwort';

  @override
  String get authPasswordMin6Characters =>
      'Das Passwort muss mindestens 6 Zeichen lang sein';

  @override
  String get authPasswordsDoNotMatch => 'Passwörter stimmen nicht überein';

  @override
  String get authSelectLearningLanguage => 'Lernsprache auswählen';

  @override
  String get authSelectNativeAndLearningLanguage =>
      'Bitte wählen Sie Muttersprache und Lernsprache aus';

  @override
  String get authSelectNativeLanguage => 'Wählen Sie die Muttersprache aus';

  @override
  String get authSignIn => 'Anmelden';

  @override
  String get authSignUp => 'Melden Sie sich an';

  @override
  String get authAccountNotFoundGoToSignUp =>
      'Diese E-Mail ist nicht registriert. Bitte gehen Sie zur Registerkarte „Registrieren“, um ein Konto zu erstellen.';

  @override
  String get authGoToSignUpButton => 'Gehen Sie zu Anmelden';

  @override
  String get authEmailHint => 'Geben Sie Ihre E-Mail-Adresse ein';

  @override
  String get authForgotPassword => 'Passwort vergessen?';

  @override
  String get authForgotPasswordDialogTitle => 'Passwort zurücksetzen';

  @override
  String get authForgotPasswordDialogMessage =>
      'Geben Sie Ihre E-Mail-Adresse ein und wir senden Ihnen einen Link zum Zurücksetzen Ihres Passworts.';

  @override
  String get authSendResetLink => 'Link zum Zurücksetzen senden';

  @override
  String get authResetEmailSent =>
      'Suchen Sie in Ihren E-Mails nach einem Link zum Zurücksetzen Ihres Passworts.';

  @override
  String get authValidEmail =>
      'Bitte geben Sie eine gültige E-Mail-Adresse ein';

  @override
  String get authWelcomeBack => 'Willkommen zurück';

  @override
  String get authSessionExpired =>
      'Sitzung abgelaufen. Bitte melden Sie sich erneut an.';

  @override
  String get authDontHaveAccountHeadToSignUp =>
      'Sie haben noch kein Konto? Melden Sie sich an!';

  @override
  String get authAlreadyHaveAccountHeadToSignIn =>
      'Sie haben bereits ein Konto? Anmelden!';

  @override
  String get authLanguageOnboardingTitle => 'Ihre Sprachen';

  @override
  String get authLanguageOnboardingNativeQuestion =>
      'Was ist Ihre Muttersprache?';

  @override
  String get authLanguageOnboardingLearningQuestion =>
      'Welche Sprache möchten Sie lernen?';

  @override
  String get commonCancelButton => 'Stornieren';

  @override
  String get commonCheckingQuota => 'Kontingent wird geprüft…';

  @override
  String get commonClearTooltip => 'Klar';

  @override
  String get commonContinueButton => 'Weitermachen';

  @override
  String get commonCopiedToClipboard => 'Kopiert';

  @override
  String get commonDeleteButton => 'Löschen';

  @override
  String get commonEditButton => 'Bearbeiten';

  @override
  String get commonManageButton => 'Verwalten';

  @override
  String commonMinutesShort(Object count) {
    return '$count min';
  }

  @override
  String get commonPleaseEnterTitle => 'Bitte geben Sie einen Titel ein';

  @override
  String get commonRetry => 'Wiederholen';

  @override
  String get commonSaveButton => 'Speichern';

  @override
  String get commonSummaryCreated => 'Erstellt';

  @override
  String get commonSummaryGraduated => 'Absolvent';

  @override
  String get commonSummaryLearning => 'Lernen';

  @override
  String get commonSummaryWords => 'Worte';

  @override
  String get commonTips => 'Tipps';

  @override
  String get commonTutorialDone => 'Erledigt';

  @override
  String get commonTutorialNext => 'Nächste';

  @override
  String get commonTutorialPrevious => 'Vorherige';

  @override
  String get lemmaActionGrammarLabel => 'Mikroartikel';

  @override
  String get grammarBreakdownTitle => 'Grammatikaufschlüsselung';

  @override
  String get grammarBreakdownTooltip => 'Grammatikaufschlüsselung';

  @override
  String get grammarBreakdownSignInRequired =>
      'Melden Sie sich an, um die Aufschlüsselung der Sprachfunktionen anzuzeigen';

  @override
  String get grammarBreakdownLoadError =>
      'Die Aufschlüsselung der Sprachfunktionen konnte nicht geladen werden';

  @override
  String get grammarBreakdownPhraseLanguageMismatch =>
      'Fügen Sie eine Übersetzung in Ihre Lernsprache hinzu, damit die Erklärungen in Ihrer Muttersprache bleiben können.';

  @override
  String get grammarBreakdownDailyLimitReached =>
      'Tageslimit erreicht. Wird um Mitternacht in Ihrer Zeitzone zurückgesetzt.';

  @override
  String get grammarBreakdownAdminRegenerateSheetTitle => 'Panne regenerieren';

  @override
  String get grammarBreakdownAdminRegenerateSheetBody =>
      'Ruft eine neue Aufschlüsselung vom Server ab. Admin-Konten sind nicht durch das Tageskontingent begrenzt.';

  @override
  String get grammarBreakdownAdminRegenerateButton => 'Regenerieren';

  @override
  String get lemmaRegenerateQuotaExceeded =>
      'Heute sind keine Karten mehr übrig. Versuchen Sie es morgen noch einmal.';

  @override
  String lemmaRegenerateError(Object error) {
    return 'Karte konnte nicht neu generiert werden: $error';
  }

  @override
  String get createAdvancedLabel => 'Fortschrittlich';

  @override
  String get createAttributionHint => 'z.B. Urheber- oder Bildnachweis';

  @override
  String get createAttributionLabel => 'Quelle';

  @override
  String get createContextTooltip =>
      'Geben Sie etwas Kontext an, um genauere Übersetzungen zu erstellen. Dazu können Geschlecht, Formalität, Register usw. gehören.';

  @override
  String get createSourceTooltip =>
      'Geben Sie gegebenenfalls eine Quelle an, beispielsweise einen Autor. Dies wird auf der Karte angezeigt und ist nur dekorativ.';

  @override
  String get createCaptionHint => 'Geben Sie in einer beliebigen Sprache ein';

  @override
  String get createCaptionLabel => 'Wort oder Satz';

  @override
  String get createConceptPhraseTooltip =>
      'Geben Sie ein Wort oder einen Satz ein, um eine Karte zu erstellen. Dies kann in jeder Sprache erfolgen und wird in Ihre Lernsprache übersetzt.';

  @override
  String get createCaptionRequired =>
      'Bitte geben Sie eine Bildunterschrift ein';

  @override
  String get createLoggedOutCaption =>
      'Melden Sie sich an, um Ihre Karten zu erstellen';

  @override
  String get createLoggedOutCaptionPlaceholder =>
      'Erstellen Sie Ihre eigenen Karten';

  @override
  String get createCardButton => 'Karte erstellen';

  @override
  String get createCardTitle => 'Karten erstellen';

  @override
  String get createCardsButton => 'Erstellen Sie Karten';

  @override
  String get createDrawerIncompleteSlot =>
      '1 Karte benötigt ein Bild und/oder eine Bildunterschrift.';

  @override
  String createDrawerIncompleteSlots(Object count) {
    return '$count-Karten benötigen ein Bild und/oder eine Bildunterschrift.';
  }

  @override
  String get createGenerateCaptions => 'Bildunterschriften generieren';

  @override
  String get createGenerateButtonLabel => 'Erzeugen';

  @override
  String get createGenerateCaptionsNoImages =>
      'Es können keine Bilder ohne Bildunterschrift generiert werden.';

  @override
  String get createGenerateCaptionDialogTitle => 'Bildunterschrift generieren';

  @override
  String get createGenerateCaptionThisImageOnly => 'Nur dieses Bild';

  @override
  String get createGenerateCaptionAllWithoutCaption =>
      'Alle Bilder ohne Bildunterschrift';

  @override
  String get createGenerateCaptionAddImageFirst =>
      'Fügen Sie zuerst ein Bild hinzu.';

  @override
  String get createMaxCardsPerBatchHint =>
      'Sie können jeweils nur 20 Karten erstellen.';

  @override
  String get createConceptDeleteMessage =>
      'Möchten Sie diese Karte wirklich löschen? Dadurch werden alle zugehörigen Lernprozesse gelöscht.';

  @override
  String get createConceptDeleteTitle => 'Karte löschen';

  @override
  String get createConceptDeletedSuccessfully => 'Konzept erfolgreich gelöscht';

  @override
  String get createCreateButton => 'Erstellen';

  @override
  String get createCreateTopicIslandTitle => 'Erstellen Sie ein Themendeck';

  @override
  String get createNewDeck => 'Neues Deck';

  @override
  String get createAddOwnTopicDeckSubtitle =>
      'Erstellen Sie Ihr eigenes Themendeck';

  @override
  String get createAddCommunityDeckSubtitle =>
      'Fügen Sie ein vorhandenes Community-Deck hinzu';

  @override
  String createTopicIslandsLimitReached(int limit) {
    return 'Als kostenloser Benutzer haben Sie die maximale Anzahl von $limit Themendecks erreicht. Erhalten Sie Premium für unbegrenzte Themendecks.';
  }

  @override
  String get createDescriptionHint =>
      'Optional: Geschlecht, Formalität, Register usw.';

  @override
  String get createDescriptionLabel => 'Kontext';

  @override
  String get createEditConceptCaptionHint =>
      'Geben Sie eine Begriffsphrase ein';

  @override
  String get createEditConceptDescriptionHint =>
      'Geschlecht, Formalität, Register usw.';

  @override
  String get createEditConceptTitle => 'Karte bearbeiten';

  @override
  String get createEditQuotaExceededMessage =>
      'Sie haben heute keine Karten mehr übrig. Wenn Sie den Satz ändern, wird eine neue Karte generiert, aber Ihr Tageslimit ist erreicht. Versuchen Sie es morgen noch einmal.';

  @override
  String createEditQuotaInfoNoLimit(Object remaining) {
    return 'Wenn Sie mit dieser Bearbeitung fortfahren, wird eine neue Karte erstellt und 1 Teil Ihres Tageslimits verwendet. Sie haben heute noch $remaining übrig.';
  }

  @override
  String createEditQuotaInfoWithLimit(Object remaining, Object limit) {
    return 'Wenn Sie mit dieser Bearbeitung fortfahren, wird eine neue Karte erstellt und 1 Teil Ihres Tageslimits verwendet. Sie haben heute noch $remaining von $limit übrig.';
  }

  @override
  String get createFailedToCreateConcept =>
      'Konzept konnte nicht erstellt werden';

  @override
  String createFailedToDeleteConcept(Object error) {
    return 'Konzept konnte nicht gelöscht werden: $error';
  }

  @override
  String get createHowToCreateCard => 'So erstellen Sie eine Karte';

  @override
  String get createImagePickError =>
      'Fehler beim Auswählen/Hochladen des Bildes';

  @override
  String get createImageUploadFailed => 'Bild konnte nicht hochgeladen werden';

  @override
  String get createImageUploadSuccess => 'Bild erfolgreich hochgeladen';

  @override
  String get createScreenDescription =>
      'Erstellen Sie neue Karteikarten, indem Sie Konzepte mit Phrasen in jeder Sprache erstellen. Fügen Sie Bilder und Audio hinzu, um Ihr Lernerlebnis zu verbessern.';

  @override
  String get createScreenTitle => 'Erstellen Sie Karteikarten';

  @override
  String get createSetPhotoDateAndTime =>
      'Stellen Sie Datum und Uhrzeit des Fotos ein';

  @override
  String get createTutorialButton =>
      'Tippen Sie hier, um Ihre Karte zu erstellen. Es wird bald im Wörterbuch verfügbar sein.';

  @override
  String get createTutorialCaption =>
      'Geben Sie eine Beschriftung in einer beliebigen Sprache ein oder generieren Sie sie. Dies wird übersetzt, um eine Karte zu erstellen.';

  @override
  String get createTutorialImage =>
      'Tippen Sie auf die Bildvorschau, um bis zu 20 Bilder aus Ihrer Galerie auszuwählen.';

  @override
  String get createTutorialIntro =>
      'Erstellen Sie eine Karte\n\nHier erstellen Sie neue Karten. Fügen Sie eine beliebige Anzahl von Bildern hinzu, schreiben oder generieren Sie Bildunterschriften in einer beliebigen Sprache und weisen Sie optional Themendecks zu.\n\nIhre Karte wird mit Übersetzungen, IPA-Symbolen, Beschreibungen und Audio erstellt. Sobald sie fertig sind, werden sie in Ihrem Wörterbuch angezeigt.';

  @override
  String get createTutorialTopics =>
      'Erstellen Sie optional Themendecks, um Ihre Karten zu kategorisieren.';

  @override
  String get dictionaryCardShowMore => 'Mehr anzeigen';

  @override
  String get dictionaryCardShowLess => 'Weniger anzeigen';

  @override
  String get dictionaryCardsFabLearningMode => 'Lernen';

  @override
  String get dictionaryCardsFabTestingMode => 'Testen';

  @override
  String get dictionaryConceptPlural => 'Konzepte';

  @override
  String get dictionaryConceptSingular => 'Konzept';

  @override
  String get dictionaryExportBackLabel => 'Zurück:';

  @override
  String get dictionaryExportButton => 'Export';

  @override
  String get dictionaryExportDescription =>
      'Konzepte, die Ihren aktuellen Filtern entsprechen, werden als A7-Karten exportiert.';

  @override
  String dictionaryExportError(Object error) {
    return 'Fehler: $error';
  }

  @override
  String get dictionaryExportFlashcardsTitle => 'Karten exportieren';

  @override
  String get dictionaryExportFrontLabel => 'Front:';

  @override
  String get dictionaryExportWhatWillBeExported => 'Was wird exportiert?';

  @override
  String get dictionaryExportPreparingHint =>
      'Der Export ist vorbereitet. Sie werden benachrichtigt, sobald verfügbar. Sie können diese Schublade schließen.';

  @override
  String dictionaryExportWeeklyLimitReached(int limit) {
    return 'Als kostenloser Benutzer können Sie bis zu $limit pro Woche exportieren. Erhalten Sie Premium für unbegrenzte Exporte und individuelles Kartendesign.';
  }

  @override
  String get dictionaryExportArrangeForA4 => 'Sorgen Sie für einen A4-Druck';

  @override
  String get dictionaryExportArrangeForA4Description =>
      '8 A7-Karten pro A4-Blatt (4×2, Querformat), Rückseite auf der Rückseite – ausgerichtet für doppelseitigen Druck.';

  @override
  String get dictionaryExportAddTitleCard => 'Titelkarte hinzufügen';

  @override
  String get dictionaryExportAddTitleCardDescription =>
      'Die erste Karte ist ein Umschlag mit einem Raster aus Kartenbildern.';

  @override
  String get dictionaryExportAddTitleCardNeedSix =>
      'Benötigt werden mindestens 6 Karten';

  @override
  String get dictionaryFailedToExportFlashcards =>
      'Karteikarten konnten nicht exportiert werden';

  @override
  String get dictionaryFilteredLabel => 'gefiltert';

  @override
  String get dictionaryLongPressEditDisabled =>
      'Sie können nur Karten bearbeiten, die Sie selbst erstellt haben, oder Karten zu Themen, die mit Ihnen als Miteigentümer geteilt wurden.';

  @override
  String get dictionaryLongPressLearnSetLanguage =>
      'Legen Sie im Profil Ihre Lernsprache fest, um diese Karte zu lernen.';

  @override
  String get dictionaryLongPressLearnNoLemma =>
      'Fügen Sie zunächst eine Übersetzung in Ihrer Lernsprache hinzu.';

  @override
  String get dictionaryLogInToBrowseCards =>
      'Melden Sie sich an, um Ihre Karten zu durchsuchen';

  @override
  String get dictionaryFlashcardsExportedSuccessfully =>
      'Karteikarten erfolgreich exportiert';

  @override
  String get dictionaryGeneratingLemmas => 'Karte generieren';

  @override
  String get dictionaryCardContentPending => 'Übersetzung steht noch aus';

  @override
  String get dictionaryHowToUseDictionary => 'So verwenden Sie das Wörterbuch';

  @override
  String get dictionaryNoConceptsToExport =>
      'Es wurden keine Konzepte zum Exportieren mit den aktuellen Filtern gefunden';

  @override
  String get dictionaryScreenDescription =>
      'Durchsuchen und verwalten Sie Ihren Wortschatz. Suchen, filtern und organisieren Sie Ihre Karteikarten nach Thema, Sprache und mehr.';

  @override
  String get dictionarySetNativeAndLearningLanguageToExport =>
      'Aktivieren Sie in den Sichtbarkeitseinstellungen des Filters mindestens zwei Sprachen für den Export.';

  @override
  String get dictionaryTutorialFilter =>
      'Filtern Sie nach Thema, Lernstatus und Suche, welche Karten angezeigt werden.';

  @override
  String get dictionaryTutorialCard =>
      'Diese Karte ist ein Beispiel. Tippen Sie, um sie umzudrehen, oder lange drücken für weitere Aktionen.';

  @override
  String get dictionaryTutorialLearnTest =>
      'Wechseln Sie zwischen Lernen und Testen. Im Testmodus wird die Antwort verborgen, damit Sie sich selbst prüfen können.';

  @override
  String get dictionaryTutorialCreate =>
      'Erstellen Sie neue Karteikarten aus einem Foto oder Text.';

  @override
  String get dictionaryTutorialGenerated =>
      'Dies ist der generierte Teil: die Übersetzung, IPA-Aussprachesymbole und eine Beschreibung, standardmäßig sowohl in Ihrer Muttersprache als auch in Ihrer Lernsprache.';

  @override
  String get dictionaryTutorialImageCaption =>
      'Dies ist das Bild und die Bildunterschrift, die Sie (oder jemand anderes) bereitgestellt haben.';

  @override
  String get dictionaryTutorialIntro =>
      'Wörterbuch\n\nDies ist Ihr Wörterbuch – alle Karten, die Sie lernen, an einem Ort.\n\nDurchsuchen und durchsuchen Sie Ihre Karten, filtern Sie nach Thema oder Status und generieren oder exportieren Sie Inhalte.';

  @override
  String get dictionaryVisibilityLabel => 'Sichtweite';

  @override
  String get dictionaryVisibilitySortLabel => 'SORTIEREN';

  @override
  String get dictionarySortRandom => 'Zufällig';

  @override
  String get dictionarySortAlphabetical => 'Alfa';

  @override
  String get dictionarySortRecent => 'Jüngste';

  @override
  String get dictionarySortOldest => 'Älteste';

  @override
  String get filterAllOff => 'Alles aus';

  @override
  String get filterAllOn => 'Alles an';

  @override
  String get filterCardFiltersTitle => 'Kartenfilter';

  @override
  String get filterFiltersTitle => 'Filter';

  @override
  String filterSheetCountPair(int filtered, int total) {
    return '$filtered von $total';
  }

  @override
  String get filterNoTopicsAvailable => 'Keine Themen verfügbar';

  @override
  String get filterNoTopicChip => 'Kein Thema';

  @override
  String get filterNoTopicDescription =>
      'Karten, die zu keinem Themendeck gehören';

  @override
  String get filterSearchHint => 'Suchen...';

  @override
  String get filterStatusDue => 'Fällig';

  @override
  String get filterStatusGraduated => 'Absolvent';

  @override
  String get filterStatusLearning => 'Lernen';

  @override
  String get filterStatusNew => 'Neu';

  @override
  String get filterStatusSectionLabel => 'STATUS';

  @override
  String get filterTypeSectionLabel => 'TYP';

  @override
  String get filterTypeWords => 'Worte';

  @override
  String get filterTypeSentences => 'Sätze';

  @override
  String get langAr => 'Arabisch (Hocharabisch)';

  @override
  String get langEg => 'Arabisch (Ägyptisch)';

  @override
  String get langPd => 'Arabisch (Palästinensisch)';

  @override
  String get langSh => 'Arabisch (Levantinisch)';

  @override
  String get langMa => 'Arabisch (Maghrebinisch)';

  @override
  String get langAe => 'Arabisch (Golf)';

  @override
  String get langDe => 'Deutsch';

  @override
  String get langEs => 'Spanisch (Spanien)';

  @override
  String get langXl => 'Spanisch (Lateinamerika)';

  @override
  String get langFr => 'Französisch';

  @override
  String get langIt => 'Italienisch';

  @override
  String get langJa => 'Japanisch';

  @override
  String get langPt => 'Portugiesisch (Portugal)';

  @override
  String get langBr => 'Portugiesisch (Brasilien)';

  @override
  String get langJv => 'Javanisch';

  @override
  String get langMn => 'Mongolisch';

  @override
  String get langSr => 'Serbisch';

  @override
  String get langBs => 'Bosnisch';

  @override
  String get langGa => 'Irisch (Gälisch)';

  @override
  String get langTr => 'Türkisch';

  @override
  String get langHi => 'Hindi';

  @override
  String get langNo => 'Norwegisch';

  @override
  String get langSv => 'Schwedisch';

  @override
  String get langFi => 'Finnisch';

  @override
  String get langIs => 'Isländisch';

  @override
  String get langZh => 'Mandarin-Chinesisch';

  @override
  String get langTh => 'Thailändisch';

  @override
  String get langDa => 'Dänisch';

  @override
  String get langEl => 'Griechisch';

  @override
  String get langPl => 'Polnisch';

  @override
  String get langUk => 'Ukrainisch';

  @override
  String get langRu => 'Russisch';

  @override
  String get langHe => 'Hebräisch';

  @override
  String get langRo => 'Rumänisch';

  @override
  String get langEv => 'Elbisch (Sindarin)';

  @override
  String get langEo => 'Esperanto';

  @override
  String get langEe => 'Estnisch';

  @override
  String get langLv => 'Lettisch';

  @override
  String get langBn => 'Bengalisch';

  @override
  String get langCa => 'Katalanisch';

  @override
  String get langCs => 'Tschechisch';

  @override
  String get langFa => 'Persisch';

  @override
  String get langGu => 'Gujarati';

  @override
  String get langHu => 'Ungarisch';

  @override
  String get langHk => 'Kantonesisch';

  @override
  String get langId => 'Indonesisch';

  @override
  String get langKo => 'Koreanisch';

  @override
  String get langMr => 'Marathi';

  @override
  String get langMs => 'Malaiisch';

  @override
  String get langSw => 'Suaheli';

  @override
  String get langTa => 'Tamil';

  @override
  String get langTe => 'Telugu';

  @override
  String get langTl => 'Filipino';

  @override
  String get langUr => 'Urdu';

  @override
  String get langVi => 'Vietnamesisch';

  @override
  String get langWu => 'Wu (Shanghainesisch)';

  @override
  String get langPa => 'Punjabi';

  @override
  String get langMy => 'Birmanisch';

  @override
  String get langKm => 'Khmer';

  @override
  String get langNe => 'Nepalesisch';

  @override
  String get langAf => 'Afrikaans';

  @override
  String get langSi => 'Singhalesisch';

  @override
  String get langHr => 'Kroatisch';

  @override
  String get langBg => 'Bulgarisch';

  @override
  String get langSk => 'Slowakisch';

  @override
  String get langSl => 'Slowenisch';

  @override
  String get langSq => 'Albanisch';

  @override
  String get langAm => 'Amharisch';

  @override
  String get langHa => 'Hausa';

  @override
  String get langYo => 'Yoruba';

  @override
  String get langIg => 'Igbo';

  @override
  String get langOm => 'Oromo';

  @override
  String get langSo => 'Somali';

  @override
  String get langMg => 'Madagassisch';

  @override
  String get langZu => 'Zulu';

  @override
  String get langXh => 'Xhosa';

  @override
  String get langTi => 'Tigrinya';

  @override
  String get langKn => 'Kannada';

  @override
  String get langMl => 'Malayalam';

  @override
  String get langOr => 'Odia';

  @override
  String get langLo => 'Laotisch';

  @override
  String get langPs => 'Paschtu';

  @override
  String get langSd => 'Sindhi';

  @override
  String get langKk => 'Kasachisch';

  @override
  String get langUz => 'Usbekisch';

  @override
  String get langAz => 'Aserbaidschanisch';

  @override
  String get langKu => 'Kurdisch';

  @override
  String get langMk => 'Mazedonisch';

  @override
  String get langBe => 'Belarussisch';

  @override
  String get langMt => 'Maltesisch';

  @override
  String get langGd => 'Schottisch-Gälisch';

  @override
  String get langCy => 'Walisisch';

  @override
  String get langHy => 'Armenisch';

  @override
  String get langKa => 'Georgisch';

  @override
  String get langEu => 'Baskisch';

  @override
  String get langTg => 'Tadschikisch';

  @override
  String get langKy => 'Kirgisisch';

  @override
  String get langTk => 'Turkmenisch';

  @override
  String get langBo => 'Tibetisch';

  @override
  String get langIa => 'Interlingua';

  @override
  String get langLa => 'Latein';

  @override
  String get langUs => 'Englisch (Amerikanisch)';

  @override
  String get langNd => 'Niederländisch (Niederlande)';

  @override
  String get langSa => 'Sanskrit';

  @override
  String get langAg => 'Altgriechisch';

  @override
  String get langOn => 'Altnordisch';

  @override
  String get langMi => 'Māori';

  @override
  String get langDt => 'Dothraki';

  @override
  String get langHv => 'Hochvalyrisch';

  @override
  String get langPi => 'Pali';

  @override
  String get langOe => 'Altenglisch';

  @override
  String get langWy => 'Klassisches Chinesisch';

  @override
  String get langBh => 'Biblisches Hebräisch';

  @override
  String get langCu => 'Altkirchenslawisch';

  @override
  String get langSectionLearning => 'Deine Lernsprache';

  @override
  String get langSectionLearningPlural => 'Deine Lernsprachen';

  @override
  String get langSectionLiving => 'Lebende Sprachen';

  @override
  String get langSectionAncient => 'Antike Sprachen';

  @override
  String get langSectionFantasy => 'Fantasy-Sprachen';

  @override
  String get leaderboardCountLabelCards => 'Karten';

  @override
  String get leaderboardCountLabelWords => 'Wörter';

  @override
  String get leaderboardErrorLoadingLeaderboards =>
      'Fehler beim Laden der Bestenlisten';

  @override
  String get leaderboardFilterAllLanguages => 'Alle Sprachen';

  @override
  String get leaderboardFilterTooltip => 'Filter';

  @override
  String get leaderboardLanguageLearnersTitle => 'Sprachlerner';

  @override
  String get leaderboardLeaderboardCreated => 'Erstellt';

  @override
  String get leaderboardLeaderboardGraduated => 'Absolvent';

  @override
  String get leaderboardLeaderboardLearning => 'Lernen';

  @override
  String get leaderboardLeaderboardLoadFailed =>
      'Das Laden der Bestenliste ist fehlgeschlagen';

  @override
  String get leaderboardPleaseLogInToViewProfiles =>
      'Bitte melden Sie sich an, um Benutzerprofile anzuzeigen';

  @override
  String get leaderboardTimeFrameThisYear => 'Jahr';

  @override
  String get leaderboardTimeFrameThisMonth => 'Monat';

  @override
  String get leaderboardTimeFrameThisWeek => 'Woche';

  @override
  String get leaderboardNext => 'Nächste';

  @override
  String get leaderboardPrevious => 'Vorherige';

  @override
  String get leaderboardUnknownError => 'Unbekannter Fehler';

  @override
  String get leaderboardPremiumTrophiesMessage =>
      'Jeder kann an den Bestenlisten teilnehmen. Premium-Benutzern werden ihre Trophäen auf der Profilseite angezeigt.';

  @override
  String get learnDueForReview => 'Fällig';

  @override
  String get learnBinWithNewCards => 'Neue Karten';

  @override
  String get learnBinDrawerEmptyTitle =>
      'In diesem Fach befinden sich keine Karten';

  @override
  String get learnBinDrawerEmptyHint =>
      'Überprüfen Sie die Karten aus dem vorherigen Behälter, um sie hier anzuzeigen';

  @override
  String learnReviewInTime(Object time) {
    return 'Überprüfungszeit: $time';
  }

  @override
  String get learnGraduatedCards => 'Absolvent';

  @override
  String get learnHowToUseLearn => 'So verwenden Sie den Lernbildschirm';

  @override
  String get learnLearningCards => 'Lernen';

  @override
  String get learnNewCards => 'Neu';

  @override
  String get learnCardsPerBinTitle => 'Karte und Behälter';

  @override
  String get learnScreenDescription =>
      'Üben Sie Ihre Karteikarten mit räumlichen Wiederholungen. Beginnen Sie eine Lektion, um neue Karten zu wiederholen oder bereits Gelerntes zu festigen.';

  @override
  String get guideScreenDescription =>
      'Kurze Artikel zu Lauten, Schrift, Grammatik, Bedeutung und Sprachgebrauch.';

  @override
  String get courseScreenDescription =>
      'Folgen Sie dem CEFR-Pfad und lesen Sie Artikel Schritt für Schritt. Öffnen Sie jederzeit den Katalog zum freien Stöbern.';

  @override
  String get courseOpenCatalog => 'Katalog';

  @override
  String get courseCatalogUpdateTooltip => 'Kurskatalog aktualisieren';

  @override
  String get courseCatalogUpdateTitle => 'Kurskatalog aktualisieren?';

  @override
  String get courseCatalogUpdateMessage =>
      'Ein neuerer Katalog ist verfügbar. Favoriten und Lesefortschritt bleiben erhalten.';

  @override
  String get courseCatalogUpdateConfirm => 'Aktualisieren';

  @override
  String get courseContinue => 'Weiter';

  @override
  String get courseCategoryBasics => 'Grundlagen';

  @override
  String get courseCategoryLetters => 'Buchstaben';

  @override
  String get courseCategorySounds => 'Laute';

  @override
  String get courseCategoryWords => 'Wörter';

  @override
  String get courseCategorySentences => 'Sätze';

  @override
  String get courseCategoryMeaning => 'Bedeutung';

  @override
  String get courseCategoryContext => 'Kontext';

  @override
  String get courseCategoryConversations => 'Gespräch';

  @override
  String get courseCategoryPractice => 'Übung';

  @override
  String get coursePracticeEmpty =>
      'Für diese Übung gibt es noch keine Fragen.';

  @override
  String get courseNextLesson => 'Nächste Lektion';

  @override
  String get coursePracticeSmallPrint => 'Wiederhole alles bisher';

  @override
  String get coursePracticeStart => 'Übung starten';

  @override
  String get courseContinueLesson => 'Lektion fortsetzen';

  @override
  String get coursePracticeWhatYouKnow => 'Übe, was du kennst';

  @override
  String coursePracticeReadyCount(int count) {
    return '$count abgeschlossene Lektionen zum Üben bereit';
  }

  @override
  String get courseFullCatalogTitle => 'Vollständiger Katalog';

  @override
  String get courseFullCatalogSubtitle => 'Alle Lektionen durchstöbern';

  @override
  String courseFavoritesSavedCount(int count) {
    return '$count gespeichert';
  }

  @override
  String get coursePathTitle => 'Kurspfad';

  @override
  String courseLessonBadge(String cefr, int number) {
    return '$cefr · LEKTION $number';
  }

  @override
  String coursePracticeBadge(String cefr) {
    return '$cefr · ÜBUNG';
  }

  @override
  String courseLevelProgressLabel(String cefr) {
    return '$cefr-Fortschritt';
  }

  @override
  String courseLessonMinutes(int minutes) {
    return '$minutes Min.';
  }

  @override
  String get courseCompleteTitle => 'Kurs abgeschlossen';

  @override
  String get courseCompleteSubtitle => 'Du hast jede Lektion beendet';

  @override
  String get courseHowToUseCourse => 'So verwenden Sie den Kursbildschirm';

  @override
  String get courseTutorialIntro =>
      'Das ist Ihr Kurs. Folgen Sie dem CEFR-Pfad Lektion für Lektion und üben Sie danach, was Sie schon kennen.';

  @override
  String get courseTutorialNextStep =>
      'Hier ist Ihre nächste Lektion. Fortsetzen macht genau dort weiter, wo Sie auf dem Pfad geblieben sind.';

  @override
  String get courseTutorialPractice =>
      'Üben Sie, was Sie schon gelernt haben. Filtern Sie die Lektionen und starten Sie eine gemischte Wiederholung.';

  @override
  String get courseTutorialCatalog =>
      'Öffnen Sie den vollständigen Katalog, um alle Lektionen frei zu durchstöbern, ohne dem Pfad zu folgen.';

  @override
  String get courseTutorialFavorites =>
      'Favoriten merkt sich die Lektionen, die Sie markiert haben, damit Sie sie jederzeit wieder öffnen können.';

  @override
  String get courseTutorialPath =>
      'Der Kurspfad zeigt jedes CEFR-Niveau. Schließen Sie Lektionen und Übungen ab, um die nächste Stufe freizuschalten.';

  @override
  String coursePracticeArticleCount(int count) {
    return '$count Lektionen';
  }

  @override
  String get coursePracticeFilterTitle => 'Übungsfilter';

  @override
  String get coursePracticeFilterTooltip => 'Übungslektionen filtern';

  @override
  String get coursePracticeFilterCefr => 'Niveau';

  @override
  String get coursePracticeFilterFavorites => 'Favoriten';

  @override
  String get coursePracticeFilterFavoritesHint =>
      'Nur favorisierte Lektionen auswählen';

  @override
  String get coursePracticeFilterSelectAll => 'Alle auswählen';

  @override
  String get coursePracticeFilterDeselectAll => 'Auswahl aufheben';

  @override
  String coursePracticeFilterSelectedCount(int count) {
    return '$count ausgewählt';
  }

  @override
  String get coursePracticeFilterArticles => 'Erledigte Lektionen';

  @override
  String get coursePracticeFilterEmpty => 'Keine passenden Lektionen';

  @override
  String get courseLocked => 'Gesperrt';

  @override
  String courseLevelProgress(int read, int total) {
    return '$read/$total';
  }

  @override
  String get guideCatalogEmpty =>
      'Für diese Sprache gibt es noch keine Artikel.';

  @override
  String get guideCatalogLoadError => 'Artikel konnten nicht geladen werden.';

  @override
  String get guidePersonalSectionTitle => 'Persönlich';

  @override
  String get guideCatalogSectionTitle => 'Katalog';

  @override
  String get guideHowToUseGuide => 'So verwenden Sie den Guide';

  @override
  String get guideTutorialIntro =>
      'Das ist Ihr Sprachguide. Lesen Sie kurze Artikel zu Lauten, Schrift, Grammatik, Bedeutung und Sprachgebrauch.';

  @override
  String get guideTutorialPersonal =>
      'Weiterlernen öffnet Ihren nächsten Artikel. Favoriten sammelt die Artikel, die Sie markiert haben.';

  @override
  String get guideTutorialCatalog =>
      'Durchsuchen Sie den Katalog nach Thema oder CEFR-Niveau. Tippen Sie auf eine Karte, um die Artikel zu lesen.';

  @override
  String get learnStartLesson => 'Karten lernen';

  @override
  String get learnStartNewCards => 'Lernen';

  @override
  String get learnStartPracticeLearnedCards => 'Üben';

  @override
  String get learnStartReviewDueCards => 'Wiederholen';

  @override
  String learnStartNewCardsSmallPrint(int count) {
    return '$count neue Karten';
  }

  @override
  String get learnStartPracticeLearnedCardsSmallPrint => 'Freies Üben';

  @override
  String get learnStartReviewDueCardsSmallPrint => 'Behaltenstest';

  @override
  String get learnStartCreateCardsSmallPrint => 'Eigene Karteikarten';

  @override
  String learnHubReviewTitle(int count) {
    return 'Review $count Karten';
  }

  @override
  String get learnHubReviewDueToday => 'Heute fällig';

  @override
  String learnHubReviewAboutMinutes(int minutes) {
    return 'ca. $minutes Min.';
  }

  @override
  String get learnHubStartReview => 'Review starten';

  @override
  String get learnHubStartLearn => 'Lernen starten';

  @override
  String get learnHubNothingDue => 'Nichts fällig';

  @override
  String learnHubLearnNewTitle(int count) {
    return '$count neue lernen';
  }

  @override
  String learnHubLearnNewAvailable(int count) {
    return '$count verfügbar';
  }

  @override
  String get learnHubPracticeChooseAny => 'Beliebige Karten';

  @override
  String get learnHubLearningBins => 'Lernfächer';

  @override
  String get learnBinGroupNew => 'Neu';

  @override
  String get learnBinGroupLearning => 'Lernen';

  @override
  String get learnBinGroupFamiliar => 'Vertraut';

  @override
  String get learnBinGroupStrong => 'Stark';

  @override
  String get learnBinGroupMastered => 'Gemeistert';

  @override
  String get learnFinishLesson => 'Beenden Sie die Lektion';

  @override
  String get learnSwipeForgot => 'Ich habe vergessen';

  @override
  String get learnSwipeKnow => 'Ich weiß';

  @override
  String get learnReportPerfectLessonMessage =>
      'Perfekte Lektion. Sie haben jede Karte ohne Hinweise oder Fehler ausgefüllt.';

  @override
  String get learnTotalLabel => 'Gesamt';

  @override
  String get learnTutorialBins =>
      'Das sind Ihre Leitner-Behälter. Ihre Karten beginnen im neuen Fach und bewegen sich nach und nach nach oben, während Sie sie lernen. Jeder Behälter hat eine längere Überprüfungszeit. Erreichen Sie Fach 8, um eine Karte zum Abschluss zu erhalten!';

  @override
  String get learnTutorialCounters =>
      'Dadurch erhalten Sie einen Überblick darüber, wie viele Karten neu sind, wie viele Sie lernen, wie viele Sie abgeschlossen haben und wie viele zur Überprüfung anstehen.';

  @override
  String get learnTutorialIntro =>
      'Dies ist Ihr Lernzentrum. Lernen Sie Ihre Karten und verschieben Sie sie durch Übungen in Ihre Leitner-Behälter.';

  @override
  String get learnTutorialLearnBinButton =>
      'Lernen Sie 4 neue Karten in einer maßgeschneiderten Lektion, die die Erinnerung maximiert.';

  @override
  String get learnTutorialPracticeButton =>
      'Üben Sie Ihre gelernten Karten frei, ohne die Ergebnisse zu verfolgen.';

  @override
  String get learnTutorialDueButton =>
      'Testen Sie Ihre Aufbewahrung, indem Sie fällige Karten in bestimmten Zeitabständen überprüfen. Erfolgreiche Überprüfungen verschieben Ihre Karten in die nächsten Fächer.';

  @override
  String get learnTutorialFilterButton =>
      'Filtern Sie Ihre Lektionen, um das Lernen auf bestimmte Karten oder Themen zu konzentrieren.';

  @override
  String get learnLogInToSeeProgress =>
      'Melden Sie sich an, um mit dem Lernen zu beginnen';

  @override
  String learnClozeFreeInputHintFullSentence(String language) {
    return 'Geben Sie den vollständigen Satz in $language ein.';
  }

  @override
  String learnClozeFreeInputHintScript(String script) {
    return 'Typ $script';
  }

  @override
  String get navCreate => 'Erstellen';

  @override
  String get navCards => 'Karten';

  @override
  String get cardsAllDecks => 'Alle';

  @override
  String get cardsMyCards => 'Meine Karten';

  @override
  String get cardsMyCardsSubtitle => 'Durchsuchen, filtern und exportieren';

  @override
  String cardsMyCardsCount(int count) {
    return '$count Karten';
  }

  @override
  String get cardsShowCards => 'Karten anzeigen';

  @override
  String get cardsGreetingMorning => 'Guten Morgen';

  @override
  String get cardsGreetingAfternoon => 'Guten Tag';

  @override
  String get cardsGreetingEvening => 'Guten Abend';

  @override
  String cardsHubIntro(String language) {
    return 'Baue deinen $language-Wortschatz auf';
  }

  @override
  String get cardsHubIntroGeneric => 'Baue deinen Wortschatz auf';

  @override
  String courseHubIntro(String language) {
    return 'Lerne die $language-Grundlagen für fließendes Sprechen';
  }

  @override
  String get courseHubIntroGeneric =>
      'Lerne die Grundlagen für fließendes Sprechen';

  @override
  String talksHubIntro(String language) {
    return 'Übe deine $language-Konversationsfähigkeiten';
  }

  @override
  String get talksHubIntroGeneric => 'Übe deine Konversationsfähigkeiten';

  @override
  String get cardsScreenDescription =>
      'Durchsuchen und verwalten Sie Ihre Karteikarten, filtern und exportieren Sie sie und organisieren Sie Themendecks für Ihr Lernen.';

  @override
  String get navDictionary => 'Wörterbuch';

  @override
  String get navLearn => 'Lernen';

  @override
  String get navGuide => 'Guide';

  @override
  String get navCourse => 'Kurs';

  @override
  String get navChat => 'Gespräche';

  @override
  String get chatStartPrompt => 'Starte ein Gespräch';

  @override
  String get chatLevelHint => 'A1 ist sehr leicht. C2 ist fließend.';

  @override
  String get chatOpenerAgent => 'KI wählt ein Thema';

  @override
  String get chatSpeak => 'Sprechen';

  @override
  String get chatWrite => 'Schreiben';

  @override
  String get chatWriteHint => 'Nachricht eingeben';

  @override
  String get chatRecording => 'Aufnahme…';

  @override
  String get chatHistory => 'Chatverlauf';

  @override
  String get chatNewConversation => 'Neues Gespräch';

  @override
  String get chatNoConversations => 'Noch keine Gespräche';

  @override
  String get chatUntitled => 'Gespräch';

  @override
  String get chatPickLanguage => 'Wähle eine Lernsprache zum Chatten.';

  @override
  String get chatMicUnavailable =>
      'Sprache ist hier nicht verfügbar. Nutze Schreiben.';

  @override
  String get chatMicDenied => 'Mikrofonzugriff ist zum Sprechen nötig.';

  @override
  String get chatNothingRecorded => 'Nichts aufgenommen';

  @override
  String get talksTabForYou => 'Für dich';

  @override
  String get talksTabExplore => 'Entdecken';

  @override
  String get talksTabHistory => 'Verlauf';

  @override
  String get talksFreeTalkTitle => 'Worüber möchtest du sprechen?';

  @override
  String talksSpeakFreely(String language) {
    return 'Sprich frei auf $language.';
  }

  @override
  String get talksSpeakFreelyGeneric => 'Sprich frei.';

  @override
  String get talksTopicHint => 'Thema eingeben oder einfach sprechen...';

  @override
  String get talksSurpriseMe => 'Überrasch mich';

  @override
  String get talksRecommended => 'Empfohlen';

  @override
  String get talksSeeAll => 'Alle anzeigen';

  @override
  String get talksArticlesYouRead => 'Gelesene Artikel';

  @override
  String get talksLetAiPick => 'KI wählen lassen';

  @override
  String get talksArticlesEmpty =>
      'Lies eine Lektion im Kurs und sprich hier darüber.';

  @override
  String get talksContinue => 'Weiter';

  @override
  String get talksLastChat => 'Letzter Chat';

  @override
  String get talksHistorySubtitle => 'Frühere Gespräche';

  @override
  String get talksHowToUseTalks => 'So nutzt du den Talks-Bildschirm';

  @override
  String get talksTutorialIntro =>
      'Talks\n\nÜbe echte Gespräche in deiner Lernsprache. Starte frei, setze einen kürzlichen Chat fort, wähle ein Rollenspiel oder sprich über eine gelesene Lektion.';

  @override
  String get talksTutorialFreeTalk =>
      'Tippe ein Thema oder sprich ins Mikrofon, um frei zu starten. Überrasch mich wählt ein Thema für dich.';

  @override
  String get talksTutorialContinue =>
      'Spring zurück in deinen letzten Chat, oder öffne Verlauf, um frühere Gespräche mit Niveau und Zeitpunkt zu sehen.';

  @override
  String get talksTutorialRecommended =>
      'Empfohlene Rollenspiele für Alltagssituationen. Alle anzeigen öffnet den vollständigen Katalog.';

  @override
  String get talksTutorialArticles =>
      'Sprich über Grammatikartikel, die du schon im Kurs gelesen hast. KI wählen lässt eines für dich aussuchen.';

  @override
  String get talksLastTalkedToday => 'Zuletzt heute gesprochen';

  @override
  String get talksLastTalkedYesterday => 'Zuletzt gestern gesprochen';

  @override
  String get talksCategoryRolePlay => 'Rollenspiel';

  @override
  String get talksCategoryDailyLife => 'Alltag';

  @override
  String get talksCategoryTravel => 'Reisen';

  @override
  String get talksCategoryCulture => 'Kultur';

  @override
  String get talksCategoryDebate => 'Debatte';

  @override
  String get talksTopicOrderCafe => 'Im Café bestellen';

  @override
  String get talksTopicShopping => 'Einkaufen gehen';

  @override
  String get talksTopicDirections => 'Nach dem Weg fragen';

  @override
  String get talksTopicMeetSomeone => 'Jemanden kennenlernen';

  @override
  String get talksTopicIntroduceProfessionally =>
      'Sich professionell vorstellen';

  @override
  String get talksTopicDoctor => 'Beim Arzt';

  @override
  String get talksTopicWeekendPlans => 'Wochenendpläne';

  @override
  String get talksTopicFood => 'Essen und Kochen';

  @override
  String get talksTopicFamily => 'Familie und Freunde';

  @override
  String get talksTopicWorkSchool => 'Arbeit oder Schule';

  @override
  String get talksTopicHobbies => 'Hobbys';

  @override
  String get talksTopicWeather => 'Wetter';

  @override
  String get talksTopicHome => 'Zuhause und Nachbarschaft';

  @override
  String get talksTopicTrip => 'Eine Reise planen';

  @override
  String get talksTopicCulture => 'Lokale Kultur';

  @override
  String get talksTopicOpinion => 'Eine Meinung teilen';

  @override
  String get navProfile => 'Profil';

  @override
  String get navTopicIslands => 'Themendecks';

  @override
  String get notificationBatchReady => 'Chargenbereit';

  @override
  String notificationBatchCardsUpdated(int count) {
    return '$count-Karten aktualisiert';
  }

  @override
  String get notificationBatchOneCardUpdated => '1 Karte aktualisiert';

  @override
  String get notificationNewLanguagesGenerated => 'Neue Sprachen generiert';

  @override
  String get notificationMarkAllAsRead => 'Alle als gelesen markieren';

  @override
  String get notificationNoNotificationsYet => 'Noch keine Benachrichtigungen';

  @override
  String notificationTopicShareRequestReceivedTitle(Object username) {
    return '$username hat ein Themendeck mit Ihnen geteilt';
  }

  @override
  String notificationTopicShareRequestAcceptedTitle(Object username) {
    return '$username hat Ihre Freigabeanfrage angenommen';
  }

  @override
  String notificationTopicShareRequestDeclinedTitle(Object username) {
    return '$username hat Ihre Freigabeanfrage abgelehnt';
  }

  @override
  String notificationTopicShareAccessRemovedTitle(Object username) {
    return '$username hat Ihren Zugriff auf ein Themendeck entfernt';
  }

  @override
  String notificationTopicShareMadeCoOwnerTitle(Object username) {
    return '$username hat Sie zum Miteigentümer eines Themendecks gemacht';
  }

  @override
  String notificationTopicShareMadeViewerTitle(Object username) {
    return '$username hat Sie zum Betrachter eines Themendecks gemacht';
  }

  @override
  String get notificationTapToGoToLearn =>
      'Tippen Sie hier, um zu „Lernen“ zu gelangen';

  @override
  String get notificationTapToView => 'Zum Ansehen antippen';

  @override
  String get notificationTrophyAllLanguages => 'Alle Sprachen';

  @override
  String get notificationTrophyEarned => 'Du hast dir eine Trophäe verdient!';

  @override
  String get notificationTrophyPeriodMonth => 'Monat';

  @override
  String get notificationTrophyPeriodWeek => 'Woche';

  @override
  String get notificationTrophyPeriodYear => 'Jahr';

  @override
  String profileAccountError(Object error) {
    return 'Fehler: $error';
  }

  @override
  String get profileAccountTab => 'Konto';

  @override
  String get profileCannotUnlink =>
      'Die Verknüpfung kann nicht aufgehoben werden';

  @override
  String get profileConfirmNewPassword => 'Bestätigen Sie das neue Passwort';

  @override
  String get profileCurrentPassword => 'Aktuelles Passwort';

  @override
  String get profileCurrentPasswordRequired =>
      'Zum Ändern des Passworts ist das aktuelle Passwort erforderlich';

  @override
  String get profileEmailAndPassword => 'E-Mail und Passwort';

  @override
  String get profileErrorCheckingUsername =>
      'Fehler beim Überprüfen des Benutzernamens';

  @override
  String get profileExerciseCalendar => 'Übungskalender';

  @override
  String get profileTrophiesEmpty =>
      'Noch keine Trophäen. Erobere die Bestenlisten, um etwas zu verdienen!';

  @override
  String get profileFailedToLink => 'Verlinkung fehlgeschlagen';

  @override
  String get profileFailedToUpdateLanguages => 'Failed to update languages';

  @override
  String get profileFailedToUpdateProfile =>
      'Profil konnte nicht aktualisiert werden';

  @override
  String get profileFree => 'Frei';

  @override
  String get profileFullNameLabel => 'Vollständiger Name';

  @override
  String get profileCommunity => 'Gemeinschaft';

  @override
  String get profileLink => 'Link';

  @override
  String get profileLogout => 'Abmelden';

  @override
  String profileDeleteLanguageProgressTitle(Object language) {
    return '$language-Fortschritt löschen?';
  }

  @override
  String profileDeleteLanguageProgressBody(Object language) {
    return 'Dadurch werden deine Lernfortschritte für $language gelöscht. Von dir erstellte Karten bleiben erhalten. Dies kann nicht rückgängig gemacht werden.';
  }

  @override
  String profileDeleteLanguageProgressSuccess(Object language) {
    return 'Lernfortschritt für $language gelöscht';
  }

  @override
  String get profileDeleteLanguageProgressFailed =>
      'Lernfortschritt konnte nicht gelöscht werden';

  @override
  String get profileNewPassword => 'Neues Passwort';

  @override
  String get profilePleaseWaitUsernameCheck =>
      'Bitte warten Sie auf die Überprüfung der Benutzernamenverfügbarkeit';

  @override
  String get profileScreenDescription =>
      'Verfolgen Sie Ihren Lernfortschritt und Ihre Statistiken. Sehen Sie sich Ihre tägliche Praxis und Ihren Kalender an und verwalten Sie Ihre Kontoeinstellungen.';

  @override
  String get profileSignInMethods => 'Anmeldemethoden';

  @override
  String get profilePremium => 'Premium';

  @override
  String get profileSubscriptionStatus => 'Abonnementstatus';

  @override
  String get profileUnlink => 'Verknüpfung aufheben';

  @override
  String profileUnlinkAccountMessage(Object provider) {
    return '$provider als Anmeldemethode entfernen? Für die Anmeldung benötigen Sie mindestens eine Methode.';
  }

  @override
  String get profileUnlinkAccountTitle => 'Kontoverknüpfung aufheben';

  @override
  String get profileUsernameLabel => 'Benutzername';

  @override
  String get profileUsernameMax50 =>
      'Der Benutzername darf höchstens 50 Zeichen lang sein';

  @override
  String get profileUsernameMin3 =>
      'Der Benutzername muss mindestens 3 Zeichen lang sein';

  @override
  String get profileUsernameNotAvailable => 'Benutzername ist nicht verfügbar';

  @override
  String get profileUsernameRequired => 'Benutzername ist erforderlich';

  @override
  String get settingsAppSettingsTab => 'App';

  @override
  String get settingsAppLanguageDutch => 'Niederländisch (Flämisch)';

  @override
  String get settingsAppLanguageEnglish => 'Englisch (Britisch)';

  @override
  String get settingsAppLanguageLithuanian => 'Litauisch';

  @override
  String get settingsAppLanguageGerman => 'Deutsch';

  @override
  String get settingsAppLanguageSpanish => 'Spanisch (Spanien)';

  @override
  String get settingsAppLanguageItalian => 'Italienisch';

  @override
  String get settingsAppLanguagePortuguese => 'Portugiesisch (Portugal)';

  @override
  String get settingsAppearance => 'Aussehen';

  @override
  String get settingsAppearanceDescription =>
      'Hell, dunkel oder Geräteeinstellung folgen.';

  @override
  String get settingsAppearanceLight => 'Licht';

  @override
  String get settingsAppearanceDark => 'Dunkel';

  @override
  String get settingsAppearanceDevice => 'Gerät';

  @override
  String get settingsLanguageLabelApp => 'App-Sprache';

  @override
  String get settingsLanguageLabelNative => 'Muttersprache';

  @override
  String get settingsLanguageLabelLearning => 'Sprache lernen';

  @override
  String get settingsAppLanguageDescription =>
      'Die Sprache der App selbst, der Menüs und der Benutzeroberfläche.';

  @override
  String get settingsNativeLanguageDescription =>
      'Die Sprache, die als Vorderseite der Karten und für Erklärungen verwendet werden soll.';

  @override
  String get settingsLearningLanguageDescription =>
      'Die Sprache, die Sie lernen möchten.';

  @override
  String get settingsCourseModelLabel => 'Kursmodell';

  @override
  String get settingsCourseModelDescription =>
      'Welche Kurskatalog-Generation Sie für dieses Sprachpaar verwenden.';

  @override
  String get settingsSavedSuccessfully =>
      'Einstellungen erfolgreich gespeichert';

  @override
  String get settingsProfileDescription =>
      'Tippen Sie hier, um Ihr Profilfoto zu ändern.';

  @override
  String get settingsTitle => 'Einstellungen';

  @override
  String get settingsNotificationsTitle => 'Benachrichtigungen';

  @override
  String get settingsNotificationsCardsDue => 'Karten müssen überprüft werden';

  @override
  String settingsNotificationsCardsDueMessage(String language) {
    return 'Die Überprüfung der Karten ist im $language fällig.';
  }

  @override
  String get settingsNotificationsCardsDueMessageFallback =>
      'Eine Rezension wartet auf Sie!';

  @override
  String get settingsNotificationsDailyReminder => 'Tägliche Erinnerung';

  @override
  String get settingsNotificationsTrophies => 'Trophäen und Auszeichnungen';

  @override
  String get settingsNotificationsSharing => 'Themenfreigabe';

  @override
  String get settingsNotificationsFriendRequests => 'Freundschaftsanfragen';

  @override
  String topicsAccessRemovedFor(Object name) {
    return 'Zugriff für $name entfernt';
  }

  @override
  String get topicsAddPhrasesToTopicHint =>
      'Fügen Sie Phrasen zu diesem Thema hinzu, um sie hier anzuzeigen';

  @override
  String get topicsDeleteTopicButton => 'Thema löschen';

  @override
  String get topicsDeleteCardsInTopicQuestion =>
      'Möchten Sie die Karten in diesem Thema auch löschen?';

  @override
  String get topicsDeleteTopicConfirmMessage =>
      'Sind Sie sicher, dass Sie dieses Thema löschen möchten? Diese Aktion kann nicht rückgängig gemacht werden.';

  @override
  String get topicsDeleteTopicConfirmTitle => 'Thema löschen';

  @override
  String get topicsRemoveFromCardsConfirmButton => 'Entfernen';

  @override
  String get topicsRemovePublicTopicConfirmMessage =>
      'Sie sind dabei, diesen öffentlichen Themenstapel von Ihren Karten zu entfernen, genau wie alle Lernfortschritte auf diesen Karten. Befolgen Sie diese erneut, um die Karten und Ihren Lernfortschritt zurückzuerhalten.';

  @override
  String topicsRemoveSharedTopicConfirmMessage(String userName) {
    return 'Sie sind dabei, diesen Themenstapel von $userName von Ihren Karten zu entfernen, genau wie alle Lernfortschritte auf diesen Karten.';
  }

  @override
  String get topicsRemoveTopicIslandConfirmTitle => 'Themendeck entfernen?';

  @override
  String topicsUnshareUserConfirmMessage(String userName) {
    return 'Sie sind dabei, $userName den Zugriff auf dieses Themendeck zu entziehen. Sie verlieren diese Karten und ihren Lernfortschritt zu diesem Thema in ihrem Deck.';
  }

  @override
  String get topicsUnshareUserConfirmTitle => 'Zugriff entfernen?';

  @override
  String get topicsAccessSettingsTitle => 'Zugriffseinstellungen';

  @override
  String get topicsCancelShareRequestConfirmTitle =>
      'Freigabeanfrage abbrechen?';

  @override
  String topicsCancelShareRequestConfirmMessage(String userName) {
    return 'Sie sind dabei, die Freigabeanfrage für $userName abzubrechen.';
  }

  @override
  String get topicsCancelShareRequestButton => 'Anfrage abbrechen';

  @override
  String get topicsErrorLoadingItems => 'Fehler beim Laden der Elemente';

  @override
  String get topicsFailedToShare => 'Teilen fehlgeschlagen';

  @override
  String get topicsFailedToUnshare =>
      'Die Freigabe konnte nicht aufgehoben werden';

  @override
  String get topicsFollowLabel => 'Folgen';

  @override
  String get topicsFollowUpdateFailed =>
      'Der Follow-Status konnte nicht aktualisiert werden';

  @override
  String topicsMakeTopicPrivateMessage(Object count) {
    return 'Dieses Thema hat $count Follower. Wenn Sie es privat machen, werden alle Follower entfernt. Weitermachen?';
  }

  @override
  String get topicsMakeTopicPrivateTitle => 'Thema privat machen?';

  @override
  String get topicsMakeTopicPublicConfirmMessage =>
      'Durch die Veröffentlichung werden alle Freigaben entfernt. Weitermachen?';

  @override
  String get topicsMakeTopicPublicTitle => 'Thema öffentlich machen?';

  @override
  String get topicsNoItemsInTopic => 'Keine Elemente in diesem Thema';

  @override
  String get topicsNoCommunityDecksAvailable =>
      'Keine Community-Decks verfügbar';

  @override
  String get topicsNoUsersMatchSearch =>
      'Keine Benutzer entsprechen Ihrer Suche.';

  @override
  String get topicsNotSharedWithAnyone => 'Noch mit niemandem geteilt.';

  @override
  String get topicsPleaseLogInToCreateTopics =>
      'Bitte melden Sie sich an, um Themen zu erstellen';

  @override
  String get topicsPrivateLabel => 'Privat';

  @override
  String get topicsPublicLabel => 'Öffentlich';

  @override
  String get topicsPrivateSharedDecks => 'Private & geteilte Decks';

  @override
  String get topicsCommunityDecks => 'Community-Decks';

  @override
  String get topicsPublicDeckSentences => 'Sätze';

  @override
  String get topicsPublicDeckWords => 'Worte';

  @override
  String get topicsNoTopicDecksAvailable => 'Keine Themendecks verfügbar';

  @override
  String get topicsRemoveAccessTooltip => 'Zugriff entfernen';

  @override
  String get communityLeaderboardsTab => 'Bestenlisten';

  @override
  String get communityFriendsTitle => 'Freunde';

  @override
  String get communityNoFriendsYet => 'Noch keine Freunde.';

  @override
  String get communityNoFriendsMatchSearch =>
      'Keine Freunde passen zu Ihrer Suche.';

  @override
  String get communityNoLanguageLearnersYet => 'Keine Sprachlerner gefunden.';

  @override
  String get communityNoLanguageLearnersMatchSearch =>
      'Zu Ihrer Suche passen keine Sprachlerner.';

  @override
  String get topicsShareTooltip => 'Aktie';

  @override
  String get topicsShareTopicIslandTitle => 'Thema teilen';

  @override
  String get topicsShareWith => 'Teilen mit';

  @override
  String get topicsSharedWith => 'Geteilt mit';

  @override
  String topicsSharedWithUser(Object username) {
    return 'Geteilt mit $username';
  }

  @override
  String get topicsShareConfirmTitle => 'Themendeck teilen';

  @override
  String topicsShareConfirmSubtitle(String displayName) {
    return 'Teilen mit $displayName';
  }

  @override
  String get topicsShareCoOwnerLabel => 'Mitinhaber';

  @override
  String get topicsShareCoOwnerDescription =>
      'Sie können in diesem Themendeck Karten hinzufügen, bearbeiten und löschen.';

  @override
  String get topicsShareViewerDescription =>
      'Sie können Karten anzeigen und lernen, sie jedoch nicht hinzufügen, bearbeiten oder löschen.';

  @override
  String get topicsShareChangeRoleIconTooltip => 'Zugriff ändern';

  @override
  String get topicsShareConfirmButton => 'Aktie';

  @override
  String get topicsShowLess => 'Weniger anzeigen';

  @override
  String get topicsShowMore => 'Mehr anzeigen';

  @override
  String get topicsTopicCreateFailed => 'Thema konnte nicht erstellt werden';

  @override
  String get topicsTopicCreatedSuccess => 'Thema erfolgreich erstellt!';

  @override
  String get topicsTopicDeleteFailed =>
      'Das Thema konnte nicht gelöscht werden';

  @override
  String get topicsTopicDeletedSuccess => 'Thema erfolgreich gelöscht';

  @override
  String get topicsTopicDescriptionHint =>
      'Geben Sie eine Themenbeschreibung ein';

  @override
  String get topicsTopicDescriptionLabel => 'Beschreibung (optional)';

  @override
  String get topicsTopicIconHint => 'Geben Sie ein einzelnes Emoji ein';

  @override
  String get topicsTopicIconLabel => 'Symbol';

  @override
  String get topicsTopicSettingsTooltip => 'Themeneinstellungen';

  @override
  String get topicsTopicTitleHint => 'Geben Sie den Thementitel ein';

  @override
  String get topicsTopicTitleLabel => 'Titel';

  @override
  String get topicsTopicUpdateFailed =>
      'Das Thema konnte nicht aktualisiert werden';

  @override
  String get topicsTopicUpdatedSuccess => 'Thema aktualisiert';

  @override
  String get topicsTranslationDeleteFailed =>
      'Die Übersetzung konnte nicht gelöscht werden';

  @override
  String get topicsTranslationDeletedSuccess => 'Karte erfolgreich gelöscht';

  @override
  String get topicsUnfollowLabel => 'Nicht mehr folgen';

  @override
  String get settingsDeleteAllDataButton =>
      'Alle meine Daten löschen (Konto behalten)';

  @override
  String get settingsDeleteAllDataDialogTitle => 'Alle Daten löschen?';

  @override
  String get settingsDeleteAllDataDialogBody =>
      'Dadurch werden alle Ihre Inhalte dauerhaft gelöscht, Ihr Konto bleibt jedoch erhalten. Ihre Karten, Konzepte, Themen, Fotos, Profilbilder und Namen werden entfernt. Sie können die App weiterhin nutzen und sich wie gewohnt anmelden. Dies kann nicht rückgängig gemacht werden.';

  @override
  String get settingsDeleteAllDataConfirmPrompt =>
      'Geben Sie zur Bestätigung DATEN LÖSCHEN ein';

  @override
  String get settingsDeleteAllDataConfirmHint => 'DATEN LÖSCHEN';

  @override
  String get settingsDeleteAllDataSuccess => 'Alle Ihre Daten wurden gelöscht.';

  @override
  String get settingsDeleteAllDataFailed =>
      'Es konnten nicht alle Daten gelöscht werden';

  @override
  String get settingsDeleteAccountButton => 'Mein Konto löschen';

  @override
  String get settingsDeleteAccountDialogTitle => 'Konto löschen?';

  @override
  String get settingsDeleteAccountDialogBody =>
      'Dadurch werden Ihr Konto und alle Ihre Daten dauerhaft gelöscht: Profil, Themenabonnements, Lektionen, Übungen, Karten und Konzepte, die Sie erstellt haben (wo sonst niemand Karten hat). Dies kann nicht rückgängig gemacht werden.';

  @override
  String get settingsDeleteAccountConfirmPrompt =>
      'Geben Sie zur Bestätigung DELETE ein';

  @override
  String get settingsDeleteAccountConfirmHint => 'LÖSCHEN';

  @override
  String get settingsDeleteAccountSuccess => 'Ihr Konto wurde gelöscht.';

  @override
  String get settingsDeleteAccountFailed =>
      'Konto konnte nicht gelöscht werden';

  @override
  String get aboutDataAndAccountDeletion => 'Daten- und Kontolöschung';

  @override
  String get privacyPolicy => 'Datenschutzrichtlinie';

  @override
  String get premiumTitle => 'Premium';

  @override
  String get premiumFree => 'Frei';

  @override
  String get premiumMember => 'Premium';

  @override
  String get premiumTranslateLanguages => 'Über 100 Sprachen';

  @override
  String get premiumCreationLimit => 'Tägliche KI-Generationen';

  @override
  String premiumCreationLimitFree(int count) {
    return '$count pro Tag';
  }

  @override
  String premiumCreationLimitMember(int count) {
    return '$count pro Tag';
  }

  @override
  String get premiumAiImageCaption => 'KI-Bild und Bildunterschrift';

  @override
  String premiumAiImageCaptionFree(int count) {
    return '$count pro Tag';
  }

  @override
  String premiumAiImageCaptionMember(int count) {
    return '$count pro Tag';
  }

  @override
  String get premiumExportPrint => 'Exportieren und drucken Sie A7-Karten';

  @override
  String premiumExportPrintFree(int count) {
    return '$count pro Woche';
  }

  @override
  String get premiumExportPrintMember => 'Unbegrenzt';

  @override
  String get premiumCustomizePrinting => 'Individuelles Kartendesign';

  @override
  String get premiumLessons => 'Unbegrenzter Unterricht';

  @override
  String get premiumCustomizedLessons => 'Maßgeschneiderter Unterricht';

  @override
  String get premiumTopicIslands => 'Themendecks';

  @override
  String premiumTopicIslandsFree(int count) {
    return 'Bis zu $count';
  }

  @override
  String get premiumTopicIslandsMember => 'Unbegrenzt';

  @override
  String get premiumRowStatistics => 'Statistiken und Trophäen';

  @override
  String get premiumStatistics => 'Basic';

  @override
  String get premiumStatisticsMember => 'Erweitert';

  @override
  String get premiumTrophies => 'Messen Sie sich mit der Community';

  @override
  String get premiumCta => 'Holen Sie sich Premium';

  @override
  String get premiumPlanMonthly => 'Monatlich';

  @override
  String get premiumPlanYearly => 'Jährlich';

  @override
  String get premiumRestorePurchases => 'Käufe wiederherstellen';

  @override
  String get premiumPrivacyPolicy => 'Datenschutzrichtlinie';

  @override
  String get premiumTermsOfUse => 'Nutzungsbedingungen';

  @override
  String get premiumAutoRenewDisclosure =>
      'Die Zahlung wird bei Bestätigung über Ihre Apple-ID oder Ihr Google-Play-Konto abgebucht. Der gewählte Plan verlängert sich automatisch monatlich oder jährlich, sofern Sie nicht mindestens 24 Stunden vor Periodenende kündigen. Verwalten oder kündigen Sie in den Kontoeinstellungen des Stores.';

  @override
  String get premiumSignInToSubscribe =>
      'Bitte melden Sie sich an, um zu abonnieren.';

  @override
  String get premiumStoreUnavailable =>
      'Abonnements sind verfügbar, wenn die App aus dem App Store oder Play Store installiert ist.';

  @override
  String get premiumPurchaseSuccess => 'Sie haben jetzt Premium!';

  @override
  String get premiumProductsLoading => 'Preise werden geladen…';

  @override
  String get premiumProductsUnavailable =>
      'Abonnementpreise sind gerade nicht verfügbar. Versuchen Sie es später erneut.';

  @override
  String get premiumPleaseWait => 'Bitte warten…';

  @override
  String get premiumPurchaseTimedOut =>
      'Kauf abgelaufen oder abgebrochen. Sie können es erneut versuchen.';

  @override
  String get premiumRestoreNoneFound =>
      'Für dieses Store-Konto wurde kein Abonnement zum Wiederherstellen gefunden.';

  @override
  String get premiumRestoreSuccess =>
      'Ihr Premium-Abo wurde wiederhergestellt.';

  @override
  String get premiumSubscribeComingSoon =>
      'Die App startete im Frühjahr 2026. Premium-Funktionen werden im Sommer 2026 freigeschaltet.';

  @override
  String get premiumSectionCards => 'Kartenerstellung';

  @override
  String get premiumSectionPhysical => 'Physische Karten';

  @override
  String get premiumSectionLessonsReviews => 'Lektionen und Rezensionen';

  @override
  String get premiumSectionTracking => 'Verfolgung';

  @override
  String get premiumInfoTranslateLanguages =>
      'Für die Kartenerstellung stehen uns über 100 Sprachen zur Verfügung, darunter viele gesprochene Sprachen, aber auch Latein und Esperanto!';

  @override
  String get premiumInfoLessons =>
      'Nehmen Sie so viele Unterrichtsstunden, wie Sie möchten, um Ihre Karten zu üben.';

  @override
  String get premiumInfoCreationLimit =>
      'Jede neue Karte, Lemma-Neuerstellung oder Grammatikaufschlüsselung zählt als eine Generation. Premium beinhaltet ein viel höheres Tageslimit.';

  @override
  String get premiumInfoExportPrint =>
      'Exportieren und drucken Sie physische Karteikarten! Mit Optionen zum Gestalten der Karten nach Ihren Wünschen.';

  @override
  String get premiumInfoTopicIslands =>
      'Themendecks bündeln verwandte Karten und ermöglichen es Ihnen, bestimmte Themen fließend zu beherrschen.';

  @override
  String get premiumInfoStatistics =>
      'Tauchen Sie ein in nützliche Lernstatistiken, wie z. B. die Anzahl der beherrschten Wörter, und geben Sie so eine Schätzung des GER-Niveaus ab. Holen Sie sich Trophäen und konkurrieren Sie mit der Community.';

  @override
  String get premiumInfoAiImageCaption =>
      'Generieren Sie Bilder basierend auf einer bestimmten Bildunterschrift mit KI oder umgekehrt, um den Erstellungsprozess zu beschleunigen.';

  @override
  String get premiumInfoCustomizePrinting =>
      'Passen Sie die Art und Weise an, wie Karten als PDF exportiert werden sollen, z. B. das Format (auf A4 oder A7) oder die Titelkarte.';

  @override
  String get premiumInfoCustomizedLessons =>
      'Passen Sie Ihre Lektionen an bestimmte Karten und Themendecks an.';

  @override
  String get premiumInfoTrophies =>
      'Verdiene Trophäen und konkurriere mit der Community.';

  @override
  String get reportContentTitle => 'Inhalte melden';

  @override
  String get reportReasonLabel => 'Grund';

  @override
  String get reportReasonSpam => 'Spam oder Betrug';

  @override
  String get reportReasonHarassment => 'Belästigung oder Missbrauch';

  @override
  String get reportReasonIncorrect => 'Falsch oder irreführend';

  @override
  String get reportReasonCopyright => 'Urheberrecht oder geistiges Eigentum';

  @override
  String get reportReasonDuplicate => 'Doppelt oder von geringer Qualität';

  @override
  String get reportReasonOther => 'Andere';

  @override
  String get reportDetailsLabel => 'Details (optional)';

  @override
  String get reportAddScreenshot => 'Screenshot anhängen';

  @override
  String get reportRemoveScreenshot => 'Bild entfernen';

  @override
  String get reportSubmit => 'Bericht absenden';

  @override
  String get reportSubmitting => 'Senden…';

  @override
  String get reportSentSuccess => 'Bericht gesendet';

  @override
  String get reportErrorGeneric =>
      'Der Bericht konnte nicht gesendet werden. Bitte versuchen Sie es erneut.';

  @override
  String get reportLoadError =>
      'Der Berichtsstatus konnte nicht geladen werden. Bitte versuchen Sie es erneut.';

  @override
  String get reportRetry => 'Wiederholen';

  @override
  String get reportPendingIntroTitle => 'Wir haben Ihren Bericht erhalten';

  @override
  String get reportPendingIntroBody =>
      'Sie haben einen Bericht für diesen Inhalt eingereicht. Wir nehmen Ihre Bedenken ernst und unser Moderationsteam prüft Ihre Einreichung. Sobald die Überprüfung abgeschlossen ist, können Sie einen weiteren Bericht für diese Karte einreichen.';

  @override
  String get reportDetailsSectionTitle => 'Details melden';

  @override
  String get reportSubmittedAtLabel => 'Eingereicht';

  @override
  String get reportStatusLabel => 'Status';

  @override
  String get reportStatusValueNew => 'Zur Überprüfung in der Warteschlange';

  @override
  String get reportStatusValueInReview => 'Wird überprüft';

  @override
  String get reportScreenshotLabel => 'Screenshot';

  @override
  String get reportScreenshotLoadFailed => 'Bild konnte nicht geladen werden';

  @override
  String get reportViewNotesLabel => 'Notizen';

  @override
  String get reportOutcomeResolved =>
      'Wir haben Ihre Meldung geprüft und entsprechende Maßnahmen ergriffen.';

  @override
  String get reportOutcomeDismissed =>
      'Wir haben Ihre Meldung überprüft und sie ohne Richtlinienverstoß geschlossen.';

  @override
  String get dictionaryLongPressReport => 'Inhalte melden';

  @override
  String get dictionaryLongPressReportDisabled =>
      'Für die Meldung dieser Karte sind beide Sprachseiten erforderlich.';

  @override
  String get cardsOrAddFromCommunityDecks =>
      'Oder fügen Sie Karten aus Community-Decks hinzu';

  @override
  String get cardsAddMoreFromCommunityDecks =>
      'Fügen Sie weitere Karten aus Community-Decks hinzu';

  @override
  String grammarCatalogGroupReadProgress(int readCount, int totalCount) {
    return '$readCount von $totalCount';
  }

  @override
  String get grammarCatalogFavoritesSectionTitle => 'Favoriten';

  @override
  String get grammarCatalogFavoritesSectionSubtitle =>
      'Sammeln Sie hier Ihre Lieblingsartikel';

  @override
  String get grammarCatalogResumeLearningSectionTitle => 'Lernen Sie weiter';

  @override
  String get grammarCatalogStartLearningSectionTitle =>
      'Fangen Sie an zu lernen';

  @override
  String get grammarArticleButtonsAddToFavorites => 'Zu Favoriten hinzufügen';

  @override
  String get grammarArticleButtonsRemoveFromFavorites =>
      'Aus Favoriten entfernen';

  @override
  String get grammarArticleButtonsMarkAsRead => 'Als gelesen markieren';

  @override
  String get grammarArticleButtonsMarkAsUnread => 'Als ungelesen markieren';

  @override
  String get grammarArticleButtonsNextArticle => 'Nächster Artikel';

  @override
  String grammarArticleButtonsNextArticleCaption(String title) {
    return '$title';
  }

  @override
  String get grammarArticleScheduledNotice =>
      'Dieser Artikel ist zur Erstellung vorgesehen. Schau in ein paar Tagen wieder vorbei.';

  @override
  String get grammarArticleContinue => 'Weiter';

  @override
  String get grammarArticleFinish => 'Fertig';

  @override
  String get grammarArticleQuizMatchHint => 'Tap two matching cells.';

  @override
  String get grammarArticleQuizOrderHint =>
      'Tap the words in the correct order.';

  @override
  String get grammarArticlePracticeGenerating =>
      'Eine neue Übungssitzung ist bald fertig.';

  @override
  String get grammarArticlePracticeExhausted =>
      'Du hast heute alle Übungen zu diesem Artikel gemacht.';

  @override
  String get grammarArticleAdminRegenerate => 'Artikel neu generieren';

  @override
  String get grammarArticleAdminMoreQuestions => 'Weitere Fragen generieren';

  @override
  String get grammarArticleAdminRegenerated => 'Artikel aktualisiert.';

  @override
  String get grammarArticleAdminQuestionsExhausted =>
      'Dieser Artikel hat bereits die maximale Anzahl Übungsfragen.';

  @override
  String get grammarArticleQuizCloseReveal => 'Zeigen';

  @override
  String get grammarArticleQuizCloseHint => 'Tipp';

  @override
  String get grammarArticleQuizCloseEnter => 'Enter';

  @override
  String get grammarArticleQuizLike => 'Diese Frage ist hilfreich';

  @override
  String get grammarArticleQuizDislike => 'Diese Frage ist nicht hilfreich';

  @override
  String get offlineReconnectToContinue =>
      'Stellen Sie die Verbindung wieder her, um fortzufahren.';

  @override
  String get offlineReconnectAndRetry =>
      'Stellen Sie die Verbindung wieder her und versuchen Sie es erneut.';

  @override
  String get offlinePlaceholderTitle => 'Keine Verbindung';

  @override
  String get forceUpdateTitle => 'Update erforderlich';

  @override
  String get forceUpdateBody =>
      'Diese Version von Talivo wird nicht mehr unterstützt. Bitte aktualisieren Sie, um fortzufahren.';

  @override
  String get forceUpdateCta => 'Aktualisieren';

  @override
  String get cefrTrackVocabularyTitle => 'Wortschatz';

  @override
  String get cefrTrackTheoryTitle => 'Linguistik';

  @override
  String get cefrTrackCommunicationTitle => 'Kommunikation';

  @override
  String cefrTrackLevel(int level) {
    return 'Lvl $level';
  }

  @override
  String cefrTrackXpTowardNext(String xp, String remaining) {
    return '$xp XP · $remaining bis zum nächsten';
  }

  @override
  String cefrTrackXpComplete(String xp) {
    return '$xp XP';
  }

  @override
  String get cefrTrackNoLevel => 'noch kein Niveau';

  @override
  String get cefrTracksSubtitle => 'XP und GER';

  @override
  String get cefrMilestoneInfoLabel =>
      'Was du für das nächste GER-Niveau brauchst';

  @override
  String get cefrReachA1Hint => 'Sammle XP, um A1 zu erreichen';

  @override
  String get cefrMilestoneC2Heading => 'C2-Meisterschaft';

  @override
  String cefrMilestoneNextHeading(String level) {
    return 'Um $level zu erreichen';
  }

  @override
  String cefrMilestoneCards(String current, String target) {
    return 'Karten: $current / $target Wörter abgeschlossen';
  }

  @override
  String cefrMilestoneLessons(String current, String target) {
    return 'Lektionen: $current / $target gelesen';
  }

  @override
  String cefrMilestoneExercises(String current, String target) {
    return 'Übungen: $current / $target richtig';
  }

  @override
  String cefrMilestoneTalks(String current, String target) {
    return 'Talks: $current / $target Wörter gesendet';
  }

  @override
  String get cefrXpSourceHeading => 'So hast du diese XP verdient';

  @override
  String get cefrXpSourceNone => 'Noch keine XP';

  @override
  String cefrXpSourceLearnWord(String count, String xp) {
    return '$count Wörter gelernt · $xp XP';
  }

  @override
  String cefrXpSourceWordBin(String count, String xp) {
    return '$count Wort-Wiederholungen · $xp XP';
  }

  @override
  String cefrXpSourceGraduateWord(String count, String xp) {
    return '$count Wörter abgeschlossen · $xp XP';
  }

  @override
  String cefrXpSourceLearnSentence(String count, String xp) {
    return '$count Sätze gelernt · $xp XP';
  }

  @override
  String cefrXpSourceSentenceBin(String count, String xp) {
    return '$count Satz-Wiederholungen · $xp XP';
  }

  @override
  String cefrXpSourceGraduateSentence(String count, String xp) {
    return '$count Sätze abgeschlossen · $xp XP';
  }

  @override
  String cefrXpSourceLesson(String count, String xp) {
    return '$count Lektionen gelesen · $xp XP';
  }

  @override
  String cefrXpSourceExercise(String count, String xp) {
    return '$count Übungen richtig · $xp XP';
  }

  @override
  String cefrXpSourceTalksWord(String count, String xp) {
    return '$count Wörter gesendet · $xp XP';
  }
}
