/// Part-of-speech names in languages the app itself is not translated into
/// (those come from the app's translations). A name missing here shows in
/// English.
String? lemmaPosNameIn(String languageCode, String pos) {
  final names = _names[_sameNames[languageCode] ?? languageCode];
  final index = _order.indexOf(_broader[pos] ?? pos);
  if (names == null || index < 0 || index >= names.length) return null;
  return names[index].isEmpty ? null : names[index];
}

const _order = [
  'noun', 'verb', 'adjective', 'adverb', 'pronoun', 'preposition', //
  'numeral', 'conjunction', 'particle', 'interjection', 'determiner',
  'postposition',
];

/// Finer kinds take the name of their word class, as in the API's `pos_aliases`.
const _broader = {
  'proper noun': 'noun',
  'auxiliary': 'verb',
  'modal verb': 'verb',
  'coordinating conjunction': 'conjunction',
  'subordinating conjunction': 'conjunction',
};

const _sameNames = {
  'eg': 'ar', 'pd': 'ar', 'sh': 'ar', 'ma': 'ar', 'ae': 'ar', //
  'wu': 'zh',
};

/// In [_order]; an empty or left-out name shows in English.
const _names = <String, List<String>>{
  'af': ['selfstandige naamwoord', 'werkwoord', 'byvoeglike naamwoord', 'bywoord', 'voornaamwoord', 'voorsetsel', 'telwoord', 'voegwoord', 'partikel', 'tussenwerpsel'],
  'ar': ['اسم', 'فعل', 'صفة', 'ظرف', 'ضمير', 'حرف جر', 'عدد', 'حرف عطف', 'أداة', 'تعجب', 'محدد'],
  'az': ['isim', 'fel', 'sifət', 'zərf', 'əvəzlik', '', 'say', 'bağlayıcı', 'ədat', 'nida', '', 'qoşma'],
  'be': ['назоўнік', 'дзеяслоў', 'прыметнік', 'прыслоўе', 'займеннік', 'прыназоўнік', 'лічэбнік', 'злучнік', 'часціца', 'выклічнік'],
  'bg': ['съществително име', 'глагол', 'прилагателно име', 'наречие', 'местоимение', 'предлог', 'числително име', 'съюз', 'частица', 'междуметие'],
  'bn': ['বিশেষ্য', 'ক্রিয়া', 'বিশেষণ', 'ক্রিয়াবিশেষণ', 'সর্বনাম', '', 'সংখ্যা', '', '', '', '', 'অনুসর্গ'],
  'bs': ['imenica', 'glagol', 'pridjev', 'prilog', 'zamjenica', 'prijedlog', 'broj', 'veznik', 'riječca', 'uzvik', 'determinator'],
  'ca': ['nom', 'verb', 'adjectiu', 'adverbi', 'pronom', 'preposició', 'numeral', 'conjunció', 'partícula', 'interjecció', 'determinant'],
  'cs': ['podstatné jméno', 'sloveso', 'přídavné jméno', 'příslovce', 'zájmeno', 'předložka', 'číslovka', 'spojka', 'částice', 'citoslovce', 'determinátor'],
  'cy': ['enw', 'berf', 'ansoddair', 'adferf', 'rhagenw', 'arddodiad', 'rhifol', 'cysylltair', 'geiryn', 'ebychiad'],
  'da': ['substantiv', 'verbum', 'adjektiv', 'adverbium', 'pronomen', 'præposition', 'talord', 'konjunktion', 'partikel', 'udråbsord'],
  'ee': ['nimisõna', 'tegusõna', 'omadussõna', 'määrsõna', 'asesõna', 'eessõna', 'arvsõna', 'sidesõna', 'partikkel', 'hüüdsõna', '', 'tagasõna'],
  'el': ['ουσιαστικό', 'ρήμα', 'επίθετο', 'επίρρημα', 'αντωνυμία', 'πρόθεση', 'αριθμητικό', 'σύνδεσμος', 'μόριο', 'επιφώνημα', 'προσδιοριστής'],
  'eo': ['substantivo', 'verbo', 'adjektivo', 'adverbo', 'pronomo', 'prepozicio', 'numeralo', 'konjunkcio', 'partikulo', 'interjekcio'],
  'eu': ['izena', 'aditza', 'adjektiboa', 'adberbioa', 'izenordaina', 'preposizioa', 'zenbatzailea', 'juntagailua', 'partikula', 'interjekzioa', 'determinatzailea', 'postposizioa'],
  'fa': ['اسم', 'فعل', 'صفت', 'قید', 'ضمیر', 'حرف اضافه', 'عدد', 'حرف ربط', '', 'صوت'],
  'fi': ['substantiivi', 'verbi', 'adjektiivi', 'adverbi', 'pronomini', 'prepositio', 'numeraali', 'konjunktio', 'partikkeli', 'interjektio', 'determinantti', 'postpositio'],
  'ga': ['ainmfhocal', 'briathar', 'aidiacht', 'dobhriathar', 'forainm', 'réamhfhocal', 'uimhir', 'cónasc', 'mír', 'intriacht'],
  'he': ['שם עצם', 'פועל', 'שם תואר', 'תואר הפועל', 'כינוי גוף', 'מילת יחס', 'שם מספר', 'מילת חיבור', 'מילית', 'מילת קריאה'],
  'hi': ['संज्ञा', 'क्रिया', 'विशेषण', 'क्रियाविशेषण', 'सर्वनाम', '', 'संख्यावाचक', 'समुच्चयबोधक', 'निपात', 'विस्मयादिबोधक', '', 'परसर्ग'],
  'hk': ['名詞', '動詞', '形容詞', '副詞', '代詞', '介詞', '數詞', '連詞', '助詞', '感歎詞', '限定詞'],
  'hr': ['imenica', 'glagol', 'pridjev', 'prilog', 'zamjenica', 'prijedlog', 'broj', 'veznik', 'čestica', 'uzvik', 'determinator'],
  'hu': ['főnév', 'ige', 'melléknév', 'határozószó', 'névmás', '', 'számnév', 'kötőszó', 'partikula', 'indulatszó', 'determináns', 'névutó'],
  'hy': ['գոյական', 'բայ', 'ածական', 'մակբայ', 'դերանուն', 'նախդիր', 'թվական', 'շաղկապ', '', 'ձայնարկություն'],
  'id': ['nomina', 'verba', 'adjektiva', 'adverbia', 'pronomina', 'preposisi', 'numeralia', 'konjungsi', 'partikel', 'interjeksi'],
  'is': ['nafnorð', 'sögn', 'lýsingarorð', 'atviksorð', 'fornafn', 'forsetning', 'töluorð', 'samtenging', '', 'upphrópun'],
  'jp': ['名詞', '動詞', '形容詞', '副詞', '代名詞', '前置詞', '数詞', '接続詞', '助詞', '感動詞', '限定詞', '後置詞'],
  'ka': ['არსებითი სახელი', 'ზმნა', 'ზედსართავი სახელი', 'ზმნიზედა', 'ნაცვალსახელი', 'წინდებული', 'რიცხვითი სახელი', 'კავშირი', 'ნაწილაკი', 'შორისდებული', '', 'თანდებული'],
  'kk': ['зат есім', 'етістік', 'сын есім', 'үстеу', 'есімдік', '', 'сан есім', 'жалғаулық', '', 'одағай'],
  'ko': ['명사', '동사', '형용사', '부사', '대명사', '전치사', '수사', '접속사', '조사', '감탄사', '관형사', '후치사'],
  'la': ['nomen substantivum', 'verbum', 'nomen adiectivum', 'adverbium', 'pronomen', 'praepositio', 'numerale', 'coniunctio', 'particula', 'interiectio'],
  'lv': ['lietvārds', 'darbības vārds', 'īpašības vārds', 'apstākļa vārds', 'vietniekvārds', 'prievārds', 'skaitļa vārds', 'saiklis', 'partikula', 'izsauksmes vārds'],
  'mk': ['именка', 'глагол', 'придавка', 'прилог', 'заменка', 'предлог', 'број', 'сврзник', 'честица', 'извик'],
  'ms': ['kata nama', 'kata kerja', 'kata adjektif', 'kata adverba', 'kata ganti nama', 'kata sendi nama', 'kata bilangan', 'kata hubung', '', 'kata seru'],
  'no': ['substantiv', 'verb', 'adjektiv', 'adverb', 'pronomen', 'preposisjon', 'tallord', 'konjunksjon', 'partikkel', 'interjeksjon', 'determinativ'],
  'pl': ['rzeczownik', 'czasownik', 'przymiotnik', 'przysłówek', 'zaimek', 'przyimek', 'liczebnik', 'spójnik', 'partykuła', 'wykrzyknik', 'określnik'],
  'ro': ['substantiv', 'verb', 'adjectiv', 'adverb', 'pronume', 'prepoziție', 'numeral', 'conjuncție', 'particulă', 'interjecție', 'determinant'],
  'ru': ['существительное', 'глагол', 'прилагательное', 'наречие', 'местоимение', 'предлог', 'числительное', 'союз', 'частица', 'междометие', 'детерминатив', 'послелог'],
  'sk': ['podstatné meno', 'sloveso', 'prídavné meno', 'príslovka', 'zámeno', 'predložka', 'číslovka', 'spojka', 'častica', 'citoslovce', 'determinátor'],
  'sl': ['samostalnik', 'glagol', 'pridevnik', 'prislov', 'zaimek', 'predlog', 'števnik', 'veznik', 'členek', 'medmet', 'določilnik'],
  'sq': ['emër', 'folje', 'mbiemër', 'ndajfolje', 'përemër', 'parafjalë', 'numëror', 'lidhëz', 'pjesëz', 'pasthirrmë'],
  'sr': ['именица', 'глагол', 'придев', 'прилог', 'заменица', 'предлог', 'број', 'везник', 'речца', 'узвик', 'детерминатор'],
  'sv': ['substantiv', 'verb', 'adjektiv', 'adverb', 'pronomen', 'preposition', 'räkneord', 'konjunktion', 'partikel', 'interjektion', 'bestämningsord', 'postposition'],
  'sw': ['nomino', 'kitenzi', 'kivumishi', 'kielezi', 'kiwakilishi', 'kihusishi', '', 'kiunganishi', '', 'kiingizi'],
  'th': ['คำนาม', 'คำกริยา', 'คำคุณศัพท์', 'คำกริยาวิเศษณ์', 'คำสรรพนาม', 'คำบุพบท', 'คำบอกจำนวน', 'คำสันธาน', 'คำอนุภาค', 'คำอุทาน'],
  'tl': ['pangngalan', 'pandiwa', 'pang-uri', 'pang-abay', 'panghalip', 'pang-ukol', 'pamilang', 'pangatnig', '', 'pandamdam'],
  'tr': ['isim', 'fiil', 'sıfat', 'zarf', 'zamir', 'edat', 'sayı', 'bağlaç', '', 'ünlem', '', 'edat'],
  'uk': ['іменник', 'дієслово', 'прикметник', 'прислівник', 'займенник', 'прийменник', 'числівник', 'сполучник', 'частка', 'вигук'],
  'ur': ['اسم', 'فعل', 'صفت', 'متعلق فعل', 'ضمیر', '', 'عدد', 'حرف عطف', '', 'حرف ندا', '', 'حرف جار'],
  'uz': ['ot', "fe'l", 'sifat', 'ravish', 'olmosh', '', 'son', "bog'lovchi", 'yuklama', 'undov', '', "ko'makchi"],
  'vi': ['danh từ', 'động từ', 'tính từ', 'trạng từ', 'đại từ', 'giới từ', 'số từ', 'liên từ', 'trợ từ', 'thán từ', 'định từ'],
  'zh': ['名词', '动词', '形容词', '副词', '代词', '介词', '数词', '连词', '助词', '叹词', '限定词'],
};
