// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Lithuanian (`lt`).
class AppLocalizationsLt extends AppLocalizations {
  AppLocalizationsLt([String locale = 'lt']) : super(locale);

  @override
  String aboutAfterInterval(Object interval) {
    return 'Po $interval';
  }

  @override
  String aboutBinLabel(Object number) {
    return 'Dėžutė $number';
  }

  @override
  String get aboutClose => 'Uždaryti';

  @override
  String get aboutCreateDrawerDescription =>
      'Čia kuriate savo korteles.\n\nPasirinkite bet kurią nuotrauką iš galerijos ir sugalvokite antraštę bet kuria pasirinkta kalba. Rekomenduojame pradėti nuo trumpų frazių ir naujos žodyno dalies, kur įmanoma. Apribojimų beveik nėra – leiskite veikti kūrybai!\n\nKorteles galite praturtinti pasirinkdami temų salą (žr. skyrių apie temų salas), taip pat pridėdami neprivalomą kontekstą (tiksliau vertimui) ir neprivalomą šaltinį (pvz. autorių, rodomą kortelėje).\n\nKai viskas paruošta, paspauskite „Kurti“ ir kortelė bus sukurta per kelias sekundes. Eikite į žodyną, kad ją pamatytumėte.';

  @override
  String get aboutDictionaryDrawerDescription =>
      'Čia galite naršyti ir tvarkyti savo korteles.';

  @override
  String get aboutDictionaryDrawerIntro =>
      'Čia galite naršyti ir tvarkyti savo korteles.\n\nRasite visų sukurtų kortelių sąrašą – taip pat kortelių iš savo temų salų ir iš Talivo paruoštų temų salų, kuriomis sekate. Paspauskite kortelę, kad geriau peržiūrėtumėte, čia galite redaguoti ar ištrinti korteles.\n\nPagal numatytuosius nustatymus matysite korteles gimtąja ir mokomosiomis kalbomis, kaip nustatyta profilio puslapyje. Paspausdami garsiakalbio piktogramą paleisite įrašą. Žemiau matysite IPA (tarptautinės fonetinės abėcėlės) simbolius, skirtus standartizuoti tarimą. Dar žemiau – aprašymą kaip alternatyvą pažodinei vertimui.\n\nApatiniame dešiniajame kampe rasite iki 3 mygtukų.';

  @override
  String get aboutDictionaryDrawerFilterButton => 'Filtro mygtukas';

  @override
  String get aboutDictionaryDrawerFilterButtonBody =>
      'Leidžia valdyti, kurios kortelės matomos ir kokios dalys bei kalbos rodomos kiekvienoje kortelėje.';

  @override
  String get aboutDictionaryDrawerExportButton => 'Eksporto mygtukas';

  @override
  String get aboutDictionaryDrawerExportButtonBody =>
      'Leidžia eksportuoti matomas – pagal jūsų filtro nustatymus – korteles į suformatuotą A7 formato PDF, tinkamą spausdinti kaip fizinę kortų kaladę.';

  @override
  String get aboutDictionaryDrawerGenerateButton => 'Generavimo mygtukas';

  @override
  String get aboutDictionaryDrawerGenerateButtonBody =>
      'Kai kortelėse dar nėra vertimų matomomis kalbomis, pasirodys šis mygtukas. Jis leidžia sugeneruoti vertimus matomomis kalbomis visoms matomoms kortelėms.';

  @override
  String get aboutEffectiveLearningMethod => 'Efektyvus mokymosi būdas';

  @override
  String get aboutEffectiveLearningMethodBody =>
      'Kaip paaiškinta kitoje dalyje apie kalbų įsisavinimo mokslą, mūsų pratimai sukurta padėti įsiminti žodžius ir frazes, su pabrėžimu tarimui ir asmeniniam ryšiui. Žmogaus smegenys gali įsiminti labai daug – norime tą potencialą išnaudoti.';

  @override
  String get aboutFunFactor => 'Linksnumo faktorius';

  @override
  String get aboutFunFactorBody =>
      'Naudojant savo nuotraukas ir frazes mokymasis tampa daug įtraukiančiau. Daugelis turi šimtus nuotraukų telefone, kurios retai mato dienos šviesą. Talivo suteikia jiems prasmę. Galvokite apie tai kaip savo asmeninių atminties kortelių rinkinį; nuotraukų albumą, padedantį kurti reikalingą žodyną.';

  @override
  String get aboutHowItWorks => 'Kaip tai veikia';

  @override
  String get aboutHowItWorksBullets =>
      '• Naujai išmoktos kortelės pradedamos 1 dėžutėje\n• Teisingos kortelės pereina į kitą dėžutę\n• Neteisingos nukrenta 2 dėžutes (arba į 1)\n• Pasiekus 10 dėžutę kortelė laikoma išleista\n• Kortelės aukštesnėse dėžutėse kartojamos rečiau';

  @override
  String get aboutIntroduction => 'Įvadas';

  @override
  String get aboutIpaMoreInfo => 'Daugiau informacijos';

  @override
  String get aboutIpaTitle => 'Tarptautinė fonetinė abėcėlė (IPA)';

  @override
  String get aboutIpaWhatIs =>
      'Tarptautinė fonetinė abėcėlė (IPA) yra standartinė fonetinio užrašymo sistema: vienas simbolis kiekvienam skirtingam garsui. Ją prižiūri Tarptautinė fonetikos asociacija ir naudoja visame pasaulyje bet kurios kalbos garsams transkribuoti. IPA suteikia tikslų, vienareikšmį būdą skaityti ir tarti.';

  @override
  String get aboutIpaWhyEssential =>
      'Kalbų mokymuisi IPA būtina, nes suteikia nuoseklų tarimo tikslą nepriklausomai nuo akcento ar kalbos, užpildo spragą tarp rašymo ir garsų (ypač netaisyklingoje ortografijoje), palaiko savikorekciją ir klausymosi praktiką bei atitinka „pirmiausia tarimas“ požiūrį—kaip Talivo naudoja kiekvienoje kortelėje.';

  @override
  String get aboutLearnDrawerDescription =>
      'Temų salos yra kortelių rinkiniai, leidžiantys laisvai kalbėti tam tikra tema jūsų tiksline kalba. Jūsų temos yra asmeninės. Taip pat galite sekti Talivo paruoštas temų salas. Temos, kurias kuriate ar sekate, pagal numatytuosius nustatymus rodomos jūsų žodyne ir pamokose.';

  @override
  String get aboutLearnIntro =>
      'Čia mokotės savo kortelių – su visa žodyno dalimi ir gramatika.\n\nPamokos ir kartojimai skirti supažindinti su naujais vertimais ir įsiminti juos ilgalaikėje atmintyje. Kortelės skirstomos į dėžutes – vadinamąsias Leitnerio dėžutes – ir tikslas yra pakelti korteles aukštyn ir jas „išleisti“.';

  @override
  String get aboutLeitnerDescription =>
      'Leitnerio sistema – mokymosi metodas su intervaliniu kartojimu. Kortelės suskirstytos į dėžutes pagal tai, kaip gerai jas mokate. Atsakę teisingai, kortelės pereina į aukštesnes dėžutes su ilgesniais kartojimo intervalais. Atsakę neteisingai – į žemesnes dėžutes, kad būtų kartojamos dažniau.';

  @override
  String get aboutMissionIntro =>
      'Norime padėti žmonėms mokytis kalbų linksmai ir efektyviai. Štai kaip tai darome.';

  @override
  String get aboutPersonalConnection => 'Asmeninis ryšys';

  @override
  String get aboutPersonalConnectionBody =>
      'Kurkite savo korteles! Naudodami savo nuotraukas ir antraštes, kuriate stipresnius ryšius ir ilgiau įsimenate. Ten, kur kitos programėlės dažnai rodo tik žodžius, manome gyvybiškai svarbu juos praturtinti vaizdais, garsu ir atmintimi. Frazės, o ne atskiri žodžiai, suteikia tikro gyvenimo kontekstą ir aktyvina daugiau ryšių.';

  @override
  String get aboutProfileDrawerDescription =>
      'Čia rasite savo profilį, reitingų lenteles ir paskyros nustatymus.';

  @override
  String get aboutPronunciationFirst => 'Pirmiausia tarimas';

  @override
  String get aboutPronunciationFirstBody =>
      'Suprasti tikslinės kalbos garsų sistemą būtina, kad skambėtumėte kaip gimtakalbis. Todėl kiekviena kortelė turi garso įrašą ir IPA tarimo simbolius. Taip pat rekomenduojame naudoti klaviatūros mikrofoną įvesties įrašymui užpildymo pratimuose.';

  @override
  String get aboutReasonOfExistence => 'Egzistavimo priežastis';

  @override
  String get aboutReviewIntervalsBins => 'Kartojimo intervalai (dėžutės 1–15)';

  @override
  String get aboutScienceBehindLanguageAcquisition =>
      'Mokslas apie kalbų įsisavinimą';

  @override
  String get aboutScienceIntro =>
      'Talivo remiasi 4 principais, kurių tyrimai rodo, kad jie padaro kalbų mokymąsi efektyvesnį.';

  @override
  String get aboutSpacedRepetition => 'Intervalinis kartojimas';

  @override
  String get aboutSpacedRepetitionBody =>
      'Kartojimai planuojami Leitnerio sistema – matote korteles tada, kai beveik jas pamiršite. Tai stiprina ilgalaikę atmintį nešvaistant laiko medžiagai, kurią jau mokate. Užbaikite pratimus, kad perkeltumėte korteles į aukštesnes dėžutes ir jas „išleistumėte“.';

  @override
  String get aboutStructure => 'Sandara';

  @override
  String get aboutPolicies => 'Politikos';

  @override
  String get aboutTalivo => 'Apie Talivo';

  @override
  String get aboutTimeUnitDay => 'diena';

  @override
  String get aboutTimeUnitDays => 'dienos';

  @override
  String get aboutTimeUnitHour => 'valanda';

  @override
  String get aboutTimeUnitHours => 'valandos';

  @override
  String get aboutTimeUnitMonth => 'mėnuo';

  @override
  String get aboutTimeUnitMonths => 'mėnesiai';

  @override
  String get aboutTimeUnitWeek => 'savaitė';

  @override
  String get aboutTimeUnitWeeks => 'savaitės';

  @override
  String get aboutTopicIslandsDrawerDescription =>
      'Čia grupuojate korteles į temų salas.\n\nTemų salos yra kortelių rinkiniai, leidžiantys susieti susijusias korteles į konkrečias temas. Jos leidžia susitelkti į konkrečius kontekstus ir laisvai kalbėti tam tikromis temomis.\n\nPagalvokite apie tipines situacijas restorane, darbe ar kelionėse. Arba temas su konkrečia žodyno dale: sportas, kultūra, pomėgiai ir kt. Jūsų temų salos yra asmeninės: kurkite tiek, kiek norite, ir pridėkite savo korteles.\n\nTemų salų ekrano viršuje matysite savo temų salas. Kurti naujas – paspausdami „+“. Pasirinkite pavadinimą, aprašymą ir vieną emodži. Korteles galite pridėti prie bet kurios sukurtos temų salos per redagavimo mygtuką žodyne.\n\nBe to, Talivo siūlo paruoštas viešas temų salas. Sekdami jas automatiškai pridėsite jų korteles prie žodyno ir pamokų.';

  @override
  String get aboutTopicIslandsScience => 'Temų salos';

  @override
  String get aboutTopicIslandsScienceBody =>
      'Kurkite mažas žodyno ir frazių salas aplink jums svarbias temas – prisistatymas, darbo situacijos, kelionės, žinomi citatai ar bet kuri scenarijus, kurį norite įvaldyti. Kiekviena temų sala laiko susijusią kalbą vienoje vietoje, kad galėtumėte praktikuoti kontekste.';

  @override
  String aboutVersionLabel(Object version) {
    return 'Versija $version';
  }

  @override
  String get aboutWelcomeSubtitle =>
      'Jūsų mokymosi partneris, taikantis kalbų įsisavinimo mokslą linksmai, efektyviai ir asmeniškai.';

  @override
  String get aboutWelcomeToTalivo => 'Sveiki atvykę į Talivo';

  @override
  String get aboutWhatIsLeitner => 'Kas yra Leitnerio sistema?';

  @override
  String get authChooseUsername => 'Pasirinkite vartotojo vardą';

  @override
  String get authCreateAccountButton => 'Sukurti paskyrą';

  @override
  String get authCreateAnAccount => 'Sukurti paskyrą';

  @override
  String get authCreatePasswordHint => 'Sukurkite slaptažodį';

  @override
  String get authDebugQuickLogin => 'Derinimas: greitas prisijungimas';

  @override
  String get authEmailLabel => 'El. paštas';

  @override
  String get authEmailRequired => 'El. paštas būtinas';

  @override
  String get authEnterEmail => 'Įveskite el. paštą';

  @override
  String get authOrContinueWith => 'arba tęskite su';

  @override
  String get authPasswordCreateHint =>
      'Sukurkite slaptažodį (min. 6 simboliai)';

  @override
  String get authPasswordHint => 'Įveskite slaptažodį';

  @override
  String get authPasswordLabel => 'Slaptažodis';

  @override
  String get authPasswordMin6Characters =>
      'Slaptažodis turi būti bent 6 simbolių';

  @override
  String get authPasswordsDoNotMatch => 'Slaptažodžiai nesutampa';

  @override
  String get authPleaseFillAllFields => 'Užpildykite visus laukus';

  @override
  String get authPleaseSelectNativeLanguage => 'Pasirinkite gimtąją kalbą';

  @override
  String get authSelectLearningLanguage => 'Pasirinkite mokomąją kalbą';

  @override
  String get authSelectNativeAndLearningLanguage =>
      'Pasirinkite gimtąją ir mokomąją kalbas';

  @override
  String get authSelectNativeLanguage => 'Pasirinkite gimtąją kalbą';

  @override
  String get authSignIn => 'Prisijungti';

  @override
  String get authSignUp => 'Registruotis';

  @override
  String get authAccountNotFoundGoToSignUp =>
      'Šis el. paštas neregistruotas. Eikite į skirtuką „Registruotis“, kad sukurtumėte paskyrą.';

  @override
  String get authGoToSignUpButton => 'Eiti į Registraciją';

  @override
  String get authUsernameOrEmail => 'Vartotojo vardas arba el. paštas';

  @override
  String get authUsernameOrEmailHint =>
      'Įveskite vartotojo vardą arba el. paštą';

  @override
  String get authEmailHint => 'Įveskite savo el. paštą';

  @override
  String get authForgotPassword => 'Pamiršote slaptažodį?';

  @override
  String get authForgotPasswordDialogTitle => 'Atstatyti slaptažodį';

  @override
  String get authForgotPasswordDialogMessage =>
      'Įveskite el. paštą ir atsiųsime nuorodą slaptažodžiui atstatyti.';

  @override
  String get authSendResetLink => 'Siųsti nuorodą';

  @override
  String get authResetEmailSent =>
      'Patikrinkite el. paštą – atsiuntėme nuorodą slaptažodžiui atstatyti.';

  @override
  String get authValidEmail => 'Įveskite tinkamą el. paštą';

  @override
  String get authWelcomeBack => 'Sveiki sugrįžę';

  @override
  String get authSessionExpired => 'Sesija baigėsi. Prisijunkite dar kartą.';

  @override
  String get authDontHaveAccountHeadToSignUp =>
      'Neturite paskyros? Eikite į Registraciją';

  @override
  String get authAlreadyHaveAccountHeadToSignIn =>
      'Jau turite paskyrą? Eikite į Prisijungimą';

  @override
  String get authLanguageOnboardingTitle => 'Jūsų kalbos';

  @override
  String get authLanguageOnboardingNativeQuestion =>
      'Kokia yra jūsų gimtoji kalba?';

  @override
  String get authLanguageOnboardingLearningQuestion =>
      'Kokios kalbos norite mokytis?';

  @override
  String get commonCancelButton => 'Atšaukti';

  @override
  String get commonCheckingQuota => 'Tikrinama kvota…';

  @override
  String get commonClearTooltip => 'Išvalyti';

  @override
  String get commonContinueButton => 'Tęsti';

  @override
  String get commonCopiedToClipboard => 'Nukopijuota';

  @override
  String get commonDeleteButton => 'Ištrinti';

  @override
  String get commonEditButton => 'Redaguoti';

  @override
  String get commonEmptyLabel => 'Tuščia';

  @override
  String get commonLoading => 'Kraunama…';

  @override
  String commonMinutesShort(Object count) {
    return '$count min';
  }

  @override
  String get commonPleaseEnterTitle => 'Įveskite pavadinimą';

  @override
  String get commonRetry => 'Bandyti dar kartą';

  @override
  String get commonSaveButton => 'Išsaugoti';

  @override
  String get commonSummaryCreated => 'Sukurtos';

  @override
  String get commonSummaryGraduated => 'Baigta';

  @override
  String get commonSummaryLearning => 'Mokymasis';

  @override
  String get commonSummaryWords => 'Žodžiai';

  @override
  String get commonTutorialDone => 'Baigta';

  @override
  String get commonTutorialNext => 'Kitas';

  @override
  String get commonTutorialPrevious => 'Ankstesnis';

  @override
  String get commonTutorialTapToContinue =>
      'Palieskite bet kur, kad tęstumėte.';

  @override
  String get lemmaActionEditLemma => 'Redaguoti vertimą';

  @override
  String get lemmaActionEditHint => 'Redaguoti frazę, IPA ir aprašymą.';

  @override
  String get lemmaActionRegenerateAi => 'Generuoti iš naujo su AI';

  @override
  String get lemmaActionRegenerateAiHint => 'Naudoja 1 dienos kvotą.';

  @override
  String get lemmaActionRegenerateSound => 'Generuoti garsą iš naujo';

  @override
  String get lemmaActionRegenerateSoundHint =>
      'Įrašyti garso įrašą šiai kortelei iš naujo.';

  @override
  String get lemmaActionRegenerateLabel => 'Generuoti';

  @override
  String get lemmaActionSoundLabel => 'Garsas';

  @override
  String get lemmaActionGrammarLabel => 'Mikro straipsniai';

  @override
  String get learnHubOtherSectionTitle => 'Kitas turinys';

  @override
  String get grammarBreakdownTitle => 'Gramatinė analizė';

  @override
  String get grammarBreakdownTooltip => 'Gramatinė analizė';

  @override
  String get grammarBreakdownSignInRequired =>
      'Prisijunkite, kad pamatytumėte gramatinę analizę';

  @override
  String get grammarBreakdownLoadError => 'Nepavyko įkelti gramatinės analizės';

  @override
  String get grammarBreakdownPhraseLanguageMismatch =>
      'Pridėkite lemą mokymosi kalba, kad paaiškinimai liktų gimtąja kalba.';

  @override
  String get grammarBreakdownDailyLimitReached =>
      'Dienos limitas pasiektas. Atnaujinama vidurnaktį (jūsų laiko juosta).';

  @override
  String get grammarBreakdownAdminRegenerateSheetTitle =>
      'Iš naujo generuoti analizę';

  @override
  String get grammarBreakdownAdminRegenerateSheetBody =>
      'Gauna naują analizę iš serverio. Administratoriams dienos limitas netaikomas.';

  @override
  String get grammarBreakdownAdminRegenerateButton => 'Generuoti iš naujo';

  @override
  String get commonClose => 'Uždaryti';

  @override
  String get lemmaEditPhraseLabel => 'Frazė';

  @override
  String get lemmaEditIpaLabel => 'IPA';

  @override
  String get lemmaEditDescriptionLabel => 'Aprašymas';

  @override
  String get lemmaGenerateIpaTooltip => 'Generuoti IPA pagal frazę';

  @override
  String get lemmaGenerateDescriptionTooltip =>
      'Generuoti aprašymą pagal frazę';

  @override
  String get lemmaGenerateIpaSuccess => 'IPA sugeneruota.';

  @override
  String get lemmaGenerateDescriptionSuccess => 'Aprašymas sugeneruotas.';

  @override
  String get lemmaGenerateIpaErrorUnknown => 'Nepavyko sugeneruoti IPA.';

  @override
  String get lemmaGenerateDescriptionErrorUnknown =>
      'Nepavyko sugeneruoti aprašymo.';

  @override
  String get lemmaEditSaved => 'Vertimas atnaujintas.';

  @override
  String get lemmaRegenerateAiSuccess => 'Vertimas atnaujintas.';

  @override
  String get lemmaRegenerateSoundSuccess => 'Garsas atnaujintas.';

  @override
  String get lemmaRegenerateQuotaExceeded =>
      'Šiandien nebeliko kortelių. Bandykite rytoj.';

  @override
  String lemmaRegenerateError(Object error) {
    return 'Nepavyko generuoti kortelės iš naujo: $error';
  }

  @override
  String lemmaRegenerateSoundError(Object error) {
    return 'Nepavyko generuoti garso iš naujo: $error';
  }

  @override
  String get createAdvancedLabel => 'Išplėstiniai';

  @override
  String get createAttributionHint => 'pvz. autorius ar nuotraukos šaltinis';

  @override
  String get createAttributionLabel => 'Šaltinis';

  @override
  String get createContextTooltip =>
      'Pateikite kontekstą tikslesniams vertimams, pvz. giminę, formalumą, registrą ir pan.';

  @override
  String get createSourceTooltip =>
      'Nurodykite šaltinį, jei tinka, pvz. autorių. Tai rodoma kortelėje ir skirta tik dekoracijai.';

  @override
  String get createCaptionHint => 'Įveskite bet kuria kalba';

  @override
  String get createCaptionLabel => 'Žodis ar sakinys';

  @override
  String get createConceptPhraseTooltip =>
      'Įveskite žodį ar sakinį kortelei. Galima bet kuria kalba; bus verčiama į jūsų mokymosi kalbą.';

  @override
  String get createCaptionRequired => 'Įveskite antraštę';

  @override
  String get createLoggedOutCaption => 'Prisijunkite, kad kurtumėte korteles';

  @override
  String get createLoggedOutCaptionPlaceholder => 'Kurkite savo korteles';

  @override
  String get createCardAvailableInDictionarySoon =>
      'Jūsų kortelė netrukus bus prieinama žodyne.';

  @override
  String get createCardButton => 'Sukurti kortelę';

  @override
  String createCardCreatedInMultiple(Object languages) {
    return 'Ši kortelė bus sukurta $languages.\nAtnaujinkite kalbas skiltyje Profilis > Nustatymai.';
  }

  @override
  String get createCardCreatedInConnector => 'ir ';

  @override
  String get createCardCreatedInPrefix => 'Ši kortelė bus sukurta ';

  @override
  String get createCardsCreatedInPrefix => 'Šios kortelės bus sukurtos ';

  @override
  String createCardCreatedInSingle(Object language) {
    return 'Ši kortelė bus sukurta $language.\nAtnaujinkite kalbas skiltyje Profilis > Nustatymai.';
  }

  @override
  String get createCardCreatedInSuffix =>
      ' Atnaujinkite kalbas skiltyje Profilis > Nustatymai.';

  @override
  String get createCardTitle => 'Kurti vieną ar kelias korteles';

  @override
  String createCardsRemainingToday(Object count) {
    return 'Šiandien galite sukurti dar $count kortelių.';
  }

  @override
  String get createCardsButton => 'Sukurti korteles';

  @override
  String get createDrawerTitle => 'Sukurti';

  @override
  String createDrawerCardsForTopics(Object count) {
    return '$count kortelė(-ių) temai (-oms)';
  }

  @override
  String createDrawerNoTopics(Object count) {
    return '$count kortelė(-ių) (tema nepasirinkta)';
  }

  @override
  String get createDrawerIncompleteSlot =>
      '1 kortelei reikia nuotraukos ir/arba antraštės.';

  @override
  String createDrawerIncompleteSlots(Object count) {
    return '$count kortelėms reikia nuotraukos ir/arba antraštės.';
  }

  @override
  String get createGenerateCaptions => 'Generuoti antraštes';

  @override
  String get createGenerateButtonLabel => 'Generuoti';

  @override
  String get createGenerateCaptionsNoImages =>
      'Nėra paveikslėlių be antraštės generuoti.';

  @override
  String get createGenerateCaptionDialogTitle => 'Generuoti antraštę';

  @override
  String get createGenerateCaptionThisImageOnly => 'Tik šis paveikslėlis';

  @override
  String get createGenerateCaptionAllWithoutCaption =>
      'Visi paveikslėliai be antraštės';

  @override
  String get createGenerateCaptionAddImageFirst =>
      'Pirmiausia pridėkite paveikslėlį.';

  @override
  String createCardsCreated(Object count) {
    return '$count kortelė(-ių) sukurta. ';
  }

  @override
  String get createAddAnotherCard => 'Pridėti kitą kortelę';

  @override
  String get createMaxCardsPerBatchHint =>
      'Vienu metu galite sukurti ne daugiau kaip 20 kortelių.';

  @override
  String get createImageLimitReachedFree =>
      'Kortelių limitas pasiektas. Naudokitės Premium, kad kurtumėte daugiau.';

  @override
  String get createChangesSaved => 'Pakeitimai išsaugoti.';

  @override
  String get createConceptButton => 'Sukurti sąvoką';

  @override
  String get createConceptDeleteMessage =>
      'Ar tikrai norite ištrinti šią sąvoką? Bus ištrinti visi lemai ir susijusi sąvoka.';

  @override
  String get createConceptDeleteTitle => 'Ištrinti sąvoką';

  @override
  String get createConceptDeletedSuccessfully =>
      'Konceptas sėkmingai ištrintas';

  @override
  String get createCreateButton => 'Sukurti';

  @override
  String get createCreateTopicIslandTitle => 'Sukurti temų salą';

  @override
  String get createAddOwnTopicDeckSubtitle => 'Add your own topic deck';

  @override
  String get createAddCommunityDeckSubtitle => 'Add an existing community deck';

  @override
  String createTopicIslandsLimitReached(int limit) {
    return 'Kaip nemokamas vartotojas pasiekėte maksimalų $limit temų salų skaičių. Gauti premium – neribotas temų salų skaičius.';
  }

  @override
  String get createDescriptionHint =>
      'Neprivaloma: giminė, formalumas, registras ir pan.';

  @override
  String get createDescriptionLabel => 'Kontekstas';

  @override
  String get createEditConceptCaptionHint => 'Įveskite sąvokos frazę';

  @override
  String get createEditConceptDescriptionHint =>
      'Giminė, formalumas, registras ir pan.';

  @override
  String get createEditConceptTitle => 'Redaguoti sąvoką';

  @override
  String get createEditQuotaExceededMessage =>
      'Šiandien nebeliko kortelių. Frazės keitimas sugeneruotų naujus lemus, bet pasiekėte dienos limitą. Bandykite rytoj.';

  @override
  String createEditQuotaInfoNoLimit(Object remaining) {
    return 'Tęsdami šį redagavimą sugeneruosite naujus lemus ir panaudosite 1 iš dienos limito. Šiandien liko $remaining.';
  }

  @override
  String createEditQuotaInfoWithLimit(Object remaining, Object limit) {
    return 'Tęsdami šį redagavimą sugeneruosite naujus lemus ir panaudosite 1 iš dienos limito. Šiandien liko $remaining iš $limit.';
  }

  @override
  String get createFailedToCreateConcept => 'Nepavyko sukurti koncepto';

  @override
  String createFailedToDeleteConcept(Object error) {
    return 'Nepavyko ištrinti koncepto: $error';
  }

  @override
  String get createHowToCreateCard => 'Kaip sukurti kortelę';

  @override
  String get createImagePickError => 'Klaida renkant arba įkeliant paveikslėlį';

  @override
  String get createImageUploadFailed => 'Nepavyko įkelti paveikslėlio';

  @override
  String get createImageUploadSuccess => 'Paveikslėlis sėkmingai įkeltas';

  @override
  String get createNotifiedWhenCardUpdated =>
      'Gausite pranešimą, kai kortelė bus atnaujinta.';

  @override
  String get createNotifyWhenCardReady =>
      'Gausite pranešimą, kai kortelė bus paruošta.';

  @override
  String get createPhotoDateAndTimeLabel => 'Nuotraukos data ir laikas';

  @override
  String get createScreenDescription =>
      'Kurkite naujas korteles su sąvokomis, lemais ir frazėmis. Pridėkite paveikslėlių ir garso, kad pagerintumėte mokymąsi.';

  @override
  String get createScreenTitle => 'Kurti korteles';

  @override
  String get createSetPhotoDateAndTime => 'Nustatyti nuotraukos datą ir laiką';

  @override
  String get createTutorialButton =>
      'Palieskite čia, kad sukurtumėte kortelę. Netrukus ji atsiras žodyne.';

  @override
  String get createTutorialCaption =>
      'Įveskite arba sugeneruokite antraštę bet kuria kalba. Ji bus išversta ir bus sukurta kortelė.';

  @override
  String get createTutorialImage =>
      'Palieskite paveikslėlio peržiūrą, kad pasirinktumėte iki 20 paveikslėlių iš galerijos.';

  @override
  String get createTutorialIntro =>
      'Sukurti kortelę\n\nČia kuriate naujas korteles. Pridėkite bet kokį skaičių paveikslėlių, parašykite arba sugeneruokite antraštes bet kuria kalba ir pasirinktinai priskirkite temų salas.\n\nKortelė bus sukurta su vertimais, IPA simboliais, aprašymais ir garsu. Kai bus paruošta, jos bus rodomos jūsų žodyne.';

  @override
  String get createTutorialTopics =>
      'Pasirinktinai sukurkite temų salas, kad suskirstytumėte korteles.';

  @override
  String dictionaryCardsLeftForGenerationToday(Object count) {
    return 'Šiandien dar turite $count kortelių generavimui';
  }

  @override
  String get dictionaryConceptCardBeingUpdated => 'Kortelė atnaujinama…';

  @override
  String get dictionaryCardShowMore => 'Rodyti daugiau';

  @override
  String get dictionaryCardShowLess => 'Rodyti mažiau';

  @override
  String get dictionaryCardsFabLearningMode => 'Mokymasis';

  @override
  String get dictionaryCardsFabTestingMode => 'Testavimas';

  @override
  String get dictionaryCardsSnackbarComprehensionMode => 'Mokymasis';

  @override
  String get dictionaryCardsSnackbarReproductionMode => 'Testavimas';

  @override
  String get dictionaryConceptCardDeletedHint => 'Gali būti, kad ji ištrinta.';

  @override
  String get dictionaryConceptCardNotFound => 'Šios kortelės nepavyko rasti';

  @override
  String get dictionaryConceptNotFound => 'Sąvoka nerasta';

  @override
  String get dictionaryConceptPlural => 'konceptai';

  @override
  String get dictionaryConceptSingular => 'konceptas';

  @override
  String get dictionaryExportBackLabel => 'Galas:';

  @override
  String get dictionaryExportButton => 'Eksportuoti';

  @override
  String get dictionaryExportDescription =>
      'Konceptai, atitinkantys jūsų filtrus, bus eksportuoti kaip A7 kortelės.';

  @override
  String dictionaryExportError(Object error) {
    return 'Klaida: $error';
  }

  @override
  String get dictionaryExportFlashcardsTitle => 'Eksportuoti korteles';

  @override
  String get dictionaryExportFrontLabel => 'Priekis:';

  @override
  String get dictionaryExportWhatWillBeExported => 'Kas bus eksportuota?';

  @override
  String get dictionaryExporting => 'Eksportuojama…';

  @override
  String dictionaryExportWeeklyLimitReached(int limit) {
    return 'Kaip nemokamas vartotojas galite eksportuoti iki $limit per savaitę. Naudokite premium neribotam eksportavimui ir pritaikytiems kortelių dizainams.';
  }

  @override
  String get dictionaryExportArrangeForA4 => 'Išdėstyti A4 spausdinimui';

  @override
  String get dictionaryExportArrangeForA4Description =>
      '8 A7 kortelės per A4 lapą (4×2, gulsčiai), užpakaliai kitoje pusėje—sulygiuota dvipusiam spausdinimui.';

  @override
  String get dictionaryExportAddTitleCard => 'Pridėti antraščių kortelę';

  @override
  String get dictionaryExportAddTitleCardDescription =>
      'Pirmoji kortelė yra viršelis su kortelių paveikslėlių tinkleliu.';

  @override
  String get dictionaryExportAddTitleCardNeedSix => 'Reikia bent 6 kortelių';

  @override
  String get dictionaryFailedToExportFlashcards =>
      'Nepavyko eksportuoti kortelių';

  @override
  String get dictionaryFilteredLabel => 'atfiltruota';

  @override
  String get dictionaryLongPressEditDisabled =>
      'Redaguoti galite tik savo korteles ar korteles temų salų, su kuriomis jumis pasidalinta kaip bendrasavininkui.';

  @override
  String get dictionaryLongPressLearnSetLanguage =>
      'Profilyje nustatykite mokomąją kalbą, kad galėtumėte mokytis šios kortelės.';

  @override
  String get dictionaryLongPressLearnNoLemma =>
      'Pirmiausia pridėkite vertimą mokomąja kalba.';

  @override
  String get dictionaryLongPressLearnAlreadyLearning =>
      'Ši kortelė jau yra jūsų mokymosi progresuose.';

  @override
  String get dictionaryLogInToBrowseCards =>
      'Prisijunkite, kad peržiūrėtumėte savo korteles';

  @override
  String get dictionaryFlashcardsExportedSuccessfully =>
      'Kortelės sėkmingai eksportuotos';

  @override
  String dictionaryGenerateError(Object error) {
    return 'Klaida: $error';
  }

  @override
  String get dictionaryGenerateLemmasButton => 'Generuoti kortelę';

  @override
  String get dictionaryGenerateOnlyOwnCardsHint =>
      'Įskaitytos tik jūsų kortelės su dabartiniais filtrais';

  @override
  String get dictionaryGenerateStarting => 'Pradedama…';

  @override
  String get dictionaryGenerateWithAITitle => 'Generuoti su AI';

  @override
  String dictionaryGenerationRequestedForCards(Object count) {
    return 'Generavimas užklaustas $count kortelei(-ų)';
  }

  @override
  String get dictionaryGeneratingLemmas => 'Generuojama kortelė';

  @override
  String get dictionaryCardContentPending => 'Laukiama vertimo';

  @override
  String get dictionaryCancelling => 'Atšaukiama…';

  @override
  String get dictionaryGenerationCancelled => 'Generavimas atšauktas';

  @override
  String get dictionaryGenerationComplete => 'Generavimas baigtas';

  @override
  String dictionaryFinishingCurrentCard(Object term) {
    return 'Baigiama dabartinė kortelė: $term';
  }

  @override
  String get dictionaryFinishingCurrentCardShort =>
      'Baigiama dabartinė kortelė…';

  @override
  String dictionaryLastCard(Object term) {
    return 'Paskutinė kortelė: $term';
  }

  @override
  String get dictionaryNotifiedWhenReady =>
      'Gausite pranešimą, kai bus paruošta.';

  @override
  String get dictionaryWaitingForCurrentCard =>
      'Laukiama, kol dabartinė kortelė bus baigta, tada generavimas sustos.';

  @override
  String dictionaryProcessingOf(Object current, Object total) {
    return 'Apdorojama $current iš $total';
  }

  @override
  String dictionaryCardsGeneratedOf(Object processed, Object total) {
    return '$processed iš $total kortelių sugeneruota';
  }

  @override
  String get dictionaryDismiss => 'Uždaryti';

  @override
  String get dictionaryHowToUseDictionary => 'Kaip naudoti Žodyną';

  @override
  String dictionaryLemmaGeneratedWithRemaining(Object count, Object remaining) {
    return 'Sugeneruota $count kortelių. Šiandien liko $remaining kortelių.';
  }

  @override
  String get dictionaryNoConceptsToExport =>
      'Su dabartiniais filtrais nerasta eksportuotinų konceptų';

  @override
  String get dictionaryNoLanguagesAvailable => 'Nėra prieinamų kalbų';

  @override
  String get dictionaryScreenDescription =>
      'Naršykite ir tvarkykite žodyną. Ieškokite, filtruokite ir rūšiuokite korteles pagal temą, kalbą ir kt.';

  @override
  String get dictionarySetNativeAndLearningLanguageToExport =>
      'Įjunkite bent dvi kalbas filtro matomumo nustatymuose, kad galėtumėte eksportuoti.';

  @override
  String get dictionaryTutorialExport =>
      'Eksportuokite matomas korteles į patogų PDF formatą spausdinimui!';

  @override
  String get dictionaryTutorialFilter =>
      'Filtruokite korteles pagal temą, mokymosi būseną ir paiešką.';

  @override
  String get dictionaryTutorialGenerate =>
      'Čia generuokite lemas naujoms kalboms!';

  @override
  String get dictionaryTutorialGenerated =>
      'Tai – sugeneruota dalis: vertimas, IPA tarimo simboliai ir aprašymas, pagal numatytuosius nustatymus gimtaja ir mokomaja kalba.';

  @override
  String get dictionaryTutorialImageCaption =>
      'Tai – paveikslėlis ir antraštė, kuriuos pateikėte jūs (ar kas nors kitas).';

  @override
  String get dictionaryTutorialIntro =>
      'Žodynas\n\nČia – jūsų Žodynas: visos kortelės, kurių mokotės, vienoje vietoje.\n\nNaršykite ir ieškokite kortelių, filtruokite pagal temą ar būseną, kurkite ar eksportuokite turinį.';

  @override
  String get dictionaryVisibilityLabel => 'Matomumas';

  @override
  String get dictionaryVisibilityLanguageLabel => 'KALBA';

  @override
  String get dictionaryVisibilitySortLabel => 'RŪŠIUOTI';

  @override
  String get filterAllOff => 'Viskas išjungta';

  @override
  String get filterAllOn => 'Viskas įjungta';

  @override
  String get filterCardFiltersTitle => 'Kortelių filtrai';

  @override
  String get filterCardFiltersSubtitle =>
      'Šie filtrai taikomi tiek kortelių apžvalgai, tiek pamokoms';

  @override
  String get filterFiltersTitle => 'Filtrai';

  @override
  String filterSheetCountPair(int filtered, int total) {
    return '$filtered iš $total';
  }

  @override
  String get filterNoTopicsAvailable => 'Temų nėra';

  @override
  String get filterNoTopicChip => 'Be temos';

  @override
  String get filterNoTopicDescription =>
      'Kortelės, nepriklausančios jokiai temų salai';

  @override
  String get filterSearchHint => 'Ieškoti...';

  @override
  String get filterSearchSectionLabel => 'IEŠKOTI';

  @override
  String get filterStatusDue => 'Laika kartoti';

  @override
  String get filterStatusGraduated => 'Baigta';

  @override
  String get filterStatusLearning => 'Mokymasis';

  @override
  String get filterStatusNew => 'Naujos';

  @override
  String get filterStatusSectionLabel => 'BŪSENA';

  @override
  String get filterTopicsSectionLabel => 'TEMOS';

  @override
  String get langAr => 'Arabų (MSA)';

  @override
  String get langEg => 'Arabų (egiptietiška)';

  @override
  String get langPd => 'Arabų (palestinietiška)';

  @override
  String get langSh => 'Arabų (levantietiška)';

  @override
  String get langMa => 'Arabų (magrebiška)';

  @override
  String get langAe => 'Arabų (achaliko)';

  @override
  String get langDe => 'Vokiečių';

  @override
  String get langEs => 'Ispanų (Ispanija)';

  @override
  String get langXl => 'Ispanų (Lotynų Amerika)';

  @override
  String get langFr => 'Prancūzų';

  @override
  String get langIt => 'Italų';

  @override
  String get langJa => 'Japonų';

  @override
  String get langPt => 'Portugalų (Portugalija)';

  @override
  String get langBr => 'Portugalų (Brazilija)';

  @override
  String get langJv => 'Javiečių';

  @override
  String get langMn => 'Mongolų';

  @override
  String get langSr => 'Serbų';

  @override
  String get langBs => 'Bosnių';

  @override
  String get langGa => 'Airių (gėlų)';

  @override
  String get langTr => 'Turkų';

  @override
  String get langHi => 'Hindi';

  @override
  String get langNo => 'Norvegų';

  @override
  String get langSv => 'Švedų';

  @override
  String get langFi => 'Suomi';

  @override
  String get langIs => 'Islandų';

  @override
  String get langZh => 'Mandarinų kinų';

  @override
  String get langTh => 'Tajų';

  @override
  String get langDa => 'Danų';

  @override
  String get langEl => 'Graikų';

  @override
  String get langPl => 'Lenkų';

  @override
  String get langUk => 'Ukrainiečių';

  @override
  String get langRu => 'Rusų';

  @override
  String get langHe => 'Hebrajų';

  @override
  String get langRo => 'Rumunų';

  @override
  String get langEv => 'Elfų (Sindarino)';

  @override
  String get langEo => 'Esperanto';

  @override
  String get langEe => 'Estų';

  @override
  String get langLv => 'Latvių';

  @override
  String get langBn => 'Bengalų';

  @override
  String get langCa => 'Katalonų';

  @override
  String get langCs => 'Čekų';

  @override
  String get langFa => 'Persų';

  @override
  String get langGu => 'Gudžaratų';

  @override
  String get langHu => 'Vengrų';

  @override
  String get langHk => 'Kantoniečių';

  @override
  String get langId => 'Indoneziečių';

  @override
  String get langKo => 'Korėjiečių';

  @override
  String get langMr => 'Maratų';

  @override
  String get langMs => 'Malajų';

  @override
  String get langSw => 'Suahilių';

  @override
  String get langTa => 'Tamilų';

  @override
  String get langTe => 'Telugų';

  @override
  String get langTl => 'Filipiniečių';

  @override
  String get langUr => 'Urdu';

  @override
  String get langVi => 'Vietnamiečių';

  @override
  String get langWu => 'Vu (šanchajiečių)';

  @override
  String get langPa => 'Pandžabų';

  @override
  String get langMy => 'Birmiečių';

  @override
  String get langKm => 'Khmerų';

  @override
  String get langNe => 'Nepaliečių';

  @override
  String get langAf => 'Afrikanų';

  @override
  String get langSi => 'Sinhalų';

  @override
  String get langHr => 'Kroatų';

  @override
  String get langBg => 'Bulgarų';

  @override
  String get langSk => 'Slovakų';

  @override
  String get langSl => 'Slovėnų';

  @override
  String get langSq => 'Albanų';

  @override
  String get langAm => 'Amharų';

  @override
  String get langHa => 'Hausų';

  @override
  String get langYo => 'Jorubų';

  @override
  String get langIg => 'Igbo';

  @override
  String get langOm => 'Oromų';

  @override
  String get langSo => 'Somaliečių';

  @override
  String get langMg => 'Malagasių';

  @override
  String get langZu => 'Zulų';

  @override
  String get langXh => 'Kosų';

  @override
  String get langTi => 'Tigrajų';

  @override
  String get langKn => 'Kanadų';

  @override
  String get langMl => 'Malajalių';

  @override
  String get langOr => 'Odijų';

  @override
  String get langLo => 'Laoso';

  @override
  String get langPs => 'Puštūnų';

  @override
  String get langSd => 'Sindhų';

  @override
  String get langKk => 'Kazachų';

  @override
  String get langUz => 'Uzbekų';

  @override
  String get langAz => 'Azerbaidžaniečių';

  @override
  String get langKu => 'Kurdų';

  @override
  String get langMk => 'Makedonų';

  @override
  String get langBe => 'Baltarusių';

  @override
  String get langMt => 'Maltiečių';

  @override
  String get langGd => 'Škotų gėlų';

  @override
  String get langCy => 'Valų';

  @override
  String get langHy => 'Armėnų';

  @override
  String get langKa => 'Gruzijiečių';

  @override
  String get langEu => 'Baskų';

  @override
  String get langTg => 'Tadžikų';

  @override
  String get langKy => 'Kirgizų';

  @override
  String get langTk => 'Turkmėnų';

  @override
  String get langBo => 'Tibetiečių';

  @override
  String get langIa => 'Interlingua';

  @override
  String get langLa => 'Lotynų';

  @override
  String get langUs => 'Anglų (amerikiečių)';

  @override
  String get langNd => 'Olandų (Nyderlandai)';

  @override
  String get leaderboardCountLabelCards => 'kortelės';

  @override
  String get leaderboardCountLabelWords => 'žodžiai';

  @override
  String get leaderboardErrorLoadingLeaderboards => 'Klaida įkeliant reitingus';

  @override
  String get leaderboardFilterAllLanguages => 'Visos kalbos';

  @override
  String get leaderboardFilterTooltip => 'Filtras';

  @override
  String get leaderboardLanguageLearnersTitle => 'Kalbų besimokantys';

  @override
  String get leaderboardLeaderboardCreated => 'Sukurtos';

  @override
  String get leaderboardLeaderboardGraduated => 'Baigta';

  @override
  String get leaderboardLeaderboardLearning => 'Mokymasis';

  @override
  String get leaderboardLeaderboardLoadFailed => 'Nepavyko įkelti reitingo';

  @override
  String get leaderboardLeaderboardWords => 'Žodžiai';

  @override
  String get leaderboardPleaseLogInToViewProfiles =>
      'Prisijunkite, kad peržiūrėtumėte profilius';

  @override
  String get leaderboardRankingsTitle => 'Reitingai';

  @override
  String get leaderboardTimeFrameThisYear => 'Metai';

  @override
  String get leaderboardTimeFrameThisMonth => 'Mėnuo';

  @override
  String get leaderboardTimeFrameThisWeek => 'Savaitė';

  @override
  String get leaderboardNext => 'Kitas';

  @override
  String get leaderboardNextWeek => 'Kita savaitė';

  @override
  String get leaderboardNextMonth => 'Kitas mėnuo';

  @override
  String get leaderboardNextYear => 'Kiti metai';

  @override
  String get leaderboardPrevious => 'Praėjusi';

  @override
  String get leaderboardPreviousWeek => 'Praėjusi savaitė';

  @override
  String get leaderboardPreviousMonth => 'Praėjęs mėnuo';

  @override
  String get leaderboardPreviousYear => 'Praėję metai';

  @override
  String get leaderboardUnknownError => 'Nežinoma klaida';

  @override
  String get leaderboardPremiumTrophiesMessage =>
      'Visi gali varžytis lyderių lentelėse. Premium vartotojų trofėjos rodomos profilio puslapyje.';

  @override
  String get learnDueForReview => 'Laiku';

  @override
  String learnDueForReviewNextIn(Object time) {
    return 'Laika kartoti (kitas $time)';
  }

  @override
  String get learnBinWithNewCards => 'Dėžutė su naujomis kortelėmis';

  @override
  String get learnBinDrawerEmptyTitle => 'Šioje dėžutėje nėra kortelių';

  @override
  String get learnBinDrawerEmptyHint =>
      'Peržiūrėkite korteles iš ankstesnės dėžutės, kad jos čia atsirastų';

  @override
  String learnReviewInTime(Object time) {
    return 'Peržiūros laikas: $time';
  }

  @override
  String get learnGraduatedCards => 'Baigtos';

  @override
  String get learnHowToUseLearn => 'Kaip naudoti Mokymosi ekraną';

  @override
  String get learnHowToUseGrammarCatalog => 'Kaip veikia gramatikos katalogas';

  @override
  String get learnLearningCards => 'Mokomos';

  @override
  String get learnNewCards => 'Naujos';

  @override
  String learnNextReviewAt(Object time) {
    return 'Kitas kartojimas: $time';
  }

  @override
  String get learnReadyToLearn => 'Pasiruošę mokytis';

  @override
  String get learnCardsPerBinTitle => 'Card and Bins';

  @override
  String get learnReviewBins => 'Kartojimo dėžutės';

  @override
  String get learnCardsPerLeitnerBin => 'Kortelės pagal Leitner dėžutę';

  @override
  String get learnScreenDescription =>
      'Praktikuokite korteles naudodami intervalinį kartojimą. Pradėkite pamoką naujoms kortelėms išmokti ar įtvirtinti jau išmoktą.';

  @override
  String get learnShowAllBins => 'Rodyti visas dėžutes';

  @override
  String get learnStartLesson => 'Pradėti pamoką';

  @override
  String get learnStartReview => 'Pradėti kartojimą';

  @override
  String get learnStartNewCards => 'Mokytis naujų kortelių';

  @override
  String get learnStartPracticeLearnedCards => 'Praktikuoti išmoktas korteles';

  @override
  String get learnStartReviewDueCards => 'Kartoti laukiančias korteles';

  @override
  String learnStartNewCardsSmallPrint(int cardsToLearn) {
    return 'Pritaikyta pamoka iš $cardsToLearn žalių kortelių';
  }

  @override
  String learnStartPracticeLearnedCardsSmallPrint(int count) {
    return 'Laisva praktika su $count mėlynomis kortelėmis';
  }

  @override
  String get learnStartReviewDueCardsSmallPrint =>
      'Įsiminimo testas nustatytais kartojimo intervalais';

  @override
  String learnStartReviewDueCardsNextIn(Object time) {
    return 'Kartoti po $time';
  }

  @override
  String get learnFinishLesson => 'Finish lesson';

  @override
  String get learnReportPerfectLessonMessage =>
      'Puiki pamoka. Į visas korteles atsakei be užuominų ir klaidų.';

  @override
  String get learnTotalLabel => 'Iš viso';

  @override
  String get learnTutorialBins =>
      'Tai jūsų Leitner dėžutės. Kortelės pradeda nuo naujų kortelių dėžutės ir, jums mokantis, pamažu kyla aukštyn. Kiekviena dėžutė turi ilgesnį kartojimo intervalą. Pasiekite 10 dėžutę, kad kortelė būtų baigta!';

  @override
  String get learnTutorialCounters =>
      'Čia matysite, kiek kortelių yra naujų, kiek mokotės, kiek jau baigta ir kiek laukia kartojimo.';

  @override
  String get learnTutorialFilters =>
      'Filtruokite korteles, kad sutelktumėte dėmesį į tam tikrą temą ar korteles su konkrečia būsena.';

  @override
  String get learnTutorialIntro =>
      'Tai jūsų mokymosi centras. Mokykitės korteles ir, atlikdami pratimus, kelkite jas aukštyn per Leitner dėžutes.';

  @override
  String get learnTutorialStart =>
      'Spauskite čia, kad pradėtumėte pamokas. Pamokos visada yra viena iš trijų: 1) naujų kortelių mokymasis, 2) kortelių, kurių kartojimo laikas atėjo, kartojimas arba 3) kitų kortelių praktika. Pamokos tipas parenkamas automatiškai.';

  @override
  String get learnTutorialLearnBinButton =>
      'Išmokite 4 naujas korteles pritaikytoje pamokoje, kuri maksimaliai sustiprina įsiminimą.';

  @override
  String get learnTutorialPracticeButton =>
      'Laisvai praktikuokite išmoktas korteles, nefiksuodami rezultatų.';

  @override
  String get learnTutorialDueButton =>
      'Tikrinkite įsiminimą kartodami korteles, kurių laikas atėjo, tam tikrais intervalais. Sėkmingi kartojimai perkelia korteles į kitas dėžutes.';

  @override
  String get learnTutorialFilterButton =>
      'Filtruokite pamokas, kad sutelktumėte mokymąsi į konkrečias korteles ar temas.';

  @override
  String get learnTutorialLanguageFeatures =>
      'Spauskite čia, kad mokytumėtės įvairių kalbos ypatybių, pvz., gramatikos ir tarimo patarimų. Kiekvienai kalbai yra straipsnių serija, susieta su jūsų kortelėmis.';

  @override
  String get learnZoomToLearningBins =>
      'Priartinti prie mokymosi dėžučių (1–9)';

  @override
  String get learnLogInToSeeProgress =>
      'Prisijunkite, kad matytumėte savo pažangą';

  @override
  String learnClozeFreeInputHintFullSentence(String language) {
    return 'Įveskite visą sakinį $language kalba';
  }

  @override
  String learnClozeFreeInputHintWord(String language) {
    return 'Įveskite žodį $language kalba';
  }

  @override
  String learnClozeFreeInputHintScript(String script) {
    return 'Įveskite $script';
  }

  @override
  String get navCreate => 'Kurti';

  @override
  String get navCards => 'Kortelės';

  @override
  String get cardsScreenDescription =>
      'Naršykite ir tvarkykite korteles, filtruokite ir eksportuokite, organizuokite temų salas mokymuisi.';

  @override
  String get navDictionary => 'Žodynas';

  @override
  String get navLearn => 'Mokytis';

  @override
  String get navProfile => 'Profilis';

  @override
  String get navTopicIslands => 'Temų salos';

  @override
  String get notificationBatchReady => 'Partija paruošta';

  @override
  String get notificationCardReady => 'Jūsų kortelė paruošta';

  @override
  String get notificationCardUpdated => 'Jūsų kortelė redaguota';

  @override
  String notificationFollowedTopic(Object username, Object topicName) {
    return '$username pradėjo sekti jūsų temą \"$topicName\"';
  }

  @override
  String get notificationLemmaDone => 'Kortelių generavimas baigtas';

  @override
  String notificationBatchCardsUpdated(int count) {
    return '$count kortelės atnaujintos';
  }

  @override
  String get notificationBatchOneCardUpdated => '1 kortelė atnaujinta';

  @override
  String get notificationNewLanguagesGenerated => 'Sugeneruotos naujos kalbos';

  @override
  String get notificationMarkAllAsRead => 'Pažymėti viską kaip perskaitytą';

  @override
  String get notificationNoNotificationsYet => 'Dar nėra pranešimų';

  @override
  String notificationSharedTopic(Object username, Object topicName) {
    return '$username pasidalino \"$topicName\" su jumis';
  }

  @override
  String notificationTopicShareRequestReceivedTitle(Object username) {
    return '$username su jumis pasidalino temų sala';
  }

  @override
  String notificationTopicShareRequestAcceptedTitle(Object username) {
    return '$username priėmė jūsų dalijimosi užklausą';
  }

  @override
  String notificationTopicShareRequestDeclinedTitle(Object username) {
    return '$username atmetė jūsų dalijimosi užklausą';
  }

  @override
  String notificationTopicShareAccessRemovedTitle(Object username) {
    return '$username pašalino jūsų prieigą prie temų salos';
  }

  @override
  String notificationTopicShareMadeCoOwnerTitle(Object username) {
    return '$username padarė jus temų salos bendrasavininku';
  }

  @override
  String notificationTopicShareMadeViewerTitle(Object username) {
    return '$username padarė jus temų salos peržiūros naudotoju';
  }

  @override
  String get notificationTapToGoToDictionary =>
      'Palieskite, kad atidarytumėte Žodyną';

  @override
  String get notificationTapToOpenCard =>
      'Palieskite, kad atidarytumėte kortelę';

  @override
  String get notificationTapToOpenTopic => 'Palieskite, kad atidarytumėte temą';

  @override
  String get notificationTapToGoToLearn =>
      'Palieskite, kad atidarytumėte Mokymąsi';

  @override
  String get notificationTapToView => 'Palieskite, kad peržiūrėtumėte';

  @override
  String get notificationTapToViewTrophy =>
      'Palieskite, kad peržiūrėtumėte trofėją';

  @override
  String get notificationTrophyAllLanguages => 'Visos kalbos';

  @override
  String get notificationTrophyEarned => 'Jūs užsidirbote trofėjų!';

  @override
  String get notificationTrophyPeriodMonth => 'Mėnuo';

  @override
  String get notificationTrophyPeriodWeek => 'Savaitė';

  @override
  String get notificationTrophyPeriodYear => 'Metai';

  @override
  String profileAccountError(Object error) {
    return 'Klaida: $error';
  }

  @override
  String get profileAccountTab => 'Paskyra';

  @override
  String get profileAppleAccountLinked => 'Apple paskyra susieta';

  @override
  String get profileCannotUnlink => 'Nepavyko atjungti';

  @override
  String get profileCardsMade => 'Kortelės sukurtos';

  @override
  String profileCardsPerDayLimit(Object count) {
    return 'Iki $count kortelių per dieną.';
  }

  @override
  String profileCardsTodayQuota(Object remaining, Object limit) {
    return 'Šiandien dar galite sukurti $remaining iš $limit kortelių.';
  }

  @override
  String profileExportQuotaResetsOn(Object date) {
    return 'Atnaujinama $date.';
  }

  @override
  String get profileExportQuotaUnlimited => 'Neribotas eksportavimas.';

  @override
  String profileExportsPerWeekLimit(Object count) {
    return 'Iki $count eksportų per savaitę.';
  }

  @override
  String profileExportsThisWeekQuota(Object remaining, Object limit) {
    return 'Šią savaitę dar turite $remaining iš $limit eksportų.';
  }

  @override
  String get profileConfirmNewPassword => 'Patvirtinkite naują slaptažodį';

  @override
  String get profileCurrentPassword => 'Dabartinis slaptažodis';

  @override
  String get profileCurrentPasswordRequired =>
      'Dabartinis slaptažodis reikalingas slaptažodžiui keisti';

  @override
  String get profileEmailAndPassword => 'El. paštas ir slaptažodis';

  @override
  String get profileErrorCheckingUsername => 'Klaida tikrinant vartotojo vardą';

  @override
  String get profileExerciseCalendar => 'Pratimų kalendorius';

  @override
  String get profileTrophies => 'Taurės';

  @override
  String get profileTrophiesEmpty =>
      'Dar nėra taurių. Būkite lyderių lentelėje, kad jas užsidirbtumėte!';

  @override
  String get profileFailedToLink => 'Nepavyko susieti';

  @override
  String get profileFailedToUpdateLanguages => 'Nepavyko atnaujinti kalbų';

  @override
  String get profileFailedToUpdateProfile => 'Nepavyko atnaujinti profilio';

  @override
  String get profileFree => 'Nemokama';

  @override
  String get profileFullNameLabel => 'Pilnas vardas';

  @override
  String get profileGoogleAccountLinked => 'Google paskyra susieta';

  @override
  String get profileJoin => 'Prisijungti';

  @override
  String get profileLeaderboards => 'Lyderių lentelės';

  @override
  String get profileCommunity => 'Community';

  @override
  String get profileLink => 'Susieti';

  @override
  String get profileLinked => 'Susieta';

  @override
  String get profileLogout => 'Atsijungti';

  @override
  String get profileNewPassword => 'Naujas slaptažodis';

  @override
  String get profilePleaseWaitUsernameCheck =>
      'Palaukite, kol bus patikrintas vartotojo vardas';

  @override
  String get profileScreenDescription =>
      'Stebėkite mokymosi pažangą ir statistiką. Peržiūrėkite dienos pratimus, kalendorių ir paskyros nustatymus.';

  @override
  String get profileSignInMethods => 'Prisijungimo būdai';

  @override
  String get profilePremium => 'Premium';

  @override
  String get profileSubscriptionStatus => 'Prenumeratos būsena';

  @override
  String get profileUnlink => 'Atjungti';

  @override
  String profileUnlinkAccountMessage(Object provider) {
    return 'Pašalinti $provider kaip prisijungimo būdą? Jums reikia bent vieno būdo prisijungimui.';
  }

  @override
  String get profileUnlinkAccountTitle => 'Atjungti paskyrą';

  @override
  String get profileUnlinked => 'Atjungta';

  @override
  String get profileUsernameLabel => 'Vartotojo vardas';

  @override
  String get profileUsernameMax50 =>
      'Vartotojo vardas ne daugiau kaip 50 simbolių';

  @override
  String get profileUsernameMin3 =>
      'Vartotojo vardas turi būti bent 3 simbolių';

  @override
  String get profileUsernameNotAvailable => 'Vartotojo vardas užimtas';

  @override
  String get profileUsernameRequired => 'Vartotojo vardas būtinas';

  @override
  String get settingsAppSettingsTab => 'Programos nustatymai';

  @override
  String get settingsAppAndProfileTab => 'Programa ir profilis';

  @override
  String get settingsAppLanguage => 'Programos kalba';

  @override
  String get settingsAppLanguageDutch => 'Olandų (flamandų)';

  @override
  String get settingsAppLanguageEnglish => 'Anglų (britų)';

  @override
  String get settingsAppLanguageLithuanian => 'Lietuvių';

  @override
  String get settingsAppearance => 'Išvaizda';

  @override
  String get settingsAppearanceDescription =>
      'Šviesi, tamsi arba pagal įrenginio nustatymus.';

  @override
  String get settingsAppearanceLight => 'Šviesi';

  @override
  String get settingsAppearanceDark => 'Tamsi';

  @override
  String get settingsAppearanceDevice => 'Įrenginys';

  @override
  String get settingsDarkTheme => 'Tamsi tema';

  @override
  String get settingsLearningLanguage => 'Mokomoji kalba';

  @override
  String get settingsNativeLanguage => 'Gimtoji kalba';

  @override
  String get settingsLanguagesHeader => 'Kalbos';

  @override
  String get settingsLanguageLabelApp => 'Programos kalba';

  @override
  String get settingsLanguageLabelNative => 'Gimtoji kalba';

  @override
  String get settingsLanguageLabelLearning => 'Mokomoji kalba';

  @override
  String get settingsAppLanguageDescription =>
      'Programos kalba, meniu ir sąsaja.';

  @override
  String get settingsNativeLanguageDescription =>
      'Kalbos naudojamos kortelių priekyje ir paaiškinimuose.';

  @override
  String get settingsLearningLanguageDescription =>
      'Kalbos, kurią norite išmokti.';

  @override
  String get settingsSavedSuccessfully => 'Nustatymai išsaugoti';

  @override
  String get settingsProfileDescription =>
      'Palieskite, kad pakeistumėte profilio nuotrauką.';

  @override
  String get settingsTitle => 'Nustatymai';

  @override
  String get settingsNotificationsTitle => 'Stumdomieji pranešimai';

  @override
  String get settingsNotificationsCardsDue => 'Kortelės laukia peržiūros';

  @override
  String settingsNotificationsCardsDueMessage(String language) {
    return 'Kortelės laukia peržiūros $language kalba';
  }

  @override
  String get settingsNotificationsCardsDueMessageFallback =>
      'Jums laukia kortelių peržiūrai!';

  @override
  String get settingsNotificationsDailyReminder => 'Kasdienė priminimas';

  @override
  String get settingsNotificationsDailyReminderMessage =>
      'Kasdienė dozė kalbos mokymosi!';

  @override
  String get settingsNotificationsDailyReminderTime =>
      'Kasdienės priminimo laikas';

  @override
  String get settingsNotificationsTrophies => 'Trofėjai ir apdovanojimai';

  @override
  String get settingsNotificationsTrophiesMessage =>
      'Kai užsidirbate savaitinį, mėnesinį ar metinį trofėjų';

  @override
  String get settingsNotificationsSharing => 'Temų dalijimasis';

  @override
  String get settingsNotificationsFriendRequests => 'Draugų užklausos';

  @override
  String topicsAccessRemovedFor(Object name) {
    return 'Prieiga pašalinta: $name';
  }

  @override
  String get topicsAddPhrasesToTopicHint =>
      'Pridėkite frazių prie šios temos, kad jas čia matytumėte';

  @override
  String get topicsCouldNotLoadTopic => 'Nepavyko įkelti temos';

  @override
  String get topicsDeleteTopicButton => 'Ištrinti temą';

  @override
  String get topicsDeleteCardsInTopicQuestion =>
      'Ar norite taip pat ištrinti šios temos korteles?';

  @override
  String get topicsDeleteTopicConfirmMessage =>
      'Ar tikrai norite ištrinti šią temą? Šio veiksmo negalima atšaukti.';

  @override
  String get topicsDeleteTopicConfirmTitle => 'Ištrinti temą';

  @override
  String get topicsRemoveFromCardsConfirmButton => 'Pašalinti';

  @override
  String get topicsRemovePublicTopicConfirmMessage =>
      'You are about to remove this public topic deck from your cards, just as any learning progress in those cards. Follow it again to get back the cards and your learning progress.';

  @override
  String topicsRemoveSharedTopicConfirmMessage(String userName) {
    return 'You are about to remove this topic deck from $userName from your cards, just as any learning progress in those cards.';
  }

  @override
  String get topicsRemoveTopicIslandConfirmTitle => 'Remove topic deck?';

  @override
  String topicsUnshareUserConfirmMessage(String userName) {
    return 'You are about to revoke $userName\'s access to this topic deck. They will lose these cards and their learning progress for this topic in their deck.';
  }

  @override
  String get topicsUnshareUserConfirmTitle => 'Remove access?';

  @override
  String get topicsAccessSettingsTitle => 'Prieigos nustatymai';

  @override
  String get topicsCancelShareRequestConfirmTitle =>
      'Atšaukti bendrinimo užklausą?';

  @override
  String topicsCancelShareRequestConfirmMessage(String userName) {
    return 'Ketinate atšaukti bendrinimo užklausą naudotojui $userName.';
  }

  @override
  String get topicsCancelShareRequestButton => 'Atšaukti užklausą';

  @override
  String get topicsEditTopicIslandTitle => 'Redaguoti temų salą';

  @override
  String get topicsErrorLoadingItems => 'Klaida įkeliant elementus';

  @override
  String get topicsFailedToShare => 'Nepavyko bendrinti';

  @override
  String get topicsFailedToUnshare => 'Nepavyko atšaukti bendrinimo';

  @override
  String get topicsFollowLabel => 'Sekti';

  @override
  String get topicsFollowUpdateFailed => 'Nepavyko atnaujinti sekimo būsenos';

  @override
  String topicsMakeTopicPrivateMessage(Object count) {
    return 'Ši tema turi $count sekėjų. Padarius privačią, visi sekėjai bus pašalinti. Tęsti?';
  }

  @override
  String get topicsMakeTopicPrivateTitle => 'Padaryti temą privačią?';

  @override
  String topicsMakeTopicPublicMessage(Object count) {
    return 'Ši tema bendrinama su $count naudotojų. Padarius viešą, visi bendrinimai bus pašalinti. Tęsti?';
  }

  @override
  String get topicsMakeTopicPublicConfirmMessage =>
      'Padarius viešą, visi bendrinimai bus pašalinti. Tęsti?';

  @override
  String get topicsMakeTopicPublicTitle => 'Padaryti temą viešą?';

  @override
  String get topicsNoItemsInTopic => 'Šioje temoje nėra elementų';

  @override
  String get topicsNoOtherUsersToShareWith =>
      'Nėra kitų vartotojų, su kuriais galima dalintis.';

  @override
  String get topicsNoCommunityDecksAvailable => 'No community decks available';

  @override
  String get topicsNoUsersMatchSearch => 'Nerasta vartotojų.';

  @override
  String get topicsNotSharedWithAnyone => 'Dar su niekuo nesidalinta.';

  @override
  String get topicsPleaseLogInToCreateTopics =>
      'Prisijunkite, kad galėtumėte kurti temas';

  @override
  String get topicsPleaseLogInToViewTopic =>
      'Prisijunkite, kad peržiūrėtumėte temos duomenis';

  @override
  String get topicsPrivateLabel => 'Privati';

  @override
  String get topicsPublicLabel => 'Vieša';

  @override
  String get topicsCommunityDecks => 'Community decks';

  @override
  String get topicsPublicDeckSentences => 'Sentences';

  @override
  String get topicsPublicDeckWords => 'Words';

  @override
  String get topicsTopicDecks => 'Topic Decks';

  @override
  String get topicsNoTopicDecksAvailable => 'No topic decks available';

  @override
  String get topicsRemoveAccessTooltip => 'Pašalinti prieigą';

  @override
  String get topicsScreenDescription =>
      'Tvarkykite asmenines temų salas ir atraskite Talivo paruoštas temų salas.';

  @override
  String get topicsSearchByNameOrUsername =>
      'Ieškoti pagal vardą ar vartotojo vardą';

  @override
  String get communityLeaderboardsTab => 'Leaderboards';

  @override
  String get communityFriendsTitle => 'Friends';

  @override
  String get communityFriendsSearchHint => 'Search friends by name or username';

  @override
  String get communityNoFriendsYet => 'No friends yet.';

  @override
  String get communityNoFriendsMatchSearch => 'No friends match your search.';

  @override
  String get communityLanguageLearnersSearchHint =>
      'Search language learners by name or username';

  @override
  String get communityNoLanguageLearnersYet => 'No language learners found.';

  @override
  String get communityNoLanguageLearnersMatchSearch =>
      'No language learners match your search.';

  @override
  String get topicsShareTooltip => 'Bendrinti';

  @override
  String get topicsShareTopicIslandTitle => 'Bendrinti temų salą';

  @override
  String get topicsShareTopicTooltip => 'Bendrinti temą';

  @override
  String get topicsShareWith => 'Bendrinti su';

  @override
  String get topicsSharedWith => 'Bendrinama su';

  @override
  String topicsSharedWithUser(Object username) {
    return 'Bendrinama su $username';
  }

  @override
  String get topicsShareConfirmTitle => 'Bendrinti temų salą';

  @override
  String topicsShareConfirmSubtitle(String displayName) {
    return 'Bendrinti su $displayName';
  }

  @override
  String get topicsShareCoOwnerLabel => 'Bendrasavininkas';

  @override
  String get topicsShareCoOwnerDescription =>
      'Jie gali pridėti, redaguoti ir trinti korteles šioje temų saloje.';

  @override
  String get topicsShareViewerDescription =>
      'Jie gali peržiūrėti ir mokytis korteles, bet ne pridėti, redaguoti ar trinti.';

  @override
  String get topicsShareCoOwnerIconTooltip => 'Bendrasavininkas';

  @override
  String get topicsShareChangeRoleIconTooltip => 'Keisti prieigą';

  @override
  String get topicsShareConfirmButton => 'Bendrinti';

  @override
  String get topicsShowAll => 'Rodyti viską';

  @override
  String get topicsShowLess => 'Rodyti mažiau';

  @override
  String get topicsShowMore => 'Rodyti daugiau';

  @override
  String get topicsTopicCreateFailed => 'Nepavyko sukurti temos';

  @override
  String get topicsTopicCreatedSuccess => 'Tema sėkmingai sukurta!';

  @override
  String get topicsTopicDeleteFailed => 'Nepavyko ištrinti temos';

  @override
  String get topicsTopicDeletedSuccess => 'Tema sėkmingai ištrinta';

  @override
  String get topicsTopicDescriptionHint => 'Įveskite temos aprašymą';

  @override
  String get topicsTopicDescriptionLabel => 'Aprašymas (nebūtina)';

  @override
  String get topicsTopicIconHint => 'Įveskite vieną emodži';

  @override
  String get topicsTopicIconLabel => 'Piktograma';

  @override
  String get topicsTopicSettingsTooltip => 'Temos nustatymai';

  @override
  String get topicsTopicTitleHint => 'Įveskite temos pavadinimą';

  @override
  String get topicsTopicTitleLabel => 'Pavadinimas';

  @override
  String get topicsTopicUpdateFailed => 'Nepavyko atnaujinti temos';

  @override
  String get topicsTopicUpdatedSuccess => 'Tema atnaujinta';

  @override
  String get topicsTranslationDeleteFailed => 'Nepavyko ištrinti vertimo';

  @override
  String get topicsTranslationDeletedSuccess => 'Kortelė sėkmingai ištrinta';

  @override
  String get topicsUnfollowLabel => 'Nebesekti';

  @override
  String get topicsYourTopicsEmptyDescription =>
      'Čia – jūsų temų salos: sukurtos jumis ar Talivo paruoštos, kuriomis sekate. Jos rodomos žodyne ir pamokose.';

  @override
  String get settingsDeleteAllDataSection => 'Delete all data';

  @override
  String get settingsDeleteAllDataButton => 'Delete all my data (keep account)';

  @override
  String get settingsDeleteAllDataDialogTitle => 'Delete all data?';

  @override
  String get settingsDeleteAllDataDialogBody =>
      'This will permanently delete all your content but keep your account. Your cards, concepts, topics, photos, profile picture and name will be removed. You can keep using the app and log in as usual. This cannot be undone.';

  @override
  String get settingsDeleteAllDataConfirmPrompt =>
      'Type DELETE DATA to confirm';

  @override
  String get settingsDeleteAllDataConfirmHint => 'DELETE DATA';

  @override
  String get settingsDeleteAllDataSuccess => 'All your data has been deleted.';

  @override
  String get settingsDeleteAllDataFailed => 'Failed to delete all data';

  @override
  String get settingsDeleteAccountSection => 'Delete account';

  @override
  String get settingsDeleteAccountButton => 'Delete my account';

  @override
  String get settingsDeleteAccountDialogTitle => 'Delete account?';

  @override
  String get settingsDeleteAccountDialogBody =>
      'This will permanently delete your account and all your data: profile, topic subscriptions, lessons, exercises, cards, and concepts you created (where no one else has cards). This cannot be undone.';

  @override
  String get settingsDeleteAccountConfirmPrompt => 'Type DELETE to confirm';

  @override
  String get settingsDeleteAccountConfirmHint => 'DELETE';

  @override
  String get settingsDeleteAccountSuccess => 'Your account has been deleted.';

  @override
  String get settingsDeleteAccountFailed => 'Failed to delete account';

  @override
  String get aboutDataAndAccountDeletion => 'Duomenų ir paskyros trynimas';

  @override
  String get privacyPolicy => 'Privatumo politika';

  @override
  String get premiumTitle => 'Premium';

  @override
  String get premiumFree => 'Nemokama';

  @override
  String get premiumMember => 'Premium';

  @override
  String get premiumTranslateLanguages => '100+ kalbos';

  @override
  String get premiumUnlimitedCards => 'Neribota kortelių';

  @override
  String get premiumCreationLimit => 'Kortelių kūrimas per dieną';

  @override
  String premiumCreationLimitFree(int count) {
    return '$count per dieną';
  }

  @override
  String premiumCreationLimitMember(int count) {
    return '$count per dieną';
  }

  @override
  String get premiumAiImageCaption => 'AI paveikslas ir antraštė';

  @override
  String premiumAiImageCaptionFree(int count) {
    return '$count per dieną';
  }

  @override
  String premiumAiImageCaptionMember(int count) {
    return '$count per dieną';
  }

  @override
  String get premiumExportPrint => 'Eksportuoti ir spausdinti A7 korteles';

  @override
  String premiumExportPrintFree(int count) {
    return '$count per savaitę';
  }

  @override
  String get premiumExportPrintMember => 'Neribota';

  @override
  String get premiumCustomizePrinting => 'Pritaikytas kortelės dizainas';

  @override
  String get premiumLessons => 'Neribota pamokų';

  @override
  String get premiumCustomizedLessons => 'Pritaikytos pamokos';

  @override
  String get premiumGrammaticalBreakdowns => 'Gramatinės analizės';

  @override
  String premiumGrammaticalBreakdownsFree(int count) {
    return '$count per dieną';
  }

  @override
  String premiumGrammaticalBreakdownsMember(int count) {
    return '$count per dieną';
  }

  @override
  String get premiumTopicIslands => 'Temų salos';

  @override
  String premiumTopicIslandsFree(int count) {
    return 'Iki $count';
  }

  @override
  String get premiumTopicIslandsMember => 'Neribota';

  @override
  String get premiumRowStatistics => 'Statistika';

  @override
  String get premiumStatistics => 'Pagrindinė';

  @override
  String get premiumStatisticsMember => 'Išplėstinė';

  @override
  String get premiumTrophies => 'Varžykitės su bendruomene';

  @override
  String get premiumCta => 'Gauti Premium';

  @override
  String get premiumSubscribeComingSoon =>
      'Premium funkcijos bus atvertos vėliau';

  @override
  String get premiumSectionCards => 'Kortelių kūrimas';

  @override
  String get premiumSectionPhysical => 'Fizinės kortelės';

  @override
  String get premiumSectionLessonsReviews => 'Pamokos ir kartojimai';

  @override
  String get premiumSectionTracking => 'Sekimas';

  @override
  String get premiumSectionTopics => 'Temų salos';

  @override
  String get premiumSectionProfile => 'Profilis';

  @override
  String get premiumInfoTranslateLanguages =>
      'Daugiau nei 100 kalbų kortelėms kurti – kasdienės kalbos, taip pat lotynų ir esperanto!';

  @override
  String get premiumInfoUnlimitedCards => 'Kortelių skaičiaus limito nėra.';

  @override
  String get premiumInfoLessons =>
      'Dalykite kiek norite pamokų praktikuoti korteles.';

  @override
  String get premiumInfoCreationLimit =>
      'Premium naudotojams praktiškai nėra dienos limito kortelių kūrimui.';

  @override
  String get premiumInfoExportPrint =>
      'Eksportuokite ir spausdinkite fizines korteles! Su galimybe juos suprojektuoti savo nuožiūra.';

  @override
  String get premiumInfoTopicIslands =>
      'Temų salos grupuoja susijusias korteles ir leidžia laisvai kalbėti tam tikromis temomis.';

  @override
  String get premiumInfoStatistics =>
      'Naršykite naudingą mokymosi statistiką: įvaldytų žodžių skaičius, CEFR lygio įvertinimas.';

  @override
  String get premiumInfoAiImageCaption =>
      'Generuokite paveikslėlius pagal antraštę arba antraštę pagal paveikslėlį, kad pagreitintumėte kūrimą.';

  @override
  String get premiumInfoCustomizePrinting =>
      'Pritaikykite, kaip kortelės eksportuojamos į PDF: formatas (A4 ar A7) arba antraščių kortelė.';

  @override
  String get premiumInfoCustomizedLessons =>
      'Pritaikykite pamokas konkrečioms kortelėms ir temų kaladėms.';

  @override
  String get premiumInfoGrammaticalBreakdowns =>
      'Peržiūrėkite žodyno gramatinę frazių analizę gimtąja kalba.';

  @override
  String get premiumInfoTrophies =>
      'Užsidirbkite taurių ir varžykitės su bendruomene.';

  @override
  String get reportContentTitle => 'Pranešti apie turinį';

  @override
  String get reportReasonLabel => 'Priežastis';

  @override
  String get reportReasonSpam => 'Šlamštas ar apgaulė';

  @override
  String get reportReasonHarassment => 'Priekabiavimas ar piktnaudžiavimas';

  @override
  String get reportReasonIncorrect => 'Neteisinga ar klaidinanti informacija';

  @override
  String get reportReasonCopyright => 'Autorių teisės ar intelektinė nuosavybė';

  @override
  String get reportReasonDuplicate => 'Dublikatas ar prasta kokybė';

  @override
  String get reportReasonOther => 'Kita';

  @override
  String get reportDetailsLabel => 'Išsami informacija (nebūtina)';

  @override
  String get reportAddScreenshot => 'Pridėti ekrano kopiją';

  @override
  String get reportRemoveScreenshot => 'Pašalinti paveikslėlį';

  @override
  String get reportSubmit => 'Siųsti pranešimą';

  @override
  String get reportSubmitting => 'Siunčiama…';

  @override
  String get reportSentSuccess => 'Pranešimas išsiųstas';

  @override
  String get reportErrorGeneric =>
      'Nepavyko išsiųsti pranešimo. Bandykite dar kartą.';

  @override
  String get reportLoadError =>
      'Nepavyko įkelti pranešimo būsenos. Bandykite dar kartą.';

  @override
  String get reportRetry => 'Bandyti dar kartą';

  @override
  String get reportPendingIntroTitle => 'Gavome jūsų pranešimą';

  @override
  String get reportPendingIntroBody =>
      'Jūs jau pateikėte pranešimą apie šį turinį. Mes rimtai vertiname jūsų susirūpinimą ir mūsų moderavimo komanda peržiūri jūsų pranešimą. Negalite pateikti kito pranešimo apie šią kortelę, kol peržiūra nebus baigta.';

  @override
  String get reportDetailsSectionTitle => 'Pranešimo informacija';

  @override
  String get reportSubmittedAtLabel => 'Pateikta';

  @override
  String get reportStatusLabel => 'Būsena';

  @override
  String get reportStatusValueNew => 'Laukiama peržiūros';

  @override
  String get reportStatusValueInReview => 'Peržiūrima';

  @override
  String get reportScreenshotLabel => 'Ekrano nuotrauka';

  @override
  String get reportScreenshotLoadFailed => 'Nepavyko įkelti vaizdo';

  @override
  String get reportViewNotesLabel => 'Pastabos';

  @override
  String get reportOutcomeResolved =>
      'Peržiūrėjome jūsų pranešimą ir ėmėmės veiksmų.';

  @override
  String get reportOutcomeDismissed =>
      'Peržiūrėjome jūsų pranešimą ir uždarėme be taisyklių pažeidimo.';

  @override
  String get dictionaryLongPressReport => 'Pranešti apie turinį';

  @override
  String get dictionaryLongPressReportDisabled =>
      'Norint pranešti, kortelėje turi būti abi kalbos.';

  @override
  String get cardsOrAddFromCommunityDecks =>
      'Or add cards from community decks';

  @override
  String get cardsAddMoreFromCommunityDecks =>
      'Add more cards from community decks';

  @override
  String grammarCatalogGroupReadProgress(int readCount, int totalCount) {
    return '$readCount iš $totalCount';
  }

  @override
  String get grammarCatalogFavoritesSectionTitle => 'Mėgstami';

  @override
  String get grammarCatalogFavoritesSectionSubtitle =>
      'Čia rinkite mėgstamus straipsnius';

  @override
  String get grammarCatalogResumeLearningSectionTitle => 'Tęsti mokymąsi';

  @override
  String get grammarCatalogStartLearningSectionTitle => 'Pradėti mokytis';

  @override
  String get grammarArticleFavoriteStarTooltip => 'Mėgstamas';

  @override
  String get grammarArticleFavoriteFabShowFavorites => 'Tik mėgstami';

  @override
  String get grammarArticleFavoriteFabShowAll => 'Rodyti viską';

  @override
  String get grammarArticleButtonsAddToFavorites => 'Į mėgstamus';

  @override
  String get grammarArticleButtonsRemoveFromFavorites =>
      'Pašalinti iš mėgstamų';

  @override
  String get grammarArticleButtonsMarkAsRead => 'Pažymėti kaip perskaitytą';

  @override
  String get grammarArticleButtonsMarkAsUnread => 'Pažymėti kaip neperskaitytą';

  @override
  String get grammarArticleButtonsNextArticle => 'Kitas straipsnis';

  @override
  String grammarArticleButtonsNextArticleCaption(String title) {
    return '$title';
  }

  @override
  String get offlineYouAreOffline => 'Esate neprisijungę';

  @override
  String get offlineReconnectToContinue => 'Prisijunkite, kad tęstumėte.';

  @override
  String get offlineReconnectAndRetry => 'Prisijunkite ir bandykite dar kartą.';

  @override
  String get offlineActionUnavailable => 'Neprieinama neprisijungus';

  @override
  String get offlinePlaceholderTitle => 'Nėra ryšio';
}
