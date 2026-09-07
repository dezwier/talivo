// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Italian (`it`).
class AppLocalizationsIt extends AppLocalizations {
  AppLocalizationsIt([String locale = 'it']) : super(locale);

  @override
  String aboutAfterInterval(Object interval) {
    return 'Dopo $interval';
  }

  @override
  String aboutBinLabel(Object number) {
    return 'Cestino $number';
  }

  @override
  String get aboutClose => 'Vicino';

  @override
  String get aboutCreateDrawerDescription =>
      'Qui è dove crei le tue carte.\n\nScegli un\'immagine dalla tua galleria e aggiungi una didascalia nella lingua che preferisci. Ti consigliamo di iniziare con frasi brevi e di introdurre nuovi vocaboli man mano che procedi. Non ci sono quasi limiti, quindi lascia fluire la tua creatività.\n\nLe carte possono essere arricchite con mazzi di argomenti, contesto opzionale (per traduzioni più accurate) e una fonte opzionale (ad esempio autore, mostrato sulla carta).\n\nUna volta pronto, premi il pulsante \"Crea\" e la tua carta verrà generata in pochi secondi. Vai su Carte per vederlo.';

  @override
  String get aboutDictionaryDrawerIntro =>
      'Qui è dove puoi sfogliare e gestire le tue carte.\n\nQui troverai le carte che hai creato tu stesso, le carte dei tuoi mazzi tematici e le carte dei mazzi della community che segui. Tocca qualsiasi carta per una visione più ravvicinata, quindi modifica o elimina dove necessario.\n\nPer impostazione predefinita, le carte vengono visualizzate nelle tue lingue native e in quelle di apprendimento dalle tue impostazioni. Tocca l\'icona dell\'altoparlante per ascoltare la pronuncia. Puoi anche visualizzare i simboli IPA (alfabeto fonetico internazionale) e le descrizioni opzionali per ulteriore contesto.\n\nIn basso a destra troverai fino a 3 pulsanti.';

  @override
  String get aboutDictionaryDrawerFilterButton => 'Pulsante filtro';

  @override
  String get aboutDictionaryDrawerFilterButtonBody =>
      'Usalo per controllare quali carte sono visibili e quali parti o lingue sono mostrate per carta. Qui è anche dove vengono gestiti i mazzi tematici: includi le tue isole, segui quelle pubbliche e condividi le tue isole con altri.';

  @override
  String get aboutDictionaryDrawerModeButton => 'Pulsante Apprendimento/Test';

  @override
  String get aboutDictionaryDrawerModeButtonBody =>
      'Cambia il modo in cui sono disposte le facce delle carte. Nella modalità Apprendimento, la parte anteriore mostra la tua lingua di apprendimento in tutti i dettagli e la parte posteriore mostra la tua lingua madre con una suddivisione grammaticale. In modalità Test, la parte anteriore mostra solo la frase nativa (come una flashcard fisica) e la parte posteriore rivela la traduzione completa, così puoi eseguire un autotest prima di girarla.';

  @override
  String get aboutDictionaryDrawerExportButton => 'Pulsante Esporta';

  @override
  String get aboutDictionaryDrawerExportButtonBody =>
      'Ti consente di esportare le carte visibili, in base alle impostazioni del filtro, in un PDF con stile in formato A7, adatto per la stampa su un mazzo di carte fisico.';

  @override
  String get aboutEffectiveLearningMethod => 'Metodo di apprendimento efficace';

  @override
  String get aboutEffectiveLearningMethodBody =>
      'Come spiegato nella parte successiva sulla scienza alla base dell\'acquisizione del linguaggio, i nostri esercizi sono progettati per aiutarti a memorizzare parole e frasi, con particolare attenzione alla pronuncia e alla connessione personale. Il cervello umano è in grado di trattenere molte cose: vogliamo sfruttare davvero questo potenziale.';

  @override
  String get aboutFunFactor => 'Fattore divertente';

  @override
  String get aboutFunFactorBody =>
      'Usare le tue immagini e frasi rende l\'apprendimento molto più coinvolgente. Molte persone hanno centinaia di foto sui loro telefoni che raramente vedono la luce. Talivo ne fa buon uso. Consideralo come il tuo mazzo di schede di memoria personali; un album fotografico che ti aiuta a costruire un vocabolario pertinente.';

  @override
  String get aboutGuideDrawerDescription =>
      'Corso è un percorso QCER di articoli brevi su pronuncia, scrittura, grammatica, significato e uso. Completa un livello per sbloccare il successivo. Apri il catalogo in qualsiasi momento per esplorare per argomento o QCER.';

  @override
  String get aboutHowItWorks => 'Come funziona';

  @override
  String get aboutHowItWorksBullets =>
      '• Le carte appena apprese iniziano nel contenitore 1\n• Le carte corrette vengono spostate nel contenitore successivo\n• Le carte errate vengono spostate verso il basso di 2 contenitori (o del contenitore 1)\n• Raggiungere il contenitore 8 gradua la carta\n• Le carte nei contenitori più alti vengono riviste meno spesso';

  @override
  String get aboutIntroduction => 'Introduzione';

  @override
  String get aboutIpaMoreInfo => 'Maggiori informazioni';

  @override
  String get aboutIpaTitle => 'Alfabeto fonetico internazionale (IPA)';

  @override
  String get aboutIpaWhatIs =>
      'L\'alfabeto fonetico internazionale (IPA) è un sistema standardizzato di notazione fonetica: un simbolo per suono distinto. È gestito dall\'International Phonetic Association e utilizzato in tutto il mondo per trascrivere i suoni di qualsiasi lingua. Imparare l\'IPA ti offre un modo preciso e inequivocabile per leggere e produrre la pronuncia.';

  @override
  String get aboutIpaWhyEssential =>
      'Nell\'acquisizione del linguaggio, l\'IPA è essenziale perché fornisce un obiettivo coerente per la pronuncia attraverso accenti e lingue, colma il divario tra ortografia e suono (specialmente nelle ortografie irregolari), supporta l\'autocorrezione e la pratica di ascolto e si allinea con un approccio incentrato sulla pronuncia, come quello che Talivo utilizza su ogni carta.';

  @override
  String get aboutLearnIntro =>
      'Qui è dove impari le tue carte, con tutto il loro vocabolario e le caratteristiche linguistiche.\n\nLe lezioni e le revisioni sono progettate per farti conoscere le nuove traduzioni e per conservarle nella memoria a lungo termine. Le carte vengono posizionate in contenitori, i cosiddetti contenitori Leitner e l\'obiettivo è spostare le carte verso l\'alto per \"graduarle\".';

  @override
  String get aboutLeitnerDescription =>
      'Il Sistema Leitner è un metodo di apprendimento a ripetizione distanziata. Le carte sono organizzate in contenitori in base a quanto bene le conosci. Quando rispondi correttamente, le carte vengono spostate nei contenitori più alti con tempi di revisione più lunghi. Quando rispondi in modo errato, le carte vengono spostate nei contenitori inferiori per una revisione più frequente.';

  @override
  String get aboutMissionIntro =>
      'Vogliamo aiutare le persone a imparare una lingua in modo divertente ed efficace. Ecco come lo facciamo.';

  @override
  String get aboutPersonalConnection => 'Connessione personale';

  @override
  String get aboutPersonalConnectionBody =>
      'Crea le tue flashcard. Man mano che usi le tue foto e didascalie, crei connessioni più forti e le conservi più a lungo. Laddove altre app mostrano solo parole, riteniamo fondamentale arricchirle con immagini, suoni e ricordi. Inoltre, l’uso di frasi anziché di parole introduce un contesto di vita reale e attiva più connessioni.';

  @override
  String get aboutProfileDrawerDescription =>
      'Qui è dove trovi il tuo profilo, le classifiche e le impostazioni dell\'account.';

  @override
  String get aboutPronunciationFirst => 'Prima la pronuncia';

  @override
  String get aboutPronunciationFirstBody =>
      'Comprendere il sistema sonoro della tua lingua di destinazione è fondamentale per sembrare un madrelingua. Ecco perché ogni carta viene fornita con la registrazione audio e i simboli della pronuncia IPA. Ti consigliamo inoltre vivamente di utilizzare il microfono della tastiera per registrare i tuoi input negli esercizi di cloze libero.';

  @override
  String get aboutReasonOfExistence => 'Ragione dell\'esistenza';

  @override
  String get aboutReviewIntervalsBins =>
      'Intervalli di revisione (raccoglitori 1–15)';

  @override
  String get aboutScienceBehindLanguageAcquisition =>
      'La scienza dietro l’acquisizione del linguaggio';

  @override
  String get aboutScienceIntro =>
      'Talivo si basa su 4 principi che rendono l\'apprendimento delle lingue più efficace.';

  @override
  String get aboutSpacedRepetition => 'Ripetizione distanziata';

  @override
  String get aboutSpacedRepetitionBody =>
      'Le revisioni vengono programmate utilizzando il sistema Leitner in modo da vedere le carte quando stai per dimenticarle. Ciò rafforza la fidelizzazione a lungo termine senza perdere tempo con materiale che già conosci. Esercizi completi per spostare le carte nei contenitori e graduarle.';

  @override
  String get aboutStructure => 'Struttura';

  @override
  String get aboutPolicies => 'Politiche';

  @override
  String get aboutTalivo => 'Informazioni su Talivo';

  @override
  String get aboutTimeUnitDay => 'giorno';

  @override
  String get aboutTimeUnitDays => 'giorni';

  @override
  String get aboutTimeUnitHour => 'ora';

  @override
  String get aboutTimeUnitHours => 'ore';

  @override
  String get aboutTimeUnitMonth => 'mese';

  @override
  String get aboutTimeUnitMonths => 'mesi';

  @override
  String get aboutTimeUnitWeek => 'settimana';

  @override
  String get aboutTimeUnitWeeks => 'settimane';

  @override
  String get aboutTopicIslandsScience => 'Mazzi di argomenti';

  @override
  String get aboutTopicIslandsScienceBody =>
      'Costruisci piccole isole di vocabolario e frasi attorno ad argomenti che ti interessano: presentandoti, interazioni di lavoro, interazioni di viaggio, citazioni famose o qualsiasi scenario che desideri padroneggiare. Ogni raccolta di argomenti mantiene il linguaggio correlato in un unico posto in modo da poter esercitarsi nel contesto.';

  @override
  String aboutVersionLabel(Object version) {
    return 'Versione $version';
  }

  @override
  String get aboutWelcomeSubtitle =>
      'Il tuo compagno di apprendimento che applica la scienza dietro l\'acquisizione della lingua in modo divertente, efficace e personale.';

  @override
  String get aboutWelcomeToTalivo => 'Benvenuto su Talivo';

  @override
  String get aboutWhatIsLeitner => 'Cos\'è il sistema Leitner?';

  @override
  String get authChooseUsername => 'Scegli un nome utente';

  @override
  String get authCreateAccountButton => 'Creare un account';

  @override
  String get authCreateAnAccount => 'Creare un account';

  @override
  String get authDebugQuickLogin => 'Debug: accesso rapido';

  @override
  String get authEmailLabel => 'E-mail';

  @override
  String get authEmailRequired => 'L\'e-mail è obbligatoria';

  @override
  String get authEnterEmail => 'Inserisci il tuo indirizzo email';

  @override
  String get authOrContinueWith => 'o continuare con';

  @override
  String get authPasswordCreateHint => 'Crea una password (minimo 6 caratteri)';

  @override
  String get authPasswordHint => 'Inserisci la tua password';

  @override
  String get authPasswordLabel => 'Password';

  @override
  String get authPasswordMin6Characters =>
      'La password deve contenere almeno 6 caratteri';

  @override
  String get authPasswordsDoNotMatch => 'Le password non corrispondono';

  @override
  String get authSelectLearningLanguage =>
      'Seleziona la lingua di apprendimento';

  @override
  String get authSelectNativeAndLearningLanguage =>
      'Seleziona la lingua madre e quella di apprendimento';

  @override
  String get authSelectNativeLanguage => 'Seleziona la lingua madre';

  @override
  String get authSignIn => 'Registrazione';

  @override
  String get authSignUp => 'Iscrizione';

  @override
  String get authAccountNotFoundGoToSignUp =>
      'Questa email non è registrata. Vai alla scheda Iscriviti per creare un account.';

  @override
  String get authGoToSignUpButton => 'Vai su Iscriviti';

  @override
  String get authEmailHint => 'Inserisci la tua email';

  @override
  String get authForgotPassword => 'Ha dimenticato la password?';

  @override
  String get authForgotPasswordDialogTitle => 'Reimposta la password';

  @override
  String get authForgotPasswordDialogMessage =>
      'Inserisci la tua email e ti invieremo un link per reimpostare la password.';

  @override
  String get authSendResetLink => 'Invia collegamento di reimpostazione';

  @override
  String get authResetEmailSent =>
      'Controlla la tua email per un collegamento per reimpostare la password.';

  @override
  String get authValidEmail => 'Inserisci un\'e-mail valida';

  @override
  String get authWelcomeBack => 'Bentornato';

  @override
  String get authSessionExpired =>
      'Sessione scaduta. Effettua nuovamente l\'accesso.';

  @override
  String get authDontHaveAccountHeadToSignUp =>
      'Non hai un account? Iscrizione!';

  @override
  String get authAlreadyHaveAccountHeadToSignIn =>
      'Hai già un account? Registrazione!';

  @override
  String get authLanguageOnboardingTitle => 'Le tue lingue';

  @override
  String get authLanguageOnboardingNativeQuestion =>
      'Qual è la tua lingua madre?';

  @override
  String get authLanguageOnboardingLearningQuestion =>
      'Quale lingua vuoi imparare?';

  @override
  String get commonCancelButton => 'Cancellare';

  @override
  String get commonCheckingQuota => 'Verifica quota…';

  @override
  String get commonClearTooltip => 'Chiaro';

  @override
  String get commonContinueButton => 'Continuare';

  @override
  String get commonCopiedToClipboard => 'Copiato';

  @override
  String get commonDeleteButton => 'Eliminare';

  @override
  String get commonEditButton => 'Modificare';

  @override
  String get commonManageButton => 'Gestisci';

  @override
  String commonMinutesShort(Object count) {
    return '$count min';
  }

  @override
  String get commonPleaseEnterTitle => 'Inserisci un titolo';

  @override
  String get commonRetry => 'Riprova';

  @override
  String get commonSaveButton => 'Salva';

  @override
  String get commonSummaryCreated => 'Creato';

  @override
  String get commonSummaryGraduated => 'Laureato';

  @override
  String get commonSummaryLearning => 'Apprendimento';

  @override
  String get commonSummaryWords => 'Parole';

  @override
  String get commonTips => 'Consigli';

  @override
  String get commonTutorialDone => 'Fatto';

  @override
  String get commonTutorialNext => 'Prossimo';

  @override
  String get commonTutorialPrevious => 'Precedente';

  @override
  String get lemmaActionGrammarLabel => 'Microarticoli';

  @override
  String get grammarBreakdownTitle => 'Ripartizione grammaticale';

  @override
  String get grammarBreakdownTooltip => 'Ripartizione grammaticale';

  @override
  String get grammarBreakdownSignInRequired =>
      'Accedi per visualizzare la suddivisione delle funzionalità della lingua';

  @override
  String get grammarBreakdownLoadError =>
      'Impossibile caricare la suddivisione delle funzionalità della lingua';

  @override
  String get grammarBreakdownPhraseLanguageMismatch =>
      'Aggiungi una traduzione nella tua lingua di apprendimento in modo che le spiegazioni possano rimanere nella tua lingua madre.';

  @override
  String get grammarBreakdownDailyLimitReached =>
      'Limite giornaliero raggiunto. Si reimposta a mezzanotte nel tuo fuso orario.';

  @override
  String get grammarBreakdownAdminRegenerateSheetTitle =>
      'Rigenerare la ripartizione';

  @override
  String get grammarBreakdownAdminRegenerateSheetBody =>
      'Recupera una nuova suddivisione dal server. Gli account amministratore non sono limitati dalla quota giornaliera.';

  @override
  String get grammarBreakdownAdminRegenerateButton => 'Rigenerare';

  @override
  String get lemmaRegenerateQuotaExceeded =>
      'Nessuna carta rimasta oggi. Riprovare domani.';

  @override
  String lemmaRegenerateError(Object error) {
    return 'Impossibile rigenerare la carta: $error';
  }

  @override
  String get createAdvancedLabel => 'Avanzato';

  @override
  String get createAttributionHint =>
      'per esempio. autore o credito fotografico';

  @override
  String get createAttributionLabel => 'Fonte';

  @override
  String get createContextTooltip =>
      'Fornisci un po\' di contesto per effettuare traduzioni più accurate. Ciò può includere genere, formalità, registro, ecc.';

  @override
  String get createSourceTooltip =>
      'Fornisci una fonte quando applicabile, ad esempio un autore. Questo verrà mostrato sulla carta ed è solo decorativo.';

  @override
  String get createCaptionHint => 'Inserisci in qualsiasi lingua';

  @override
  String get createCaptionLabel => 'Parola o frase';

  @override
  String get createConceptPhraseTooltip =>
      'Fornisci una parola o una frase per creare una carta. Può essere in qualsiasi lingua e verrà tradotto nella tua lingua di apprendimento.';

  @override
  String get createCaptionRequired => 'Inserisci una didascalia';

  @override
  String get createLoggedOutCaption => 'Accedi per creare le tue carte';

  @override
  String get createLoggedOutCaptionPlaceholder => 'Crea le tue carte';

  @override
  String get createCardButton => 'Crea carta';

  @override
  String get createCardTitle => 'Crea carte';

  @override
  String get createCardsButton => 'Crea carte';

  @override
  String get createDrawerIncompleteSlot =>
      '1 carta necessita di un\'immagine e/o di una didascalia.';

  @override
  String createDrawerIncompleteSlots(Object count) {
    return 'Le carte $count necessitano di un\'immagine e/o di una didascalia.';
  }

  @override
  String get createGenerateCaptions => 'Genera didascalie';

  @override
  String get createGenerateButtonLabel => 'Generare';

  @override
  String get createGenerateCaptionsNoImages =>
      'Nessuna immagine senza didascalia da generare.';

  @override
  String get createGenerateCaptionDialogTitle => 'Genera didascalia';

  @override
  String get createGenerateCaptionThisImageOnly => 'Solo questa immagine';

  @override
  String get createGenerateCaptionAllWithoutCaption =>
      'Tutte le immagini senza didascalia';

  @override
  String get createGenerateCaptionAddImageFirst =>
      'Aggiungi prima un\'immagine.';

  @override
  String get createMaxCardsPerBatchHint =>
      'Puoi creare solo 20 carte alla volta.';

  @override
  String get createConceptDeleteMessage =>
      'Sei sicuro di voler eliminare questa carta? Ciò eliminerà tutto il processo di apprendimento correlato.';

  @override
  String get createConceptDeleteTitle => 'Elimina carta';

  @override
  String get createConceptDeletedSuccessfully =>
      'Concetto eliminato correttamente';

  @override
  String get createCreateButton => 'Creare';

  @override
  String get createCreateTopicIslandTitle => 'Crea un mazzo di argomenti';

  @override
  String get createNewDeck => 'Nuovo mazzo';

  @override
  String get createAddOwnTopicDeckSubtitle => 'Crea il tuo mazzo di argomenti';

  @override
  String get createAddCommunityDeckSubtitle =>
      'Aggiungi un mazzo della community esistente';

  @override
  String createTopicIslandsLimitReached(int limit) {
    return 'Come utente gratuito hai raggiunto il numero massimo di mazzi di argomenti posseduti in $limit. Ottieni premium per mazzi di argomenti illimitati.';
  }

  @override
  String get createDescriptionHint =>
      'Facoltativo: genere, formalità, registro, ecc.';

  @override
  String get createDescriptionLabel => 'Contesto';

  @override
  String get createEditConceptCaptionHint => 'Inserisci la frase concettuale';

  @override
  String get createEditConceptDescriptionHint =>
      'Genere, formalità, registro, ecc.';

  @override
  String get createEditConceptTitle => 'Modifica carta';

  @override
  String get createEditQuotaExceededMessage =>
      'Non hai più carte oggi. La modifica della frase genererebbe una nuova carta ma il tuo limite giornaliero verrà raggiunto. Riprovare domani.';

  @override
  String createEditQuotaInfoNoLimit(Object remaining) {
    return 'Procedendo con questa modifica genererai una nuova carta e utilizzerai 1 del tuo limite giornaliero. Hai $remaining rimasto oggi.';
  }

  @override
  String createEditQuotaInfoWithLimit(Object remaining, Object limit) {
    return 'Procedendo con questa modifica genererai una nuova carta e utilizzerai 1 del tuo limite giornaliero. Ti restano $remaining di $limit oggi.';
  }

  @override
  String get createFailedToCreateConcept => 'Impossibile creare il concetto';

  @override
  String createFailedToDeleteConcept(Object error) {
    return 'Impossibile eliminare il concetto: $error';
  }

  @override
  String get createHowToCreateCard => 'Come creare una carta';

  @override
  String get createImagePickError =>
      'Errore nella raccolta/caricamento dell\'immagine';

  @override
  String get createImageUploadFailed => 'Impossibile caricare l\'immagine';

  @override
  String get createImageUploadSuccess => 'Immagine caricata correttamente';

  @override
  String get createScreenDescription =>
      'Genera nuove flashcard creando concetti con frasi in ogni lingua. Aggiungi immagini e audio per migliorare la tua esperienza di apprendimento.';

  @override
  String get createScreenTitle => 'Crea flashcard';

  @override
  String get createSetPhotoDateAndTime => 'Imposta la data e l\'ora della foto';

  @override
  String get createTutorialButton =>
      'Tocca qui per creare la tua carta. Sarà presto disponibile nel dizionario.';

  @override
  String get createTutorialCaption =>
      'Inserisci o genera una didascalia in qualsiasi lingua. Questo verrà tradotto per creare una carta.';

  @override
  String get createTutorialImage =>
      'Tocca l\'anteprima dell\'immagine per selezionare fino a 20 immagini dalla tua galleria.';

  @override
  String get createTutorialIntro =>
      'Crea una carta\n\nQui è dove crei nuove carte. Aggiungi un numero qualsiasi di immagini, scrivi o genera didascalie in qualsiasi lingua e, facoltativamente, assegna gruppi di argomenti.\n\nLa tua carta verrà generata con traduzioni, simboli IPA, descrizioni e audio. Una volta pronti, verranno visualizzati nel tuo dizionario.';

  @override
  String get createTutorialTopics =>
      'Facoltativamente, crea mazzi di argomenti per classificare le tue carte.';

  @override
  String get dictionaryCardShowMore => 'Mostra di più';

  @override
  String get dictionaryCardShowLess => 'Mostra meno';

  @override
  String get dictionaryCardsFabLearningMode => 'Apprendimento';

  @override
  String get dictionaryCardsFabTestingMode => 'Test';

  @override
  String get dictionaryConceptPlural => 'concetti';

  @override
  String get dictionaryConceptSingular => 'concetto';

  @override
  String get dictionaryExportBackLabel => 'Indietro:';

  @override
  String get dictionaryExportButton => 'Esportare';

  @override
  String get dictionaryExportDescription =>
      'I concetti che corrispondono ai filtri attuali verranno esportati come schede A7.';

  @override
  String dictionaryExportError(Object error) {
    return 'Errore: $error';
  }

  @override
  String get dictionaryExportFlashcardsTitle => 'Carte di esportazione';

  @override
  String get dictionaryExportFrontLabel => 'Anteriore:';

  @override
  String get dictionaryExportWhatWillBeExported => 'Cosa verrà esportato?';

  @override
  String get dictionaryExportPreparingHint =>
      'L\'esportazione è pronta. Riceverai una notifica quando disponibile. Puoi chiudere questo cassetto.';

  @override
  String dictionaryExportWeeklyLimitReached(int limit) {
    return 'Come utente gratuito puoi esportare fino a $limit a settimana. Ottieni premium per esportazioni illimitate e design di carte personalizzate.';
  }

  @override
  String get dictionaryExportArrangeForA4 => 'Organizzare la stampa A4';

  @override
  String get dictionaryExportArrangeForA4Description =>
      '8 biglietti A7 per foglio A4 (4×2, orizzontale), retro sul retro allineato per la stampa fronte-retro.';

  @override
  String get dictionaryExportAddTitleCard => 'Aggiungi intertitolo';

  @override
  String get dictionaryExportAddTitleCardDescription =>
      'La prima carta è una copertina con una griglia di immagini di carte.';

  @override
  String get dictionaryExportAddTitleCardNeedSix =>
      'Sono necessarie almeno 6 carte';

  @override
  String get dictionaryFailedToExportFlashcards =>
      'Impossibile esportare le flashcard';

  @override
  String get dictionaryFilteredLabel => 'filtrato';

  @override
  String get dictionaryLongPressEditDisabled =>
      'Puoi modificare solo le schede che hai creato o le schede degli argomenti condivisi con te come comproprietario.';

  @override
  String get dictionaryLongPressLearnSetLanguage =>
      'Imposta la lingua di apprendimento nel Profilo per apprendere questa scheda.';

  @override
  String get dictionaryLongPressLearnNoLemma =>
      'Aggiungi prima una traduzione nella tua lingua di apprendimento.';

  @override
  String get dictionaryLogInToBrowseCards =>
      'Accedi per sfogliare le tue carte';

  @override
  String get dictionaryFlashcardsExportedSuccessfully =>
      'Flashcard esportate con successo';

  @override
  String get dictionaryGeneratingLemmas => 'Scheda generatrice';

  @override
  String get dictionaryCardContentPending => 'Traduzione in attesa';

  @override
  String get dictionaryHowToUseDictionary => 'Come utilizzare il Dizionario';

  @override
  String get dictionaryNoConceptsToExport =>
      'Nessun concetto trovato da esportare con i filtri attuali';

  @override
  String get dictionaryScreenDescription =>
      'Sfoglia e gestisci il tuo vocabolario. Cerca, filtra e organizza le tue flashcard per argomento, lingua e altro.';

  @override
  String get dictionarySetNativeAndLearningLanguageToExport =>
      'Abilita almeno due lingue nelle impostazioni di visibilità del filtro da esportare.';

  @override
  String get dictionaryTutorialFilter =>
      'Filtra quali schede vengono visualizzate per argomento, stato di apprendimento e ricerca.';

  @override
  String get dictionaryTutorialCard =>
      'Questa carta è un esempio. Toccala per girarla, o tieni premuto per altre azioni.';

  @override
  String get dictionaryTutorialLearnTest =>
      'Passa da Apprendimento a Test. In Test la risposta è nascosta così puoi metterti alla prova.';

  @override
  String get dictionaryTutorialCreate =>
      'Crea nuove flashcard da una foto o da un testo.';

  @override
  String get dictionaryTutorialGenerated =>
      'Questa è la parte generata: la traduzione, i simboli della pronuncia IPA e una descrizione, per impostazione predefinita sia nella tua lingua madre che in quella di apprendimento.';

  @override
  String get dictionaryTutorialImageCaption =>
      'Questa è l\'immagine e la didascalia che hai fornito (o qualcun altro).';

  @override
  String get dictionaryTutorialIntro =>
      'Dizionario\n\nQuesto è il tuo dizionario: tutte le carte che stai imparando in un unico posto.\n\nSfoglia e cerca le tue schede, filtra per argomento o stato e genera o esporta contenuti.';

  @override
  String get dictionaryVisibilityLabel => 'Visibilità';

  @override
  String get dictionaryVisibilitySortLabel => 'ORDINARE';

  @override
  String get dictionarySortRandom => 'Casuale';

  @override
  String get dictionarySortAlphabetical => 'Alfa';

  @override
  String get dictionarySortRecent => 'Recente';

  @override
  String get dictionarySortOldest => 'Il più antico';

  @override
  String get filterAllOff => 'Tutto spento';

  @override
  String get filterAllOn => 'Tutto acceso';

  @override
  String get filterCardFiltersTitle => 'Filtri delle carte';

  @override
  String get filterFiltersTitle => 'Filtri';

  @override
  String filterSheetCountPair(int filtered, int total) {
    return '$filtered da $total';
  }

  @override
  String get filterNoTopicsAvailable => 'Nessun argomento disponibile';

  @override
  String get filterNoTopicChip => 'Nessun argomento';

  @override
  String get filterNoTopicDescription =>
      'Carte che non appartengono ad alcun mazzo tematico';

  @override
  String get filterSearchHint => 'Ricerca...';

  @override
  String get filterStatusDue => 'Dovuto';

  @override
  String get filterStatusGraduated => 'Laureato';

  @override
  String get filterStatusLearning => 'Apprendimento';

  @override
  String get filterStatusNew => 'Nuovo';

  @override
  String get filterStatusSectionLabel => 'STATO';

  @override
  String get filterTypeSectionLabel => 'TIPO';

  @override
  String get filterTypeWords => 'Parole';

  @override
  String get filterTypeSentences => 'Frasi';

  @override
  String get langAr => 'Arabo (MSA)';

  @override
  String get langEg => 'Arabo (egiziano)';

  @override
  String get langPd => 'Arabo (palestinese)';

  @override
  String get langSh => 'Arabo (levantino)';

  @override
  String get langMa => 'Arabo (magrebino)';

  @override
  String get langAe => 'Arabo (del Golfo)';

  @override
  String get langDe => 'Tedesco';

  @override
  String get langEs => 'Spagnolo (Spagna)';

  @override
  String get langXl => 'Spagnolo (America Latina)';

  @override
  String get langFr => 'Francese';

  @override
  String get langIt => 'Italiano';

  @override
  String get langJa => 'Giapponese';

  @override
  String get langPt => 'Portoghese (Portogallo)';

  @override
  String get langBr => 'Portoghese (Brasile)';

  @override
  String get langJv => 'Giavanese';

  @override
  String get langMn => 'Mongolo';

  @override
  String get langSr => 'Serbo';

  @override
  String get langBs => 'Bosniaco';

  @override
  String get langGa => 'Irlandese (gaelico)';

  @override
  String get langTr => 'Turco';

  @override
  String get langHi => 'Hindi';

  @override
  String get langNo => 'Norvegese';

  @override
  String get langSv => 'Svedese';

  @override
  String get langFi => 'Finlandese';

  @override
  String get langIs => 'Islandese';

  @override
  String get langZh => 'Cinese mandarino';

  @override
  String get langTh => 'Thailandese';

  @override
  String get langDa => 'Danese';

  @override
  String get langEl => 'Greco';

  @override
  String get langPl => 'Polacco';

  @override
  String get langUk => 'Ucraino';

  @override
  String get langRu => 'Russo';

  @override
  String get langHe => 'Ebraico';

  @override
  String get langRo => 'Rumeno';

  @override
  String get langEv => 'Elfico (sindarin)';

  @override
  String get langEo => 'Esperanto';

  @override
  String get langEe => 'Estone';

  @override
  String get langLv => 'Lettone';

  @override
  String get langBn => 'Bengalese';

  @override
  String get langCa => 'Catalano';

  @override
  String get langCs => 'Ceco';

  @override
  String get langFa => 'Persiano';

  @override
  String get langGu => 'Gujarati';

  @override
  String get langHu => 'Ungherese';

  @override
  String get langHk => 'Cantonese';

  @override
  String get langId => 'Indonesiano';

  @override
  String get langKo => 'Coreano';

  @override
  String get langMr => 'Marathi';

  @override
  String get langMs => 'Malese';

  @override
  String get langSw => 'Swahili';

  @override
  String get langTa => 'Tamil';

  @override
  String get langTe => 'Telugu';

  @override
  String get langTl => 'Filipino';

  @override
  String get langUr => 'Urdu';

  @override
  String get langVi => 'Vietnamita';

  @override
  String get langWu => 'Wu (shanghaiense)';

  @override
  String get langPa => 'Punjabi';

  @override
  String get langMy => 'Birmano';

  @override
  String get langKm => 'Khmer';

  @override
  String get langNe => 'Nepalese';

  @override
  String get langAf => 'Afrikaans';

  @override
  String get langSi => 'Singalese';

  @override
  String get langHr => 'Croato';

  @override
  String get langBg => 'Bulgaro';

  @override
  String get langSk => 'Slovacco';

  @override
  String get langSl => 'Sloveno';

  @override
  String get langSq => 'Albanese';

  @override
  String get langAm => 'Amarico';

  @override
  String get langHa => 'Hausa';

  @override
  String get langYo => 'Yoruba';

  @override
  String get langIg => 'Igbo';

  @override
  String get langOm => 'Oromo';

  @override
  String get langSo => 'Somalo';

  @override
  String get langMg => 'Malgascio';

  @override
  String get langZu => 'Zulu';

  @override
  String get langXh => 'Xhosa';

  @override
  String get langTi => 'Tigrino';

  @override
  String get langKn => 'Kannada';

  @override
  String get langMl => 'Malayalam';

  @override
  String get langOr => 'Odia';

  @override
  String get langLo => 'Lao';

  @override
  String get langPs => 'Pashto';

  @override
  String get langSd => 'Sindhi';

  @override
  String get langKk => 'Kazako';

  @override
  String get langUz => 'Uzbeco';

  @override
  String get langAz => 'Azerbaigiano';

  @override
  String get langKu => 'Curdo';

  @override
  String get langMk => 'Macedone';

  @override
  String get langBe => 'Bielorusso';

  @override
  String get langMt => 'Maltese';

  @override
  String get langGd => 'Gaelico scozzese';

  @override
  String get langCy => 'Gallese';

  @override
  String get langHy => 'Armeno';

  @override
  String get langKa => 'Georgiano';

  @override
  String get langEu => 'Basco';

  @override
  String get langTg => 'Tagico';

  @override
  String get langKy => 'Kirghiso';

  @override
  String get langTk => 'Turkmeno';

  @override
  String get langBo => 'Tibetano';

  @override
  String get langIa => 'Interlingua';

  @override
  String get langLa => 'Latino';

  @override
  String get langUs => 'Inglese (americano)';

  @override
  String get langNd => 'Olandese (Paesi Bassi)';

  @override
  String get langSa => 'Sanscrito';

  @override
  String get langAg => 'Greco antico';

  @override
  String get langOn => 'Norreno';

  @override
  String get langMi => 'Māori';

  @override
  String get langDt => 'Dothraki';

  @override
  String get langHv => 'Alto Valyriano';

  @override
  String get langPi => 'Pali';

  @override
  String get langOe => 'Inglese antico';

  @override
  String get langWy => 'Cinese classico';

  @override
  String get langBh => 'Ebraico biblico';

  @override
  String get langCu => 'Slavo ecclesiastico antico';

  @override
  String get langSectionLearning => 'La tua lingua di studio';

  @override
  String get langSectionLearningPlural => 'Le tue lingue di studio';

  @override
  String get langSectionLiving => 'Lingue vive';

  @override
  String get langSectionAncient => 'Lingue antiche';

  @override
  String get langSectionFantasy => 'Lingue fantasy';

  @override
  String get leaderboardCountLabelCards => 'carte';

  @override
  String get leaderboardCountLabelWords => 'parole';

  @override
  String get leaderboardErrorLoadingLeaderboards =>
      'Errore durante il caricamento delle classifiche';

  @override
  String get leaderboardFilterAllLanguages => 'Tutte le lingue';

  @override
  String get leaderboardFilterTooltip => 'Filtro';

  @override
  String get leaderboardLanguageLearnersTitle => 'Studenti di lingue';

  @override
  String get leaderboardLeaderboardCreated => 'Creato';

  @override
  String get leaderboardLeaderboardGraduated => 'Laureato';

  @override
  String get leaderboardLeaderboardLearning => 'Apprendimento';

  @override
  String get leaderboardLeaderboardLoadFailed =>
      'Impossibile caricare la classifica';

  @override
  String get leaderboardPleaseLogInToViewProfiles =>
      'Effettua il login per visualizzare i profili utente';

  @override
  String get leaderboardTimeFrameThisYear => 'Anno';

  @override
  String get leaderboardTimeFrameThisMonth => 'Mese';

  @override
  String get leaderboardTimeFrameThisWeek => 'Settimana';

  @override
  String get leaderboardNext => 'Prossimo';

  @override
  String get leaderboardPrevious => 'Precedente';

  @override
  String get leaderboardUnknownError => 'Errore sconosciuto';

  @override
  String get leaderboardPremiumTrophiesMessage =>
      'Chiunque può competere nelle classifiche. Gli utenti Premium vedono i loro trofei mostrati nella pagina del profilo.';

  @override
  String get learnDueForReview => 'Dovuto';

  @override
  String get learnBinWithNewCards => 'Nuove carte';

  @override
  String get learnBinDrawerEmptyTitle => 'Nessuna carta in questo contenitore';

  @override
  String get learnBinDrawerEmptyHint =>
      'Rivedi le carte del contenitore precedente per vederle qui';

  @override
  String learnReviewInTime(Object time) {
    return 'Tempo di revisione: $time';
  }

  @override
  String get learnGraduatedCards => 'Laureato';

  @override
  String get learnHowToUseLearn => 'Come utilizzare la schermata Impara';

  @override
  String get learnLearningCards => 'Apprendimento';

  @override
  String get learnNewCards => 'Nuovo';

  @override
  String get learnCardsPerBinTitle => 'Carta e contenitori';

  @override
  String get learnScreenDescription =>
      'Esercitati con le flashcard utilizzando la ripetizione spaziata. Inizia una lezione per rivedere nuove carte o rafforzare ciò che hai già imparato.';

  @override
  String get guideScreenDescription =>
      'Brevi articoli su suoni, scrittura, grammatica, significato e uso della lingua.';

  @override
  String get courseScreenDescription =>
      'Segui il percorso QCER e leggi gli articoli un passo alla volta. Apri il catalogo in qualsiasi momento per esplorare liberamente.';

  @override
  String get courseOpenCatalog => 'Catalogo';

  @override
  String get courseCatalogUpdateTooltip => 'Aggiorna il catalogo del corso';

  @override
  String get courseCatalogUpdateTitle => 'Aggiornare il catalogo del corso?';

  @override
  String get courseCatalogUpdateMessage =>
      'È disponibile un catalogo più recente. Preferiti e progresso di lettura verranno mantenuti.';

  @override
  String get courseCatalogUpdateConfirm => 'Aggiorna';

  @override
  String get courseContinue => 'Continua';

  @override
  String get courseCategoryBasics => 'Basi';

  @override
  String get courseCategoryLetters => 'Lettere';

  @override
  String get courseCategorySounds => 'Suoni';

  @override
  String get courseCategoryWords => 'Parole';

  @override
  String get courseCategorySentences => 'Frasi';

  @override
  String get courseCategoryMeaning => 'Significato';

  @override
  String get courseCategoryContext => 'Contesto';

  @override
  String get courseCategoryConversations => 'Conversazione';

  @override
  String get courseCategoryPractice => 'Pratica';

  @override
  String get coursePracticeEmpty =>
      'Non ci sono ancora domande per questa pratica.';

  @override
  String get courseNextLesson => 'Prossima lezione';

  @override
  String get coursePracticeSmallPrint => 'Ripassa tutto finora';

  @override
  String get coursePracticeStart => 'Inizia pratica';

  @override
  String get courseContinueLesson => 'Continua lezione';

  @override
  String get coursePracticeWhatYouKnow => 'Pratica quello che sai';

  @override
  String coursePracticeReadyCount(int count) {
    return '$count lezioni completate pronte da praticare';
  }

  @override
  String get courseFullCatalogTitle => 'Catalogo completo';

  @override
  String get courseFullCatalogSubtitle => 'Sfoglia tutte le lezioni';

  @override
  String courseFavoritesSavedCount(int count) {
    return '$count salvate';
  }

  @override
  String get coursePathTitle => 'Percorso del corso';

  @override
  String courseLessonBadge(String cefr, int number) {
    return '$cefr · LEZIONE $number';
  }

  @override
  String coursePracticeBadge(String cefr) {
    return '$cefr · PRATICA';
  }

  @override
  String courseLevelProgressLabel(String cefr) {
    return 'Progresso $cefr';
  }

  @override
  String courseLessonMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get courseCompleteTitle => 'Corso completato';

  @override
  String get courseCompleteSubtitle => 'Hai finito ogni lezione';

  @override
  String get courseHowToUseCourse => 'Come usare la schermata Corso';

  @override
  String get courseTutorialIntro =>
      'Questo è il tuo corso. Segui il percorso QCER una lezione alla volta, poi pratica quello che già sai.';

  @override
  String get courseTutorialNextStep =>
      'Qui c\'è la prossima lezione. Continua riprende esattamente da dove eri rimasto sul percorso.';

  @override
  String get courseTutorialPractice =>
      'Pratica quello che hai già studiato. Filtra le lezioni da includere e avvia un ripasso misto.';

  @override
  String get courseTutorialCatalog =>
      'Apri il catalogo completo per sfogliare liberamente tutte le lezioni, senza seguire il percorso.';

  @override
  String get courseTutorialFavorites =>
      'I preferiti tengono le lezioni che hai salvato, così puoi riaprirle quando vuoi.';

  @override
  String get courseTutorialPath =>
      'Il percorso del corso mostra ogni livello QCER. Completa lezioni e pratiche per sbloccare il livello successivo.';

  @override
  String coursePracticeArticleCount(int count) {
    return '$count lezioni';
  }

  @override
  String get coursePracticeFilterTitle => 'Filtro pratica';

  @override
  String get coursePracticeFilterTooltip => 'Filtra le lezioni della pratica';

  @override
  String get coursePracticeFilterCefr => 'Livello';

  @override
  String get coursePracticeFilterFavorites => 'Preferiti';

  @override
  String get coursePracticeFilterFavoritesHint =>
      'Seleziona solo le lezioni preferite';

  @override
  String get coursePracticeFilterSelectAll => 'Seleziona tutto';

  @override
  String get coursePracticeFilterDeselectAll => 'Deseleziona tutto';

  @override
  String coursePracticeFilterSelectedCount(int count) {
    return '$count selezionati';
  }

  @override
  String get coursePracticeFilterArticles => 'Lezioni fatte';

  @override
  String get coursePracticeFilterEmpty => 'Nessuna lezione corrispondente';

  @override
  String get courseLocked => 'Bloccato';

  @override
  String courseLevelProgress(int read, int total) {
    return '$read/$total';
  }

  @override
  String get guideCatalogEmpty =>
      'Nessun articolo per questa lingua al momento.';

  @override
  String get guideCatalogLoadError => 'Impossibile caricare gli articoli.';

  @override
  String get guidePersonalSectionTitle => 'Personale';

  @override
  String get guideCatalogSectionTitle => 'Catalogo';

  @override
  String get guideHowToUseGuide => 'Come usare la Guida';

  @override
  String get guideTutorialIntro =>
      'Questa è la tua guida alla lingua. Leggi brevi articoli su suoni, scrittura, grammatica, significato e uso della lingua.';

  @override
  String get guideTutorialPersonal =>
      'Continua ad imparare apre il prossimo articolo. I preferiti raccolgono gli articoli che hai salvato.';

  @override
  String get guideTutorialCatalog =>
      'Sfoglia il catalogo per argomento o livello QCER. Tocca una scheda per leggere gli articoli.';

  @override
  String get learnStartLesson => 'Impara le carte';

  @override
  String get learnStartNewCards => 'Impara';

  @override
  String get learnStartPracticeLearnedCards => 'Pratica';

  @override
  String get learnStartReviewDueCards => 'Ripassa';

  @override
  String learnStartNewCardsSmallPrint(int count) {
    return '$count carte nuove';
  }

  @override
  String get learnStartPracticeLearnedCardsSmallPrint => 'Esercitazione libera';

  @override
  String get learnStartReviewDueCardsSmallPrint => 'Test di ritenzione';

  @override
  String get learnStartCreateCardsSmallPrint => 'Flashcard personalizzate';

  @override
  String learnHubReviewTitle(int count) {
    return 'Ripassa $count carte';
  }

  @override
  String get learnHubReviewDueToday => 'Scadute oggi';

  @override
  String learnHubReviewAboutMinutes(int minutes) {
    return 'circa $minutes min';
  }

  @override
  String get learnHubStartReview => 'Inizia ripasso';

  @override
  String get learnHubStartLearn => 'Inizia a imparare';

  @override
  String get learnHubNothingDue => 'Niente in scadenza';

  @override
  String learnHubLearnNewTitle(int count) {
    return 'Impara $count nuove';
  }

  @override
  String learnHubLearnNewAvailable(int count) {
    return '$count disponibili';
  }

  @override
  String get learnHubPracticeChooseAny => 'Scegli qualsiasi carta';

  @override
  String get learnHubLearningBins => 'Contenitori di apprendimento';

  @override
  String get learnBinGroupNew => 'Nuovo';

  @override
  String get learnBinGroupLearning => 'Apprendimento';

  @override
  String get learnBinGroupFamiliar => 'Familiare';

  @override
  String get learnBinGroupStrong => 'Forte';

  @override
  String get learnBinGroupMastered => 'Padroneggiato';

  @override
  String get learnFinishLesson => 'Finisci la lezione';

  @override
  String get learnSwipeForgot => 'ho dimenticato';

  @override
  String get learnSwipeKnow => 'Lo so';

  @override
  String get learnReportPerfectLessonMessage =>
      'Lezione perfetta. Hai completato ogni carta senza suggerimenti o errori.';

  @override
  String get learnTotalLabel => 'Totale';

  @override
  String get learnTutorialBins =>
      'Questi sono i tuoi contenitori Leitner. Le tue carte iniziano nel nuovo contenitore e aumentano gradualmente man mano che le impari. Ogni contenitore ha un tempo di revisione più lungo. Raggiungi il contenitore 8 per una carta per laurearlo!';

  @override
  String get learnTutorialCounters =>
      'Questo ti dà una panoramica di quante carte sono nuove, quante stai imparando, quante sono state completate e quante devono essere revisionate.';

  @override
  String get learnTutorialIntro =>
      'Questo è il tuo centro di apprendimento. Impara le tue carte e spostale nei contenitori Leitner facendo esercizi.';

  @override
  String get learnTutorialLearnBinButton =>
      'Impara 4 nuove carte in una lezione su misura che massimizza la fidelizzazione.';

  @override
  String get learnTutorialPracticeButton =>
      'Esercita liberamente le tue carte apprese, senza tenere traccia dei risultati.';

  @override
  String get learnTutorialDueButton =>
      'Metti alla prova la tua fidelizzazione rivedendo le carte dovute a intervalli di tempo specifici. Le revisioni riuscite spostano le tue carte nei contenitori successivi.';

  @override
  String get learnTutorialFilterButton =>
      'Filtra le tue lezioni per concentrare l\'apprendimento su schede o argomenti specifici.';

  @override
  String get learnLogInToSeeProgress =>
      'Accedi per iniziare il tuo apprendimento';

  @override
  String learnClozeFreeInputHintFullSentence(String language) {
    return 'Digita la frase completa in $language';
  }

  @override
  String learnClozeFreeInputHintScript(String script) {
    return 'Digita $script';
  }

  @override
  String get navCreate => 'Creare';

  @override
  String get navCards => 'Carte';

  @override
  String get cardsAllDecks => 'Tutte';

  @override
  String get cardsMyCards => 'Le mie carte';

  @override
  String get cardsMyCardsSubtitle => 'Sfoglia, filtra ed esporta le tue carte';

  @override
  String cardsMyCardsCount(int count) {
    return '$count carte';
  }

  @override
  String get cardsShowCards => 'Mostra le carte';

  @override
  String get cardsGreetingMorning => 'Buongiorno';

  @override
  String get cardsGreetingAfternoon => 'Buon pomeriggio';

  @override
  String get cardsGreetingEvening => 'Buonasera';

  @override
  String cardsHubIntro(String language) {
    return 'Costruisci il tuo vocabolario di $language';
  }

  @override
  String get cardsHubIntroGeneric => 'Costruisci il tuo vocabolario';

  @override
  String courseHubIntro(String language) {
    return 'Impara le basi di $language necessarie per la fluidità';
  }

  @override
  String get courseHubIntroGeneric =>
      'Impara le basi necessarie per la fluidità';

  @override
  String talksHubIntro(String language) {
    return 'Esercita le tue abilità di conversazione in $language';
  }

  @override
  String get talksHubIntroGeneric => 'Esercita le tue abilità di conversazione';

  @override
  String get cardsScreenDescription =>
      'Sfoglia e gestisci le tue flashcard, filtra ed esporta e organizza gruppi di argomenti per il tuo apprendimento.';

  @override
  String get navDictionary => 'Dizionario';

  @override
  String get navLearn => 'Imparare';

  @override
  String get navGuide => 'Guida';

  @override
  String get navCourse => 'Corso';

  @override
  String get navChat => 'Conversazioni';

  @override
  String get chatStartPrompt => 'Inizia una conversazione';

  @override
  String get chatLevelHint => 'A1 è molto facile. C2 è fluente.';

  @override
  String get chatOpenerAgent => 'Lascia che l\'IA scelga un argomento';

  @override
  String get chatSpeak => 'Parla';

  @override
  String get chatWrite => 'Scrivi';

  @override
  String get chatWriteHint => 'Scrivi un messaggio';

  @override
  String get chatRecording => 'Registrazione…';

  @override
  String get chatHistory => 'Cronologia chat';

  @override
  String get chatNewConversation => 'Nuova conversazione';

  @override
  String get chatNoConversations => 'Nessuna conversazione';

  @override
  String get chatUntitled => 'Conversazione';

  @override
  String get chatPickLanguage => 'Scegli una lingua per chattare.';

  @override
  String get chatMicUnavailable => 'La voce non è disponibile qui. Usa Scrivi.';

  @override
  String get chatMicDenied => 'Serve il microfono per parlare.';

  @override
  String get chatNothingRecorded => 'Niente registrato';

  @override
  String get talksTabForYou => 'Per te';

  @override
  String get talksTabExplore => 'Esplora';

  @override
  String get talksTabHistory => 'Cronologia';

  @override
  String get talksFreeTalkTitle => 'Di cosa vuoi parlare?';

  @override
  String talksSpeakFreely(String language) {
    return 'Parla liberamente in $language.';
  }

  @override
  String get talksSpeakFreelyGeneric => 'Parla liberamente.';

  @override
  String get talksTopicHint => 'Scrivi un argomento o inizia a parlare...';

  @override
  String get talksSurpriseMe => 'Sorprendimi';

  @override
  String get talksRecommended => 'Consigliati';

  @override
  String get talksSeeAll => 'Vedi tutti';

  @override
  String get talksArticlesYouRead => 'Articoli che hai letto';

  @override
  String get talksLetAiPick => 'Lascia scegliere all\'IA';

  @override
  String get talksArticlesEmpty =>
      'Leggi una lezione in Corso, poi parlane qui.';

  @override
  String get talksContinue => 'Continua';

  @override
  String get talksLastChat => 'Ultima chat';

  @override
  String get talksHistorySubtitle => 'Conversazioni passate';

  @override
  String get talksHowToUseTalks => 'Come usare la schermata Talks';

  @override
  String get talksTutorialIntro =>
      'Talks\n\nEsercitati con conversazioni reali nella lingua che stai imparando. Inizia liberamente, riprendi una chat recente, scegli un gioco di ruolo o parla di una lezione che hai letto.';

  @override
  String get talksTutorialFreeTalk =>
      'Digita un argomento o parla al microfono per iniziare liberamente. Sorprendimi sceglie un argomento per te.';

  @override
  String get talksTutorialContinue =>
      'Torna all\'ultima chat, oppure apri Cronologia per vedere le conversazioni passate con livello e orario.';

  @override
  String get talksTutorialRecommended =>
      'Giochi di ruolo consigliati per situazioni quotidiane. Vedi tutto apre il catalogo completo.';

  @override
  String get talksTutorialArticles =>
      'Parla degli articoli di grammatica che hai già letto in Corso. Lascia scegliere all\'IA ne seleziona uno per te.';

  @override
  String get talksLastTalkedToday => 'Ultima volta oggi';

  @override
  String get talksLastTalkedYesterday => 'Ultima volta ieri';

  @override
  String get talksCategoryRolePlay => 'Gioco di ruolo';

  @override
  String get talksCategoryDailyLife => 'Vita quotidiana';

  @override
  String get talksCategoryTravel => 'Viaggi';

  @override
  String get talksCategoryCulture => 'Cultura';

  @override
  String get talksCategoryDebate => 'Dibattito';

  @override
  String get talksTopicOrderCafe => 'Ordinare al caffè';

  @override
  String get talksTopicShopping => 'Fare shopping';

  @override
  String get talksTopicDirections => 'Chiedere indicazioni';

  @override
  String get talksTopicMeetSomeone => 'Conoscere qualcuno';

  @override
  String get talksTopicIntroduceProfessionally =>
      'Presentarsi professionalmente';

  @override
  String get talksTopicDoctor => 'Dal medico';

  @override
  String get talksTopicWeekendPlans => 'Piani per il weekend';

  @override
  String get talksTopicFood => 'Cibo e cucina';

  @override
  String get talksTopicFamily => 'Famiglia e amici';

  @override
  String get talksTopicWorkSchool => 'Lavoro o scuola';

  @override
  String get talksTopicHobbies => 'Hobby';

  @override
  String get talksTopicWeather => 'Il tempo';

  @override
  String get talksTopicHome => 'Casa e quartiere';

  @override
  String get talksTopicTrip => 'Pianificare un viaggio';

  @override
  String get talksTopicCulture => 'Cultura locale';

  @override
  String get talksTopicOpinion => 'Condividere un\'opinione';

  @override
  String get navProfile => 'Profilo';

  @override
  String get navTopicIslands => 'Mazzi di argomenti';

  @override
  String get notificationBatchReady => 'Lotto pronto';

  @override
  String notificationBatchCardsUpdated(int count) {
    return 'Schede $count aggiornate';
  }

  @override
  String get notificationBatchOneCardUpdated => '1 carta aggiornata';

  @override
  String get notificationNewLanguagesGenerated => 'Nuove lingue generate';

  @override
  String get notificationMarkAllAsRead => 'Segna tutto come letto';

  @override
  String get notificationNoNotificationsYet => 'Nessuna notifica ancora';

  @override
  String notificationTopicShareRequestReceivedTitle(Object username) {
    return '$username ha condiviso una raccolta di argomenti con te';
  }

  @override
  String notificationTopicShareRequestAcceptedTitle(Object username) {
    return '$username ha accettato la tua richiesta di condivisione';
  }

  @override
  String notificationTopicShareRequestDeclinedTitle(Object username) {
    return '$username ha rifiutato la tua richiesta di condivisione';
  }

  @override
  String notificationTopicShareAccessRemovedTitle(Object username) {
    return '$username ha rimosso il tuo accesso a una raccolta di argomenti';
  }

  @override
  String notificationTopicShareMadeCoOwnerTitle(Object username) {
    return '$username ti ha reso comproprietario di una raccolta di argomenti';
  }

  @override
  String notificationTopicShareMadeViewerTitle(Object username) {
    return '$username ti ha reso spettatore di una raccolta di argomenti';
  }

  @override
  String get notificationTapToGoToLearn => 'Tocca per andare su Impara';

  @override
  String get notificationTapToView => 'Tocca per visualizzare';

  @override
  String get notificationTrophyAllLanguages => 'Tutte le lingue';

  @override
  String get notificationTrophyEarned => 'Hai guadagnato un trofeo!';

  @override
  String get notificationTrophyPeriodMonth => 'Mese';

  @override
  String get notificationTrophyPeriodWeek => 'Settimana';

  @override
  String get notificationTrophyPeriodYear => 'Anno';

  @override
  String profileAccountError(Object error) {
    return 'Errore: $error';
  }

  @override
  String get profileAccountTab => 'Account';

  @override
  String get profileCannotUnlink => 'Impossibile scollegare';

  @override
  String get profileConfirmNewPassword => 'Conferma nuova password';

  @override
  String get profileCurrentPassword => 'password attuale';

  @override
  String get profileCurrentPasswordRequired =>
      'Per modificare la password è necessaria la password corrente';

  @override
  String get profileEmailAndPassword => 'E-mail e password';

  @override
  String get profileErrorCheckingUsername =>
      'Errore durante il controllo del nome utente';

  @override
  String get profileExerciseCalendar => 'Calendario degli esercizi';

  @override
  String get profileTrophiesEmpty =>
      'Nessun trofeo ancora. Scala le classifiche per guadagnarne un po\'!';

  @override
  String get profileFailedToLink => 'Collegamento non riuscito';

  @override
  String get profileFailedToUpdateLanguages =>
      'Impossibile aggiornare le lingue';

  @override
  String get profileFailedToUpdateProfile =>
      'Impossibile aggiornare il profilo';

  @override
  String get profileFree => 'Gratuito';

  @override
  String get profileFullNameLabel => 'Nome e cognome';

  @override
  String get profileCommunity => 'Comunità';

  @override
  String get profileLink => 'Collegamento';

  @override
  String get profileLogout => 'Esci';

  @override
  String profileDeleteLanguageProgressTitle(Object language) {
    return 'Eliminare i progressi di $language?';
  }

  @override
  String profileDeleteLanguageProgressBody(Object language) {
    return 'Questo eliminerà i tuoi record di apprendimento per $language. Le carte che hai creato non verranno eliminate. L\'operazione non può essere annullata.';
  }

  @override
  String profileDeleteLanguageProgressSuccess(Object language) {
    return 'Progressi di apprendimento per $language eliminati';
  }

  @override
  String get profileDeleteLanguageProgressFailed =>
      'Impossibile eliminare i progressi di apprendimento';

  @override
  String get profileNewPassword => 'Nuova parola d\'ordine';

  @override
  String get profilePleaseWaitUsernameCheck =>
      'Attendi la verifica della disponibilità del nome utente';

  @override
  String get profileScreenDescription =>
      'Tieni traccia dei tuoi progressi di apprendimento e delle statistiche. Visualizza la tua pratica quotidiana, il calendario e gestisci le impostazioni del tuo account.';

  @override
  String get profileSignInMethods => 'Metodi di accesso';

  @override
  String get profilePremium => 'Premio';

  @override
  String get profileSubscriptionStatus => 'Stato dell\'abbonamento';

  @override
  String get profileUnlink => 'Scollega';

  @override
  String profileUnlinkAccountMessage(Object provider) {
    return 'Rimuovere $provider come metodo di accesso? Avrai bisogno di almeno un metodo per accedere.';
  }

  @override
  String get profileUnlinkAccountTitle => 'Scollega account';

  @override
  String get profileUsernameLabel => 'Nome utente';

  @override
  String get profileUsernameMax50 =>
      'Il nome utente deve contenere al massimo 50 caratteri';

  @override
  String get profileUsernameMin3 =>
      'Il nome utente deve contenere almeno 3 caratteri';

  @override
  String get profileUsernameNotAvailable => 'Il nome utente non è disponibile';

  @override
  String get profileUsernameRequired => 'Il nome utente è obbligatorio';

  @override
  String get settingsAppSettingsTab => 'App';

  @override
  String get settingsAppLanguageDutch => 'Olandese (fiammingo)';

  @override
  String get settingsAppLanguageEnglish => 'Inglese (britannico)';

  @override
  String get settingsAppLanguageLithuanian => 'Lituano';

  @override
  String get settingsAppLanguageGerman => 'Tedesco';

  @override
  String get settingsAppLanguageSpanish => 'Spagnolo (Spagna)';

  @override
  String get settingsAppLanguageItalian => 'Italiano';

  @override
  String get settingsAppLanguagePortuguese => 'Portoghese (Portogallo)';

  @override
  String get settingsAppearance => 'Aspetto';

  @override
  String get settingsAppearanceDescription =>
      'Chiaro, scuro o segui l\'impostazione del dispositivo.';

  @override
  String get settingsAppearanceLight => 'Leggero';

  @override
  String get settingsAppearanceDark => 'Buio';

  @override
  String get settingsAppearanceDevice => 'Dispositivo';

  @override
  String get settingsLanguageLabelApp => 'Lingua dell\'app';

  @override
  String get settingsLanguageLabelNative => 'Madrelingua';

  @override
  String get settingsLanguageLabelLearning => 'Imparare la lingua';

  @override
  String get settingsAppLanguageDescription =>
      'La lingua dell\'app stessa, dei menu e dell\'interfaccia.';

  @override
  String get settingsNativeLanguageDescription =>
      'La lingua da utilizzare come fronte delle carte e per le spiegazioni.';

  @override
  String get settingsLearningLanguageDescription =>
      'La lingua che intendi imparare.';

  @override
  String get settingsCourseModelLabel => 'Modello del corso';

  @override
  String get settingsCourseModelDescription =>
      'Quale generazione del catalogo Corso seguire per questa coppia di lingue.';

  @override
  String get settingsSavedSuccessfully => 'Impostazioni salvate con successo';

  @override
  String get settingsProfileDescription =>
      'Tocca per cambiare la foto del tuo profilo.';

  @override
  String get settingsTitle => 'Impostazioni';

  @override
  String get settingsNotificationsTitle => 'Notifiche';

  @override
  String get settingsNotificationsCardsDue => 'Carte in attesa di revisione';

  @override
  String settingsNotificationsCardsDueMessage(String language) {
    return 'La revisione delle schede è prevista tra $language';
  }

  @override
  String get settingsNotificationsCardsDueMessageFallback =>
      'Una recensione ti aspetta!';

  @override
  String get settingsNotificationsDailyReminder => 'Promemoria quotidiano';

  @override
  String get settingsNotificationsTrophies => 'Trofei e premi';

  @override
  String get settingsNotificationsSharing => 'Condivisione degli argomenti';

  @override
  String get settingsNotificationsFriendRequests => 'Richieste di amicizia';

  @override
  String topicsAccessRemovedFor(Object name) {
    return 'Accesso rimosso per $name';
  }

  @override
  String get topicsAddPhrasesToTopicHint =>
      'Aggiungi frasi a questo argomento per vederle qui';

  @override
  String get topicsDeleteTopicButton => 'Elimina argomento';

  @override
  String get topicsDeleteCardsInTopicQuestion =>
      'Vuoi eliminare anche le carte in questo argomento?';

  @override
  String get topicsDeleteTopicConfirmMessage =>
      'Sei sicuro di voler eliminare questo argomento? Questa azione non può essere annullata.';

  @override
  String get topicsDeleteTopicConfirmTitle => 'Elimina argomento';

  @override
  String get topicsRemoveFromCardsConfirmButton => 'Rimuovere';

  @override
  String get topicsRemovePublicTopicConfirmMessage =>
      'Stai per rimuovere questo mazzo di argomenti pubblici dalle tue carte, così come qualsiasi progresso di apprendimento in quelle carte. Seguitelo di nuovo per recuperare le carte e i vostri progressi di apprendimento.';

  @override
  String topicsRemoveSharedTopicConfirmMessage(String userName) {
    return 'Stai per rimuovere questo mazzo di argomenti da $userName dalle tue carte, così come qualsiasi progresso di apprendimento in quelle carte.';
  }

  @override
  String get topicsRemoveTopicIslandConfirmTitle =>
      'Rimuovere il mazzo di argomenti?';

  @override
  String topicsUnshareUserConfirmMessage(String userName) {
    return 'Stai per revocare l\'accesso di $userName a questo gruppo di argomenti. Perderanno queste carte e i progressi di apprendimento su questo argomento nel loro mazzo.';
  }

  @override
  String get topicsUnshareUserConfirmTitle => 'Rimuovere l\'accesso?';

  @override
  String get topicsAccessSettingsTitle => 'Accedi alle impostazioni';

  @override
  String get topicsCancelShareRequestConfirmTitle =>
      'Annullare la richiesta di condivisione?';

  @override
  String topicsCancelShareRequestConfirmMessage(String userName) {
    return 'Stai per annullare la richiesta di condivisione per $userName.';
  }

  @override
  String get topicsCancelShareRequestButton => 'Annulla richiesta';

  @override
  String get topicsErrorLoadingItems =>
      'Errore durante il caricamento degli articoli';

  @override
  String get topicsFailedToShare => 'Impossibile condividere';

  @override
  String get topicsFailedToUnshare => 'Impossibile annullare la condivisione';

  @override
  String get topicsFollowLabel => 'Seguire';

  @override
  String get topicsFollowUpdateFailed =>
      'Impossibile aggiornare lo stato di follow';

  @override
  String topicsMakeTopicPrivateMessage(Object count) {
    return 'Questo argomento ha $count follower/i. Rendendolo privato rimuoverai tutti i follower. Continuare?';
  }

  @override
  String get topicsMakeTopicPrivateTitle => 'Rendere privato l\'argomento?';

  @override
  String get topicsMakeTopicPublicConfirmMessage =>
      'Renderlo pubblico rimuoverà tutta la condivisione. Continuare?';

  @override
  String get topicsMakeTopicPublicTitle => 'Rendere pubblico l\'argomento?';

  @override
  String get topicsNoItemsInTopic => 'Nessun elemento in questo argomento';

  @override
  String get topicsNoCommunityDecksAvailable =>
      'Nessun mazzo comunitario disponibile';

  @override
  String get topicsNoUsersMatchSearch =>
      'Nessun utente corrisponde alla tua ricerca.';

  @override
  String get topicsNotSharedWithAnyone => 'Non ancora condiviso con nessuno.';

  @override
  String get topicsPleaseLogInToCreateTopics =>
      'Effettua l\'accesso per creare argomenti';

  @override
  String get topicsPrivateLabel => 'Privato';

  @override
  String get topicsPublicLabel => 'Pubblico';

  @override
  String get topicsPrivateSharedDecks => 'Mazzi privati e condivisi';

  @override
  String get topicsCommunityDecks => 'Mazzi comunitari';

  @override
  String get topicsPublicDeckSentences => 'Frasi';

  @override
  String get topicsPublicDeckWords => 'Parole';

  @override
  String get topicsNoTopicDecksAvailable =>
      'Nessun mazzo di argomenti disponibile';

  @override
  String get topicsRemoveAccessTooltip => 'Rimuovere l\'accesso';

  @override
  String get communityLeaderboardsTab => 'Classifiche';

  @override
  String get communityFriendsTitle => 'Amici';

  @override
  String get communityNoFriendsYet => 'Nessun amico ancora.';

  @override
  String get communityNoFriendsMatchSearch =>
      'Nessun amico corrisponde alla tua ricerca.';

  @override
  String get communityNoLanguageLearnersYet =>
      'Nessuno studente di lingua trovato.';

  @override
  String get communityNoLanguageLearnersMatchSearch =>
      'Nessuno studente di lingua corrisponde alla tua ricerca.';

  @override
  String get topicsShareTooltip => 'Condividere';

  @override
  String get topicsShareTopicIslandTitle => 'Condividi argomento';

  @override
  String get topicsShareWith => 'Condividi con';

  @override
  String get topicsSharedWith => 'Condiviso con';

  @override
  String topicsSharedWithUser(Object username) {
    return 'Condiviso con $username';
  }

  @override
  String get topicsShareConfirmTitle => 'Condividi il mazzo di argomenti';

  @override
  String topicsShareConfirmSubtitle(String displayName) {
    return 'Condividi con $displayName';
  }

  @override
  String get topicsShareCoOwnerLabel => 'Coproprietario';

  @override
  String get topicsShareCoOwnerDescription =>
      'Possono aggiungere, modificare ed eliminare le carte in questo mazzo di argomenti.';

  @override
  String get topicsShareViewerDescription =>
      'Possono visualizzare e apprendere le carte, ma non aggiungerle, modificarle o eliminarle.';

  @override
  String get topicsShareChangeRoleIconTooltip => 'Modifica accesso';

  @override
  String get topicsShareConfirmButton => 'Condividere';

  @override
  String get topicsShowLess => 'Mostra meno';

  @override
  String get topicsShowMore => 'Mostra di più';

  @override
  String get topicsTopicCreateFailed => 'Impossibile creare l\'argomento';

  @override
  String get topicsTopicCreatedSuccess => 'Argomento creato con successo!';

  @override
  String get topicsTopicDeleteFailed => 'Impossibile eliminare l\'argomento';

  @override
  String get topicsTopicDeletedSuccess => 'Argomento eliminato con successo';

  @override
  String get topicsTopicDescriptionHint =>
      'Inserisci la descrizione dell\'argomento';

  @override
  String get topicsTopicDescriptionLabel => 'Descrizione (facoltativa)';

  @override
  String get topicsTopicIconHint => 'Inserisci una singola emoji';

  @override
  String get topicsTopicIconLabel => 'Icona';

  @override
  String get topicsTopicSettingsTooltip => 'Impostazioni dell\'argomento';

  @override
  String get topicsTopicTitleHint => 'Inserisci il titolo dell\'argomento';

  @override
  String get topicsTopicTitleLabel => 'Titolo';

  @override
  String get topicsTopicUpdateFailed => 'Impossibile aggiornare l\'argomento';

  @override
  String get topicsTopicUpdatedSuccess => 'Argomento aggiornato';

  @override
  String get topicsTranslationDeleteFailed =>
      'Impossibile eliminare la traduzione';

  @override
  String get topicsTranslationDeletedSuccess => 'Carta cancellata con successo';

  @override
  String get topicsUnfollowLabel => 'Smetti di seguire';

  @override
  String get settingsDeleteAllDataButton =>
      'Elimina tutti i miei dati (mantieni l\'account)';

  @override
  String get settingsDeleteAllDataDialogTitle => 'Eliminare tutti i dati?';

  @override
  String get settingsDeleteAllDataDialogBody =>
      'Ciò eliminerà definitivamente tutti i tuoi contenuti ma manterrà il tuo account. Le tue carte, concetti, argomenti, foto, immagine del profilo e nome verranno rimossi. Puoi continuare a utilizzare l\'app e accedere come al solito. Questa operazione non può essere annullata.';

  @override
  String get settingsDeleteAllDataConfirmPrompt =>
      'Digitare ELIMINA DATI per confermare';

  @override
  String get settingsDeleteAllDataConfirmHint => 'ELIMINA DATI';

  @override
  String get settingsDeleteAllDataSuccess =>
      'Tutti i tuoi dati sono stati cancellati.';

  @override
  String get settingsDeleteAllDataFailed =>
      'Impossibile eliminare tutti i dati';

  @override
  String get settingsDeleteAccountButton => 'Elimina il mio account';

  @override
  String get settingsDeleteAccountDialogTitle => 'Eliminare l\'account?';

  @override
  String get settingsDeleteAccountDialogBody =>
      'Ciò eliminerà definitivamente il tuo account e tutti i tuoi dati: profilo, iscrizioni agli argomenti, lezioni, esercizi, carte e concetti che hai creato (dove nessun altro ha carte). Questa operazione non può essere annullata.';

  @override
  String get settingsDeleteAccountConfirmPrompt =>
      'Digita CANCELLA per confermare';

  @override
  String get settingsDeleteAccountConfirmHint => 'ELIMINARE';

  @override
  String get settingsDeleteAccountSuccess =>
      'Il tuo account è stato eliminato.';

  @override
  String get settingsDeleteAccountFailed => 'Impossibile eliminare l\'account';

  @override
  String get aboutDataAndAccountDeletion => 'Cancellazione dati e account';

  @override
  String get privacyPolicy => 'Politica sulla riservatezza';

  @override
  String get premiumTitle => 'Premio';

  @override
  String get premiumFree => 'Gratuito';

  @override
  String get premiumMember => 'Premio';

  @override
  String get premiumTranslateLanguages => 'Oltre 100 lingue';

  @override
  String get premiumCreationLimit =>
      'Generazioni giornaliere di intelligenza artificiale';

  @override
  String premiumCreationLimitFree(int count) {
    return '$count al giorno';
  }

  @override
  String premiumCreationLimitMember(int count) {
    return '$count al giorno';
  }

  @override
  String get premiumAiImageCaption => 'Immagine e didascalia AI';

  @override
  String premiumAiImageCaptionFree(int count) {
    return '$count al giorno';
  }

  @override
  String premiumAiImageCaptionMember(int count) {
    return '$count al giorno';
  }

  @override
  String get premiumExportPrint => 'Esporta e stampa cartoline A7';

  @override
  String premiumExportPrintFree(int count) {
    return '$count a settimana';
  }

  @override
  String get premiumExportPrintMember => 'Illimitato';

  @override
  String get premiumCustomizePrinting =>
      'Progettazione di carte personalizzate';

  @override
  String get premiumLessons => 'Lezioni illimitate';

  @override
  String get premiumCustomizedLessons => 'Lezioni personalizzate';

  @override
  String get premiumTopicIslands => 'Mazzi di argomenti';

  @override
  String premiumTopicIslandsFree(int count) {
    return 'Fino a $count';
  }

  @override
  String get premiumTopicIslandsMember => 'Illimitato';

  @override
  String get premiumRowStatistics => 'Statistiche e trofei';

  @override
  String get premiumStatistics => 'Di base';

  @override
  String get premiumStatisticsMember => 'Espanso';

  @override
  String get premiumTrophies => 'Competere con la comunità';

  @override
  String get premiumCta => 'Ottieni Premium';

  @override
  String get premiumPlanMonthly => 'Mensile';

  @override
  String get premiumPlanYearly => 'Annuale';

  @override
  String get premiumRestorePurchases => 'Ripristina acquisti';

  @override
  String get premiumPrivacyPolicy => 'Informativa sulla privacy';

  @override
  String get premiumTermsOfUse => 'Termini di utilizzo';

  @override
  String get premiumAutoRenewDisclosure =>
      'Il pagamento viene addebitato sul tuo Apple ID o account Google Play alla conferma. Il piano scelto si rinnova automaticamente ogni mese o anno a meno che non annulli almeno 24 ore prima della fine del periodo. Gestisci o annulla nelle impostazioni dell\'account dello store.';

  @override
  String get premiumSignInToSubscribe => 'Accedi per abbonarti.';

  @override
  String get premiumStoreUnavailable =>
      'Gli abbonamenti sono disponibili quando l\'app è installata da App Store o Play Store.';

  @override
  String get premiumPurchaseSuccess => 'Ora hai Premium!';

  @override
  String get premiumProductsLoading => 'Caricamento prezzi…';

  @override
  String get premiumProductsUnavailable =>
      'I prezzi dell\'abbonamento non sono disponibili in questo momento. Riprova più tardi.';

  @override
  String get premiumPleaseWait => 'Attendi…';

  @override
  String get premiumPurchaseTimedOut =>
      'Acquisto scaduto o annullato. Puoi riprovare.';

  @override
  String get premiumRestoreNoneFound =>
      'Nessun abbonamento da ripristinare per questo account dello store.';

  @override
  String get premiumRestoreSuccess =>
      'Il tuo abbonamento Premium è stato ripristinato.';

  @override
  String get premiumSubscribeComingSoon =>
      'L\'app è stata lanciata nella primavera del 2026. Le funzionalità premium saranno disponibili nell\'estate 2026.';

  @override
  String get premiumSectionCards => 'Creazione della carta';

  @override
  String get premiumSectionPhysical => 'Carte fisiche';

  @override
  String get premiumSectionLessonsReviews => 'Lezioni e recensioni';

  @override
  String get premiumSectionTracking => 'Monitoraggio';

  @override
  String get premiumInfoTranslateLanguages =>
      'Abbiamo più di 100 lingue disponibili per creare le carte, molte lingue parlate ma anche latino ed esperanto!';

  @override
  String get premiumInfoLessons =>
      'Prendi tutte le lezioni che vuoi per esercitarti con le tue carte.';

  @override
  String get premiumInfoCreationLimit =>
      'Ogni nuova carta, rigenerazione di lemma o suddivisione grammaticale conta come una generazione. Premium include un limite giornaliero molto più elevato.';

  @override
  String get premiumInfoExportPrint =>
      'Esporta e stampa flashcard fisiche! Con opzioni per progettare le carte nel modo desiderato.';

  @override
  String get premiumInfoTopicIslands =>
      'I Topic Deck raggruppano insieme le carte correlate e ti permettono di diventare fluente in argomenti particolari.';

  @override
  String get premiumInfoStatistics =>
      'Immergiti in utili statistiche di apprendimento, come il numero di parole padroneggiate, fornendo una stima del livello QCER. Cerca trofei e competi con la community.';

  @override
  String get premiumInfoAiImageCaption =>
      'Genera immagini basate su una determinata didascalia con l\'intelligenza artificiale o viceversa per accelerare il processo di creazione.';

  @override
  String get premiumInfoCustomizePrinting =>
      'Personalizza il modo in cui desideri che i biglietti vengano esportati in PDF, ad esempio il formato (su A4 o A7) o l\'intertitolo.';

  @override
  String get premiumInfoCustomizedLessons =>
      'Modifica le tue lezioni su carte e mazzi tematici specifici.';

  @override
  String get premiumInfoTrophies =>
      'Guadagna trofei e competi con la community.';

  @override
  String get reportContentTitle => 'Segnala contenuto';

  @override
  String get reportReasonLabel => 'Motivo';

  @override
  String get reportReasonSpam => 'Spam o truffe';

  @override
  String get reportReasonHarassment => 'Molestie o abusi';

  @override
  String get reportReasonIncorrect => 'Errato o fuorviante';

  @override
  String get reportReasonCopyright =>
      'Diritto d\'autore o proprietà intellettuale';

  @override
  String get reportReasonDuplicate => 'Duplicato o di bassa qualità';

  @override
  String get reportReasonOther => 'Altro';

  @override
  String get reportDetailsLabel => 'Dettagli (facoltativo)';

  @override
  String get reportAddScreenshot => 'Allega schermata';

  @override
  String get reportRemoveScreenshot => 'Rimuovi l\'immagine';

  @override
  String get reportSubmit => 'Invia rapporto';

  @override
  String get reportSubmitting => 'Invio…';

  @override
  String get reportSentSuccess => 'Rapporto inviato';

  @override
  String get reportErrorGeneric =>
      'Impossibile inviare il rapporto. Per favore riprova.';

  @override
  String get reportLoadError =>
      'Impossibile caricare lo stato del rapporto. Per favore riprova.';

  @override
  String get reportRetry => 'Riprova';

  @override
  String get reportPendingIntroTitle => 'Abbiamo ricevuto la tua segnalazione';

  @override
  String get reportPendingIntroBody =>
      'Hai inviato una segnalazione per questo contenuto. Prendiamo sul serio le tue preoccupazioni e il nostro team di moderazione sta esaminando la tua richiesta. Puoi inviare un\'altra segnalazione per questa scheda una volta completata la revisione.';

  @override
  String get reportDetailsSectionTitle => 'Dettagli del rapporto';

  @override
  String get reportSubmittedAtLabel => 'Inviato';

  @override
  String get reportStatusLabel => 'Stato';

  @override
  String get reportStatusValueNew => 'In coda per la revisione';

  @override
  String get reportStatusValueInReview => 'In fase di revisione';

  @override
  String get reportScreenshotLabel => 'Schermata';

  @override
  String get reportScreenshotLoadFailed => 'Impossibile caricare l\'immagine';

  @override
  String get reportViewNotesLabel => 'Note';

  @override
  String get reportOutcomeResolved =>
      'Abbiamo esaminato la tua segnalazione e abbiamo adottato le misure appropriate.';

  @override
  String get reportOutcomeDismissed =>
      'Abbiamo esaminato la tua segnalazione e l\'abbiamo chiusa senza alcuna violazione delle norme.';

  @override
  String get dictionaryLongPressReport => 'Segnala contenuto';

  @override
  String get dictionaryLongPressReportDisabled =>
      'Questa carta necessita di entrambe le parti linguistiche per essere segnalata.';

  @override
  String get cardsOrAddFromCommunityDecks =>
      'Oppure aggiungi carte dai mazzi della community';

  @override
  String get cardsAddMoreFromCommunityDecks =>
      'Aggiungi più carte dai mazzi della community';

  @override
  String grammarCatalogGroupReadProgress(int readCount, int totalCount) {
    return '$readCount di $totalCount';
  }

  @override
  String get grammarCatalogFavoritesSectionTitle => 'Preferiti';

  @override
  String get grammarCatalogFavoritesSectionSubtitle =>
      'Raccogli qui i tuoi articoli preferiti';

  @override
  String get grammarCatalogResumeLearningSectionTitle => 'Continua ad imparare';

  @override
  String get grammarCatalogStartLearningSectionTitle => 'Inizia ad imparare';

  @override
  String get grammarArticleButtonsAddToFavorites => 'Aggiungi ai preferiti';

  @override
  String get grammarArticleButtonsRemoveFromFavorites =>
      'Rimuovi dai preferiti';

  @override
  String get grammarArticleButtonsMarkAsRead => 'Segna come letto';

  @override
  String get grammarArticleButtonsMarkAsUnread => 'Segna come non letto';

  @override
  String get grammarArticleButtonsNextArticle => 'Articolo successivo';

  @override
  String grammarArticleButtonsNextArticleCaption(String title) {
    return '$title';
  }

  @override
  String get grammarArticleScheduledNotice =>
      'Questo articolo è in programma. Torna tra qualche giorno.';

  @override
  String get grammarArticleContinue => 'Continua';

  @override
  String get grammarArticleFinish => 'Fine';

  @override
  String get grammarArticleQuizMatchHint => 'Tap two matching cells.';

  @override
  String get grammarArticleQuizOrderHint =>
      'Tap the words in the correct order.';

  @override
  String get grammarArticlePracticeGenerating =>
      'Una nuova sessione di pratica sarà pronta a breve.';

  @override
  String get grammarArticlePracticeExhausted =>
      'Hai già fatto tutta la pratica di questo articolo per oggi.';

  @override
  String get grammarArticleAdminRegenerate => 'Rigenera articolo';

  @override
  String get grammarArticleAdminMoreQuestions => 'Genera altre domande';

  @override
  String get grammarArticleAdminRegenerated => 'Articolo aggiornato.';

  @override
  String get grammarArticleAdminQuestionsExhausted =>
      'Questo articolo ha già il numero massimo di domande di pratica.';

  @override
  String get grammarArticleQuizCloseReveal => 'Mostra';

  @override
  String get grammarArticleQuizCloseHint => 'Aiuto';

  @override
  String get grammarArticleQuizCloseEnter => 'Invio';

  @override
  String get grammarArticleQuizLike => 'Questa domanda è utile';

  @override
  String get grammarArticleQuizDislike => 'Questa domanda non è utile';

  @override
  String get offlineReconnectToContinue => 'Riconnettiti per continuare.';

  @override
  String get offlineReconnectAndRetry => 'Riconnettiti e riprova.';

  @override
  String get offlinePlaceholderTitle => 'Nessuna connessione';

  @override
  String get forceUpdateTitle => 'Aggiornamento obbligatorio';

  @override
  String get forceUpdateBody =>
      'Questa versione di Talivo non è più supportata. Aggiorna per continuare.';

  @override
  String get forceUpdateCta => 'Aggiorna';

  @override
  String get cefrTrackVocabularyTitle => 'Lessico';

  @override
  String get cefrTrackTheoryTitle => 'Linguistica';

  @override
  String get cefrTrackCommunicationTitle => 'Comunicazione';

  @override
  String cefrTrackLevel(int level) {
    return 'Liv. $level';
  }

  @override
  String cefrTrackXpTowardNext(String xp, String remaining) {
    return '$xp XP · $remaining al successivo';
  }

  @override
  String cefrTrackXpComplete(String xp) {
    return '$xp XP';
  }

  @override
  String get cefrTrackNoLevel => 'ancora nessun livello';

  @override
  String get cefrTracksSubtitle => 'XP e QCER';

  @override
  String get cefrMilestoneInfoLabel =>
      'Cosa serve per il prossimo livello QCER';

  @override
  String get cefrReachA1Hint => 'Guadagna XP per raggiungere A1';

  @override
  String get cefrMilestoneC2Heading => 'Padronanza C2';

  @override
  String cefrMilestoneNextHeading(String level) {
    return 'Per raggiungere $level';
  }

  @override
  String cefrMilestoneCards(String current, String target) {
    return 'Carte: $current / $target parole graduate';
  }

  @override
  String cefrMilestoneLessons(String current, String target) {
    return 'Lezioni: $current / $target lette';
  }

  @override
  String cefrMilestoneExercises(String current, String target) {
    return 'Esercizi: $current / $target corretti';
  }

  @override
  String cefrMilestoneTalks(String current, String target) {
    return 'Talks: $current / $target parole inviate';
  }

  @override
  String get cefrXpSourceHeading => 'Come hai guadagnato questa XP';

  @override
  String get cefrXpSourceNone => 'Ancora niente XP';

  @override
  String cefrXpSourceLearnWord(String count, String xp) {
    return '$count parole imparate · $xp XP';
  }

  @override
  String cefrXpSourceWordBin(String count, String xp) {
    return '$count ripassi di parole · $xp XP';
  }

  @override
  String cefrXpSourceGraduateWord(String count, String xp) {
    return '$count parole graduate · $xp XP';
  }

  @override
  String cefrXpSourceLearnSentence(String count, String xp) {
    return '$count frasi imparate · $xp XP';
  }

  @override
  String cefrXpSourceSentenceBin(String count, String xp) {
    return '$count ripassi di frasi · $xp XP';
  }

  @override
  String cefrXpSourceGraduateSentence(String count, String xp) {
    return '$count frasi graduate · $xp XP';
  }

  @override
  String cefrXpSourceLesson(String count, String xp) {
    return '$count lezioni lette · $xp XP';
  }

  @override
  String cefrXpSourceExercise(String count, String xp) {
    return '$count esercizi corretti · $xp XP';
  }

  @override
  String cefrXpSourceTalksWord(String count, String xp) {
    return '$count parole inviate · $xp XP';
  }
}
