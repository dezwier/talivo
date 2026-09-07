// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String aboutAfterInterval(Object interval) {
    return 'Después de $interval';
  }

  @override
  String aboutBinLabel(Object number) {
    return 'Papelera $number';
  }

  @override
  String get aboutClose => 'Cerca';

  @override
  String get aboutCreateDrawerDescription =>
      'Aquí es donde creas tus tarjetas.\n\nElija cualquier imagen de su galería y agregue un título en el idioma que elija. Recomendamos comenzar con frases cortas e introducir vocabulario nuevo a medida que avanza. Apenas existen límites, así que deja fluir tu creatividad.\n\nLas tarjetas se pueden enriquecer con conjuntos de temas, contexto opcional (para traducciones más precisas) y una fuente opcional (por ejemplo, el autor, que se muestra en la tarjeta).\n\nUna vez que esté listo, presione el botón \'Crear\' y su tarjeta se generará en unos segundos. Dirígete a Cards para verlo.';

  @override
  String get aboutDictionaryDrawerIntro =>
      'Aquí es donde puede navegar y administrar sus tarjetas.\n\nAquí encontrarás cartas que creaste tú mismo, cartas de tus propios mazos temáticos y cartas de mazos comunitarios que sigues. Toque cualquier tarjeta para verla más de cerca y luego edítela o elimínela cuando sea necesario.\n\nDe forma predeterminada, las tarjetas se muestran en su idioma nativo y en el de aprendizaje desde su configuración. Toque el ícono del altavoz para escuchar la pronunciación. También puede ver los símbolos IPA (Alfabeto Fonético Internacional) y descripciones opcionales para contexto adicional.\n\nEn la parte inferior derecha encontrarás hasta 3 botones.';

  @override
  String get aboutDictionaryDrawerFilterButton => 'Botón de filtro';

  @override
  String get aboutDictionaryDrawerFilterButtonBody =>
      'Utilícelo para controlar qué tarjetas son visibles y qué partes o idiomas se muestran por tarjeta. Aquí también es donde se gestionan los mazos temáticos: incluye tus propias islas, sigue las públicas y comparte tus islas con otros.';

  @override
  String get aboutDictionaryDrawerModeButton => 'Botón de aprendizaje/prueba';

  @override
  String get aboutDictionaryDrawerModeButtonBody =>
      'Cambia la disposición de las caras de las cartas. En el modo de aprendizaje, el frente muestra el idioma que está aprendiendo con todos los detalles y la parte posterior muestra su idioma nativo con un desglose gramatical. En el modo de prueba, el frente muestra solo la frase nativa (como una tarjeta física) y la parte posterior revela la traducción completa, para que puedas realizar una autoprueba antes de voltear.';

  @override
  String get aboutDictionaryDrawerExportButton => 'Botón exportar';

  @override
  String get aboutDictionaryDrawerExportButtonBody =>
      'Le permite exportar las tarjetas visibles (de acuerdo con la configuración del filtro) a un PDF con estilo en formato A7, que es adecuado para imprimir en una baraja de tarjetas física.';

  @override
  String get aboutEffectiveLearningMethod => 'Método de aprendizaje efectivo';

  @override
  String get aboutEffectiveLearningMethodBody =>
      'Como se explica en la siguiente parte sobre la ciencia detrás de la adquisición del lenguaje, nuestros ejercicios están diseñados para ayudarlo a retener palabras y frases, con un enfoque en la pronunciación y la conexión personal. El cerebro humano es capaz de retener mucho y queremos aprovechar ese potencial.';

  @override
  String get aboutFunFactor => 'factor de diversión';

  @override
  String get aboutFunFactorBody =>
      'Usar tus propias imágenes y frases hace que el aprendizaje sea mucho más atractivo. Mucha gente tiene cientos de fotografías en sus teléfonos que rara vez ven la luz del día. Talivo les da un buen uso. Piense en ello como su propia baraja de tarjetas de memoria personales; un álbum de fotos que le ayudará a desarrollar vocabulario relevante.';

  @override
  String get aboutGuideDrawerDescription =>
      'Curso es un recorrido MCER de artículos cortos sobre pronunciación, escritura, gramática, significado y uso. Termina un nivel para desbloquear el siguiente. Abre el catálogo cuando quieras para explorar por tema o MCER.';

  @override
  String get aboutHowItWorks => 'Cómo funciona';

  @override
  String get aboutHowItWorksBullets =>
      '• Las tarjetas recién aprendidas comienzan en el contenedor 1\n• Las tarjetas correctas pasan al siguiente contenedor\n• Las tarjetas incorrectas bajan 2 contenedores (o contenedor 1)\n• Al llegar al contenedor 8, la tarjeta se gradúa.\n• Las tarjetas en contenedores más altos se revisan con menos frecuencia';

  @override
  String get aboutIntroduction => 'Introducción';

  @override
  String get aboutIpaMoreInfo => 'Más información';

  @override
  String get aboutIpaTitle => 'Alfabeto Fonético Internacional (IPA)';

  @override
  String get aboutIpaWhatIs =>
      'El Alfabeto Fonético Internacional (IPA) es un sistema estandarizado de notación fonética: un símbolo por sonido distinto. Lo mantiene la Asociación Fonética Internacional y se utiliza en todo el mundo para transcribir los sonidos de cualquier idioma. Aprender IPA le brinda una forma precisa e inequívoca de leer y producir pronunciación.';

  @override
  String get aboutIpaWhyEssential =>
      'En la adquisición de idiomas, IPA es esencial porque le brinda un objetivo consistente para la pronunciación en todos los acentos e idiomas, cierra la brecha entre la ortografía y el sonido (especialmente en ortografías irregulares), apoya la autocorrección y la práctica auditiva, y se alinea con un enfoque que prioriza la pronunciación, como el que Talivo usa en cada tarjeta.';

  @override
  String get aboutLearnIntro =>
      'Aquí es donde aprendes tus cartas, con todo su vocabulario y características del lenguaje.\n\nLas lecciones y revisiones están diseñadas para que se familiarice con nuevas traducciones y las retenga en la memoria a largo plazo. Las tarjetas se colocan en contenedores, los llamados contenedores Leitner, y el objetivo es mover las tarjetas hacia arriba para \"graduarlas\".';

  @override
  String get aboutLeitnerDescription =>
      'El Sistema Leitner es un método de aprendizaje de repetición espaciada. Las tarjetas se organizan en contenedores según lo bien que las conozcas. Cuando responde correctamente, las tarjetas pasan a contenedores más altos con tiempos de revisión más largos. Cuando responde incorrectamente, las tarjetas se mueven a los contenedores inferiores para una revisión más frecuente.';

  @override
  String get aboutMissionIntro =>
      'Queremos ayudar a las personas a aprender un idioma de una manera divertida y eficaz. Así es como lo hacemos.';

  @override
  String get aboutPersonalConnection => 'Conexión personal';

  @override
  String get aboutPersonalConnectionBody =>
      'Crea tus propias tarjetas didácticas. A medida que utilizas tus propias fotos y subtítulos, construyes conexiones más fuertes y las conservas por más tiempo. Mientras que otras aplicaciones pueden mostrar sólo palabras, creemos que es vital enriquecerlas con imágenes, sonido y memoria. Además, el uso de frases en lugar de palabras introduce un contexto de la vida real y genera más conexiones.';

  @override
  String get aboutProfileDrawerDescription =>
      'Aquí es donde encontrará su perfil, tablas de clasificación y configuración de cuenta.';

  @override
  String get aboutPronunciationFirst => 'Pronunciación primero';

  @override
  String get aboutPronunciationFirstBody =>
      'Comprender el sistema de sonido de su idioma de destino es fundamental para hablar como un nativo. Es por eso que cada tarjeta viene con grabación de audio y símbolos de pronunciación IPA. También recomendamos encarecidamente utilizar el micrófono de su teclado para grabar sus entradas en los ejercicios de cloze libre.';

  @override
  String get aboutReasonOfExistence => 'razón de existencia';

  @override
  String get aboutReviewIntervalsBins =>
      'Intervalos de revisión (contenedores 1 a 15)';

  @override
  String get aboutScienceBehindLanguageAcquisition =>
      'La ciencia detrás de la adquisición del lenguaje';

  @override
  String get aboutScienceIntro =>
      'Talivo se basa en 4 principios que hacen que el aprendizaje de idiomas sea más efectivo.';

  @override
  String get aboutSpacedRepetition => 'Repetición espaciada';

  @override
  String get aboutSpacedRepetitionBody =>
      'Las revisiones se programan mediante el sistema Leitner para que veas las tarjetas cuando estés a punto de olvidarlas. Esto fortalece la retención a largo plazo sin perder tiempo en material que ya conoce. Complete ejercicios para subir tarjetas a los contenedores y graduarlas.';

  @override
  String get aboutStructure => 'Estructura';

  @override
  String get aboutPolicies => 'Políticas';

  @override
  String get aboutTalivo => 'Acerca de Talivo';

  @override
  String get aboutTimeUnitDay => 'día';

  @override
  String get aboutTimeUnitDays => 'días';

  @override
  String get aboutTimeUnitHour => 'hora';

  @override
  String get aboutTimeUnitHours => 'horas';

  @override
  String get aboutTimeUnitMonth => 'mes';

  @override
  String get aboutTimeUnitMonths => 'meses';

  @override
  String get aboutTimeUnitWeek => 'semana';

  @override
  String get aboutTimeUnitWeeks => 'semanas';

  @override
  String get aboutTopicIslandsScience => 'Mazos de temas';

  @override
  String get aboutTopicIslandsScienceBody =>
      'Cree pequeñas islas de vocabulario y frases sobre temas que le interesen: presentarse, interacciones laborales, interacciones de viajes, citas famosas o cualquier escenario que desee dominar. Cada conjunto de temas mantiene el lenguaje relacionado en un solo lugar para que puedas practicar en contexto.';

  @override
  String aboutVersionLabel(Object version) {
    return 'Versión $version';
  }

  @override
  String get aboutWelcomeSubtitle =>
      'Tu compañero de aprendizaje que aplica la ciencia detrás de la adquisición del lenguaje de una manera divertida, efectiva y personal.';

  @override
  String get aboutWelcomeToTalivo => 'Bienvenido a Talivo';

  @override
  String get aboutWhatIsLeitner => '¿Qué es el sistema Leitner?';

  @override
  String get authChooseUsername => 'Elige un nombre de usuario';

  @override
  String get authCreateAccountButton => 'Crear una cuenta';

  @override
  String get authCreateAnAccount => 'Crear una cuenta';

  @override
  String get authDebugQuickLogin => 'Depuración: inicio de sesión rápido';

  @override
  String get authEmailLabel => 'Correo electrónico';

  @override
  String get authEmailRequired => 'Se requiere correo electrónico';

  @override
  String get authEnterEmail => 'Introduce tu dirección de correo electrónico';

  @override
  String get authOrContinueWith => 'o continuar con';

  @override
  String get authPasswordCreateHint =>
      'Crear una contraseña (mínimo 6 caracteres)';

  @override
  String get authPasswordHint => 'Introduce tu contraseña';

  @override
  String get authPasswordLabel => 'Contraseña';

  @override
  String get authPasswordMin6Characters =>
      'La contraseña debe tener al menos 6 caracteres.';

  @override
  String get authPasswordsDoNotMatch => 'Las contraseñas no coinciden';

  @override
  String get authSelectLearningLanguage => 'Seleccionar idioma de aprendizaje';

  @override
  String get authSelectNativeAndLearningLanguage =>
      'Por favor seleccione el idioma nativo y de aprendizaje';

  @override
  String get authSelectNativeLanguage => 'Seleccione idioma nativo';

  @override
  String get authSignIn => 'Iniciar sesión';

  @override
  String get authSignUp => 'Inscribirse';

  @override
  String get authAccountNotFoundGoToSignUp =>
      'Este correo electrónico no está registrado. Vaya a la pestaña Registrarse para crear una cuenta.';

  @override
  String get authGoToSignUpButton => 'Ir a Registrarse';

  @override
  String get authEmailHint => 'Introduce tu correo electrónico';

  @override
  String get authForgotPassword => '¿Has olvidado tu contraseña?';

  @override
  String get authForgotPasswordDialogTitle => 'Restablecer contraseña';

  @override
  String get authForgotPasswordDialogMessage =>
      'Ingresa tu correo electrónico y te enviaremos un enlace para restablecer tu contraseña.';

  @override
  String get authSendResetLink => 'Enviar enlace de reinicio';

  @override
  String get authResetEmailSent =>
      'Revise su correo electrónico para obtener un enlace para restablecer su contraseña.';

  @override
  String get authValidEmail =>
      'Por favor introduce un correo electrónico válido';

  @override
  String get authWelcomeBack => 'Bienvenido de nuevo';

  @override
  String get authSessionExpired =>
      'La sesión expiró. Por favor inicia sesión nuevamente.';

  @override
  String get authDontHaveAccountHeadToSignUp =>
      '¿No tienes una cuenta? ¡Inscribirse!';

  @override
  String get authAlreadyHaveAccountHeadToSignIn =>
      '¿Ya tienes una cuenta? ¡Iniciar sesión!';

  @override
  String get authLanguageOnboardingTitle => 'Tus idiomas';

  @override
  String get authLanguageOnboardingNativeQuestion =>
      '¿Cuál es tu lengua materna?';

  @override
  String get authLanguageOnboardingLearningQuestion =>
      '¿Qué idioma quieres aprender?';

  @override
  String get commonCancelButton => 'Cancelar';

  @override
  String get commonCheckingQuota => 'Comprobando cuota...';

  @override
  String get commonClearTooltip => 'Claro';

  @override
  String get commonContinueButton => 'Continuar';

  @override
  String get commonCopiedToClipboard => 'Copiado';

  @override
  String get commonDeleteButton => 'Borrar';

  @override
  String get commonEditButton => 'Editar';

  @override
  String get commonManageButton => 'Gestionar';

  @override
  String commonMinutesShort(Object count) {
    return '$count min';
  }

  @override
  String get commonPleaseEnterTitle => 'Por favor introduce un título';

  @override
  String get commonRetry => 'Rever';

  @override
  String get commonSaveButton => 'Ahorrar';

  @override
  String get commonSummaryCreated => 'Creado';

  @override
  String get commonSummaryGraduated => 'Graduado';

  @override
  String get commonSummaryLearning => 'Aprendiendo';

  @override
  String get commonSummaryWords => 'Palabras';

  @override
  String get commonTips => 'Consejos';

  @override
  String get commonTutorialDone => 'Hecho';

  @override
  String get commonTutorialNext => 'Próximo';

  @override
  String get commonTutorialPrevious => 'Anterior';

  @override
  String get lemmaActionGrammarLabel => 'Microartículos';

  @override
  String get grammarBreakdownTitle => 'Desglose gramatical';

  @override
  String get grammarBreakdownTooltip => 'Desglose gramatical';

  @override
  String get grammarBreakdownSignInRequired =>
      'Inicia sesión para ver el desglose de las funciones de idioma';

  @override
  String get grammarBreakdownLoadError =>
      'No se pudo cargar el desglose de funciones de idioma';

  @override
  String get grammarBreakdownPhraseLanguageMismatch =>
      'Agregue una traducción en su idioma de aprendizaje para que las explicaciones permanezcan en su idioma nativo.';

  @override
  String get grammarBreakdownDailyLimitReached =>
      'Límite diario alcanzado. Se reinicia a medianoche en su zona horaria.';

  @override
  String get grammarBreakdownAdminRegenerateSheetTitle => 'regenerar averia';

  @override
  String get grammarBreakdownAdminRegenerateSheetBody =>
      'Obtiene un nuevo desglose del servidor. Las cuentas de administrador no están limitadas por la cuota diaria.';

  @override
  String get grammarBreakdownAdminRegenerateButton => 'Regenerado';

  @override
  String get lemmaRegenerateQuotaExceeded =>
      'No quedan tarjetas hoy. Inténtalo de nuevo mañana.';

  @override
  String lemmaRegenerateError(Object error) {
    return 'No se pudo regenerar la tarjeta: $error';
  }

  @override
  String get createAdvancedLabel => 'Avanzado';

  @override
  String get createAttributionHint => 'p.ej. crédito del autor o de la foto';

  @override
  String get createAttributionLabel => 'Fuente';

  @override
  String get createContextTooltip =>
      'Proporcione algo de contexto para hacer traducciones más precisas. Esto puede incluir género, formalidad, registro, etc.';

  @override
  String get createSourceTooltip =>
      'Proporcione una fuente cuando corresponda, como un autor. Esto se verá en la tarjeta y es sólo decorativo.';

  @override
  String get createCaptionHint => 'Entra en cualquier idioma';

  @override
  String get createCaptionLabel => 'Palabra u oración';

  @override
  String get createConceptPhraseTooltip =>
      'Proporcione una palabra u oración para hacer una tarjeta. Esto puede estar en cualquier idioma y se traducirá a su idioma de aprendizaje.';

  @override
  String get createCaptionRequired => 'Por favor introduce un título';

  @override
  String get createLoggedOutCaption => 'Inicia sesión para crear tus tarjetas';

  @override
  String get createLoggedOutCaptionPlaceholder => 'Crea tus propias tarjetas';

  @override
  String get createCardButton => 'Crear tarjeta';

  @override
  String get createCardTitle => 'crear tarjetas';

  @override
  String get createCardsButton => 'Crear tarjetas';

  @override
  String get createDrawerIncompleteSlot =>
      '1 tarjeta necesita una imagen y/o título.';

  @override
  String createDrawerIncompleteSlots(Object count) {
    return 'Las tarjetas $count necesitan una imagen y/o título.';
  }

  @override
  String get createGenerateCaptions => 'Generar subtítulos';

  @override
  String get createGenerateButtonLabel => 'Generar';

  @override
  String get createGenerateCaptionsNoImages =>
      'No hay imágenes sin título para generar.';

  @override
  String get createGenerateCaptionDialogTitle => 'Generar título';

  @override
  String get createGenerateCaptionThisImageOnly => 'Sólo esta imagen';

  @override
  String get createGenerateCaptionAllWithoutCaption =>
      'Todas las imágenes sin título';

  @override
  String get createGenerateCaptionAddImageFirst => 'Agrega una imagen primero.';

  @override
  String get createMaxCardsPerBatchHint =>
      'Sólo puedes crear 20 tarjetas a la vez.';

  @override
  String get createConceptDeleteMessage =>
      '¿Estás seguro de que deseas eliminar esta tarjeta? Esto eliminará todo el proceso de aprendizaje relacionado.';

  @override
  String get createConceptDeleteTitle => 'Eliminar tarjeta';

  @override
  String get createConceptDeletedSuccessfully => 'Concepto eliminado con éxito';

  @override
  String get createCreateButton => 'Crear';

  @override
  String get createCreateTopicIslandTitle => 'Crear plataforma de temas';

  @override
  String get createNewDeck => 'Nuevo mazo';

  @override
  String get createAddOwnTopicDeckSubtitle =>
      'Crea tu propia plataforma temática';

  @override
  String get createAddCommunityDeckSubtitle =>
      'Agregar una plataforma comunitaria existente';

  @override
  String createTopicIslandsLimitReached(int limit) {
    return 'Como usuario gratuito, alcanzaste el máximo de posesión de mazos de temas $limit. Obtenga premium para mazos de temas ilimitados.';
  }

  @override
  String get createDescriptionHint =>
      'Opcional: género, formalidad, registro, etc.';

  @override
  String get createDescriptionLabel => 'Contexto';

  @override
  String get createEditConceptCaptionHint => 'Introduzca la frase conceptual';

  @override
  String get createEditConceptDescriptionHint =>
      'Género, formalidad, registro, etc.';

  @override
  String get createEditConceptTitle => 'Editar tarjeta';

  @override
  String get createEditQuotaExceededMessage =>
      'No te quedan cartas hoy. Cambiar la frase generaría una nueva tarjeta pero se alcanzó su límite diario. Inténtalo de nuevo mañana.';

  @override
  String createEditQuotaInfoNoLimit(Object remaining) {
    return 'Continuar con esta edición generará una nueva tarjeta y usará 1 de su límite diario. Te queda $remaining hoy.';
  }

  @override
  String createEditQuotaInfoWithLimit(Object remaining, Object limit) {
    return 'Continuar con esta edición generará una nueva tarjeta y usará 1 de su límite diario. Te quedan $remaining de $limit hoy.';
  }

  @override
  String get createFailedToCreateConcept => 'No se pudo crear el concepto';

  @override
  String createFailedToDeleteConcept(Object error) {
    return 'No se pudo eliminar el concepto: $error';
  }

  @override
  String get createHowToCreateCard => 'Cómo crear una tarjeta';

  @override
  String get createImagePickError => 'Error al seleccionar/cargar la imagen';

  @override
  String get createImageUploadFailed => 'No se pudo cargar la imagen';

  @override
  String get createImageUploadSuccess => 'Imagen cargada exitosamente';

  @override
  String get createScreenDescription =>
      'Genera nuevas flashcards creando conceptos con frases en cada idioma. Agregue imágenes y audio para mejorar su experiencia de aprendizaje.';

  @override
  String get createScreenTitle => 'Crear tarjetas didácticas';

  @override
  String get createSetPhotoDateAndTime => 'Establecer fecha y hora de la foto';

  @override
  String get createTutorialButton =>
      'Toque aquí para crear su tarjeta. Estará disponible en el diccionario pronto.';

  @override
  String get createTutorialCaption =>
      'Ingrese o genere un título en cualquier idioma. Esto se traducirá para hacer una tarjeta.';

  @override
  String get createTutorialImage =>
      'Toque la vista previa de la imagen para seleccionar hasta 20 imágenes de su galería.';

  @override
  String get createTutorialIntro =>
      'crear una tarjeta\n\nAquí es donde creas nuevas tarjetas. Agregue cualquier cantidad de imágenes, escriba o genere subtítulos en cualquier idioma y, opcionalmente, asigne conjuntos de temas.\n\nSu tarjeta se generará con traducciones, símbolos IPA, descripciones y audio. Una vez que estén listos, se mostrarán en su diccionario.';

  @override
  String get createTutorialTopics =>
      'Opcionalmente, cree mazos de temas para categorizar sus tarjetas.';

  @override
  String get dictionaryCardShowMore => 'Mostrar más';

  @override
  String get dictionaryCardShowLess => 'Mostrar menos';

  @override
  String get dictionaryCardsFabLearningMode => 'Aprendiendo';

  @override
  String get dictionaryCardsFabTestingMode => 'Pruebas';

  @override
  String get dictionaryConceptPlural => 'conceptos';

  @override
  String get dictionaryConceptSingular => 'concepto';

  @override
  String get dictionaryExportBackLabel => 'Atrás:';

  @override
  String get dictionaryExportButton => 'Exportar';

  @override
  String get dictionaryExportDescription =>
      'Los conceptos que coincidan con sus filtros actuales se exportarán como tarjetas A7.';

  @override
  String dictionaryExportError(Object error) {
    return 'Error: $error';
  }

  @override
  String get dictionaryExportFlashcardsTitle => 'Exportar Tarjetas';

  @override
  String get dictionaryExportFrontLabel => 'Frente:';

  @override
  String get dictionaryExportWhatWillBeExported => '¿Qué se exportará?';

  @override
  String get dictionaryExportPreparingHint =>
      'Se prepara la exportación. Se le notificará cuando esté disponible. Puedes cerrar este cajón.';

  @override
  String dictionaryExportWeeklyLimitReached(int limit) {
    return 'Como usuario gratuito, puedes exportar hasta $limit por semana. Obtenga premium para exportaciones ilimitadas y diseño de tarjetas personalizadas.';
  }

  @override
  String get dictionaryExportArrangeForA4 => 'Organizar la impresión A4';

  @override
  String get dictionaryExportArrangeForA4Description =>
      '8 tarjetas A7 por hoja A4 (4×2, horizontal), con el reverso al revés, alineadas para impresión a doble cara.';

  @override
  String get dictionaryExportAddTitleCard => 'Agregar tarjeta de título';

  @override
  String get dictionaryExportAddTitleCardDescription =>
      'La primera tarjeta es una portada con una cuadrícula de imágenes de tarjetas.';

  @override
  String get dictionaryExportAddTitleCardNeedSix =>
      'Necesita al menos 6 tarjetas';

  @override
  String get dictionaryFailedToExportFlashcards =>
      'No se pudieron exportar tarjetas didácticas';

  @override
  String get dictionaryFilteredLabel => 'filtrado';

  @override
  String get dictionaryLongPressEditDisabled =>
      'Solo puedes editar tarjetas que hayas creado o tarjetas de temas compartidos contigo como copropietario.';

  @override
  String get dictionaryLongPressLearnSetLanguage =>
      'Configure su idioma de aprendizaje en Perfil para aprender esta tarjeta.';

  @override
  String get dictionaryLongPressLearnNoLemma =>
      'Primero agregue una traducción en su idioma de aprendizaje.';

  @override
  String get dictionaryLogInToBrowseCards =>
      'Inicia sesión para explorar tus tarjetas';

  @override
  String get dictionaryFlashcardsExportedSuccessfully =>
      'Tarjetas didácticas exportadas correctamente';

  @override
  String get dictionaryGeneratingLemmas => 'Tarjeta generadora';

  @override
  String get dictionaryCardContentPending => 'Traducción pendiente';

  @override
  String get dictionaryHowToUseDictionary => 'Cómo utilizar el diccionario';

  @override
  String get dictionaryNoConceptsToExport =>
      'No se encontraron conceptos para exportar con los filtros actuales';

  @override
  String get dictionaryScreenDescription =>
      'Explora y gestiona tu vocabulario. Busque, filtre y organice sus tarjetas didácticas por tema, idioma y más.';

  @override
  String get dictionarySetNativeAndLearningLanguageToExport =>
      'Habilite al menos dos idiomas en la configuración de visibilidad del filtro para exportar.';

  @override
  String get dictionaryTutorialFilter =>
      'Filtre qué tarjetas se muestran por tema, estado de aprendizaje y búsqueda.';

  @override
  String get dictionaryTutorialCard =>
      'Esta tarjeta es un ejemplo. Tócala para darle la vuelta, o mantén pulsado para más acciones.';

  @override
  String get dictionaryTutorialLearnTest =>
      'Cambia entre Aprendiendo y Pruebas. En pruebas se oculta la respuesta para que puedas autoevaluarte.';

  @override
  String get dictionaryTutorialCreate =>
      'Crea nuevas tarjetas a partir de una foto o texto.';

  @override
  String get dictionaryTutorialGenerated =>
      'Esta es la parte generada: la traducción, los símbolos de pronunciación IPA y una descripción, de forma predeterminada tanto en su idioma nativo como en el de aprendizaje.';

  @override
  String get dictionaryTutorialImageCaption =>
      'Esta es la imagen y el título que usted (u otra persona) proporcionó.';

  @override
  String get dictionaryTutorialIntro =>
      'Diccionario\n\nEste es tu Diccionario: todas las cartas que estás aprendiendo en un solo lugar.\n\nExplore y busque sus tarjetas, filtre por tema o estado y genere o exporte contenido.';

  @override
  String get dictionaryVisibilityLabel => 'Visibilidad';

  @override
  String get dictionaryVisibilitySortLabel => 'CLASIFICAR';

  @override
  String get dictionarySortRandom => 'Aleatorio';

  @override
  String get dictionarySortAlphabetical => 'Esparto';

  @override
  String get dictionarySortRecent => 'Reciente';

  @override
  String get dictionarySortOldest => 'más antiguo';

  @override
  String get filterAllOff => 'Todo apagado';

  @override
  String get filterAllOn => 'Todo encendido';

  @override
  String get filterCardFiltersTitle => 'Filtros de tarjetas';

  @override
  String get filterFiltersTitle => 'Filtros';

  @override
  String filterSheetCountPair(int filtered, int total) {
    return '$filtered de $total';
  }

  @override
  String get filterNoTopicsAvailable => 'No hay temas disponibles';

  @override
  String get filterNoTopicChip => 'Sin tema';

  @override
  String get filterNoTopicDescription =>
      'Cartas que no pertenecen a ningún mazo temático.';

  @override
  String get filterSearchHint => 'Buscar...';

  @override
  String get filterStatusDue => 'Pendiente';

  @override
  String get filterStatusGraduated => 'Graduado';

  @override
  String get filterStatusLearning => 'Aprendiendo';

  @override
  String get filterStatusNew => 'Nuevo';

  @override
  String get filterStatusSectionLabel => 'ESTADO';

  @override
  String get filterTypeSectionLabel => 'TIPO';

  @override
  String get filterTypeWords => 'Palabras';

  @override
  String get filterTypeSentences => 'Oraciones';

  @override
  String get langAr => 'Árabe (árabe estándar moderno)';

  @override
  String get langEg => 'Árabe (egipcio)';

  @override
  String get langPd => 'Árabe (palestino)';

  @override
  String get langSh => 'Árabe (levantino)';

  @override
  String get langMa => 'Árabe (magrebí)';

  @override
  String get langAe => 'Árabe (del Golfo)';

  @override
  String get langDe => 'Alemán';

  @override
  String get langEs => 'Español (España)';

  @override
  String get langXl => 'Español (Latinoamérica)';

  @override
  String get langFr => 'Francés';

  @override
  String get langIt => 'Italiano';

  @override
  String get langJa => 'Japonés';

  @override
  String get langPt => 'Portugués (Portugal)';

  @override
  String get langBr => 'Portugués (Brasil)';

  @override
  String get langJv => 'Javanés';

  @override
  String get langMn => 'Mongol';

  @override
  String get langSr => 'Serbio';

  @override
  String get langBs => 'Bosnio';

  @override
  String get langGa => 'Irlandés (gaélico)';

  @override
  String get langTr => 'Turco';

  @override
  String get langHi => 'Hindi';

  @override
  String get langNo => 'Noruego';

  @override
  String get langSv => 'Sueco';

  @override
  String get langFi => 'Finlandés';

  @override
  String get langIs => 'Islandés';

  @override
  String get langZh => 'Chino mandarín';

  @override
  String get langTh => 'Tailandés';

  @override
  String get langDa => 'Danés';

  @override
  String get langEl => 'Griego';

  @override
  String get langPl => 'Polaco';

  @override
  String get langUk => 'Ucraniano';

  @override
  String get langRu => 'Ruso';

  @override
  String get langHe => 'Hebreo';

  @override
  String get langRo => 'Rumano';

  @override
  String get langEv => 'Élfico (sindarin)';

  @override
  String get langEo => 'Esperanto';

  @override
  String get langEe => 'Estonio';

  @override
  String get langLv => 'Letón';

  @override
  String get langBn => 'Bengalí';

  @override
  String get langCa => 'Catalán';

  @override
  String get langCs => 'Checo';

  @override
  String get langFa => 'Persa';

  @override
  String get langGu => 'Guyaratí';

  @override
  String get langHu => 'Húngaro';

  @override
  String get langHk => 'Cantonés';

  @override
  String get langId => 'Indonesio';

  @override
  String get langKo => 'Coreano';

  @override
  String get langMr => 'Maratí';

  @override
  String get langMs => 'Malayo';

  @override
  String get langSw => 'Suajili';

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
  String get langWu => 'Wu (shanghaiés)';

  @override
  String get langPa => 'Punyabí';

  @override
  String get langMy => 'Birmano';

  @override
  String get langKm => 'Jemer';

  @override
  String get langNe => 'Nepalí';

  @override
  String get langAf => 'Afrikáans';

  @override
  String get langSi => 'Cingalés';

  @override
  String get langHr => 'Croata';

  @override
  String get langBg => 'Búlgaro';

  @override
  String get langSk => 'Eslovaco';

  @override
  String get langSl => 'Esloveno';

  @override
  String get langSq => 'Albanés';

  @override
  String get langAm => 'Amárico';

  @override
  String get langHa => 'Hausa';

  @override
  String get langYo => 'Yoruba';

  @override
  String get langIg => 'Igbo';

  @override
  String get langOm => 'Oromo';

  @override
  String get langSo => 'Somalí';

  @override
  String get langMg => 'Malgache';

  @override
  String get langZu => 'Zulú';

  @override
  String get langXh => 'Xhosa';

  @override
  String get langTi => 'Tigriña';

  @override
  String get langKn => 'Canarés';

  @override
  String get langMl => 'Malayalam';

  @override
  String get langOr => 'Odia';

  @override
  String get langLo => 'Lao';

  @override
  String get langPs => 'Pastún';

  @override
  String get langSd => 'Sindhi';

  @override
  String get langKk => 'Kazajo';

  @override
  String get langUz => 'Uzbeko';

  @override
  String get langAz => 'Azerbaiyano';

  @override
  String get langKu => 'Kurdo';

  @override
  String get langMk => 'Macedonio';

  @override
  String get langBe => 'Bielorruso';

  @override
  String get langMt => 'Maltés';

  @override
  String get langGd => 'Gaélico escocés';

  @override
  String get langCy => 'Galés';

  @override
  String get langHy => 'Armenio';

  @override
  String get langKa => 'Georgiano';

  @override
  String get langEu => 'Vasco';

  @override
  String get langTg => 'Tayiko';

  @override
  String get langKy => 'Kirguís';

  @override
  String get langTk => 'Turcomano';

  @override
  String get langBo => 'Tibetano';

  @override
  String get langIa => 'Interlingua';

  @override
  String get langLa => 'Latín';

  @override
  String get langUs => 'Inglés (americano)';

  @override
  String get langNd => 'Neerlandés (Países Bajos)';

  @override
  String get langSa => 'Sánscrito';

  @override
  String get langAg => 'Griego antiguo';

  @override
  String get langOn => 'Nórdico antiguo';

  @override
  String get langMi => 'Maorí';

  @override
  String get langDt => 'Dothraki';

  @override
  String get langHv => 'Alto valyrio';

  @override
  String get langPi => 'Pali';

  @override
  String get langOe => 'Inglés antiguo';

  @override
  String get langWy => 'Chino clásico';

  @override
  String get langBh => 'Hebreo bíblico';

  @override
  String get langCu => 'Eslavo eclesiástico antiguo';

  @override
  String get langSectionLearning => 'Tu idioma de aprendizaje';

  @override
  String get langSectionLearningPlural => 'Tus idiomas de aprendizaje';

  @override
  String get langSectionLiving => 'Idiomas vivos';

  @override
  String get langSectionAncient => 'Idiomas antiguos';

  @override
  String get langSectionFantasy => 'Idiomas de fantasía';

  @override
  String get leaderboardCountLabelCards => 'tarjetas';

  @override
  String get leaderboardCountLabelWords => 'palabras';

  @override
  String get leaderboardErrorLoadingLeaderboards =>
      'Error al cargar tablas de clasificación';

  @override
  String get leaderboardFilterAllLanguages => 'Todos los idiomas';

  @override
  String get leaderboardFilterTooltip => 'Filtrar';

  @override
  String get leaderboardLanguageLearnersTitle => 'Estudiantes de idiomas';

  @override
  String get leaderboardLeaderboardCreated => 'Creado';

  @override
  String get leaderboardLeaderboardGraduated => 'Graduado';

  @override
  String get leaderboardLeaderboardLearning => 'Aprendiendo';

  @override
  String get leaderboardLeaderboardLoadFailed =>
      'No se pudo cargar la tabla de clasificación';

  @override
  String get leaderboardPleaseLogInToViewProfiles =>
      'Por favor inicie sesión para ver perfiles de usuario';

  @override
  String get leaderboardTimeFrameThisYear => 'Año';

  @override
  String get leaderboardTimeFrameThisMonth => 'Mes';

  @override
  String get leaderboardTimeFrameThisWeek => 'Semana';

  @override
  String get leaderboardNext => 'Próximo';

  @override
  String get leaderboardPrevious => 'Anterior';

  @override
  String get leaderboardUnknownError => 'Error desconocido';

  @override
  String get leaderboardPremiumTrophiesMessage =>
      'Cualquiera puede competir en las tablas de clasificación. Los trofeos de los usuarios Premium se muestran en la página de perfil.';

  @override
  String get learnDueForReview => 'Pendiente';

  @override
  String get learnBinWithNewCards => 'Nuevas cartas';

  @override
  String get learnBinDrawerEmptyTitle => 'No hay tarjetas en esta papelera';

  @override
  String get learnBinDrawerEmptyHint =>
      'Revise las tarjetas del contenedor anterior para verlas aquí.';

  @override
  String learnReviewInTime(Object time) {
    return 'Hora de revisión: $time';
  }

  @override
  String get learnGraduatedCards => 'Graduado';

  @override
  String get learnHowToUseLearn => 'Cómo utilizar la pantalla Aprender';

  @override
  String get learnLearningCards => 'Aprendiendo';

  @override
  String get learnNewCards => 'Nuevo';

  @override
  String get learnCardsPerBinTitle => 'Tarjeta y contenedores';

  @override
  String get learnScreenDescription =>
      'Practica tus flashcards usando repeticiones espaciadas. Comience una lección para revisar tarjetas nuevas o reforzar lo que ya ha aprendido.';

  @override
  String get guideScreenDescription =>
      'Artículos breves sobre sonidos, escritura, gramática, significado y uso del idioma.';

  @override
  String get courseScreenDescription =>
      'Sigue el recorrido MCER y lee los artículos paso a paso. Abre el catálogo cuando quieras para explorar libremente.';

  @override
  String get courseOpenCatalog => 'Catálogo';

  @override
  String get courseCatalogUpdateTooltip => 'Actualizar catálogo del curso';

  @override
  String get courseCatalogUpdateTitle => '¿Actualizar el catálogo del curso?';

  @override
  String get courseCatalogUpdateMessage =>
      'Hay un catálogo más reciente. Tus favoritos y el progreso de lectura se conservarán.';

  @override
  String get courseCatalogUpdateConfirm => 'Actualizar';

  @override
  String get courseContinue => 'Continuar';

  @override
  String get courseCategoryBasics => 'Básico';

  @override
  String get courseCategoryLetters => 'Letras';

  @override
  String get courseCategorySounds => 'Sonidos';

  @override
  String get courseCategoryWords => 'Palabras';

  @override
  String get courseCategorySentences => 'Oraciones';

  @override
  String get courseCategoryMeaning => 'Significado';

  @override
  String get courseCategoryContext => 'Contexto';

  @override
  String get courseCategoryConversations => 'Conversación';

  @override
  String get courseCategoryPractice => 'Práctica';

  @override
  String get coursePracticeEmpty => 'Aún no hay preguntas para esta práctica.';

  @override
  String get courseNextLesson => 'Siguiente lección';

  @override
  String get coursePracticeSmallPrint => 'Repasa todo hasta ahora';

  @override
  String get coursePracticeStart => 'Empezar práctica';

  @override
  String get courseContinueLesson => 'Continuar lección';

  @override
  String get coursePracticeWhatYouKnow => 'Practica lo que sabes';

  @override
  String coursePracticeReadyCount(int count) {
    return '$count lecciones hechas listas para practicar';
  }

  @override
  String get courseFullCatalogTitle => 'Catálogo completo';

  @override
  String get courseFullCatalogSubtitle => 'Explora todas las lecciones';

  @override
  String courseFavoritesSavedCount(int count) {
    return '$count guardadas';
  }

  @override
  String get coursePathTitle => 'Recorrido del curso';

  @override
  String courseLessonBadge(String cefr, int number) {
    return '$cefr · LECCIÓN $number';
  }

  @override
  String coursePracticeBadge(String cefr) {
    return '$cefr · PRÁCTICA';
  }

  @override
  String courseLevelProgressLabel(String cefr) {
    return 'Progreso de $cefr';
  }

  @override
  String courseLessonMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get courseCompleteTitle => 'Curso completado';

  @override
  String get courseCompleteSubtitle => 'Has terminado todas las lecciones';

  @override
  String get courseHowToUseCourse => 'Cómo usar la pantalla Curso';

  @override
  String get courseTutorialIntro =>
      'Este es tu curso. Sigue el recorrido MCER lección a lección y luego practica lo que ya sabes.';

  @override
  String get courseTutorialNextStep =>
      'Aquí está tu siguiente lección. Continuar retoma exactamente donde lo dejaste en el recorrido.';

  @override
  String get courseTutorialPractice =>
      'Practica lo que ya estudiaste. Filtra qué lecciones incluir y empieza un repaso mixto.';

  @override
  String get courseTutorialCatalog =>
      'Abre el catálogo completo para explorar todas las lecciones libremente, sin seguir el recorrido.';

  @override
  String get courseTutorialFavorites =>
      'Favoritos guarda las lecciones que marcaste, para reabrirlas cuando quieras.';

  @override
  String get courseTutorialPath =>
      'El recorrido del curso muestra cada nivel MCER. Completa lecciones y prácticas para desbloquear el siguiente nivel.';

  @override
  String coursePracticeArticleCount(int count) {
    return '$count lecciones';
  }

  @override
  String get coursePracticeFilterTitle => 'Filtro de práctica';

  @override
  String get coursePracticeFilterTooltip => 'Filtrar lecciones de práctica';

  @override
  String get coursePracticeFilterCefr => 'Nivel';

  @override
  String get coursePracticeFilterFavorites => 'Favoritos';

  @override
  String get coursePracticeFilterFavoritesHint =>
      'Seleccionar solo las lecciones favoritas';

  @override
  String get coursePracticeFilterSelectAll => 'Seleccionar todo';

  @override
  String get coursePracticeFilterDeselectAll => 'Deseleccionar todo';

  @override
  String coursePracticeFilterSelectedCount(int count) {
    return '$count seleccionados';
  }

  @override
  String get coursePracticeFilterArticles => 'Lecciones hechas';

  @override
  String get coursePracticeFilterEmpty => 'No hay lecciones coincidentes';

  @override
  String get courseLocked => 'Bloqueado';

  @override
  String courseLevelProgress(int read, int total) {
    return '$read/$total';
  }

  @override
  String get guideCatalogEmpty => 'Aún no hay artículos para este idioma.';

  @override
  String get guideCatalogLoadError => 'No se pudieron cargar los artículos.';

  @override
  String get guidePersonalSectionTitle => 'Personal';

  @override
  String get guideCatalogSectionTitle => 'Catálogo';

  @override
  String get guideHowToUseGuide => 'Cómo usar la Guía';

  @override
  String get guideTutorialIntro =>
      'Esta es tu guía del idioma. Lee artículos cortos sobre sonidos, escritura, gramática, significado y uso.';

  @override
  String get guideTutorialPersonal =>
      'Seguir aprendiendo abre tu próximo artículo. Favoritos guarda los artículos que marcaste.';

  @override
  String get guideTutorialCatalog =>
      'Explora el catálogo por tema o nivel MCER. Toca una tarjeta para leer sus artículos.';

  @override
  String get learnStartLesson => 'Tarjetas de aprendizaje';

  @override
  String get learnStartNewCards => 'Aprender';

  @override
  String get learnStartPracticeLearnedCards => 'Practicar';

  @override
  String get learnStartReviewDueCards => 'Repasar';

  @override
  String learnStartNewCardsSmallPrint(int count) {
    return '$count tarjetas nuevas';
  }

  @override
  String get learnStartPracticeLearnedCardsSmallPrint => 'Práctica libre';

  @override
  String get learnStartReviewDueCardsSmallPrint => 'Prueba de retención';

  @override
  String get learnStartCreateCardsSmallPrint => 'Tarjetas personalizadas';

  @override
  String learnHubReviewTitle(int count) {
    return 'Repasar $count tarjetas';
  }

  @override
  String get learnHubReviewDueToday => 'Para hoy';

  @override
  String learnHubReviewAboutMinutes(int minutes) {
    return 'unos $minutes min';
  }

  @override
  String get learnHubStartReview => 'Empezar repaso';

  @override
  String get learnHubStartLearn => 'Empezar a aprender';

  @override
  String get learnHubNothingDue => 'Nada pendiente';

  @override
  String learnHubLearnNewTitle(int count) {
    return 'Aprender $count nuevas';
  }

  @override
  String learnHubLearnNewAvailable(int count) {
    return '$count disponibles';
  }

  @override
  String get learnHubPracticeChooseAny => 'Elige cualquier tarjeta';

  @override
  String get learnHubLearningBins => 'Contenedores de aprendizaje';

  @override
  String get learnBinGroupNew => 'Nuevo';

  @override
  String get learnBinGroupLearning => 'Aprendiendo';

  @override
  String get learnBinGroupFamiliar => 'Familiar';

  @override
  String get learnBinGroupStrong => 'Fuerte';

  @override
  String get learnBinGroupMastered => 'Dominado';

  @override
  String get learnFinishLesson => 'terminar la lección';

  @override
  String get learnSwipeForgot => 'Me olvidé';

  @override
  String get learnSwipeKnow => 'Sé';

  @override
  String get learnReportPerfectLessonMessage =>
      'Lección perfecta. Completaste cada tarjeta sin pistas ni errores.';

  @override
  String get learnTotalLabel => 'Total';

  @override
  String get learnTutorialBins =>
      'Estos son tus contenedores Leitner. Sus tarjetas comienzan en el nuevo contenedor y avanzan gradualmente a medida que las aprende. Cada contenedor tiene un tiempo de revisión más largo. ¡Llega al contenedor 8 para obtener una tarjeta para graduarla!';

  @override
  String get learnTutorialCounters =>
      'Esto le brinda una descripción general de cuántas tarjetas son nuevas, cuántas está aprendiendo, cuántas se graduó y cuántas deben revisarse.';

  @override
  String get learnTutorialIntro =>
      'Este es tu centro de aprendizaje. Aprenda sus cartas y muévalas a sus contenedores Leitner haciendo ejercicios.';

  @override
  String get learnTutorialLearnBinButton =>
      'Aprenda 4 tarjetas nuevas en una lección personalizada que maximiza la retención.';

  @override
  String get learnTutorialPracticeButton =>
      'Practica libremente tus cartas aprendidas, sin realizar un seguimiento de los resultados.';

  @override
  String get learnTutorialDueButton =>
      'Pruebe su retención revisando las tarjetas de vencimiento en intervalos de tiempo específicos. Las revisiones posteriores mueven sus tarjetas a los siguientes contenedores.';

  @override
  String get learnTutorialFilterButton =>
      'Filtra tus lecciones para centrar el aprendizaje en tarjetas o temas específicos.';

  @override
  String get learnLogInToSeeProgress =>
      'Inicia sesión para comenzar tu aprendizaje';

  @override
  String learnClozeFreeInputHintFullSentence(String language) {
    return 'Escribe la oración completa en $language';
  }

  @override
  String learnClozeFreeInputHintScript(String script) {
    return 'Escriba $script';
  }

  @override
  String get navCreate => 'Crear';

  @override
  String get navCards => 'Tarjetas';

  @override
  String get cardsAllDecks => 'Todas';

  @override
  String get cardsMyCards => 'Mis tarjetas';

  @override
  String get cardsMyCardsSubtitle => 'Explora, filtra y exporta tus tarjetas';

  @override
  String cardsMyCardsCount(int count) {
    return '$count tarjetas';
  }

  @override
  String get cardsShowCards => 'Mostrar tarjetas';

  @override
  String get cardsGreetingMorning => 'Buenos días';

  @override
  String get cardsGreetingAfternoon => 'Buenas tardes';

  @override
  String get cardsGreetingEvening => 'Buenas noches';

  @override
  String cardsHubIntro(String language) {
    return 'Construye tu vocabulario de $language';
  }

  @override
  String get cardsHubIntroGeneric => 'Construye tu vocabulario';

  @override
  String courseHubIntro(String language) {
    return 'Aprende los fundamentos de $language necesarios para la fluidez';
  }

  @override
  String get courseHubIntroGeneric =>
      'Aprende los fundamentos necesarios para la fluidez';

  @override
  String talksHubIntro(String language) {
    return 'Practica tus habilidades de conversación en $language';
  }

  @override
  String get talksHubIntroGeneric => 'Practica tus habilidades de conversación';

  @override
  String get cardsScreenDescription =>
      'Explore y administre sus tarjetas didácticas, filtre y exporte, y organice conjuntos de temas para su aprendizaje.';

  @override
  String get navDictionary => 'Diccionario';

  @override
  String get navLearn => 'Aprender';

  @override
  String get navGuide => 'Guía';

  @override
  String get navCourse => 'Curso';

  @override
  String get navChat => 'Charlas';

  @override
  String get chatStartPrompt => 'Empieza una conversación';

  @override
  String get chatLevelHint => 'A1 es muy fácil. C2 es fluido.';

  @override
  String get chatOpenerAgent => 'Que la IA elija un tema';

  @override
  String get chatSpeak => 'Hablar';

  @override
  String get chatWrite => 'Escribir';

  @override
  String get chatWriteHint => 'Escribe un mensaje';

  @override
  String get chatRecording => 'Grabando…';

  @override
  String get chatHistory => 'Historial de chat';

  @override
  String get chatNewConversation => 'Nueva conversación';

  @override
  String get chatNoConversations => 'Aún no hay conversaciones';

  @override
  String get chatUntitled => 'Conversación';

  @override
  String get chatPickLanguage => 'Elige un idioma para chatear.';

  @override
  String get chatMicUnavailable =>
      'La voz no está disponible aquí. Usa Escribir.';

  @override
  String get chatMicDenied => 'Se necesita el micrófono para hablar.';

  @override
  String get chatNothingRecorded => 'Nada grabado';

  @override
  String get talksTabForYou => 'Para ti';

  @override
  String get talksTabExplore => 'Explorar';

  @override
  String get talksTabHistory => 'Historial';

  @override
  String get talksFreeTalkTitle => '¿De qué quieres hablar?';

  @override
  String talksSpeakFreely(String language) {
    return 'Habla con libertad en $language.';
  }

  @override
  String get talksSpeakFreelyGeneric => 'Habla con libertad.';

  @override
  String get talksTopicHint => 'Escribe un tema o empieza a hablar...';

  @override
  String get talksSurpriseMe => 'Sorpréndeme';

  @override
  String get talksRecommended => 'Recomendado';

  @override
  String get talksSeeAll => 'Ver todo';

  @override
  String get talksArticlesYouRead => 'Artículos que leíste';

  @override
  String get talksLetAiPick => 'Que la IA elija';

  @override
  String get talksArticlesEmpty =>
      'Lee una lección en Curso y habla de ella aquí.';

  @override
  String get talksContinue => 'Continuar';

  @override
  String get talksLastChat => 'Último chat';

  @override
  String get talksHistorySubtitle => 'Conversaciones anteriores';

  @override
  String get talksHowToUseTalks => 'Cómo usar la pantalla Talks';

  @override
  String get talksTutorialIntro =>
      'Talks\n\nPractica conversaciones reales en tu idioma de aprendizaje. Empieza libremente, continúa un chat reciente, elige un juego de roles o habla de una lección que leíste.';

  @override
  String get talksTutorialFreeTalk =>
      'Escribe un tema o habla al micro para empezar libremente. Sorpréndeme elige un tema por ti.';

  @override
  String get talksTutorialContinue =>
      'Vuelve a tu último chat, o abre Historial para ver conversaciones anteriores con nivel y momento.';

  @override
  String get talksTutorialRecommended =>
      'Juegos de roles recomendados para situaciones cotidianas. Ver todo abre el catálogo completo.';

  @override
  String get talksTutorialArticles =>
      'Habla sobre artículos de gramática que ya leíste en Curso. Que elija la IA elige uno por ti.';

  @override
  String get talksLastTalkedToday => 'Última vez hoy';

  @override
  String get talksLastTalkedYesterday => 'Última vez ayer';

  @override
  String get talksCategoryRolePlay => 'Juego de rol';

  @override
  String get talksCategoryDailyLife => 'Vida diaria';

  @override
  String get talksCategoryTravel => 'Viajes';

  @override
  String get talksCategoryCulture => 'Cultura';

  @override
  String get talksCategoryDebate => 'Debate';

  @override
  String get talksTopicOrderCafe => 'Pedir en un café';

  @override
  String get talksTopicShopping => 'Ir de compras';

  @override
  String get talksTopicDirections => 'Pedir indicaciones';

  @override
  String get talksTopicMeetSomeone => 'Conocer a alguien';

  @override
  String get talksTopicIntroduceProfessionally =>
      'Presentarse profesionalmente';

  @override
  String get talksTopicDoctor => 'En el médico';

  @override
  String get talksTopicWeekendPlans => 'Planes de fin de semana';

  @override
  String get talksTopicFood => 'Comida y cocina';

  @override
  String get talksTopicFamily => 'Familia y amigos';

  @override
  String get talksTopicWorkSchool => 'Trabajo o escuela';

  @override
  String get talksTopicHobbies => 'Aficiones';

  @override
  String get talksTopicWeather => 'El tiempo';

  @override
  String get talksTopicHome => 'Casa y barrio';

  @override
  String get talksTopicTrip => 'Planear un viaje';

  @override
  String get talksTopicCulture => 'Cultura local';

  @override
  String get talksTopicOpinion => 'Compartir una opinión';

  @override
  String get navProfile => 'Perfil';

  @override
  String get navTopicIslands => 'Mazos de temas';

  @override
  String get notificationBatchReady => 'Lote listo';

  @override
  String notificationBatchCardsUpdated(int count) {
    return '$count tarjetas actualizadas';
  }

  @override
  String get notificationBatchOneCardUpdated => '1 tarjeta actualizada';

  @override
  String get notificationNewLanguagesGenerated => 'Nuevos idiomas generados';

  @override
  String get notificationMarkAllAsRead => 'Marcar todo como leído';

  @override
  String get notificationNoNotificationsYet => 'Aún no hay notificaciones';

  @override
  String notificationTopicShareRequestReceivedTitle(Object username) {
    return '$username compartió un tema contigo';
  }

  @override
  String notificationTopicShareRequestAcceptedTitle(Object username) {
    return '$username aceptó tu solicitud para compartir';
  }

  @override
  String notificationTopicShareRequestDeclinedTitle(Object username) {
    return '$username rechazó su solicitud para compartir';
  }

  @override
  String notificationTopicShareAccessRemovedTitle(Object username) {
    return '$username eliminó tu acceso a una plataforma de temas';
  }

  @override
  String notificationTopicShareMadeCoOwnerTitle(Object username) {
    return '$username te convirtió en copropietario de una presentación temática';
  }

  @override
  String notificationTopicShareMadeViewerTitle(Object username) {
    return '$username te convirtió en espectador de una presentación temática';
  }

  @override
  String get notificationTapToGoToLearn => 'Toca para ir a Aprender';

  @override
  String get notificationTapToView => 'Toca para ver';

  @override
  String get notificationTrophyAllLanguages => 'Todos los idiomas';

  @override
  String get notificationTrophyEarned => '¡Te ganaste un trofeo!';

  @override
  String get notificationTrophyPeriodMonth => 'Mes';

  @override
  String get notificationTrophyPeriodWeek => 'Semana';

  @override
  String get notificationTrophyPeriodYear => 'Año';

  @override
  String profileAccountError(Object error) {
    return 'Error: $error';
  }

  @override
  String get profileAccountTab => 'Cuenta';

  @override
  String get profileCannotUnlink => 'No se puede desvincular';

  @override
  String get profileConfirmNewPassword => 'Confirmar nueva contraseña';

  @override
  String get profileCurrentPassword => 'Contraseña actual';

  @override
  String get profileCurrentPasswordRequired =>
      'Se requiere la contraseña actual para cambiar la contraseña';

  @override
  String get profileEmailAndPassword => 'Correo electrónico y contraseña';

  @override
  String get profileErrorCheckingUsername =>
      'Error al comprobar el nombre de usuario';

  @override
  String get profileExerciseCalendar => 'Calendario de ejercicios';

  @override
  String get profileTrophiesEmpty =>
      'Aún no hay trofeos. ¡Encabeza las tablas de clasificación para ganar algo!';

  @override
  String get profileFailedToLink => 'No se pudo vincular';

  @override
  String get profileFailedToUpdateLanguages =>
      'No se pudieron actualizar los idiomas';

  @override
  String get profileFailedToUpdateProfile => 'No se pudo actualizar el perfil';

  @override
  String get profileFree => 'Gratis';

  @override
  String get profileFullNameLabel => 'Nombre completo';

  @override
  String get profileCommunity => 'Comunidad';

  @override
  String get profileLink => 'Enlace';

  @override
  String get profileLogout => 'Cerrar sesión';

  @override
  String profileDeleteLanguageProgressTitle(Object language) {
    return '¿Eliminar el progreso de $language?';
  }

  @override
  String profileDeleteLanguageProgressBody(Object language) {
    return 'Esto eliminará tus registros de aprendizaje de $language. Las tarjetas que hayas creado no se eliminarán. Esta acción no se puede deshacer.';
  }

  @override
  String profileDeleteLanguageProgressSuccess(Object language) {
    return 'Progreso de aprendizaje de $language eliminado';
  }

  @override
  String get profileDeleteLanguageProgressFailed =>
      'No se pudo eliminar el progreso de aprendizaje';

  @override
  String get profileNewPassword => 'Nueva contraseña';

  @override
  String get profilePleaseWaitUsernameCheck =>
      'Espere la verificación de disponibilidad del nombre de usuario.';

  @override
  String get profileScreenDescription =>
      'Realice un seguimiento de su progreso de aprendizaje y estadísticas. Vea su práctica diaria, su calendario y administre la configuración de su cuenta.';

  @override
  String get profileSignInMethods => 'Métodos de inicio de sesión';

  @override
  String get profilePremium => 'De primera calidad';

  @override
  String get profileSubscriptionStatus => 'Estado de suscripción';

  @override
  String get profileUnlink => 'Desconectar';

  @override
  String profileUnlinkAccountMessage(Object provider) {
    return '¿Eliminar $provider como método de inicio de sesión? Necesitará al menos un método para iniciar sesión.';
  }

  @override
  String get profileUnlinkAccountTitle => 'Desvincular cuenta';

  @override
  String get profileUsernameLabel => 'Nombre de usuario';

  @override
  String get profileUsernameMax50 =>
      'El nombre de usuario debe tener como máximo 50 caracteres.';

  @override
  String get profileUsernameMin3 =>
      'El nombre de usuario debe tener al menos 3 caracteres.';

  @override
  String get profileUsernameNotAvailable =>
      'El nombre de usuario no está disponible';

  @override
  String get profileUsernameRequired => 'El nombre de usuario es obligatorio';

  @override
  String get settingsAppSettingsTab => 'Aplicación';

  @override
  String get settingsAppLanguageDutch => 'Neerlandés (flamenco)';

  @override
  String get settingsAppLanguageEnglish => 'Inglés (británico)';

  @override
  String get settingsAppLanguageLithuanian => 'Lituano';

  @override
  String get settingsAppLanguageGerman => 'Alemán';

  @override
  String get settingsAppLanguageSpanish => 'Español (España)';

  @override
  String get settingsAppLanguageItalian => 'Italiano';

  @override
  String get settingsAppLanguagePortuguese => 'Portugués (Portugal)';

  @override
  String get settingsAppearance => 'Apariencia';

  @override
  String get settingsAppearanceDescription =>
      'Claro, oscuro o seguir la configuración del dispositivo.';

  @override
  String get settingsAppearanceLight => 'Luz';

  @override
  String get settingsAppearanceDark => 'Oscuro';

  @override
  String get settingsAppearanceDevice => 'Dispositivo';

  @override
  String get settingsLanguageLabelApp => 'Idioma de la aplicación';

  @override
  String get settingsLanguageLabelNative => 'Lengua materna';

  @override
  String get settingsLanguageLabelLearning => 'Aprender idioma';

  @override
  String get settingsAppLanguageDescription =>
      'El idioma de la propia aplicación, menús e interfaz.';

  @override
  String get settingsNativeLanguageDescription =>
      'El lenguaje que se utilizará como anverso de las tarjetas y para explicaciones.';

  @override
  String get settingsLearningLanguageDescription =>
      'El idioma que pretendes aprender.';

  @override
  String get settingsCourseModelLabel => 'Modelo del curso';

  @override
  String get settingsCourseModelDescription =>
      'Qué generación del catálogo del Curso seguir para este par de idiomas.';

  @override
  String get settingsSavedSuccessfully => 'Configuración guardada exitosamente';

  @override
  String get settingsProfileDescription =>
      'Toca para cambiar tu foto de perfil.';

  @override
  String get settingsTitle => 'Ajustes';

  @override
  String get settingsNotificationsTitle => 'Notificaciones';

  @override
  String get settingsNotificationsCardsDue => 'Tarjetas pendientes de revisión';

  @override
  String settingsNotificationsCardsDueMessage(String language) {
    return 'Las tarjetas deben revisarse en $language';
  }

  @override
  String get settingsNotificationsCardsDueMessageFallback =>
      '¡Una reseña te está esperando!';

  @override
  String get settingsNotificationsDailyReminder => 'Recordatorio diario';

  @override
  String get settingsNotificationsTrophies => 'Trofeos y premios';

  @override
  String get settingsNotificationsSharing => 'Compartir tema';

  @override
  String get settingsNotificationsFriendRequests => 'Solicitudes de amistad';

  @override
  String topicsAccessRemovedFor(Object name) {
    return 'Acceso eliminado para $name';
  }

  @override
  String get topicsAddPhrasesToTopicHint =>
      'Añade frases a este tema para verlas aquí';

  @override
  String get topicsDeleteTopicButton => 'Eliminar tema';

  @override
  String get topicsDeleteCardsInTopicQuestion =>
      '¿Quieres eliminar también las tarjetas de este tema?';

  @override
  String get topicsDeleteTopicConfirmMessage =>
      '¿Estás seguro de que deseas eliminar este tema? Esta acción no se puede deshacer.';

  @override
  String get topicsDeleteTopicConfirmTitle => 'Eliminar tema';

  @override
  String get topicsRemoveFromCardsConfirmButton => 'Eliminar';

  @override
  String get topicsRemovePublicTopicConfirmMessage =>
      'Estás a punto de eliminar este mazo de temas públicos de tus tarjetas, al igual que cualquier progreso de aprendizaje en esas tarjetas. Síguelo nuevamente para recuperar las tarjetas y tu progreso de aprendizaje.';

  @override
  String topicsRemoveSharedTopicConfirmMessage(String userName) {
    return 'Estás a punto de eliminar este mazo de temas de $userName de tus tarjetas, al igual que cualquier progreso de aprendizaje en esas tarjetas.';
  }

  @override
  String get topicsRemoveTopicIslandConfirmTitle =>
      '¿Quitar la plataforma de temas?';

  @override
  String topicsUnshareUserConfirmMessage(String userName) {
    return 'Está a punto de revocar el acceso de $userName a esta plataforma de temas. Perderán estas cartas y su progreso de aprendizaje sobre este tema en su mazo.';
  }

  @override
  String get topicsUnshareUserConfirmTitle => '¿Eliminar el acceso?';

  @override
  String get topicsAccessSettingsTitle => 'Acceder a la configuración';

  @override
  String get topicsCancelShareRequestConfirmTitle =>
      '¿Cancelar la solicitud para compartir?';

  @override
  String topicsCancelShareRequestConfirmMessage(String userName) {
    return 'Está a punto de cancelar la solicitud para compartir de $userName.';
  }

  @override
  String get topicsCancelShareRequestButton => 'Cancelar solicitud';

  @override
  String get topicsErrorLoadingItems => 'Error al cargar elementos';

  @override
  String get topicsFailedToShare => 'No se pudo compartir';

  @override
  String get topicsFailedToUnshare => 'No se pudo dejar de compartir';

  @override
  String get topicsFollowLabel => 'Seguir';

  @override
  String get topicsFollowUpdateFailed =>
      'No se pudo actualizar el estado de seguimiento';

  @override
  String topicsMakeTopicPrivateMessage(Object count) {
    return 'Este tema tiene $count seguidores. Hacerlo privado eliminará a todos los seguidores. ¿Continuar?';
  }

  @override
  String get topicsMakeTopicPrivateTitle => '¿Hacer el tema privado?';

  @override
  String get topicsMakeTopicPublicConfirmMessage =>
      'Hacerlo público eliminará todo uso compartido. ¿Continuar?';

  @override
  String get topicsMakeTopicPublicTitle => '¿Hacer público el tema?';

  @override
  String get topicsNoItemsInTopic => 'No hay elementos en este tema.';

  @override
  String get topicsNoCommunityDecksAvailable =>
      'No hay terrazas comunitarias disponibles';

  @override
  String get topicsNoUsersMatchSearch =>
      'Ningún usuario coincide con tu búsqueda.';

  @override
  String get topicsNotSharedWithAnyone => 'Aún no compartido con nadie.';

  @override
  String get topicsPleaseLogInToCreateTopics =>
      'Por favor inicia sesión para crear temas';

  @override
  String get topicsPrivateLabel => 'Privado';

  @override
  String get topicsPublicLabel => 'Público';

  @override
  String get topicsPrivateSharedDecks => 'Mazos privados y compartidos';

  @override
  String get topicsCommunityDecks => 'Mazos comunitarios';

  @override
  String get topicsPublicDeckSentences => 'Oraciones';

  @override
  String get topicsPublicDeckWords => 'Palabras';

  @override
  String get topicsNoTopicDecksAvailable =>
      'No hay presentaciones temáticas disponibles';

  @override
  String get topicsRemoveAccessTooltip => 'Quitar acceso';

  @override
  String get communityLeaderboardsTab => 'Tablas de clasificación';

  @override
  String get communityFriendsTitle => 'Amigos';

  @override
  String get communityNoFriendsYet => 'Aún no hay amigos.';

  @override
  String get communityNoFriendsMatchSearch =>
      'Ningún amigo coincide con tu búsqueda.';

  @override
  String get communityNoLanguageLearnersYet =>
      'No se encontraron estudiantes de idiomas.';

  @override
  String get communityNoLanguageLearnersMatchSearch =>
      'Ningún estudiante de idiomas coincide con tu búsqueda.';

  @override
  String get topicsShareTooltip => 'Compartir';

  @override
  String get topicsShareTopicIslandTitle => 'Compartir tema';

  @override
  String get topicsShareWith => 'Compartir con';

  @override
  String get topicsSharedWith => 'Compartido con';

  @override
  String topicsSharedWithUser(Object username) {
    return 'Compartido con $username';
  }

  @override
  String get topicsShareConfirmTitle => 'Compartir presentación de temas';

  @override
  String topicsShareConfirmSubtitle(String displayName) {
    return 'Compartir con $displayName';
  }

  @override
  String get topicsShareCoOwnerLabel => 'copropietario';

  @override
  String get topicsShareCoOwnerDescription =>
      'Pueden agregar, editar y eliminar tarjetas en este conjunto de temas.';

  @override
  String get topicsShareViewerDescription =>
      'Pueden ver y aprender tarjetas, pero no agregarlas, editarlas ni eliminarlas.';

  @override
  String get topicsShareChangeRoleIconTooltip => 'Cambiar acceso';

  @override
  String get topicsShareConfirmButton => 'Compartir';

  @override
  String get topicsShowLess => 'Mostrar menos';

  @override
  String get topicsShowMore => 'Mostrar más';

  @override
  String get topicsTopicCreateFailed => 'No se pudo crear el tema';

  @override
  String get topicsTopicCreatedSuccess => '¡Tema creado exitosamente!';

  @override
  String get topicsTopicDeleteFailed => 'No se pudo eliminar el tema';

  @override
  String get topicsTopicDeletedSuccess => 'Tema eliminado exitosamente';

  @override
  String get topicsTopicDescriptionHint => 'Ingrese la descripción del tema';

  @override
  String get topicsTopicDescriptionLabel => 'Descripción (opcional)';

  @override
  String get topicsTopicIconHint => 'Introduce un solo emoji';

  @override
  String get topicsTopicIconLabel => 'Icono';

  @override
  String get topicsTopicSettingsTooltip => 'Configuración del tema';

  @override
  String get topicsTopicTitleHint => 'Ingrese el título del tema';

  @override
  String get topicsTopicTitleLabel => 'Título';

  @override
  String get topicsTopicUpdateFailed => 'No se pudo actualizar el tema';

  @override
  String get topicsTopicUpdatedSuccess => 'Tema actualizado';

  @override
  String get topicsTranslationDeleteFailed =>
      'No se pudo eliminar la traducción';

  @override
  String get topicsTranslationDeletedSuccess =>
      'Tarjeta eliminada exitosamente';

  @override
  String get topicsUnfollowLabel => 'Dejar de seguir';

  @override
  String get settingsDeleteAllDataButton =>
      'Eliminar todos mis datos (mantener cuenta)';

  @override
  String get settingsDeleteAllDataDialogTitle => '¿Eliminar todos los datos?';

  @override
  String get settingsDeleteAllDataDialogBody =>
      'Esto eliminará permanentemente todo su contenido pero mantendrá su cuenta. Se eliminarán tus tarjetas, conceptos, temas, fotos, foto de perfil y nombre. Puedes seguir usando la aplicación e iniciar sesión como de costumbre. Esto no se puede deshacer.';

  @override
  String get settingsDeleteAllDataConfirmPrompt =>
      'Escribe BORRAR DATOS para confirmar';

  @override
  String get settingsDeleteAllDataConfirmHint => 'BORRAR DATOS';

  @override
  String get settingsDeleteAllDataSuccess =>
      'Todos tus datos han sido eliminados.';

  @override
  String get settingsDeleteAllDataFailed =>
      'No se pudieron eliminar todos los datos';

  @override
  String get settingsDeleteAccountButton => 'eliminar mi cuenta';

  @override
  String get settingsDeleteAccountDialogTitle => '¿Eliminar cuenta?';

  @override
  String get settingsDeleteAccountDialogBody =>
      'Esto eliminará permanentemente tu cuenta y todos tus datos: perfil, suscripciones a temas, lecciones, ejercicios, tarjetas y conceptos que creaste (donde nadie más tiene tarjetas). Esto no se puede deshacer.';

  @override
  String get settingsDeleteAccountConfirmPrompt =>
      'Escribe BORRAR para confirmar';

  @override
  String get settingsDeleteAccountConfirmHint => 'BORRAR';

  @override
  String get settingsDeleteAccountSuccess => 'Tu cuenta ha sido eliminada.';

  @override
  String get settingsDeleteAccountFailed => 'No se pudo eliminar la cuenta';

  @override
  String get aboutDataAndAccountDeletion => 'Eliminación de datos y cuentas';

  @override
  String get privacyPolicy => 'Política de privacidad';

  @override
  String get premiumTitle => 'De primera calidad';

  @override
  String get premiumFree => 'Gratis';

  @override
  String get premiumMember => 'De primera calidad';

  @override
  String get premiumTranslateLanguages => 'Más de 100 idiomas';

  @override
  String get premiumCreationLimit => 'Generaciones diarias de IA';

  @override
  String premiumCreationLimitFree(int count) {
    return '$count por día';
  }

  @override
  String premiumCreationLimitMember(int count) {
    return '$count por día';
  }

  @override
  String get premiumAiImageCaption => 'Imagen y título de IA';

  @override
  String premiumAiImageCaptionFree(int count) {
    return '$count por día';
  }

  @override
  String premiumAiImageCaptionMember(int count) {
    return '$count por día';
  }

  @override
  String get premiumExportPrint => 'Exportar e imprimir tarjetas A7';

  @override
  String premiumExportPrintFree(int count) {
    return '$count por semana';
  }

  @override
  String get premiumExportPrintMember => 'Ilimitado';

  @override
  String get premiumCustomizePrinting => 'Diseño de tarjeta personalizado';

  @override
  String get premiumLessons => 'Lecciones ilimitadas';

  @override
  String get premiumCustomizedLessons => 'Lecciones personalizadas';

  @override
  String get premiumTopicIslands => 'Mazos de temas';

  @override
  String premiumTopicIslandsFree(int count) {
    return 'Hasta $count';
  }

  @override
  String get premiumTopicIslandsMember => 'Ilimitado';

  @override
  String get premiumRowStatistics => 'Estadísticas y trofeos';

  @override
  String get premiumStatistics => 'Básico';

  @override
  String get premiumStatisticsMember => 'Expandido';

  @override
  String get premiumTrophies => 'Competir con la comunidad';

  @override
  String get premiumCta => 'Obtener Premium';

  @override
  String get premiumPlanMonthly => 'Mensual';

  @override
  String get premiumPlanYearly => 'Anual';

  @override
  String get premiumRestorePurchases => 'Restaurar compras';

  @override
  String get premiumPrivacyPolicy => 'Política de privacidad';

  @override
  String get premiumTermsOfUse => 'Términos de uso';

  @override
  String get premiumAutoRenewDisclosure =>
      'El pago se carga a tu cuenta de Apple ID o Google Play al confirmar. El plan elegido se renueva automáticamente cada mes o año salvo que canceles al menos 24 horas antes del fin del periodo. Gestiona o cancela en los ajustes de tu cuenta de la tienda.';

  @override
  String get premiumSignInToSubscribe => 'Inicia sesión para suscribirte.';

  @override
  String get premiumStoreUnavailable =>
      'Las suscripciones están disponibles cuando la app está instalada desde App Store o Play Store.';

  @override
  String get premiumPurchaseSuccess => '¡Ya tienes Premium!';

  @override
  String get premiumProductsLoading => 'Cargando precios…';

  @override
  String get premiumProductsUnavailable =>
      'Los precios de suscripción no están disponibles ahora. Inténtalo más tarde.';

  @override
  String get premiumPleaseWait => 'Espera…';

  @override
  String get premiumPurchaseTimedOut =>
      'La compra caducó o se canceló. Puedes intentarlo de nuevo.';

  @override
  String get premiumRestoreNoneFound =>
      'No se encontró ninguna suscripción para restaurar en esta cuenta de la tienda.';

  @override
  String get premiumRestoreSuccess => 'Se restauró tu suscripción Premium.';

  @override
  String get premiumSubscribeComingSoon =>
      'La aplicación se lanzó en la primavera de 2026. Las funciones premium se abrirán en el verano de 2026.';

  @override
  String get premiumSectionCards => 'Creación de tarjetas';

  @override
  String get premiumSectionPhysical => 'Tarjetas físicas';

  @override
  String get premiumSectionLessonsReviews => 'Lecciones y reseñas';

  @override
  String get premiumSectionTracking => 'Seguimiento';

  @override
  String get premiumInfoTranslateLanguages =>
      '¡Tenemos más de 100 idiomas disponibles para crear tarjetas, muchos idiomas hablados pero también latín y esperanto!';

  @override
  String get premiumInfoLessons =>
      'Toma tantas lecciones como quieras para practicar tus cartas.';

  @override
  String get premiumInfoCreationLimit =>
      'Cada nueva tarjeta, regeneración de lemas o desglose gramatical cuenta como una generación. Premium incluye un límite diario mucho más alto.';

  @override
  String get premiumInfoExportPrint =>
      '¡Exporta e imprime tarjetas físicas! Con opciones para diseñar tarjetas como quieras.';

  @override
  String get premiumInfoTopicIslands =>
      'Los Topic Decks agrupan tarjetas relacionadas y le permiten dominar temas concretos.';

  @override
  String get premiumInfoStatistics =>
      'Sumérjase en estadísticas de aprendizaje útiles, como la cantidad de palabras dominadas, que brindan una estimación del nivel del MCER. Busca trofeos y compite con la comunidad.';

  @override
  String get premiumInfoAiImageCaption =>
      'Genere imágenes basadas en un título determinado con IA o viceversa para acelerar el proceso de creación.';

  @override
  String get premiumInfoCustomizePrinting =>
      'Personalice la forma en que desea exportar las tarjetas a PDF, como el formato (en A4 o A7) o la tarjeta de título.';

  @override
  String get premiumInfoCustomizedLessons =>
      'Modifica tus lecciones a cartas y mazos de temas específicos.';

  @override
  String get premiumInfoTrophies => 'Gana trofeos y compite con la comunidad.';

  @override
  String get reportContentTitle => 'Informar contenido';

  @override
  String get reportReasonLabel => 'Razón';

  @override
  String get reportReasonSpam => 'Spam o estafas';

  @override
  String get reportReasonHarassment => 'Acoso o abuso';

  @override
  String get reportReasonIncorrect => 'Incorrecto o engañoso';

  @override
  String get reportReasonCopyright =>
      'Derechos de autor o propiedad intelectual';

  @override
  String get reportReasonDuplicate => 'Duplicados o de baja calidad';

  @override
  String get reportReasonOther => 'Otro';

  @override
  String get reportDetailsLabel => 'Detalles (opcional)';

  @override
  String get reportAddScreenshot => 'Adjuntar captura de pantalla';

  @override
  String get reportRemoveScreenshot => 'Quitar imagen';

  @override
  String get reportSubmit => 'Enviar informe';

  @override
  String get reportSubmitting => 'Envío…';

  @override
  String get reportSentSuccess => 'Informe enviado';

  @override
  String get reportErrorGeneric =>
      'No se pudo enviar el informe. Por favor inténtalo de nuevo.';

  @override
  String get reportLoadError =>
      'No se pudo cargar el estado del informe. Por favor inténtalo de nuevo.';

  @override
  String get reportRetry => 'Rever';

  @override
  String get reportPendingIntroTitle => 'Hemos recibido tu informe.';

  @override
  String get reportPendingIntroBody =>
      'Enviaste un informe para este contenido. Nos tomamos en serio sus inquietudes y nuestro equipo de moderación está revisando su envío. Puede enviar otro informe para esta tarjeta una vez que se complete la revisión.';

  @override
  String get reportDetailsSectionTitle => 'Detalles del informe';

  @override
  String get reportSubmittedAtLabel => 'Enviado';

  @override
  String get reportStatusLabel => 'Estado';

  @override
  String get reportStatusValueNew => 'En cola para revisión';

  @override
  String get reportStatusValueInReview => 'En revisión';

  @override
  String get reportScreenshotLabel => 'Captura de pantalla';

  @override
  String get reportScreenshotLoadFailed => 'No se pudo cargar la imagen';

  @override
  String get reportViewNotesLabel => 'Notas';

  @override
  String get reportOutcomeResolved =>
      'Revisamos su informe y tomamos las medidas adecuadas.';

  @override
  String get reportOutcomeDismissed =>
      'Revisamos su informe y lo cerramos sin ninguna infracción de la política.';

  @override
  String get dictionaryLongPressReport => 'Informar contenido';

  @override
  String get dictionaryLongPressReportDisabled =>
      'Esta tarjeta necesita que ambos lados del idioma informen.';

  @override
  String get cardsOrAddFromCommunityDecks =>
      'O añade cartas de mazos comunitarios';

  @override
  String get cardsAddMoreFromCommunityDecks =>
      'Añade más cartas de mazos comunitarios';

  @override
  String grammarCatalogGroupReadProgress(int readCount, int totalCount) {
    return '$readCount de $totalCount';
  }

  @override
  String get grammarCatalogFavoritesSectionTitle => 'Favoritos';

  @override
  String get grammarCatalogFavoritesSectionSubtitle =>
      'Recoge tus artículos favoritos aquí';

  @override
  String get grammarCatalogResumeLearningSectionTitle =>
      'Continuar aprendiendo';

  @override
  String get grammarCatalogStartLearningSectionTitle => 'Empezar a aprender';

  @override
  String get grammarArticleButtonsAddToFavorites => 'Añadir a favoritos';

  @override
  String get grammarArticleButtonsRemoveFromFavorites => 'Quitar de favoritos';

  @override
  String get grammarArticleButtonsMarkAsRead => 'Marcar como leído';

  @override
  String get grammarArticleButtonsMarkAsUnread => 'Marcar como no leído';

  @override
  String get grammarArticleButtonsNextArticle => 'Artículo siguiente';

  @override
  String grammarArticleButtonsNextArticleCaption(String title) {
    return '$title';
  }

  @override
  String get grammarArticleScheduledNotice =>
      'Este artículo está programado para escribirse. Vuelve en unos días.';

  @override
  String get grammarArticleContinue => 'Continuar';

  @override
  String get grammarArticleFinish => 'Terminar';

  @override
  String get grammarArticleQuizMatchHint => 'Tap two matching cells.';

  @override
  String get grammarArticleQuizOrderHint =>
      'Tap the words in the correct order.';

  @override
  String get grammarArticlePracticeGenerating =>
      'Una nueva sesión de práctica estará lista pronto.';

  @override
  String get grammarArticlePracticeExhausted =>
      'Ya has hecho toda la práctica de este artículo hoy.';

  @override
  String get grammarArticleAdminRegenerate => 'Regenerar artículo';

  @override
  String get grammarArticleAdminMoreQuestions => 'Generar más preguntas';

  @override
  String get grammarArticleAdminRegenerated => 'Artículo actualizado.';

  @override
  String get grammarArticleAdminQuestionsExhausted =>
      'Este artículo ya tiene el número máximo de preguntas de práctica.';

  @override
  String get grammarArticleQuizCloseReveal => 'Mostrar';

  @override
  String get grammarArticleQuizCloseHint => 'Pista';

  @override
  String get grammarArticleQuizCloseEnter => 'Intro';

  @override
  String get grammarArticleQuizLike => 'Esta pregunta es útil';

  @override
  String get grammarArticleQuizDislike => 'Esta pregunta no es útil';

  @override
  String get offlineReconnectToContinue =>
      'Vuelva a conectarse para continuar.';

  @override
  String get offlineReconnectAndRetry =>
      'Vuelve a conectarte y vuelve a intentarlo.';

  @override
  String get offlinePlaceholderTitle => 'Sin conexión';

  @override
  String get forceUpdateTitle => 'Actualización obligatoria';

  @override
  String get forceUpdateBody =>
      'Esta versión de Talivo ya no es compatible. Actualiza para continuar.';

  @override
  String get forceUpdateCta => 'Actualizar';

  @override
  String get cefrTrackVocabularyTitle => 'Vocabulario';

  @override
  String get cefrTrackTheoryTitle => 'Lingüística';

  @override
  String get cefrTrackCommunicationTitle => 'Comunicación';

  @override
  String cefrTrackLevel(int level) {
    return 'Niv. $level';
  }

  @override
  String cefrTrackXpTowardNext(String xp, String remaining) {
    return '$xp XP · $remaining para el siguiente';
  }

  @override
  String cefrTrackXpComplete(String xp) {
    return '$xp XP';
  }

  @override
  String get cefrTrackNoLevel => 'aún sin nivel';

  @override
  String get cefrTracksSubtitle => 'XP y MCER';

  @override
  String get cefrMilestoneInfoLabel =>
      'Lo que necesitas para el siguiente nivel MCER';

  @override
  String get cefrReachA1Hint => 'Gana XP para alcanzar A1';

  @override
  String get cefrMilestoneC2Heading => 'Dominio C2';

  @override
  String cefrMilestoneNextHeading(String level) {
    return 'Para alcanzar $level';
  }

  @override
  String cefrMilestoneCards(String current, String target) {
    return 'Tarjetas: $current / $target palabras graduadas';
  }

  @override
  String cefrMilestoneLessons(String current, String target) {
    return 'Lecciones: $current / $target leídas';
  }

  @override
  String cefrMilestoneExercises(String current, String target) {
    return 'Ejercicios: $current / $target correctos';
  }

  @override
  String cefrMilestoneTalks(String current, String target) {
    return 'Talks: $current / $target palabras enviadas';
  }

  @override
  String get cefrXpSourceHeading => 'Cómo ganaste esta XP';

  @override
  String get cefrXpSourceNone => 'Aún no hay XP';

  @override
  String cefrXpSourceLearnWord(String count, String xp) {
    return '$count palabras aprendidas · $xp XP';
  }

  @override
  String cefrXpSourceWordBin(String count, String xp) {
    return '$count repasos de palabras · $xp XP';
  }

  @override
  String cefrXpSourceGraduateWord(String count, String xp) {
    return '$count palabras graduadas · $xp XP';
  }

  @override
  String cefrXpSourceLearnSentence(String count, String xp) {
    return '$count frases aprendidas · $xp XP';
  }

  @override
  String cefrXpSourceSentenceBin(String count, String xp) {
    return '$count repasos de frases · $xp XP';
  }

  @override
  String cefrXpSourceGraduateSentence(String count, String xp) {
    return '$count frases graduadas · $xp XP';
  }

  @override
  String cefrXpSourceLesson(String count, String xp) {
    return '$count lecciones leídas · $xp XP';
  }

  @override
  String cefrXpSourceExercise(String count, String xp) {
    return '$count ejercicios correctos · $xp XP';
  }

  @override
  String cefrXpSourceTalksWord(String count, String xp) {
    return '$count palabras enviadas · $xp XP';
  }
}
