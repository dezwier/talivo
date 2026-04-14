INSERT INTO script (id, code, name, type) VALUES
-- Latin & transliteration
(1, 'latin', 'Latin', 'alphabet'),
(2, 'latin_translit', 'Latin (Transliteration)', 'alphabet'),

-- East Asia
(10, 'hiragana', 'Hiragana', 'syllabary'),
(11, 'katakana', 'Katakana', 'syllabary'),
(12, 'kanji', 'Kanji', 'logographic'),
(13, 'han_simplified', 'Chinese Simplified', 'logographic'),
(14, 'han_traditional', 'Chinese Traditional', 'logographic'),
(15, 'hangul', 'Hangul', 'alphabet'),

-- European / Eurasian
(20, 'cyrillic', 'Cyrillic', 'alphabet'),
(21, 'greek', 'Greek', 'alphabet'),
(22, 'armenian', 'Armenian', 'alphabet'),
(23, 'georgian', 'Georgian', 'alphabet'),

-- Middle East
(30, 'arabic', 'Arabic', 'abjad'),
(31, 'hebrew', 'Hebrew', 'abjad'),
(32, 'syriac', 'Syriac', 'abjad'),

-- South Asia
(40, 'devanagari', 'Devanagari', 'abugida'),
(41, 'bengali', 'Bengali', 'abugida'),
(42, 'gurmukhi', 'Gurmukhi', 'abugida'),
(43, 'gujarati', 'Gujarati', 'abugida'),
(44, 'oriya', 'Oriya', 'abugida'),
(45, 'tamil', 'Tamil', 'abugida'),
(46, 'telugu', 'Telugu', 'abugida'),
(47, 'kannada', 'Kannada', 'abugida'),
(48, 'malayalam', 'Malayalam', 'abugida'),
(49, 'sinhala', 'Sinhala', 'abugida'),

-- Southeast Asia
(60, 'thai', 'Thai', 'abugida'),
(61, 'lao', 'Lao', 'abugida'),
(62, 'khmer', 'Khmer', 'abugida'),
(63, 'myanmar', 'Myanmar', 'abugida'),

-- East / Central Asia
(70, 'mongolian_traditional', 'Mongolian (Traditional)', 'alphabet'),

-- Africa
(80, 'geez', 'Geʽez (Ethiopic)', 'abugida'),

-- Indigenous / special cases
(90, 'tifinagh', 'Tifinagh', 'abjad'),
(91, 'canadian_aboriginal', 'Canadian Aboriginal Syllabics', 'syllabary'),

-- Other notable
(100, 'thaana', 'Thaana', 'abjad'),
(101, 'nko', 'N’Ko', 'alphabet'),
(102, 'vai', 'Vai', 'syllabary');