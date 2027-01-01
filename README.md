# Ghostty FX

Full-screen effects for [Ghostty](https://ghostty.org) on macOS, switched on
the fly: CRTs, VHS, Matrix, a thermal camera, Advent of Code snow and more.
Each effect brings its own cursor animation, can make the text your apps mark
glow ("accents"), and knows what it costs in GPU power and battery time.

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
| Ctrl+Shift+Cmd+Down | accents on or off for this effect |
| Ctrl+Shift+Cmd+E | an edited effect: the edited or the pushed version |
| Ctrl+Shift+Cmd+C / X | the effect's next / previous variant: a part left out, or another option |
| Ctrl+Shift+Cmd+V | back and forth between that variant and the whole effect |

From a shell: `ghostty-fx list`, `ghostty-fx matrix`, `ghostty-fx next`,
`ghostty-fx off`, `ghostty-fx accents off`. `ghostty-fx --help` lists all.

Accents cost the most. On a dense display (the MacBook's built-in one, a 4K
monitor) and on battery, an effect starts with them only where they add less
than 3 W, as measured on this Mac. Hammerspoon tells `ghostty-fx` about power
and display changes.

### Fonts

A preset can recommend a font of its own, with its sizes. So far one does:

| Preset | Font | Retina | 1x monitor | Homebrew cask |
|---|---|---|---|---|
| Amber CRT | IBM 3270 | 22 pt | 28.5 pt | `font-3270` |

Install it with `brew install --cask font-3270`. Without it the preset runs in
your normal font at your normal sizes, and the alert names the missing cask.
Switching to such a preset changes effect, font and size together, and leaving
it brings yours back. Every other preset leaves font and sizes alone.

`ghostty-fx fonts off` turns the presets' fonts off for good, `fonts on` back
on. How a preset names its font:
[A preset's own font](shaders/fx/README.md#a-presets-own-font).

### Themes

A preset can bring colors of its own, for the whole terminal. So far one does:
Advent of Code. Switching to it changes Ghostty's colors with the effect, and in
the same moment those of running programs: every tmux server, every nvim that
uses [Catppuccin](https://github.com/catppuccin/nvim), and open fish shells.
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
`file ~/.config/lsd/colors.catppuccin.yaml ~/.config/lsd/colors.yaml`.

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
the presets with accents make it glow or stand out. The markers are listed in
each preset's `MARKERS` table, and `tools/shader.py check` keeps them in step. A
preset with a theme draws them in a color of its own instead (Advent of Code:
gold).

To get marked text you need configs for the apps that draw it: tmux, your
shell prompt, nvim highlights, a status line. Without such configs the effects
still run, they just have nothing to light up. How markers are detected, and
which ones the author's configs draw: the Advent of Code and "Marked text in
other presets" paragraphs of [shaders/fx/README.md](shaders/fx/README.md).

## Development

```sh
python3 tools/shader.py check        # all shaders; needs glslangValidator (brew install glslang)
python3 -m unittest discover -s tests -q
uv run --with moderngl --with pillow tools/shader.py preview matrix /tmp/matrix.png
```

Measuring a preset's GPU power needs root and a quiet Mac; see
[Battery cost](shaders/fx/README.md#battery-cost).

## License

MIT, see [LICENSE](LICENSE). Some shaders are based on others' work; their
headers carry the credits and licenses (`manga_frozen.glsl`: MIT,
[manga_frozen.LICENSE](shaders/manga_frozen.LICENSE)).
