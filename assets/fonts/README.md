# Fonts

Expenza uses **Roboto Flex** as its only font: on every screen and in the PDF
reports (it includes the rupee sign ₹). The files are bundled in the app, so
no font is ever downloaded.

| File | Weight |
|---|---|
| RobotoFlex-Regular.ttf | 400 |
| RobotoFlex-Medium.ttf | 500 |
| RobotoFlex-SemiBold.ttf | 600 |
| RobotoFlex-Bold.ttf | 700 |

They are static instances cut from the official variable font
`RobotoFlex[GRAD,opsz,slnt,wdth,wght].ttf` in
https://github.com/google/fonts/tree/main/ofl/robotoflex with fontTools
(`instancer`, wght = 400/500/600/700, wdth 100, opsz 14, slnt 0, GRAD 0).

Licence: SIL Open Font License 1.1, see `OFL-RobotoFlex.txt` (also shown on
the app's licences page).
