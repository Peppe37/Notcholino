# Themes

A theme changes the colors of the notch and what its levels are made of. People find it in **Settings → Themes**. It is one file of data, `themes/<id>/theme.json`, with no code in it. [Dots](dots/theme.json) is the one to copy.

- `surface`: `"liquid"` (glasses that fill, with a moving surface) or `"dots"` (rows of small lights that come on).
- `wave`: how high the ripple is, from 0 (flat) to 2. Leave it out for the usual one.
- `dotSize` and `dotGap`: points, for `"dots"`.
- `colors`, each as `#RRGGBB`:
  - `accent`, what fills, and `onAccent`, what is written on it.
  - `ink` and `secondary`, the text.
  - `card`, an empty glass, and `raised`, a button. The page behind them is always black, like the notch.
  - `calm`, a level that is nothing to look at, such as time that passed.

While a song plays its card still takes the colors of the cover.

To try yours, choose **Open a theme file** in **Settings → Themes**. Open the file again after each change.

To put it in the store under your name, write it in `author`, run `python3 scripts/check_plugins.py`, which also checks that the text can be read, and open a pull request with its folder. It appears in the store once it is merged. Raise `version` when you change it, and everyone who has it gets the new one.
