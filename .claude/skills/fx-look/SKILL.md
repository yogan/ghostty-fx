---
name: fx-look
description: Give Ghostty FX presets their look, a color scheme, font and accent color, from the candidates the user picks from to the live checkout. Use when a preset is to get or change its colors or font.
---

# A preset's look

The user picks by eye, from real screenshots; every fault a tool or your own eye can find is found before they look. A **variant** is part of its preset: each step that shows or judges a preset covers all of them.

Which presets are next, the fonts and schemes on the list and what is taken: [the roadmap](../../../docs/roadmap.md), step 4. How a theme and a font work in a shader: [A preset's own font](../../../shaders/fx/README.md#a-presets-own-font) and [A preset's own colors](../../../shaders/fx/README.md#a-presets-own-colors). Read all three first. The exact commands are in the tools' docstrings (`tools/scheme.py`, `tools/look-preview.py`, `tools/readable.py`, `tools/cursors.py`).

Work on `looks`, outside measuring runs (`pgrep -fl "compare-power.py run"`). Tell the user before a test window opens, with its title ("FX pick: …", "FX test: …").

## 1. Shaders ready for any font

A preset and its cursor stages that still assume JetBrains Mono (`CURSOR_HEIGHT_1X = 26.4`, a row/cell ratio of `2.2`) take a Retina display for a monitor in another font, so the page would show their details at the wrong size. Convert them as in Unknown Pleasures (`unknown-pleasures.glsl`, `cursor/trace.glsl`): `FONT_EM`, `CURSOR_HEIGHT_1X = N * FONT_EM.y` (N about 20, less for a font used small), `2.2` as `FONT_EM.y / FONT_EM.x` where it is that ratio; `2.2` has other meanings too, so read each. A cursor stage names the normal font's `vec2(0.6, 1.32)`.

Then `readable.py <ids> --sheet <png>`, on the presets as they are: no scheme or font mends a scene that drowns text, so a preset it says "look" for is mended before any picture is taken for the user (Singularity went onto a pick page with 9% of its letters lost, December 2026). A soft darkness along words, blurred sideways in the cursor stage and up and down in the preset, as in `demo.glsl` and `singularity.glsl`, looks smooth; scattered points in one pass look grainy.

Done when every preset of the round has `FONT_EM` in all its stages, `shader.py look <id> --base HEAD` calls that change identical, and `readable.py` finds nothing, or you have looked at what it finds and name it to the user with the page.

## 2. Candidates

Per preset at least five color schemes and five fonts, picked for the scene, one of each tagged `recommended`. The page marks what other presets have already; offer mostly unused ones.

- **Schemes** are real Neovim schemes with their own highlights, dark. Clone the plugin into your scratch folder and give each its own folder: `scheme.py <id> <plugin> <scheme> <marked> --into <page folder>/variants/<id>/<scheme>`. MARKED is the color fish's command, tmux's names and Claude's project get: one that the scheme gives such things in nvim, like its functions, as a stray color there is what the user turned down in Clawd.
- **What a scheme gets wrong** goes into `CHOICES`, `HIGHLIGHTS` and `LIFTS` in `scheme.py`, then run it again. The user's taste: neon toned down; docstrings and side columns such as times relaxed and dim, in another color than keywords and file names; search hits, selection and the cursor's line clearly visible; comments apart from a gray scene.
- **Fonts** are Homebrew casks, or free ones that can ship in the repo, with Nerd Font symbols working. Two presets may share one. Where text moves, no cursive.
- **Page:** a `group.json` in `~/Documents/claude-artifacts/ghostty-fx/looks-<round>/` (the last round's is the example), tags of a word, notes of a few; `look-preview.py check`, then `shoot`.

Done when `check` finds no fault, you have looked at every scheme in all five apps on the page yourself and mended what the taste above rules out, and the user has the page's `file://` link. Stop there: colors and font are the user's pick.

## 3. Build in the picks

1. `scheme.py` without `--into` writes the picked theme into `shaders/fx/themes`; its printed lines go into the preset's `MARKERS` and `MIMICS`, where it has them, `MARKER_COUNT` with them.
2. Header lines `ghostty-fx-font`, `ghostty-fx-theme`, `ghostty-fx-accent` (you propose the accent color), `FONT_EM` and `CURSOR_HEIGHT_1X` from the font. Abyss (`abyss.glsl`) shows it all.
3. The font's sizes: rows of at least 43 pixels on Retina (`ROW_2X` in `bin/ghostty-fx`); the 1x size is a guess until seen on such a monitor.

Done when `python3 tools/tests.py` passes; `test_marks` in it finds ordinary text that lights up as marked.

## 4. Find what is wrong

- **Readable:** `readable.py <id> --base HEAD --sheet <png>`. Look at the spot of each variant it says "look" for, and of each that got worse. A scene that drowns comments gets dimmed behind text, as Clawd's dots are (`clawd.glsl`); read [What costs](../../../shaders/fx/README.md#performance) before.
- **Every app:** `look-preview.py apps <id>`. Read `overview.png`, then the single picture of anything doubtful: marked text only on what is marked (punctuation and times stay plain), diffs in delta, `git dshow` and hunk, search and selection in nvim, the statusline.
- **Cursor:** `cursors.py <id> --sheet <png>`, and once more with `--scale 1`. Look at the sheet too: every shape in the shell and in nvim, filled and empty at a glance.

Done when every variant has been through all three, and each fault is fixed or named in your report as one for the user to judge.

## 5. Record and land

1. The rows in the top README ("Fonts", "Themes", with the counts in words) and in the roadmap's table.
2. Commits: `feat(<id>): <scheme> and <font>` per preset, then one `docs:` for the tables.
3. `python3 tools/rc.py land` runs all tests and brings `looks` to the live checkout.
4. Report: `overview.png` as a `file://` link, what to judge live and in which variant, what a change to a shader costs (as AGENTS.md's "Talking cost" asks), and that the preset's power figures wait for a run of both displays.

Done when `rc.py land` has moved `fx-candidates` and the report is out. What the user changes afterwards goes through steps 4 and 5 again, for that preset.
