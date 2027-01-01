# Ghostty FX

Full-screen effects for [Ghostty](https://ghostty.org) on macOS, switched on
the fly: CRTs, VHS, Matrix, a thermal camera, Advent of Code snow and more.
Each effect brings its own cursor animation, can make the text your apps mark
glow, and knows what it costs in GPU power and battery time.

| Preset | Look |
|---|---|
| Advent of Code | navy, snow piling up, gold stars and fairy lights |
| Clawd in Space | Clawd, a little astronaut, among planets in halftone dots |
| Singularity | a black hole after Interstellar's, bending the text in front of it |
| Unknown Pleasures | the lines of Joy Division's cover, alive |
| Rain | a window pane on a rainy night, city lights behind it |
| Aurora | northern lights over snowy mountains and a lake |
| Abyss | the deep sea at night, glowing jellyfish |
| Night Garden | glowing plants and mushrooms in a moonlit glade |
| Color CRT | curved color tube, phosphor glow |
| Amber CRT | amber monochrome tube |
| Matrix | the film's green, glyph rain behind the text |
| Watcher | a surveillance terminal gone bad, a huge eye in ASCII art |
| Game CRT | arcade tube, glitching ghosts of marked text |
| Bloom | soft glow, keeps the window's transparency |
| Synthwave | a night drive to a neon city |
| Tetromino | a falling-block game playing itself, in six stages |
| Demo | five demoscene parts joined by wipes, soft plates behind text |
| VHS | tape noise, marked text as the VCR's on-screen display |
| Thermal Camera | infrared camera with a viewfinder |
| Acid | rainbow plasma with neon glow |

This repo is mostly the author's own setup, but it is meant to be easy to
clone and wire into yours.

## What's here

- `shaders/fx/`: the presets (`<id>.glsl`), their cursor shaders (`cursor/`)
  and the rotation `order`. [shaders/fx/README.md](shaders/fx/README.md) has
  the details of every preset, development notes and the battery figures.
- `shaders/manga_frozen.glsl`: the default cursor shader while effects are off.
- `bin/ghostty-fx`: switches the preset by rewriting `~/.config/ghostty/fx.conf`
  and telling Ghostty to reload (`SIGUSR2`).
- `completions/ghostty-fx.fish`: tab completion for fish, presets included.
- `hammerspoon/ghostty_fx.lua`: hotkeys, an alert with the preset's cost, and
  power and display events, for [Hammerspoon](https://www.hammerspoon.org).
- `tools/`: offline checks and previews, live GPU power measuring, and the
  FX page (`shader.py page`), which previews every preset in the browser.
- `tests/`: unit tests for the tools and `ghostty-fx`.

## Setup

Needs macOS, Ghostty 1.4 or later (the shaders use its cursor uniforms), and Python 3.11 or
later. Hammerspoon is optional but gives you the hotkeys.

```sh
git clone https://github.com/yogan/ghostty-fx.git ~/src/ghostty-fx

# Ghostty finds the shaders through its config folder
ln -s ~/src/ghostty-fx/shaders ~/.config/ghostty/shaders

# ghostty-fx on your PATH, e.g.
ln -s ~/src/ghostty-fx/bin/ghostty-fx ~/bin/ghostty-fx

# tab completion in fish (optional)
ln -s ~/src/ghostty-fx/completions/ghostty-fx.fish ~/.config/fish/completions/
```

If `~/.config/ghostty/shaders` already holds shaders of your own, move them
into the repo's `shaders/` folder or link the repo's files one by one.

Then add to `~/.config/ghostty/config`:

```
# default cursor shader while effects are off (optional)
custom-shader = shaders/manga_frozen.glsl

# the effect ghostty-fx picked; keep this below other custom-shader lines
config-file = ?fx.conf
```

The `?` makes the file optional, so Ghostty starts fine before the first
switch. `ghostty-fx` writes `fx.conf` and a few state files (`fx.*`,
`fx-state.js`, `fx-run/`) next to your config. They are local to this Mac and
not part of the repo.

Rain, Matrix and Watcher draw in step with the text's rows, which they expect a
little further apart than a font alone sets them, so add this too (the tests
compare it with the shaders):

```
adjust-cell-height = 8%
```

Most presets recommend a [font](#fonts) of their own. This installs them all,
most of them from [Homebrew](https://brew.sh):

```sh
ghostty-fx fonts install
```

### Hammerspoon

Load the module from `~/.hammerspoon/init.lua`:

```lua
package.path = os.getenv("HOME") .. "/src/ghostty-fx/hammerspoon/?.lua;" .. package.path
require("ghostty_fx")
```

The module finds `bin/ghostty-fx` in its own checkout.

It also gives each Ghostty window the font size of its screen (when it opens,
lands on another screen, and on Cmd+0), for which the Ghostty config needs
three keybinds, the sizes being yours to pick:

```
keybind = f17=set_font_size:17
keybind = f18=set_font_size:22
keybind = f19=set_font_size:23
```

F17 is for Retina (2x) screens, F18 for 1x ones, F19 for mirroring the built-in
display to a Full HD one (a projector or TV, read from further away); without
them nothing changes.
See [Font size per display](shaders/fx/README.md#font-size-per-display).

A preset with a font of its own (below) sets the sizes of all windows as it
starts, by telling Ghostty through Apple events. macOS may ask once whether
Hammerspoon may control Ghostty. Without that permission the font still
changes, but not the sizes, and the alert says that Cmd+0 sets them.

## Use

While Ghostty is frontmost, with Hammerspoon:

| Keys | Action |
|---|---|
| Ctrl+Shift+Cmd+Right / Left | next / previous effect |
| Ctrl+Shift+Cmd+Up | effects off and back on |
| Ctrl+Shift+Cmd+Down | the effect's next variant, where it has any |
| Ctrl+Shift+Cmd+E | an edited effect: the edited or the pushed version |
| Ctrl+Shift+Cmd+C / X | for working on an effect: its next / previous part left out, or another option |
| Ctrl+Shift+Cmd+V | back and forth between that and the whole effect |

From a shell: `ghostty-fx list`, `ghostty-fx matrix`, `ghostty-fx next`,
`ghostty-fx off`, `ghostty-fx variant plain`. `ghostty-fx --help` lists all.

Some presets come in variants: Plain leaves marked text as any other (it is
most of what such a preset costs), Tetromino and Demo can hold one stage or
part. The variant you pick is remembered for its preset. Until you pick one,
the full effect starts, but a lighter one where that saves enough, as measured
on this Mac: 1 W on battery, 3 W on a dense display (the MacBook's built-in
one, a 4K monitor). `ghostty-fx variant auto` goes back to that. Hammerspoon
tells `ghostty-fx` about power and display changes.

### Fonts

A preset can recommend a font of its own, with its sizes. So far twenty do:

| Preset | Font | Retina | 1x monitor | From |
|---|---|---|---|---|
| Amber CRT | IBM 3270 FX | 22 pt | 28.5 pt | comes with ghostty-fx |
| Matrix | White Rabbit FX | 20 pt | 26 pt | comes with ghostty-fx |
| Game CRT | Mother Slab FX | 18 pt | 24 pt | comes with ghostty-fx |
| Synthwave | Tech Mono FX | 19 pt | 24 pt | comes with ghostty-fx |
| Night Garden | Recursive (Rec Mono Casual) | 17 pt | 22 pt | Homebrew: `font-recursive-code` |
| Unknown Pleasures | Monaspace Xenon | 16.5 pt | 21 pt | Homebrew: `font-monaspace` |
| Clawd in Space | Kode Mono | 17.5 pt | 22.5 pt | Homebrew: `font-kode-mono` |
| Abyss | Spline Sans Mono | 17 pt | 22 pt | Homebrew: `font-spline-sans-mono` |
| Tetromino | Geist Mono | 17 pt | 22 pt | Homebrew: `font-geist-mono` |
| Demo | Departure Mono FX | 16.5 pt | 22 pt | comes with ghostty-fx |
| Rain | IBM Plex Mono | 17 pt | 22 pt | Homebrew: `font-ibm-plex-mono` |
| VHS | VT323 FX | 23 pt | 32 pt | comes with ghostty-fx |
| Thermal Camera | Martian Mono, condensed | 17 pt | 22 pt | Homebrew: `font-martian-mono` |
| Acid | Syne Mono | 18.5 pt | 24 pt | Homebrew: `font-syne-mono` |
| Singularity | Space Mono | 16.5 pt | 21.5 pt | Homebrew: `font-space-mono` |
| Aurora | Victor Mono | 17.5 pt | 22.5 pt | Homebrew: `font-victor-mono` |
| Color CRT | Fixedsys FX | 20 pt | 26 pt | comes with ghostty-fx |
| Watcher | OCR-A | 15 pt | 20.5 pt | Homebrew: `font-ocr` |
| Bloom | Nova FX | 17.5 pt | 23.5 pt | comes with ghostty-fx |
| Advent of Code | ProFont FX | 14.5 pt | 21 pt | comes with ghostty-fx |

`ghostty-fx fonts install` installs all of them that your Mac lacks. Without it, those
that come with ghostty-fx are put into `~/Library/Fonts` when you first switch to their
preset, and those from Homebrew you install with `brew install --cask`. Without its font a preset runs
in your normal one at your normal sizes, and the alert names the missing cask.
White Rabbit FX is Matthew Welch's White Rabbit (1999, MIT license) with umlauts,
accents, arrows and other signs added, more room between the lines, and a bold face.
Mother Slab FX is Denis Masharov's Kelly Slab (2011, SIL Open Font License) on one
width, with a slashed zero, a clearer 1 and l, a bold face, and the signs it lacked: near to the
screens of the ship's computer in Alien.
ProFont FX is ProFont IIx (Tobias Jung and others, MIT license) with more room
between the lines and a bold face.
Fixedsys FX is Darien Valentine's Fixedsys Excelsior (public domain) without the signs
it has where Nerd Fonts keep their icons, and with a bold face of its own.
Departure Mono FX is Helena Zhang's Departure Mono, and VT323 FX Peter Hull's VT323 (both
SIL Open Font License), each with a bold face added. So are IBM 3270 FX, the 3270font
project's IBM 3270, Nova FX, wmk69's NovaMono, and Tech Mono FX, Carrois' Share Tech Mono
(all SIL Open Font License).
Departure Mono is a pixel font, sharpest at 11 pixels per em: 5.5 pt steps on Retina,
11 pt steps on a 1x monitor.
Switching to such a preset changes effect, font and size together, and leaving
it brings yours back. Eight presets also set how far apart their lines are
(`adjust-cell-height` in their header).

`ghostty-fx fonts off` turns the presets' fonts off for good, `fonts on` back
on. How a preset names its font:
[A preset's own font](shaders/fx/README.md#a-presets-own-font).

### Themes

A preset can bring colors of its own, for the whole terminal. So far twenty do:
Advent of Code (with nvim highlights of its own), Amber CRT and Matrix in their own, and seventeen in those of a Neovim
color scheme: Game CRT ([Kanagawa](https://github.com/rebelot/kanagawa.nvim) Dragon),
Synthwave ([Fluoromachine](https://github.com/maxmx03/fluoromachine.nvim), softened),
Night Garden ([Rosé Pine](https://github.com/rose-pine/neovim) Moon), Unknown
Pleasures ([Kanso](https://github.com/webhooked/kanso.nvim) Ink), Clawd in Space
([Tokyo Night](https://github.com/folke/tokyonight.nvim)), Abyss
([Iceberg](https://github.com/cocopon/iceberg.vim)), Tetromino
([Oxocarbon](https://github.com/nyoom-engineering/oxocarbon.nvim)), Demo
([Gruvbox](https://github.com/ellisonleao/gruvbox.nvim)), Rain
([Kanagawa](https://github.com/rebelot/kanagawa.nvim) Wave), VHS
([Horizon](https://github.com/akinsho/horizon.nvim)), Thermal Camera
([Carbonfox](https://github.com/EdenEast/nightfox.nvim)), Acid
([Monokai](https://github.com/tanvirtin/monokai.nvim)), Aurora
([Night Owl](https://github.com/oxfist/night-owl.nvim)), Singularity
([Vesper](https://github.com/datsfilipe/vesper.nvim)), Color CRT
([Zenburn](https://github.com/phha/zenburn.nvim)), Watcher
([Cyberdream](https://github.com/scottmckendry/cyberdream.nvim)) and Bloom
([Aura](https://github.com/baliestri/aura-theme)); in Aurora, whose font has
cursive italics, fish and `lsd` or `ls` use them too, for commands and folders. Switching
to such a preset changes Ghostty's colors with the effect, and in the same moment those of
running programs: every tmux server, every nvim that uses
[Catppuccin](https://github.com/catppuccin/nvim), and open fish shells.
The next preset, or effects off, brings the normal colors back.

It works by replacing Catppuccin Mocha's colors wherever these programs have
them, so with other colors only Ghostty's own change. Three programs need a
line in their config, to follow or to start in the look that is on:

nvim, after its colorscheme is set (a running one needs nothing):

```lua
local look = vim.fn.expand("~/.config/ghostty/fx-theme/nvim.lua")
if vim.uv.fs_stat(look) then dofile(look) end
```

tmux, as the last line of its config (a running server needs nothing):

```
if-shell '[ -x ~/bin/ghostty-fx ]' 'run-shell "~/bin/ghostty-fx theme"'
```

fish, in `conf.d`, for its command line, fzf and `LS_COLORS`:

```fish
set -e __fx_colors_shown # read again: config.fish just chose the theme anew
function __fx_colors --on-variable ghostty_fx_colors --on-event fish_prompt
    test "$__fx_colors_shown" = "$ghostty_fx_colors"; and return
    set -l before $__fx_colors_shown
    set -g __fx_colors_shown $ghostty_fx_colors
    test -f "$before"; and source $before off
    test -f "$ghostty_fx_colors"; and source $ghostty_fx_colors
    commandline -f repaint
end
```

Colors your configs have beside Catppuccin's go into
`~/.config/ghostty/fx-colors`, each with what takes its place, by Catppuccin's
names: `435d95 surface2`, or `2a2b3c base 70 surface0` for 70% of the way from
one to the other. For an app that reads colors from a file at each start, a line
there has `ghostty-fx` write a copy in the look's colors:
`file ~/.config/lsd/colors.catppuccin.yaml ~/.config/lsd/colors.yaml`. The copy for
`lsd` is dimmed beside the names of files and folders, without an effect too.

- A word after the two files becomes the next one in a look. That is for apps with
  a theme that takes the terminal's colors:
  `file ~/.config/hunk/config.normal.toml ~/.config/hunk/config.toml "ayu-dark" "terminal"`.
- `look FROM TO` writes a copy that is empty in the normal look, for what adds to
  the normal config: a file git includes after the one with its colors and
  delta's, or a btop theme (`color_theme = "ghostty-fx"`, a file in
  `~/.config/btop/themes`; without content it is btop's default).

[bat](https://github.com/sharkdp/bat) and delta need no line, if bat's theme is a
file in its config folder. A script with colors of its own can look them up in
`~/.config/ghostty/fx-theme/colors.json`, which is only there while a preset has
a theme on.

### Wallpaper and accent color

A preset can also bring a wallpaper and one of macOS's accent colors, as Amber
CRT does. They follow about a second after the last switch, on every Space and
display, and the desktop turns gray for a moment. The next preset without them,
or effects off, brings your own back. A wallpaper you choose meanwhile stays.
To use pictures of your own with a preset, put them (`.jpg`, `.heic` or `.png`)
into a folder named by the preset's id, such as
`~/.config/ghostty/fx-wallpapers/matrix/`. Each does for all displays, cut to
each one's shape. Of several, one shows on every Space and
display: another at each switch to the preset. `ghostty-fx wallpaper next` (or `prev`, or a
file's name) picks one and stays with it, `auto` lets them change again, and
`ghostty-fx wallpaper` lists them.
`ghostty-fx desktop` shows a changed one at once. `fx-wallpapers` may be a link into a
cloud drive, to share the pictures between Macs; offline, the last copy shows.

With Hammerspoon, a soft dark strip lies behind the menu bar over pictures that
make the menu's text hard to read; the pictures are not changed. Which ones, and how
dark: `MENU_SHADED` and `MENU_SHADE` in `hammerspoon/ghostty_fx.lua`.

`ghostty-fx desktop off` leaves both alone for good, `on` allows them again. How
it works, and how to draw one:
[A preset's wallpaper](shaders/fx/README.md#a-presets-wallpaper-and-accent-color).

### The FX page

```sh
python3 tools/shader.py page -o ~/Documents/ghostty-fx.html
```

The page is a single local file. It previews every preset live in WebGL, shows
the measured battery cost per display, and applies a preset to Ghostty through
`hammerspoon://ghostty-fx` links. With the git hook enabled
(`git config core.hooksPath .githooks`), it is rebuilt whenever a branch moves,
to `~/Documents/claude-artifacts/ghostty-fx/ghostty-fx.html` or to
`git config ghostty-fx.page <file>`.

## Marked text

A shader sees only pixels. So "marked" text is text drawn in a marker color:
a theme color (Catppuccin) moved a few steps in blue. It looks the same, but
most presets make it glow or stand out. The markers are listed in
each preset's `MARKERS` table, and `tools/shader.py check` keeps them in step. A
preset with a theme draws marked text in a color of its own instead (Advent of
Code: gold).

To get marked text you need configs for the apps that draw it: tmux, your
shell prompt, nvim highlights, a status line. Without such configs the effects
still run, they just have nothing to light up. How markers are detected, and
which ones the author's configs draw:
[Marked text](shaders/fx/README.md#marked-text) in shaders/fx/README.md.

## Development

```sh
python3 tools/tests.py               # all tests and shader.py check; needs uv and glslangValidator (brew install uv glslang)
uv run --with moderngl --with pillow tools/shader.py preview matrix /tmp/matrix.png
```

`tools/look-preview.py apps matrix` takes real screenshots of every themed app in a
preset, in a test window with a home of its own (built from the author's `~/env` and
`~/dotfiles`); its docstring has the full command.

`git config core.hooksPath .githooks` turns on the hooks: a commit whose shaders or
quick tests fail is refused (a few seconds), and the FX page is rebuilt when a
branch moves.

Measuring a preset's GPU power needs root and a quiet Mac; see
[Battery cost](shaders/fx/README.md#battery-cost).

## License

MIT, see [LICENSE](LICENSE). Some shaders are based on others' work; their
headers carry the credits and licenses (`manga_frozen.glsl`: MIT,
[manga_frozen.LICENSE](shaders/manga_frozen.LICENSE)).
