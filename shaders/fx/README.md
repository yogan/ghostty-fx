Full-screen effect shaders, switched on demand with `ghostty-fx` (see
`~/env/bin/ghostty-fx`), bound in `.hammerspoon/init.lua` to Ctrl+Shift+Cmd
and the arrows while Ghostty is frontmost: Right/Left for the next/previous
effect, Up for on/off, Down for highlights. The alert shows the effect's name,
with ✦ while its highlights show.

Highlights: text the apps mark glows or stands out (see Advent of Code and
"Marked text in other presets" below). An effect has them behind its `const
bool HIGHLIGHTS`; with them off, `ghostty-fx` runs a copy with the switch set
(`~/.config/ghostty/fx-run/`). One switch serves all effects. They are most of
such an effect's cost, and on a dense display they keep the GPU at its limit:
over 400 million pixels per second, such as the built-in one (3024 × 1964 at
120 Hz, three times a 1440p monitor at 60 Hz) or a 4K monitor. So while any
screen is dense (Ghostty runs one shader for all its windows), and on battery,
highlights are off. Hammerspoon tells `ghostty-fx power battery|ac` on unplug
and plug, `display dense|normal` as screens change, and both once at start.
Down there turns highlights on until neither holds any more. See Battery cost for why.

From https://github.com/hackr-sh/ghostty-shaders (commit 6b3e4d1), with a
`// ghostty-fx: <display name>` first line added, and renamed to our
`crt-<type>` ids: `crt-color.glsl` was `bettercrt.glsl`, `crt-game.glsl` was
`in-game-crt.glsl`. `crt-color.glsl` and
`matrix.glsl` draw their scanlines from the curved position, so the
lines bend with the screen. Color CRT and Bloom keep the window's alpha (Advent of Code a little denser), so Ghostty's
`background-opacity` still applies; VHS adds a muting layer under it. Amber CRT
and Game CRT are opaque on purpose and fill the background with the terminal's
background color (`iBackgroundColor`). `matrix.glsl` (formerly `retro-terminal.glsl`) is rewritten as a
milder, green variant of `crt-amber.glsl`. `crt-amber.glsl` is our own variant
of `crt-color.glsl`. Licenses and credits are in each file's
header, where the authors gave them.

Own shaders, not based on that repo: `acid.glsl` (psychedelic rainbow plasma
with neon glow), `thermal.glsl` (infrared camera with viewfinder) and
`aoc.glsl` (Advent of Code navy with snow that piles up along the bottom and
melts back to a thin base each hour by the wall clock, dipping below text,
twinkling gold stars and glass fairy lights filling the top row, all behind the
text; text keeps its colors).

Advent of Code also glows like the site, only for text the apps mark (its
highlights, `HIGHLIGHTS`, which are about 80-90% of its GPU time; its other
parts switch off one by one for measuring: `FALLING_SNOW`, `SNOW_PILE`,
`STAR_FIELD`, `FAIRY_LIGHTS`).
The glow has to read the text as Ghostty drew it, before the navy changes the
blends, so it lives in `aoc.glsl` and not in a pass of its own. A shader sees only pixels, so the marking is by color: a marker is a theme
color moved a few steps in blue, which looks the same, and glows in its own
color. Ghostty converts colors to Display P3 before shaders see them, so the
`MARKERS` table holds the P3 value each marker arrives as; `check` recomputes
them from the hex in each comment and refuses one closer than 4 steps to its
theme color. Ghostty blends a letter's edges into its background along a
straight line (`alpha-blending = native`), so a pixel on the line from its
background to a marker is that much covered by marked text: curves and thin
strokes glow as much as straight stems, and the theme color's own blends stay
apart. Who draws in markers: `.tmux.conf` (session name, active tab),
`.config/fish/conf.d/glow.fish` (commands), `.claude/hooks/statusline.js`
(project directory, cost, context), and the nvim config in `~/dotfiles/nvim`
(functions, types). Not yet tried on an external display or with another
`window-colorspace`.

Marked text in other presets, their highlights: VHS draws marked text as the VCR's on-screen display, sharp over the
tape, with "PLAY ▶" for a few seconds after the window gets focus; Thermal
Camera makes it the hottest text; Amber CRT and Matrix show it in bright
intensity; Game CRT in stronger colors with a bloom of its own; Acid in a
faster rainbow with a pulsing glow. Each carries a copy of the detection
(`markAt`, which finds a letter's background by a vote along its row, cheaper
than aoc's glow spiral) and of `MARKERS`, which `check` checks in every preset.

Each effect brings its own cursor instead of the default cursor shader
(`../manga_frozen.glsl`): `// ghostty-fx-cursor:` lines name shaders from
`cursor/` that run before the effect, `// ghostty-fx-config:` lines add Ghostty
settings:

| Effect | Cursor |
|---|---|
| Bloom | `teleport`: dissolves and beams in on jumps, shimmers when typing |
| Color CRT | block with a soft glow that follows the cursor's blinking, in any app, a faint ghost on moves, and a phosphor wireframe of the cursor sweeping to the new position on longer ones (`pulse`) |
| Game CRT | block, sprays a cloud of flickering signal `grain` along the path |
| Matrix | block, glyph rain: a faint rain falls in the background all the time; typed characters form and start a new, brighter stream; after jumps the new cell forms and new streams appear around it, closest first (`glyphs`) |
| Amber CRT | block that switches off and on like an old tube (`power`) |
| VHS | `glitch`: torn lines, static, inverted and color-shifted blocks scattered along the path; bigger jumps break more, longer, and the breaks hop around |
| Acid | `echoes`: rainbow outlines trailing the cursor |
| Thermal Camera | thin bar, spot-meter crosshair, residual heat (in `thermal.glsl`) |
| Advent of Code | gold block; small gold `stars` pop out and fall on moves, long jumps leave a trail of sparkles |

`order` sets the rotation order (one id per line); shaders not listed there
come after, alphabetically. A new preset also gets its id in `order`, then its battery cost
measured with the others (see [Battery cost](#battery-cost)).

## Changing a shader

From `.config/ghostty` in the checkout:

```sh
python3 tools/shader.py check                         # all stages; needs glslangValidator (brew: glslang)
uv run --with moderngl --with pillow tools/shader.py preview matrix /tmp/matrix.png --move 1 0 --age 0.6
```

`check` also compares `aoc.glsl`'s `CELL_HEIGHT` with `adjust-cell-height` in `config`: Ghostty passes shaders no cell size, so the Advent lights find the rows from the cursor, which keeps the font's height.

`preview` renders the declared cursor → FX chain (or `off` for the default shader) on a synthetic macOS terminal: glass, opaque app panel, dim comments and a letter under the cursor. `--move RIGHT DOWN` is in cells; `--age` is seconds since the move. Try `--move 1 0` while typing and after the pause, `--move -40 1` for Enter/wrap, and `--move 20 8` for a jump. Compare `--cursor block`, `bar` and `hidden`. The preview never writes `fx.conf` or signals running terminals. A compiler pass checks GLSL; a still cannot validate Metal, native glass, actual blinking or motion timing.

- **Direction and grids:** in this macOS setup increasing fragment Y goes **down**. The cursor rectangle spans `y - height` to `y`. Anchor ambient rain to screen pixels, independent of cursor position. A bar/underline rectangle is not a reliable cell-size measurement. Check that distant columns stay put on a jump and a mode switch.
- **Input is positions, not keystrokes:** Enter, Home, scrolling or a tmux pane switch can resemble a long jump on one row. Keep those responses bounded. Keep text at its original coordinates in reading-oriented presets: moving pixels doesn’t move mouse hit targets. Runtime padding only applies to new terminals in Ghostty 1.4.
- **Time:** try `--time 3` and the default `1000003`. Bound hash seeds *before* multiplying by frame rate; use a stable hash (see `cursor/glyphs.glsl`). Compute animation age from the original timestamps. Wrapping the seed does not recover the precision of the clock itself.
- **Light and text:** for glass, keep empty pixels transparent and use premultiplied RGBA. For an opaque preset, composite over `iBackgroundColor` before recoloring, so empty shell cells don’t become black. Preserve the letter under a lit block, and test the dark blink phase: the app can draw the cursor itself.

## Performance

While an effect is on, every Ghostty window redraws at the display's rate (120 Hz here), focused or not (`custom-shader-animation = always`), and WindowServer blends the glass behind each new frame. That redrawing costs about as much as a cheap effect, before the effect does anything: on an M4 Pro with two windows, GPU utilization was 36% with effects off, 52% for an effect that changes nothing, and 68% for Advent of Code.

```sh
uv run --with moderngl --with pillow tools/shader.py bench                 # all presets, offline
uv run --with moderngl --with pillow tools/shader.py bench aoc --age 0.1   # just after a cursor move
uv run --with moderngl --with pillow tools/shader.py bench --image shot.png
python3 tools/shader.py measure blank aoc off                              # live, about 25 s each
sudo python3 tools/shader.py measure --power --rounds 3 aoc aoc:HIGHLIGHTS=false   # GPU power, alternating
```

`bench` times each preset's whole chain (cursor stages, then the effect) on the GPU with timer queries, at three times the preview's size or on a screenshot of a real window (`--image`, which matters for effects that look at text). It defaults to an idle cursor; `--age 0.1` times the cursor animations. It reads back a pixel of every frame: a frame nobody reads may be skipped by the driver and then measures as nearly free. Its numbers come from OpenGL and rank presets; Ghostty renders with Metal.

`measure` switches the running Ghostty through `ghostty-fx`, waits for it to settle, samples the GPU utilization macOS reports (what Activity Monitor and Stats show) and switches back. Under load macOS raises the GPU's clock, so utilization stops telling heavy effects apart near 80%: `--power` (as root, for `powermetrics`) samples the GPU's power and clock instead, the measure that counts for the battery, and the whole Mac's draw from its battery controller (which updates about once a minute: the Mac's overall draw, not a preset's). `--rounds` alternates the presets several times and adds a median per preset, as single samples vary with whatever else runs. `blank` is an effect that changes nothing, created only for the run, so the difference to it is the effect's own cost. A preset can be measured with its constants changed, `preset:NAME=value,...`, from a temporary copy: a way to try a tuning, or to see what one part of an effect costs, without editing the shader. Keep Ghostty in front and leave the Mac alone meanwhile: what other apps draw ends up in the numbers too, so `measure` leaves out samples taken while another app was in front. The effects themselves keep running in every window, focused or not. Utilization overstates small loads, since the GPU clocks down when it is lightly used. Advent of Code's glow showed that fewer screen reads do not always save power: with 12 instead of 16 wide taps the GPU ran slower for longer, at the same power.

What costs: reads of the screen texture inside per-pixel loops (glow, blur, looking for text around a pixel). Skip them where the result does not show (on text, far from text, outside a strip), sample fewer points, and avoid searches that every pixel of a column repeats. Arithmetic per pixel is cheap next to that, and so is a cursor shader that returns early while the cursor rests. A cursor animation that spends its time on every pixel of the screen should first check whether the pixel is within reach of what it draws (the stars' flight, a trail along the path): a bound that leaves out only light below half a level of 255 keeps the result identical. The 24-point bloom spirals (`bloom`, `crt-*`, `matrix`) are not that easy: half the points shows as offset copies of the letters, and probing a few points to skip uniform areas leaves dark holes next to thin glyphs.

## Battery cost

What each preset costs in battery time, measured over all presets, written into each preset's header and shown on a page with a live preview of every preset. After adding or changing a preset, from `.config/ghostty`:

```sh
sudo python3 tools/shader.py measure --power --rounds 3 --json tools/power.json all   # about 15 min
python3 tools/shader.py headers   # each preset's "// Power:" lines, from tools/power.json
python3 tools/shader.py page -o ~/Documents/claude-artifacts/env/ghostty-fx-power.html
```

`measure` needs root, so the person at the Mac runs it in their own terminal, with Ghostty in front and the screen showing typical work; it keeps the display awake, and Ctrl-C stops it with what it has. `all` is `off`, `blank` and every preset in the switcher's order; variants can follow, such as `aoc:GLOW=false`. `off` still runs the default cursor shader (`../manga_frozen.glsl`), so each number is what a preset adds to keeping just that cursor; the cursor shader's own cost is left unmeasured, as it draws only for a moment after the cursor moves and returns early otherwise. The JSON keeps every sample, the medians, the date and the battery's capacity; `tools/power.json` is the last full run, committed with the headers it produced.

`headers` writes, after each preset's `ghostty-fx` lines, its GPU power over effects off and what that costs in battery time for a Mac drawing the run's median, and replaces the lines of an earlier run. `page` writes a standalone page from `tools/power-page.html`: a battery gauge for a load the slider sets (idle to heavy, with the run's median as "light"), the presets with their extra power, and the chosen one running live on a fake terminal whose content follows the load. The preview runs the same shader chains in WebGL2 (GLSL ES; `WEBGL_FIXES` in `shader.py` lists the few int-to-float spots it patches), with the terminal's colors converted to Display P3 as Ghostty hands them to shaders, so the glow markers work. `--split preset:NAME=value` shows the part of a preset's cost that a measured variant does without: what a feature costs, or what a change saved.

The last run (3 December 2026, M4 Pro, external 1440p monitor at 1×, on AC, the Mac drawing about 7.2 W): 110 mW for Color CRT, 260 to 340 mW for VHS, Thermal Camera and Acid, 600 to 670 mW for the bloom spirals (Amber CRT, Matrix, Game CRT, Bloom) and Advent of Code, whose glow is 390 mW of its 672. So the costliest presets take about 9% of the battery time. The built-in screen has about 60% more pixels than that monitor, so the presets likely cost somewhat more there.
