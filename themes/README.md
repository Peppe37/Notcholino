# Themes

A theme changes the colors of the notch and what its levels are made of. People find it in **Settings → Themes**. It is one file of data, `themes/<id>/theme.json`, with no code in it. [Dots](dots/theme.json) is the one to copy.

- `surface`: `"liquid"` (glasses that fill, with a moving surface) or `"dots"` (rows of small lights that come on).
- `wave`: how high the ripple is, from 0 (flat) to 2. Leave it out for the usual one.
- `dotSize` and `dotGap`: points, for `"dots"`.
- `pixel`: the side of the squares the liquid is made of, from 2 to 8 points, for `"liquid"`.
- `effects`: what moves in the open notch, any of `"snow"` (which also settles on the glasses), `"leaves"`, `"petals"`, `"bats"`, `"fireflies"`, `"stars"`, `"lights"`, `"fireworks"` and `"eggs"` (in the grass, with a rabbit; these last two need `minAppVersion` 1.11.0). One is usually enough. With Reduce Motion the lights, the stars and the eggs stay still and the others do not show.
- `colors`, each as `#RRGGBB`:
  - `accent`, what fills, and `onAccent`, what is written on it.
  - `top`, if you like: the color near the surface, so the liquid goes from `accent` to this.
  - `ink` and `secondary`, the text.
  - `card`, an empty glass, and `raised`, a button. The page behind them is always black, like the notch.
  - `calm`, a level that is nothing to look at, such as time that passed.

- `hours`, for a theme that follows the day: a list in order, each with `at` (from 0 up to 24, so 6.5 is half past six), its `colors` and, if you like, its `effects`. Between two of them the colors go slowly from one to the other; repeat the same colors at two times to keep them in between. See [Day and night](daylight/theme.json).

`pixel`, `effects`, `top` and `hours` need `"minAppVersion": "1.9.0"`.

While a song plays its card still takes the colors of the cover.

To try yours, choose **Open a theme file** in **Settings → Themes**. Open the file again after each change.

To put it in the store under your name, write it in `author`, run `python3 scripts/check_plugins.py`, which also checks that the text can be read, and open a pull request with its folder. It appears in the store once it is merged. Raise `version` when you change it, and everyone who has it gets the new one.
