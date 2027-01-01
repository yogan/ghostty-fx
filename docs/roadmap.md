# Roadmap

**Goal:** a preset is a complete look, not only a shader: colors, font, the
terminal apps' themes, the wallpaper and the macOS accent color change with it,
and it can offer variants. A native app configures and controls it all.

The candidate presets on `fx-candidates` are not urgent.

Each step depends on what the one before it shows. Only the current step has a
checklist.

## 1. Trial (done)

What two presets showed, before anything was built for good:

- **Font and size** apply to open windows on reload, in one step with the effect,
  if no window was zoomed by a key. With windows on both kinds of display, the
  built-in one can show the new font at the old size for up to two refreshes, as
  Ghostty has one `font-size`.
- **A font needs its own sizes**, per display. Amber CRT: IBM 3270, 22 pt on
  Retina, 28.5 pt on a 1x monitor. Larger than the normal font's, as text near
  the curved corners is hard to read.
- **Theme colors** can change in every running tmux, nvim and fish within one to
  three frames of Ghostty's.
- **Marked text in a color of its own** makes finding it nearly free, offline 0.5%
  of the GPU instead of 6%.
- **Wallpaper:** macOS sets it only on the visible Space, so the settings file is
  edited instead; the desktop is plain gray for under half a second. The accent
  color can only be one of Apple's.

Open:

- [ ] how disruptive is the reflow in tmux and nvim when the cell width changes?
      Each pane is resized once per switch; not yet watched with the two running

## 2. Preset themes (done)

How it works: [A preset's own colors](../shaders/fx/README.md#a-presets-own-colors).
**Decided:**

- One color table per preset, from which every app's colors are made. A preset
  without one keeps Catppuccin.
- `ghostty-fx` switches theme, font and effect together, in running programs too.
  No separate command, and nothing to restart: the author keeps many tmux tabs
  with shells open.
- Marked text gets a color of its own in a preset with a theme. That color rests a
  little dimmer than full where a glint runs over it, as it could not show on a
  color already as bright as it gets.
- AoC: marked text gold, also function calls; strings and options strong green,
  types light green; snow flashes gold, both greens and the cursor (the cursor
  longer), not teal, so long docstrings stay calm. The background may stay see-through.

Open:

- [x] several windows, on both displays: four on three displays through every preset
      (1 January 2027), font sizes right in all, colors right in the five looked at

The apps, the author's most used first (each tried in a home of its own):

| App | Colors come from | In a look |
|---|---|---|
| nvim, tmux, fish | their configs | running ones follow |
| rg, grep, plain git output, the fish prompt | the terminal's 16 colors | follow Ghostty already |
| lsd | `LS_COLORS` for names; `lsd/colors.yaml` for the other columns | a variable in every open shell; a generated file, next run |
| fd | `LS_COLORS` (`vivid`, today Catppuccin Macchiato) | the same variable |
| fzf menus in fish (history, files, zoxide, git) | `FZF_DEFAULT_OPTS` | in every open shell |
| fzf in the tmux session switcher | the tmux server's `FZF_DEFAULT_OPTS` | set in the server's environment too |
| bat, man pages, code in delta | bat's cache of themes | the cache built anew, next run |
| Claude's statusline | fixed in `statusline.js` | it reads `fx-theme/colors.json`, next refresh |
| delta, git log and branch names | the git config | a generated file it includes, next run |
| hunk, opencode | a theme by name | their theme that takes the terminal's colors, next start |
| btop | a theme file (Catppuccin) | a generated one; a running one follows |
| lazygit, yazi | the 16 colors, as neither has a config | follow Ghostty already |
| tig | the 16 colors, and three of the other 240 for its bars (`SLOTS`) | a running one follows |
| glow | its own dark style | stays as it is |

## 3. Variants (done)

A preset can offer a few named variants. How it works:
[Variants](../shaders/fx/README.md#variants). **Decided:**

- Marked text always stands out, except in a variant called **Plain**. A preset
  offers that where marked text adds about 1 W or more on the built-in display:
  VHS, Matrix, Game CRT, Amber CRT, Acid, Aurora, Thermal Camera.
- Night Garden: full, and *Clearing* without the glade. Abyss: full, and *Open
  water* without the jellyfish. Judged live and kept (26 December).
- Tetromino: all stages, or one of the six. Demo: all parts, or one of the five.
- Clawd in Space: space, or *Skating*, Clawd on a frozen lake as on claude.dev.
- All others have none. Umbra, Aquarelle, Microscope and Ferrofluid are decided
  with their release.
- The variant picked is remembered for its preset and always wins. Without one, the
  lighter variant starts where it saves at least 1 W on battery, or 3 W on the
  built-in display on AC, by that Mac's own figures.
- The FX page, and later the app, shows one range per preset, from its lightest
  to its fullest variant ("0.4–1.2 W").
- The on/off parts for development stay, as "parts" (C, X and V).

Open:

- [x] measure every offered variant, on both displays: the run of 31 December 2026
- [x] Acid keeps its Plain (author, 31 December 2026): since the trim, 2.73 W built-in in
      full and 1.55 W plain, so it still saves over 40%, though Full is within the budget now

## 4. Roll out, preset by preset (current)

Theme, font, wallpaper and accent color for the released presets. Simplify the
marked text detection where the theme allows it. A preset whose shader, font or
colors changed is measured again on both displays.

Released presets first: the author picks no wallpapers, colors or fonts for
candidates until those are finished.

**Full-color presets take a real Neovim color scheme** (27 December 2026), its own
highlights in nvim and a table made from it for the other apps
(`tools/scheme.py`), not Catppuccin recolored: a scheme's character lies in what
it gives which color. Two or three that fit are shown on a page, in the preset,
and the author picks. Presets of one color (Amber CRT, Matrix) have a table of
their own.

| Preset | Colors | Font | Wallpaper | Accent color |
|---|---|---|---|---|
| Advent of Code | the site's | ProFont FX | tree of code | green |
| Amber CRT | one phosphor | IBM 3270 FX | oscilloscope curve | orange |
| Matrix | one green | White Rabbit FX | the author's own | green |
| Game CRT | Kanagawa Dragon | Mother Slab FX | the author's own | orange |
| Synthwave | Fluoromachine, softened | Tech Mono FX | the author's own | pink |
| Night Garden | Rosé Pine Moon | Rec Mono Casual | the author's own | purple |
| Unknown Pleasures | Kanso Ink | Monaspace Xenon | the author's own | graphite |
| Clawd in Space | Tokyo Night | Kode Mono | the author's own | orange |
| Abyss | Iceberg | Spline Sans Mono | the author's own | blue |
| Tetromino | Oxocarbon | Geist Mono | the author's own | purple |
| Demo | Gruvbox | Departure Mono FX | the author's own | yellow |
| Rain | Kanagawa Wave | IBM Plex Mono | the author's own | graphite |
| VHS | Horizon | VT323 FX | the author's own | pink |
| Thermal Camera | Carbonfox, side columns cooler | Martian Mono, condensed | the author's own | red |
| Acid | Monokai | Syne Mono | the author's own | green |
| Singularity | Vesper | Space Mono | the author's own | orange |
| Aurora | Night Owl | Victor Mono, cursive in fish and lsd too | the author's own | green |
| Color CRT | Zenburn | Fixedsys FX | the author's own | yellow |
| Watcher | Cyberdream | OCR-A | the author's own | blue |
| Bloom | Aura | Nova FX | the author's own | purple |

Order: the author's favorites first (27 December 2026), so that those get the best
schemes and fonts: Synthwave, Night Garden, Unknown Pleasures, Clawd in Space, Abyss,
Tetromino and Demo (done), then the others, all with wallpapers already, in two
groups (28 December 2026):

- [x] Rain, VHS, Thermal Camera and Acid. How: `/fx-look`
- [x] Singularity, Aurora, Color CRT, Watcher and Bloom: every released preset is
      finished before the measuring run, which then covers them all, and before any
      cleanup (the author, 29 December 2026). Their cursors, from the check below:
      Bloom's washed out letter under a block and Aurora's dark one are mended
- [ ] fonts: ideally every preset gets one of its own. On the list: IBM VGA 9x16 (`font-437-plus`), BigBlue
      Terminal, Terminus, and for one of the more exotic presets
      **Eirian** (https://ggbot.itch.io/eirian-font, SIL OFL, regular and italic;
      no Homebrew cask, but it may come along as a file, like White Rabbit FX).
      Also **Fairfax HD** (https://www.kreativekorp.com/software/fonts/fairfaxhd/).
      **Fantasque Sans Mono** (`font-fantasque-sans-mono`) is liked, but not for
      Night Garden: offer it for other presets. **Victor Mono** went to
      Aurora.
      The casks not chosen are uninstalled; `font-vt323`, `font-departure-mono`,
      `font-share-tech-mono`, `font-nova-mono` and `font-3270` stay, as
      `tools/embolden.py` makes the shipped fonts from them
- [x] cursors: every shape (block, outline without focus, bar, underline) in the
      shell's and in nvim's cursor color, for each preset: `tools/cursors.py`
- [x] the letter under Game CRT's block, weak on a monitor by that check: fine by eye
      (author, 1 January 2027). (Acid's is mended; Tetromino's Prism, a little dark, stays as it is)
- [x] the 1x sizes, set against the normal font's: seen on a monitor by the author (31
      December 2026). Advent of Code's is 21 pt now. Half a point for Unknown
      Pleasures, Game CRT, Synthwave and Watcher, and for Bloom on Retina, fills their window
      to about 10 points. The sizes are settled; what is
      left goes by line height, one for both displays (`adjust-cell-height` in the header):
      Demo 5%, Bloom and Clawd 7%, Singularity, Aurora and VHS 12%, Synthwave 13%. From the same look:
      Unknown Pleasures' lines 18% apart instead of 8, Game CRT's edges lighter there,
      Thermal Camera's plain text cooler, so that a page of prose no longer glows
- [x] bold and italics that Ghostty has to fake: `tools/bold.py`. Color CRT, Demo and VHS
      have a made bold and upright italics; Matrix, Bloom, Game CRT, Amber CRT, Advent of Code and Synthwave a made bold. Nine other fonts have their italics slanted
      by Ghostty (`SLANTED` there), which looks fine by picture; the author has yet to say
- [x] tmux's bar: the session name in another color than the active tab in every preset,
      green like its icon (`session` in the theme for another: Acid, Game CRT); the CPU's
      and the date's icons in the preset's yellow and sapphire, toned down to one
      brightness (`cpu` and `date`)
- [x] bold letters that ran together on a monitor in Matrix, Bloom, Game CRT and, a little, Amber
      CRT: Ghostty's thickened strokes, whose gaps the glow then filled. Each font has a
      made bold now, the glow is as it was. Advent of Code's too, wider sideways than up and
      down, as the slit in its e closed, and Synthwave's
- [x] wallpapers on external monitors (`lib/ghostty_fx_desktop.py`): seen on two by the
      author (1 January 2027)

## 5. Native Mac app

Starts once the preset format is stable. It is built for the author first, but
should not rule out a release to others later.

- **It replaces `hammerspoon/ghostty_fx.lua`:** hotkeys, the alert, power and
  display events, font size per display, and the links the FX page applies
  presets with. The two must not run side by side, as both would react to the
  same keys and events.
- **It takes over from the FX page** for browsing, previewing, choosing and
  configuring presets.
- **`bin/ghostty-fx` stays** the one place that switches presets, so the shell
  and the app do the same thing.
- **Measuring** moves last, if at all. It needs root, and `compare-power.py`
  moves windows through Hammerspoon's `hs` command, so Hammerspoon stays needed
  for measuring until that is replaced.
- **Hammerspoon keeps** what has nothing to do with Ghostty FX, such as the
  projector and receiver automation.

## Ideas for the app

- **Favorites among stages and parts:** a preset with several could run the
  ones picked, such as tunnel, rotozoom and metaballs of the Demo, not only all
  or one.
- **A setting for Abyss's ripple:** the water moves the whole screen, text too,
  which not everyone likes. A strength slider down to off, `WOBBLE_PX`, or a
  switch, `WOBBLE_TEXT`; what a jump stirs (`SURGE_PX`) goes along.
- **A setting for Game CRT's flickering**, in the same way: the author finds the
  preset too restless to keep on for long, though its font is a favorite. A
  switch or a slider for the screen's flicker (`FLICKER_STRENGTH`), and maybe for
  the glitching ghosts of marked text (`MARK_GHOST_*`).

## Ideas for presets

- **Aquarelle** needs a major rework before anything else: it was meant to be more
  like the game Gris. A wallpaper from that game fits it better than the one
  offered on 27 December.
- **A look around that offered picture**, which the author likes a lot: Lucas
  Kapla's on Unsplash (`wQLAGv4_OYs`), kept in the cloud folder's `ideas/`.

## Open besides

- **The runs of 31 December 2026** (`tools/power-*-2026-12-31-m5-looks.json` at midday,
  `…-line-heights.json` in the evening, two monitors both times): on the built-in display
  the midday run read high, the same pushed versions 18% less in the evening (median), with
  the GPU clocked lower and rounds that agree. On monitors both read the same. The evening's
  15 presets are the figures to go by. Over 3 W built-in: Aurora (4.2, Plain 3.7), Night
  Garden (3.9) and Synthwave (3.4). Of the six with midday's figures only (Abyss,
  Acid, Aquarelle, Rain, Tetromino, Umbra), Aquarelle, Umbra and Abyss
  stay over 3 W with 18% off, Rain does not.
- **Measure again**: nothing has to be. Those six on the built-in display, when a run is
  due anyway.
- **Trims**: none waiting. Matrix's background rain was the last, 7% less GPU for the
  preset with every frame identical. What was tried: "Performance" in [the shaders' README](../shaders/fx/README.md#performance).
- **Umbra and Aquarelle** wait for their own release, and with them their guard in
  `tests/test_marks.py` (`STAGES`).
- **Clawd** uses Anthropic's own frames, in both variants; the author decided on
  1 January 2027 that they go out.
- **Blur from bent text** has no check: `tools/bold.py` sees fonts alone. Compared once by hand
  on 31 December, no other preset stood out.
- **Choosing one's own wallpaper** for a preset, with previews, belongs in the Mac
  app. Until then several take turns (`ghostty-fx wallpaper`).

## Assumptions

- Effects off restores Catppuccin, the normal font, and the wallpaper and
  accent color from before.
- Preset themes are dark only.
- Signing, installation and settings for other people's setups wait until a
  release is actually planned. Until then: no new hard-coded personal paths.
