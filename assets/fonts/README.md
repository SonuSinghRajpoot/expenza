# Fonts

Expenza uses **Google Sans Flex** as its only font: on every screen and in the
PDF reports (it includes the rupee sign ₹). The files are bundled in the app,
so no font is ever downloaded.

| File | Weight |
|---|---|
| ExpenzaSans-Regular.ttf | 400 |
| ExpenzaSans-Medium.ttf | 500 |
| ExpenzaSans-SemiBold.ttf | 600 |
| ExpenzaSans-Bold.ttf | 700 |

They are static instances cut with fontTools (`instancer`; wght 400/500/600/700,
wdth 100, opsz 18, slnt 0, ROND 0) from the official variable font
`GoogleSansFlex[ROND,opsz,slnt,wdth,wght].ttf` in
https://github.com/google/fonts/tree/main/ofl/googlesansflex.

**Why "Expenza Sans":** cutting static weights makes these Modified Font
Software. The OFL has no Reserved Font Names, but "Google Sans Flex" is a
Google trademark that modified versions should not carry (see
`TRADEMARKS-GoogleSansFlex.md`), so the font names inside the files were
changed to "Expenza Sans". The design is unchanged.

Licence: SIL Open Font License 1.1, see `OFL-GoogleSansFlex.txt` (also shown on
the app's licences page).
