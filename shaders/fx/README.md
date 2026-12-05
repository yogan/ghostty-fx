Full-screen effect shaders, switched on demand with `ghostty-fx` (see
`~/env/bin/ghostty-fx`), bound in `.hammerspoon/init.lua` to Ctrl+Shift+Cmd
and the arrows while Ghostty is frontmost: Right/Left for the next/previous
effect, Up for on/off, Down for accents. The alert, as wide for every effect,
shows the effect's name, with ✦ while its accents show, and under it what
the effect adds on this display in all and, dimmed, what of it the accents
take (from its Power lines, see Battery cost), in gold as a warning while
they show on battery or a dense display, where they cost much more.

Accents: text the apps mark glows or stands out (see Advent of Code and
"Marked text in other presets" below). An effect has them behind its `const
bool ACCENTS`; with them off, `ghostty-fx` runs a copy with the switch set
(`~/.config/ghostty/fx-run/`). One switch serves all effects. They are most of
such an effect's cost, and on a dense display they add 7 to 9 W in most
presets (see Battery cost): over 400 million pixels per second, such as the built-in one (3024 × 1964 at
120 Hz, three times a 1440p monitor at 60 Hz) or a 4K monitor. So while any
screen is dense (Ghostty runs one shader for all its windows), and on battery,
accents are off, but where the effect costs less than 3 W with them there as
measured (`CHEAP_W` in `ghostty-fx`, from the preset's Power lines; now Advent of Code and VHS):
what the battery pays, all in, and far from the 1 W the readings swing by. The
FX page shows those rows' star green. Hammerspoon tells `ghostty-fx power battery|ac` on unplug
and plug, `display dense|normal` as screens change, and both once at start.
Down there turns accents on until neither holds any more. See Battery cost for why.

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

Advent of Code also lights up text the apps mark (its accents,
`ACCENTS`; its other parts switch off one by one for measuring:
`FALLING_SNOW`, `SNOW_PILE`, `STAR_FIELD`, `FAIRY_LIGHTS`): a little from
within, and a glint runs out along it from where a big or middle-sized
snowflake lands on it, like light catching tinsel. The glints read the snow's
layers (`SNOW_NEAR`, `SNOW_MID`) as the snow does, so they follow any change to it.
The light has to read the text as Ghostty drew it, before the navy changes the
blends, so it lives in `aoc.glsl` and not in a pass of its own. A shader sees only pixels, so the marking is by color: a marker is a theme
color moved a few steps in blue, which looks the same, and lights up in its own
color. Ghostty converts colors to Display P3 before shaders see them, so the
`MARKERS` table holds the P3 value each marker arrives as; `check` recomputes
them from the hex in each comment and refuses one closer than 4 steps to its
theme color. Ghostty blends a letter's edges into its background along a
straight line (`alpha-blending = native`), so a pixel on the line from its
background to a marker is that much covered by marked text: curves and thin
strokes light up as much as straight stems, and the theme color's own blends stay
apart. Who draws in markers: `.tmux.conf` (session name, active tab),
`.config/fish/conf.d/glow.fish` (commands), `.claude/hooks/statusline.js`
(project directory, cost, context), and the nvim config in `~/dotfiles/nvim`
(functions, types). AoC also accepts some ordinary muted text as a partly covered
marker. This is intentional: it lets snow glint on OpenCode's Macchiato footer.
Acid requires a nearby solid marker and does not give that footer a rainbow.

Marked text in other presets, their accents: VHS draws marked text as the VCR's on-screen display, sharp over the
tape, with "PLAY ▶" for a few seconds after the window gets focus; Thermal
Camera makes its letters white-hot, with heat stirring behind them; Amber CRT
and Matrix show it in bright intensity; Game CRT in stronger colors, with
ghosts of it drifting around it, glitching in spells now and then; Acid in a faster rainbow that swells slowly.
Each carries a copy of `MARKERS`, which `check` checks in every preset, and of
the detection. Acid's is `markAt`, as aoc's: it finds a letter's background
by a vote along its row and tells its soft edges too. The others tell marked
letters by their stems, a pixel in a marker's own color: one read, cheap
enough for every point of the heat Thermal spreads and of Game CRT's bloom;
Amber CRT, Matrix and VHS take the pixels beside the stems too (`nearMarker`,
five reads), so the letters' edges come along, a little grainy. Amber CRT,
Matrix and Game CRT now classify stems once in the cursor pass, after drawing
the cursor. Their final stage reads the tag instead of comparing each tap with
every marker. Matrix preserves glass coverage; the other two composite over
the background before storing the tag. Treat each tagged cursor and its effect
as a pair, including when compiling the accents-off chain.

Each effect brings its own cursor instead of the default cursor shader
(`../manga_frozen.glsl`): `// ghostty-fx-cursor:` lines name shaders from
`cursor/` that run before the effect, `// ghostty-fx-config:` lines add Ghostty
settings:

| Effect | Cursor |
|---|---|
| Bloom | `teleport`: dissolves into soft sparkles and beams in on jumps, glows softly when typing |
| Color CRT | block with a soft glow that follows the cursor's blinking, in any app, a faint ghost on moves, and a phosphor wireframe of the cursor sweeping to the new position on longer ones (`pulse`) |
| Game CRT | block, sprays flickering signal `grain` along the path that flies apart every way, from where it was first to where it lands last, and ghosts of the text around where it lands blip out there, jittering; typing sheds a few specks |
| Matrix | block cursor, bright and glowing like marked text; text in the film's green, colors as shades of it (warm ones yellow-green, cool ones a darker green); background black; glyph rain in katakana-like brush strokes, leading glyphs pale and glowing: a faint, glowing rain falls in the background all the time, its glyphs glittering, slowly swelling and thinning without a noticeable rhythm, one string in five with a bright leading glyph (those stammer together now and then, and some glare, pale and glowing, where no text is near), with short fragments turning up in the middle, also across panels an app paints darker (btop); typed characters form, and some start slightly brighter streams a moment later that keep falling while typing goes on; jumps scramble the rain's glyphs along the way and send drops down some of the columns crossed, one after the other, then land with a few glyphs around the new cell and new streams, closest first; cursor glyphs keep off text, and the rain stays dimmer than glowing marked text (`glyphs`) |
| Amber CRT | block that switches off and on like an old tube (`power`) |
| VHS | `glitch`: torn lines, static, inverted and color-shifted blocks scattered along the path; bigger jumps break more, longer, and the breaks hop around |
| Acid | `echoes`: rainbow outlines trailing the cursor |
| Thermal Camera | thin bar, spot-meter crosshair, residual heat (in `thermal.glsl`) |
| Advent of Code | gold block; small gold `stars` pop out and fall on moves, long jumps leave a trail of sparkles |

`order` sets the rotation order (one id per line); shaders not listed there
come after, alphabetically. A new preset also gets its id in `order`, then its battery cost
measured with the others (see [Battery cost](#battery-cost)).

Sizes in pixels (scanlines, masks, grain, glows, flakes) are given for a 1×
screen and multiplied by `pixelScale()`: 2 on Retina, so the built-in display
shows a preset as a 1440p monitor does, not at half the size. Ghostty gives
shaders no scale; the cursor's height does (the font's, 26.4 pixels at 1× for
`font-size = 20`: `CURSOR_HEIGHT_1X`), rounded, and 2 while the cursor gives
none. Sizes in rows or cells follow the cursor anyway. Every shader that uses
it carries the same copy; `check` keeps them alike and in step with
`font-size`. At 1× the presets draw exactly what they drew before.

Bloom's halo uses both rectangle dimensions instead of branching on the cursor
style: on `r`/`Esc` the style can change before the rendered glyph does. If its
size is ambiguous, Bloom tries the previous rectangle on the same surface.
Ghostty 1.4 supplies no backing-scale uniform; when both rectangles are
undecidable, Bloom falls back to 2×. The original halo kernel is unchanged.

## Changing a shader

From `.config/ghostty` in the checkout:

```sh
python3 tools/shader.py check                         # all stages; needs glslangValidator (brew: glslang)
uv run --with moderngl --with pillow tools/shader.py preview matrix /tmp/matrix.png --move 1 0 --age 0.6
uv run --with moderngl python3 -m unittest discover -s tests   # tests; without moderngl the GL ones skip
```

`check` also compares `aoc.glsl`'s `CELL_HEIGHT` with `adjust-cell-height` in `config`: Ghostty passes shaders no cell size, so the Advent lights find the rows from the cursor, which keeps the font's height.

`preview` renders the declared cursor → FX chain (or `off` for the default shader) on a synthetic macOS terminal: glass, opaque app panel, dim comments and a letter under the cursor. `--move RIGHT DOWN` is in cells; `--age` is seconds since the move. Try `--move 1 0` while typing and after the pause, `--move -40 1` for Enter/wrap, and `--move 20 8` for a jump. Compare `--cursor block`, `bar` and `hidden`. The preview never writes `fx.conf` or signals running terminals. A compiler pass checks GLSL; a still cannot validate Metal, native glass, actual blinking or motion timing.

- **Direction and grids:** in this macOS setup increasing fragment Y goes **down**. The cursor rectangle spans `y - height` to `y`. Anchor ambient rain to screen pixels, independent of cursor position. A bar/underline rectangle is not a reliable cell-size measurement. Check that distant columns stay put on a jump and a mode switch.
- **Cursor size from its shape, never its style:** Ghostty 1.4 switches `iCurrentCursorStyle` from terminal state before `iCurrentCursor` gets the new glyph's rectangle, so for a moment they disagree: nvim's `r` (replace) reports a block style with an underline's few-pixel rectangle, or the other way round. Read the font's height as `c.z > c.w ? c.z * 2.2 : c.w` (wider than tall is an underline, a cell wide: 0.6 em of a 1.32 em row), never as `c.w` alone (an underline's is a few pixels, which shrank Thermal's heat, Pulse's glow and Grain's spray), give underline and block the same row (`floor(height * CELL_HEIGHT + 0.5)`) so a switch moves no grid, and for a grid that must stay put across the screen (Matrix's rain) take the previous cursor's exact height right after a switch to an underline, and snap it to a whole font size at the display's scale (`rainRow()` in `cursor/glyphs.glsl`): a block's height and an underline's width disagree by a fraction of a pixel, which adds up over a hundred columns, while Cmd +/- still resizes it, tell a bar by `c.z < 0.3 * height`, and compare old and new style only to notice a switch. Trusting the style once collapsed Matrix's rain into hairlines and changed every `pixelScale()`; `tools/shader.py check` refuses any `CURSORSTYLE_` in a shader. Try a mode switch in nvim (`r`, insert, visual) with every preset.
- **Input is positions, not keystrokes:** Enter, Home, scrolling or a tmux pane switch can resemble a long jump on one row. Keep those responses bounded. Keep text at its original coordinates in reading-oriented presets: moving pixels doesn’t move mouse hit targets. Runtime padding only applies to new terminals in Ghostty 1.4.
- **Time:** try `--time 3` and the default `1000003`. Bound hash seeds *before* multiplying by frame rate; use a stable hash (see `cursor/glyphs.glsl`). Compute animation age from the original timestamps. Wrapping the seed does not recover the precision of the clock itself.
- **Light and text:** for glass, keep empty pixels transparent and use premultiplied RGBA. For an opaque preset, composite over `iBackgroundColor` before recoloring, so empty shell cells don’t become black. Preserve the letter under a lit block, and test the dark blink phase: the app can draw the cursor itself.

## Performance

**Keep `custom-shader-animation = always` for animated presets.** Repeated tests on this setup ruled out `true`: as soon as another window takes focus, animation stops in the previously focused terminal, even when it is still visible beside the active window or on another monitor. Even with Ghostty focused, Advent of Code's snowfall dropped to roughly one frame per second while idle. Moving the mouse or pressing a key triggered extra redraws but did not sustain smooth motion. When comparing shader optimizations, keep `always` enabled so a lower redraw rate cannot pass for cheaper frames.

While an effect is on, every Ghostty window redraws at the display's rate (120 Hz here), focused or not (`custom-shader-animation = always`), and WindowServer blends the glass behind each new frame. That redrawing costs about as much as a cheap effect, before the effect does anything: on an M4 Pro with two windows, GPU utilization was 36% with effects off, 52% for an effect that changes nothing, and 68% for Advent of Code.

```sh
uv run --with moderngl --with pillow tools/shader.py bench                 # all presets, offline
uv run --with moderngl --with pillow tools/shader.py bench aoc --age 0.1   # just after a cursor move
uv run --with moderngl --with pillow tools/shader.py bench --image shot.png
python3 tools/shader.py measure blank aoc off                              # live, about 25 s each
sudo python3 tools/shader.py measure --power --rounds 3 aoc aoc:ACCENTS=false   # GPU power, alternating
```

`bench` times each preset's whole chain (cursor stages, then the effect) on the GPU with timer queries, at three times the preview's size or on a screenshot of a real window (`--image`, which matters for effects that look at text). It defaults to an idle cursor; `--age 0.1` times the cursor animations. It reads back a pixel of every frame: a frame nobody reads may be skipped by the driver and then measures as nearly free. Its numbers come from OpenGL and rank presets; Ghostty renders with Metal.

`measure` switches the running Ghostty through `ghostty-fx`, waits for it to settle, samples the GPU utilization macOS reports (what Activity Monitor and Stats show) and switches back. Under load macOS raises the GPU's clock, so utilization stops telling heavy effects apart near 80%: `--power` (as root, for `powermetrics`) samples the GPU's power and clock instead, the measure that counts for the battery, and the whole Mac's draw from its battery controller (which updates about once a minute: the Mac's overall draw, not a preset's). `--rounds` alternates the presets several times and adds a median per preset, as single samples vary with whatever else runs. `blank` is an effect that changes nothing, created only for the run, so the difference to it is the effect's own cost. A preset can be measured with its constants changed, `preset:NAME=value,...`, from a temporary copy: a way to try a tuning, or to see what one part of an effect costs, without editing the shader. Keep Ghostty in front and leave the Mac alone meanwhile: what other apps draw ends up in the numbers too, so `measure` leaves out samples taken while another app was in front. The effects themselves keep running in every window, focused or not. Utilization overstates small loads, since the GPU clocks down when it is lightly used. Advent of Code's glow showed that fewer screen reads do not always save power: with 12 instead of 16 wide taps the GPU ran slower for longer, at the same power.

What costs: reads of the screen texture inside per-pixel loops (glow, blur, looking for text around a pixel). Skip them where the result does not show (on text, far from text, outside a strip), sample fewer points, and avoid searches that every pixel of a column repeats. Arithmetic per pixel is cheap next to that, and so is a cursor shader that returns early while the cursor rests. A cursor animation that spends its time on every pixel of the screen should first check whether the pixel is within reach of what it draws (the stars' flight, a trail along the path): a bound that leaves out only light below half a level of 255 keeps the result identical. The 24-point bloom spirals (`bloom`, `crt-*`, `matrix`) are not that easy: half the points shows as offset copies of the letters, and probing a few points to skip uniform areas leaves dark holes next to thin glyphs. Most costly of all is telling, at every point of a loop, whether it is marked text (a vote for its background, a fit to each theme color): the glows around marked text that the accents had until December 2026 took 4 to 10 ms of GPU time per frame on the built-in display, at 120 Hz in 8.3 ms per frame. Asking only whether a point lands on a letter's stem, a marker's own color, is one read.

Ghostty's `iTime` counts from its start: after hours of it, noise and hashes fed with it fall apart (their `sin` loses precision), and the effect goes flat. Feed them a clock that wraps, `mod(iTime, 600.0)`; where the jump at the wrap would show, blend across it (Thermal's blobs). A float clock also gets coarse after days, steps of about 8 ms after one, which no shader can mend.

## Battery cost

What each preset costs in battery time: measured live, written into each preset's header and shown on the FX page with a live preview of every preset.

**Measuring** is one tool: `tools/watch-power.py`, which runs `tools/compare-power.py run`, which samples through `shader.py measure --power`. It measures each preset's complete chain from `--baseline` (default `HEAD`, so: your uncommitted changes) and from the working tree side by side, each pair next to each other and the sweep reversed on alternate rounds, each against the same round's effects off. Use it alike for an optimization, a check whether a new effect costs more or less, and refreshing the FX page. From `.config/ghostty`, in your own Ghostty terminal (it needs root), with the same windows and representative text visible, the cursor idle and Ghostty in front; stop the review lab first:

```sh
sudo -v && caffeinate -di python3 tools/watch-power.py --setup builtin          # built-in display alone
sudo -v && caffeinate -di python3 tools/watch-power.py --setup dual-external    # the two monitors
```

`--presets crt-amber matrix` measures only those (default: every preset, and `icy`, the default cursor alone); `python3 tools/compare-power.py plan --setup builtin` prints the cases and the minimum duration without switching anything (all presets: about 44 min). `watch-power.py` stops the run, restoring the selection, if Ghostty loses focus, the screen locks or the screen saver starts, and logs start and end to `~/Library/Caches/ghostty-power-watch.log`; the terminal shows one progress line, redrawn in place, and the FX page shows the run's progress too. Each run writes `tools/paired-runs/<setup>/<run>/comparison.json` and `.html` (not tracked): old and new GPU watts above effects off and `saved_w`, the median of paired old minus new (negative: the new version uses more), with its range across rounds (not a confidence interval).

**Updating the FX page:** a run stays out of the FX page until you keep it. Once a preset's change is kept, turn each display's latest run into a profile, then write the headers and the page, and commit the profiles and headers with the change:

```sh
python3 tools/compare-power.py profile --comparison tools/paired-runs/builtin/<run>/comparison.json --output tools/power-builtin-<date>.json
python3 tools/compare-power.py profile --comparison tools/paired-runs/dual-external/<run>/comparison.json --output tools/power-external-<date>.json
python3 tools/shader.py headers   # each preset's "// Power" lines, from every tools/power*.json
python3 tools/shader.py page -o ~/Documents/claude-artifacts/env/ghostty-fx.html
```

A profile is the run's new chains with their effects-off readings, the GPU's busy share and clock included (runs from before 6 December 2026 kept only GPU power). Per display, the newest profile leads and older ones fill the presets it lacks, so a run of only the changed presets suffices. With only one display at hand (on the road), profile that one, and say in the commit which display still shows older figures. A preset in no revision yet can't be paired: measure it with `sudo python3 tools/shader.py measure --power --rounds 3 --json tools/power-<display>-<date>.json off <preset> <preset>:ACCENTS=false` (the second only if it has accents).

`measure` needs root, so the person at the Mac runs it in their own terminal, with Ghostty in front and the screen showing typical work; it keeps the display awake, shows in a terminal a bar with the step under way and the time left, and Ctrl-C stops it with what it has, then without writing the JSON, so a stopped run does not replace a full one. It first checks that the system is quiet (no other app using the GPU, such as a browser playing a video; this page pauses its preview while `measure` runs) and records whether the Mac ran on AC power or battery and whether external monitors were connected (`display`: `external`, or `builtin` with the built-in display alone). It measures each preset in full, also where `ghostty-fx` would turn accents off (`GHOSTTY_FX_ACCENTS=on`). `all` is `off`, `blank` and every preset in the switcher's order, each with accents and, where it has them, without (`vhs:ACCENTS=false`); variants can follow, such as `aoc:FAIRY_LIGHTS=false` (the preset with a constant changed). `off` still runs the default cursor shader (`../manga_frozen.glsl`), so each number is what a preset adds to keeping just that cursor; the cursor shader's own cost is left unmeasured, as it draws only for a moment after the cursor moves and returns early otherwise. The JSON keeps every sample, the medians, the date, the power source, the display and the battery's capacity; `tools/power-external.json` is the last full run with the external monitors (on AC) and `tools/power-builtin.json` the last on the built-in display (on battery), and `tools/power-*-2026-12-05.json` the profiles of the paired runs that followed, committed with the headers they produced; `headers` and `page` read every `tools/power*.json`, per display the newest run first (the largest of a day), and fill what it lacks from older or smaller ones, each against its own effects off. Its `mac` readings, what the battery controller says the whole Mac draws, are no measure of a preset: on battery they lag by minutes, and on AC they include charging.

`headers` writes, after each preset's `ghostty-fx` lines, its GPU power over effects off with the external monitors and on the built-in display, plain and with accents, and replaces the lines of an earlier run. `page` writes the FX page, a standalone page from `tools/fx-page.html`, from both runs (a switch on the preview, shown on hover as a video player's controls, where a green dot marks the display Ghostty is on, or a bar's icon or the bar itself, picks the display): a battery gauge for a load the slider sets, in battery time or what the Mac draws (a time / power switch), its charge followed, as in the list's bars, by what the effect drains and then what its accents do (while off, only their figure, where it fits), the loss written inside the battery, the gauge full at what that load gives with effects off, so an effect's drain shows as its share of that time at any load (idle to heavy, "light" being 7.2 W, `--light-w`), the presets with their extra power on both displays, a bar each on one scale, the picked display's in full and the other quieter, each on a line of its own that picking one does not move; under 0.5 W the gauge says at most what 0.5 W would take, as the readings cannot tell less from nothing; and its cost beside it, yellow from 3 W and red from 8 W (an FX switch, an Accents switch, which does nothing while effects are off; a bar shows in orange what accents add, hatched while off; how busy the GPU was, in the row's tooltip), and the chosen one running live on a fake terminal whose content follows the load. That terminal is a maximized Ghostty window on the built-in display (`WINDOW` in the page: the screen in points, less menu and title bar) at config's font size, scaled to the card's area so it has about as many cells as there, on either display, as a point looks about as large on the 1440p monitor and the font keeps its size when the display changes; − and + step the size as Cmd − and Cmd + do. The switch also sets the preview's pixel scale (1× for the monitors, 2× for the built-in display; the effects run at that scale and a last pass lays its pixels onto the screen's as sharp squares, alike at any browser zoom), so a preset looks as it does there; the preview's rows are the cursor's height 8% taller, rounded as the shaders round it, so they find the rows as in Ghostty. The row Ghostty runs carries a green dot. Picking a row or a switch previews: Apply, beside the FX and Accents switches at the head of the list (the display, the font size and the load slider are on the preview, shown on hover as a video player's controls) and dimmed while there is nothing to apply, lights up, a switch set otherwise than in Ghostty is dashed, and Apply opens `hammerspoon://ghostty-fx?preset=…&accents=…`, which Hammerspoon hands to `ghostty-fx` (the browser asks once whether the page may open Hammerspoon). It opens on what Ghostty runs, the display and the accents, and follows them: `ghostty-fx` writes them to `~/.config/ghostty/fx-state.js`, which the page loads as a script every 2 seconds (a page from a file may load scripts from files, but not read them). While `measure` runs, `ghostty-fx` says so there (`GHOSTTY_FX_MEASURING=on`), and the page pauses its preview, which would use the GPU; `measure` waits for it before its quiet check. The preview and the polling also stop while the page's tab is in the background. The preview runs the same shader chains in WebGL2 (GLSL ES; `WEBGL_FIXES` in `shader.py` lists the few int-to-float spots it patches), with the terminal's colors converted to Display P3 as Ghostty hands them to shaders, so the glow markers work.

The last runs (M4 Pro), GPU power over effects off, which the headers carry per preset:

- External (5 December 2026, profile of the paired run, on AC, two 1440p monitors at 1× and 60 Hz; Color CRT and Thermal from 4 December): the GPU stays at its lowest clock (338 MHz) for nearly everything, where power barely tells the presets apart, and several read below effects off (shown as 0). What registers: Game CRT's accents 0.76 W, Thermal 0.5 to 0.7 W, Acid's accents 0.46 W, Color CRT 0.15 W, Bloom 0.1 W. How busy the GPU is shows more: effects off 32%, the presets 38 to 66%, most in Thermal and in Game CRT with accents.
- Built-in (5 December 2026, profile of the paired run, on battery, 3024 × 1964 at 120 Hz: about three times the pixels per second; Color CRT and Thermal from 4 December): that run's screen kept the GPU busier than the 4 December one (the earlier Amber CRT accents read about 19 W, against 10 W then), so the two presets from 4 December likely read low beside the rest. Without accents the presets add 0.4 W (VHS) to 2.1 W (Acid), Thermal 3.6 W. With accents Advent of Code adds 0.9 W, VHS 1.1 W, Amber CRT and Matrix 1.6 W each, Thermal 8.4 W, Game CRT 15.8 W and Acid 17 W. Hence accents off there in Game CRT, Acid and Thermal, on in the others. The profile has no GPU busy share: that run kept only GPU power.

A GPU at its limit, as the earlier accents kept it (Amber CRT and Matrix 21 to 23 W, VHS 15 W), also drops frames (the display's 8.3 ms per frame are not enough), so Ghostty stutters and lags a little when typing, other apps that draw with the GPU can stutter, and the Mac warms up. The display, not the power source, makes the difference: on AC with the built-in display alone (`tools/power-builtin-ac.json`, 4 December 2026) effects off keeps the GPU 53% busy at 1.1 W, and the earlier accents added as much as on battery (Advent of Code 24.5 W, VHS 14.3 W, Thermal 23.5 W; without them 0.15, 0.18 and 4.0 W). `tools/power-aoc-builtin.json` adds Advent of Code without some of its parts (the lights, snow and stars cost nothing measurable), and `tools/power-aoc-external.json` showed that the screen's content counts too (Advent of Code's earlier accents took 2.4 W one day, 1.26 W in the full run).
