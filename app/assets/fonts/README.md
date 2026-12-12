# Fonts

**eb_garamond/** (SIL OFL, `OFL.txt` beside it): the word being learned. Regular, Medium, SemiBold and Italic are static cuts of the variable EB Garamond from google/fonts, made with `fontTools.varLib.instancer` (`{"wght": w}`), then `head.unitsPerEm` set from 1000 to 855 so every glyph draws 17% larger (a word is as wide as it was in TT Ramillas; the cap height becomes 0.76 em, `AppTypography.wordFontCapHeight`). The license has no reserved names, so modified cuts may keep the name.

**charis_sil/CharisSIL-Regular.ttf** (SIL OFL, `OFL.txt` beside it): the IPA line under a word. Shipped unmodified: the license reserves the name "Charis", so a trimmed copy would need another name.

Place **TengwarAnnatar.ttf** here for Elvish (Ring-style Tengwar) script display. Run `python3 api/assets/fonts/download_tengwar_annatar_font.py` to download it.

See `api/assets/fonts/README.md` for download and license.
