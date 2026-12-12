Full-screen effect shaders, switched on demand with `ghostty-fx` (see
`bin/ghostty-fx`), bound in `hammerspoon/ghostty_fx.lua` to Ctrl+Shift+Cmd
and the arrows while Ghostty is frontmost: Right/Left for the next/previous
effect, Up for on/off, Down for accents, E for an edited effect's version. The alert, as wide for every effect,
shows the effect's name, with ✦ while its accents show, and under it what
the effect adds on this display as it runs (from its Power lines for this
Mac, see Battery cost) and, dimmed, while Down set accents otherwise than by
default, what that adds ("+4.5 W for accents") or saves ("4.5 W saved").
For an effect whose code differs from what is pushed (comments aside;
committed or not, as a preset counts as released only once pushed), E
switches between the edited file and the pushed one (`ghostty-fx version`,
run from a copy in `fx-run/`), for the effect at hand, as Down does; a third
line says which runs ("✎ Edited version" or "Pushed version"), and the cost
line reads "not measured" while the edited file still carries the pushed
figures for this Mac. The alert shows on the screen Ghostty is on.

Accents: text the apps mark glows or stands out (see Advent of Code and
"Marked text in other presets" below). An effect has them behind its `const
bool ACCENTS`; with them off, `ghostty-fx` runs a copy with the switch set
(`~/.config/ghostty/fx-run/`). They are most of such an effect's cost, and on
a dense display, over 400 million pixels per second, such as the built-in one
(3024 × 1964 at 120 Hz, three times a 1440p monitor at 60 Hz) or a 4K monitor,
some add 4 to 9 W (see Battery cost; before the rework of December 2026 as
much as 20 W, the GPU at its limit, frames dropped and the Mac warm). So each effect starts with accents on, but while a
Ghostty window is on a dense screen (each window renders at its own screen's
size and refresh; one shader serves them all), on AC as on battery, and on battery, only where they add less than 3 W to the effect there (a new or edited preset always, to test it all, as does one not measured; on the FX page its spark takes its badge's green or yellow)
as measured (`CHEAP_W` in `ghostty-fx`, from the preset's Power lines; each Mac by
its own figures: on the built-in display now all but Game CRT, Thermal and,
on the M4 Pro, Matrix): about a fifth of
battery time at a light load, and far from the 1 W the readings swing by.
Hammerspoon tells `ghostty-fx power battery|ac` on unplug and plug, `display
dense|normal` as screens change or Ghostty's windows move between them, and
both once at start. Down switches accents
for the effect at hand only (`fx.override`): the next effect, effects off, or a change of power or display bring
back the defaults. The FX page marks each preset with a spark where accents start on (faint
where off; on hover, what they would add), as `ghostty-fx` has it for the
display Ghostty is on.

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
apart. Who draws in markers is up to the other apps' configs (see Marked text
in the top README); in the author's dotfiles: `.tmux.conf` (session name, active tab),
`.config/fish/conf.d/glow.fish` (commands), `.claude/hooks/statusline.js`
(project directory, cost, context), and the nvim config
(functions, types). AoC also accepts some ordinary muted text as a partly covered
marker. This is intentional: it lets snow glint on OpenCode's Macchiato footer.
Acid takes marked text as the others do (a marker's blend, at least half covered, in the pixel or one beside it).

Marked text in other presets, their accents: VHS draws marked text as the VCR's on-screen display, sharp over the
tape, with "PLAY ▶" for a few seconds after the window gets focus; Thermal
Camera makes its letters white-hot, with heat stirring behind them; Amber CRT
and Matrix show it in bright intensity; Game CRT in stronger colors, with
ghosts of it drifting around it, glitching in spells now and then; Acid in a faster rainbow that swells slowly.
Each carries a copy of `MARKERS`, which `check` checks in every preset, and of
the detection, `isMarker`: a pixel is marked where it is a marker's color
blended with the background, on the line between them and at least half
covered, so a letter's soft edges and thin strokes count too (they often have
no pixel of the marker's own color, especially at 1×), while a theme color a
few steps of blue away does not: one read, cheap enough for every point of
the heat Thermal spreads and of Game CRT's bloom. Acid (`markAt`)
checks the four pixels beside too, on text only, and take the
coverage from the screen as drawn; aoc finds a letter's background by a vote
along its row. Amber CRT, Matrix and VHS take the pixels beside too
(`nearMarker`, five reads). Amber CRT,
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
| VHS | `glitch`: the cursor the off-white of a VCR's on-screen menu; torn lines, static, inverted and color-shifted blocks scattered along the path; bigger jumps break more, longer, and the breaks hop around |
| Acid | `echoes`: rainbow outlines trailing the cursor |
| Thermal Camera | thin bar, spot-meter crosshair, residual heat (in `thermal.glsl`) |
| Advent of Code | gold block; small gold `stars` pop out and fall on moves, long jumps leave a trail of sparkles |
| Clawd in Space | `twinkle`: a jump strews gold pixel stars along the way, each popping up as it passes and twinkling from a dot to a plus, an x and a hollow diamond; typing pops one small star above the cursor (opaque deep space in halftone dots on a plain dark gray: planets shaded by the size of their dots, all lit from the left: a ringed planet lower right, opposite it a crescent moon upper left, its dots largest along the middle of its band, shifting a little from day to day; twinkling stars and sparse drifting dust, every dot pulsing on its own slow beat, most small and a few swelling large, now and then a shooting star; Clawd, a pixel-art critter in a glass bubble helmet, roams the screen with gold stars twinkling around it, tilting into its moves and kicking its legs, watching the cursor and keeping out of a soft bubble around it. It does not lean toward the cursor: a shader keeps no memory, so each move restarts the easing, and a lean would snap whenever a jump is followed by a keystroke; the bubble fades out at the old cell while it opens at the new, so typing barely moves it; the cursor in the critter's terracotta; marked text gold with a terracotta glow) |
| Rain | `raindrops`: the cursor a small sign in a see-through lamp-lit amber instead of the theme's color, glowing, with a faint rippling reflection; at rest a drop gathers under it and runs down; typing splashes a ring and beads, a jump slides a drop along a sagging way, leaving a thin rivulet that beads up and dries, and lands with a soft ring (Rain: a night window pane, fogged a little clearer than the glass, with beads that cling in drifting patches, flat drops that run and wipe trails, city lights smeared into tall streaks behind and rare soft lightning; marked text as neon whose light glows in the drops below; the two stages are a tagged pair, as Matrix's) |
| Aurora | `shimmer`: the cursor a see-through pane of aurora green, breathing slowly, with a soft glow, instead of the theme's color; typing leaves one soft glow of aurora light trailing over the last few letters that slowly lifts and fades once typing stops, a jump appears where it lands with a soft bloom and a glow rising there; now and then the green turns a little toward violet with the aurora (opaque, polar night over a calm lake: a sky of scattered stars of every magnitude and color, twinkling, a Milky Way arching up from a golden core behind the mountains, a dust of tiny stars split by a dark rift, blue to violet at its edges, with rose knots, now and then a satellite, a shooting star about every 40 s; two aurora curtains across the middle of the sky in a soft veil of their light, folding slowly and breaking up, sharp green edges with rays rising into magenta and violet, a broad violet wash high up, more of it now and then, folds drifting and brightening, an airglow green over the horizon, the aurora flaring up and dying down to a faint band for a while; two ranges of snowy alpine mountains, jagged peaks over concave flanks, backlit by the aurora, near silhouettes with a rim of light along their ridges, ribs of rock down the fall lines, the back range paler in the haze, a spruce forest line, the lake mirroring the mountains, their snow and the glow over the horizon, wavering on slow drifting swells and wavelets that catch the glow, green glitter under bright curtains, snowy banks with tall spruces; marked text in the aurora's colors; the two stages are a tagged pair) |

`order` sets the rotation order (one id per line); shaders not listed there
come after, alphabetically. A new preset also gets its id in `order`, then its battery cost
measured with the others (see [Battery cost](#battery-cost)).

Sizes in pixels (scanlines, masks, grain, glows, flakes) are given for a 1×
screen and multiplied by `pixelScale()`: 2 on Retina, so the built-in display
shows a preset as a 1440p monitor does, not at half the size. Ghostty gives
shaders no scale; the cursor's height does, against `CURSOR_HEIGHT_1X` (26.4
pixels), rounded, and 2 while the cursor gives none. That reference sits
between the cursor heights at the sizes Ghostty's windows get on each display
(see [Font size per display](#font-size-per-display)): 29 pixels on a monitor
at 22 pt reads as 1, 45 on Retina at 17 pt as 2. Sizes in
rows or cells follow the cursor anyway. Every shader that uses it carries the
same copy; `check` keeps them alike and makes sure the reference still tells a
monitor at its size (and 2 pt larger) from Retina at its size (and 2 pt
smaller). At 1× the presets draw exactly what they drew before.

Ghostty updates the cursor uniforms only while a cursor is drawn: under an app
that hides it, shaders keep the last one, so a window moved to the other
display keeps the old display's scale (Amber's scanlines blur away on Retina).
Claude Code hides it unless `CLAUDE_CODE_ACCESSIBILITY=1` (set in `~/env`'s
fish `env.fish`), which keeps the real cursor at its input caret, fullscreen
TUI included, and lets the cursor effects run there too.

Bloom's halo uses both rectangle dimensions instead of branching on the cursor
style: on `r`/`Esc` the style can change before the rendered glyph does. If its
size is ambiguous, Bloom tries the previous rectangle on the same surface.
Ghostty 1.4 supplies no backing-scale uniform; when both rectangles are
undecidable, Bloom falls back to 2×. The original halo kernel is unchanged.

## Font size per display

A size that reads well on a 1x monitor looks large on the built-in Retina
display, and Ghostty keeps one size per window. So the Ghostty config binds two
keys nobody presses, F17 to `set_font_size:17` (Retina screens) and F18 to
`set_font_size:22` (1x screens), and `hammerspoon/ghostty_fx.lua` presses the one
for a window's screen when the window opens, when it lands on another screen and
on Cmd+0 (`fitFont`); Cmd +/- in between stay. Measuring runs fit each display
the same way, and the FX page previews each display at its size; both read
the two sizes from those keybinds (`display_font_sizes()` in `tools/shader.py`).
The config's `font-size` is the monitors' size, what a window opens with
until Hammerspoon fits it (and every window gets without Hammerspoon). The
shaders' reference for telling 1x from 2x (`CURSOR_HEIGHT_1X`, 26.4 pixels)
is not tied to it: it sits between the two sizes' cursors, with room either way
(2x down to 15 pt on Retina, 1x up to 29 pt on a monitor), and `check` makes
sure the two sizes keep at least 2 pt of that room. A change of the
two sizes changes the measuring scene's grid, so the runs before it no longer
resume, and its figures want a new run.

## Changing a shader

From the checkout's root:

```sh
python3 tools/shader.py check                         # all stages; needs glslangValidator (brew: glslang)
uv run --with moderngl --with pillow tools/shader.py preview matrix /tmp/matrix.png --move 1 0 --age 0.6
uv run --with moderngl python3 -m unittest discover -s tests   # tests; without moderngl the GL ones skip
```

`check` also compares each shader's `CELL_HEIGHT` (`aoc.glsl`, `crt-amber.glsl`, `cursor/glyphs.glsl`) with `adjust-cell-height` in Ghostty's config (`~/.config/ghostty/config`): Ghostty passes shaders no cell size, so the Advent lights and Amber's scanlines find the rows from the cursor, which keeps the font's height.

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

What costs: reads of the screen texture inside per-pixel loops (glow, blur, looking for text around a pixel). Skip them where the result does not show (on text, far from text, outside a strip), sample fewer points, and avoid searches that every pixel of a column repeats. Arithmetic per pixel is cheap next to that, and so is a cursor shader that returns early while the cursor rests. A cursor animation that spends its time on every pixel of the screen should first check whether the pixel is within reach of what it draws (the stars' flight, a trail along the path): a bound that leaves out only light below half a level of 255 keeps the result identical. The 24-point bloom spirals (`bloom`, `crt-*`, `matrix`) are not that easy: half the points shows as offset copies of the letters, and probing a few points to skip uniform areas leaves dark holes next to thin glyphs. Most costly of all is telling, at every point of a loop, whether it is marked text (a vote for its background, a fit to each theme color): the glows around marked text that the accents had until December 2026 took 4 to 10 ms of GPU time per frame on the built-in display, at 120 Hz in 8.3 ms per frame. Asking only whether a point lands on a letter's stem, a marker's own color, is one read. Telling a marker by its blend with the background (on the line from the background to it, at least half covered; December 2026), so thin strokes and soft edges count too, timed the same offline, yet live on the built-in display with accents (M5, paired with the exact-color test) it saved 8.9 W in Thermal and 3.8 W in Acid (Acid also dropped its vote and 49-tap search), as the background, most pixels, now leaves after one test, and cost 0.3 W in Advent of Code (+23%) and 0.15 W in VHS (+9%), where more pixels now count as marked and get the glow; Amber CRT and Game CRT stayed the same. Kept everywhere for the look. Matrix read +0.5 W with accents, but +0.3 W without them too, where its chain runs the same code as before: about the noise of one Matrix run there, so repeat a run before calling a change of that size real.

Ghostty's `iTime` counts from its start: after hours of it, noise and hashes fed with it fall apart (their `sin` loses precision), and the effect goes flat. Feed them a clock that wraps, `mod(iTime, 600.0)`; where the jump at the wrap would show, blend across it (Thermal's blobs). A float clock also gets coarse after days, steps of about 8 ms after one, which no shader can mend.

## Battery cost

What each preset costs in battery time: measured live, written into each preset's header and shown on the FX page with a live preview of every preset.

**Measuring** is one tool: `tools/watch-power.py`, which runs `tools/compare-power.py run`, which samples through `shader.py measure --power`. It measures each preset's complete chain from `--baseline` (default `@{u}`, what is pushed, so: every change not pushed yet, committed or not; `HEAD` without an upstream) and from the working tree side by side, each pair next to each other and the sweep reversed on alternate rounds, each against the same round's effects off. Use it alike for an optimization, a check whether a new effect costs more or less, and refreshing the FX page. From the checkout's root, in your own Ghostty terminal (it needs root), with the same windows and representative text visible, the cursor idle and Ghostty in front; stop the review lab first:

```sh
sudo -v && caffeinate -di python3 tools/watch-power.py                          # every kind of display connected
sudo -v && caffeinate -di python3 tools/watch-power.py --setup builtin          # built-in display alone
sudo -v && caffeinate -di python3 tools/watch-power.py --setup dual-external    # the two monitors
sudo -v && caffeinate -di python3 tools/watch-power.py --setup both             # the monitors, then the built-in display (lid open)
```

`--setup auto`, the default, takes what is connected: `both` with the built-in display (lid open) and a monitor, else `dual-external` with two monitors, `external` with one, `builtin` with the panel alone. `external` takes any number of monitors (the panel may be on too); `dual-external` measures alike but insists on exactly two and keeps its runs in a folder of their own, so runs with one monitor and with two stay apart.

`--setup both` measures with the monitors, then has Hammerspoon move every Ghostty window to the built-in display (it needs Accessibility access), measures there and puts the windows back, also when stopped; each display's run lands in its own folder, as the separate setups do. `watch-power.py` renews the sudo ticket every minute, so the password is asked once however long the run. Each sample is written as it is taken (`measure --partial`): a run stopped with Ctrl-C, or by losing focus, resumes where it stopped when the same command meets the same conditions (machine, displays, power source, presets, the shaders on both sides, timing; kept in `tools/paired-runs/.resume/`), each resumed stretch after an effects-off reading of its own. A pair whose two sides run the same shaders (nothing changed since `--baseline`) is measured once, as is a preset the baseline lacks (a new one). The run measures a fixed scene of its own (`--no-scene` measures the screen as it is): a tmux window `fx-measure` in the session it runs in, with nvim on `tools/measure-scene/scene.py` (read-only, the cursor on the p of `def parse`; the folder is its language servers' root, `pyrightconfig.json` and `ruff.toml`, so they read nothing beyond it) and beside it a listing of fixed text (`lsd.txt`) over the run's own progress (`compare-power.py follow`, a small dashboard: a title line with the display, the power source and that Ghostty and `fx-measure` stay in front; its readings as a table, each against the round's effects-off reading before it (with `--setup both`, each display's under a rule naming it; no lines for pauses, which the foot shows while they last), and the step under way; at the foot a bar and one line with where the run is, or why it pauses, and the time left and when it ends; redrawn as it changes, from what the FX page reads too), so a run on the built-in display alone shows how far it is while the scene stays in front; a run never resumes onto a changed scene (its layout and files are part of the resume key); on each display Hammerspoon gives the window that display's font size (`fitFont`, as when a window lands on a screen: 17 pt on the built-in display, 22 pt on the monitors, see [Font size per display](#font-size-per-display)) and maximizes it, and the run records the grid and refuses to resume on another; afterwards it closes the window, puts Ghostty's windows back and steps the font size back to the grid the terminal had before. Don't switch tmux windows meanwhile. `--presets crt-amber matrix` measures only those (default: every preset, and `icy`, the default cursor alone); `python3 tools/compare-power.py plan --setup builtin` prints the cases and the minimum duration without switching anything (all presets: about 43 min a display, 85 with `both`). The run pauses while Ghostty is not in front, tmux shows another window than `fx-measure` (asking Claude a quick question in another window, say), the screen locks or the screen saver runs: the step under way is left out, the terminal and the FX page say why, and once all is back for two seconds it continues where it was, after an effects-off reading of its own (a new stretch, as a resumed run takes; `measure --pause-file`). `watch-power.py` renews the sudo ticket, keeps the Mac awake and logs start and end to `~/Library/Caches/ghostty-power-watch.log`; the terminal it was started in shows one progress line, redrawn in place, and the scene's pane and the FX page show the run's progress too. Each run writes `tools/paired-runs/<setup>/<run>/comparison.json` and `.html` (not tracked): old and new GPU watts above effects off and `saved_w`, the median of paired old minus new (negative: the new version uses more), with its range across rounds (not a confidence interval).

**What is missing:** `python3 tools/compare-power.py gaps` lists, for this Mac (`--machine "M4 Pro"` for another) and each display, every preset mode as *measured* (the profile measured the code there now), *changed* (the code changed since), *maybe changed* (a profile from before profiles recorded their shaders, and the code differs from the commit it likely measured) or *missing*, with the date of the profile it comes from, and each preset as existing, modified (changed since pushed, committed or not) or new (not pushed yet: a preset is released only once pushed). Comments and spacing don't count, so a header rewrite leaves a preset measured. `--fill` on `plan` and `run` measures, per display, only those not measured, so a new or edited preset costs a run of its own and not the whole set; a modified one is still paired against what is pushed.

**Release candidates:** presets about to be released live on the branch `fx-rc`, stacked between `main` and `fx-candidates` (`main` ← `fx-rc` ← `fx-candidates`, the live checkout on `fx-candidates`). A preset is a release candidate while its code on `fx-rc` differs from what is pushed; `fx-rc` is pushable (`origin/fx-rc`), so they can be worked on from another Mac. `python3 tools/rc.py status` shows the stack, the candidates and their trials; `rc.py promote <preset>` makes a candidate one (a commit on `fx-rc` with its shader, its cursor shaders (shared ones too), its cursor-table row (a row it shares with others needs writing by hand) and its id in `order`; `fx-candidates` rewritten on top, its tip's tree unchanged); `rc.py demote <preset>` is the reverse, to release the others without it (a commit that also changed other things stays on `fx-rc`, named in its output, for you to reword or split); `rc.py place <preset> --after <id>` sets its place in `order` in every commit of both branches (a fixup of `order` sunk into `fx-rc` conflicts with each candidate's own line); `rc.py sink [<commit>…]` moves commits from `fx-candidates` down onto `fx-rc`, `--into <fx-rc commit>` folds them into one. Both keep the old tip as `refs/backup/fx-candidates-<time>`. Releasing is `git push origin fx-rc:main`; afterwards rebase `fx-candidates` onto `main`. Getting a candidate ready moves its cost either way (optimizations and look tweaks alike), so each run of it is a *trial*: the newest paired run of it after its *base*, the newest profile with it (what its header shows), not kept as a profile yet. `python3 tools/compare-power.py trials` lists each trial beside its base, with the change; the Measurements tab shows the release candidates first, a group of their own, each line its trial, with its change against the base as an edited preset's against the pushed one (the base on hover, and in the trial's place until there is one); a trial of code changed since is outdated (the clock). `--fill` counts a candidate with a current trial as measured. To keep trials, `python3 tools/compare-power.py keep --presets aurora bio-abyss --name aurora-abyss` writes each display's as a profile of just those presets (`tools/power-<display>-<date>-<chip>-<name>.json`), the new base; then `shader.py headers`. `keep` also points `refs/fx-base/<preset>` (local) at a commit holding the code the new base measured (the run's commit, or a snapshot of the tree where the run measured changes not committed): for a new preset with that ref, the FX page's pencil switch and `ghostty-fx version` (⌃⇧⌘E) switch between the preset as it is now and as its base measured it, as an edited preset's switch between the edit and what is pushed; once released, what is pushed takes over.

**When a run ends,** `watch-power.py` rebuilds the FX page, so its figures show there (as trials), and sends an ntfy.sh message; also one when the run stays paused for a minute after measuring began, as nothing else tells while the screen stays unlocked. The topic: `GHOSTTY_FX_NTFY`, else `git config ghostty-fx.ntfy`, else `~/.config/agent-notify/ntfy-topic`; `--no-notify` sends none.

**Updating the FX page:** the page (`~/Documents/claude-artifacts/ghostty-fx/ghostty-fx.html`, not tracked; `git config ghostty-fx.page <file>` puts it elsewhere) is built anew by a git hook whenever a commit, pull, push, checkout or rebase moves a branch or what is pushed, so it follows what counts as new, edited or released; enable it once per clone with `git config core.hooksPath .githooks` (`.githooks/reference-transaction`; its last output in `~/Library/Caches/ghostty-fx-page.log`). Edits not committed still need `shader.py page` by hand. A run stays out of the FX page until you keep it. Once a preset's change is kept, turn each display's latest run into a profile, then write the headers and the page, and commit the profiles and headers with the change:

```sh
python3 tools/compare-power.py profile --comparison tools/paired-runs/builtin/<run>/comparison.json --output tools/power-builtin-<date>.json
python3 tools/compare-power.py profile --comparison tools/paired-runs/dual-external/<run>/comparison.json --output tools/power-external-<date>.json
python3 tools/shader.py headers   # each preset's "// Power" lines, from every tools/power*.json
python3 tools/shader.py page -o ~/Documents/claude-artifacts/ghostty-fx/ghostty-fx.html
```

A profile is the run's new chains with their effects-off readings, the GPU's busy share and clock included (runs from before 6 December 2026 kept only GPU power). Each preset's cost in it (`extra`) is the median over the rounds of new minus the effects-off reading before it, as a resumed run took effects off again after a stop; it records GPU cycles too (busy share × clock, in millions a second), which compare the work across Macs whose power management clocks the GPU differently, and the measured shaders' hashes, in full and comments aside, and commit (`chains`, `codes`, `revision`), from which `gaps` tells what changed, also after a run of changes not committed yet and a header rewrite. For an edited preset, whose baseline ran other shaders, it keeps that side too (`baseline`, as `extra`, with its chains): the committed version from the same rounds, which the Measurements tab sets beside the edit. Per machine and display, the newest profile leads (within a day, the later paired run) and older ones of that machine fill the presets it lacks, so a run of only the changed presets suffices. With only one display at hand (on the road), profile that one, and say in the commit which display still shows older figures.

`measure` needs root, so the person at the Mac runs it in their own terminal, with Ghostty in front and the screen showing typical work; it keeps the display awake, shows in a terminal a bar with the step under way and the time left, and Ctrl-C stops it with what it has, then without writing the JSON, so a stopped run does not replace a full one. It first checks that the system is quiet, with effects off, up to three times a few seconds apart: the GPU under a limit per display, about twice what a run reads there with effects off (`QUIET_GPU`: 1.5 W with the monitors, 2.5 W on the built-in display, which at 120 Hz idles near 1 W), and no other app using the GPU, such as a browser playing a video (windows behind Ghostty count too: its translucent window makes WindowServer redo the blur for each of their frames; this page pauses its preview while `measure` runs and then holds still) and records whether the Mac ran on AC power or battery and whether external monitors were connected (`display`: `external`, or `builtin` with the built-in display alone). It measures each preset in full, also where `ghostty-fx` would turn accents off (`GHOSTTY_FX_ACCENTS=on`). `all` is `off`, `blank` and every preset in the switcher's order, each with accents and, where it has them, without (`vhs:ACCENTS=false`); variants can follow, such as `aoc:FAIRY_LIGHTS=false` (the preset with a constant changed). `off` still runs the default cursor shader (`../manga_frozen.glsl`), so each number is what a preset adds to keeping just that cursor; the cursor shader's own cost is left unmeasured, as it draws only for a moment after the cursor moves and returns early otherwise. The JSON keeps every sample, the medians, the date, the power source, the display and the battery's capacity; `tools/power-external.json` (on AC) and `tools/power-builtin.json` (on battery) are the M4 Pro's last full runs of `measure` alone, with the external monitors and on the built-in display, and `tools/power-<display>-<date>.json` the profiles of the paired runs that followed (`-m5` for the M5 Pro's), committed with the headers they produced; `headers` and `page` read every `tools/power*.json` (another Mac's too, such as `power-external-2026-12-06-m5.json` from an M5 Pro), per machine and display the newest run first (the largest of a day), and fill what it lacks from older or smaller ones of the same machine, each against its own effects off; one machine's readings never fill another's. Its `mac` readings, what the battery controller says the whole Mac draws, are no measure of a preset: on battery they lag by minutes, and on AC they include charging.

`headers` writes, after each preset's `ghostty-fx` lines, its GPU power over effects off with the external monitors and on the built-in display, plain and with accents (under the run's floor as a bound, "<0.8 W", as the page shows it; the alert reads it so and shows one decimal at most, and accents beside a bound as a range, "0.8–1.6 W saved"), and replaces the lines of an earlier run: a pair of lines per machine, the newest first (`--machine` writes one machine's only); `bin/ghostty-fx` takes the pair of the Mac it runs on (else the first) for its accent defaults, so each Mac starts accents by its own figures. A pair carries the code it measured (`code <hex>`: the preset's and its cursor shader's code, comments aside) where this checkout's profiles measured exactly that on every display of the pair, the code there now or as pushed; so for an edited preset `ghostty-fx` shows each version its own figures, wherever its pair stands, and "not measured" for the edit until a run measures it (this Mac's pair stamped for other code never stands in). `page` writes the FX page, a standalone page from `tools/fx-page.html`, from every machine's runs (the list and the gauge show the Mac the page was built on; the terminal card's Measurements tab, beside Preview, shows every figure: watts, GPU busy % or GPU cycles, one machine or both and one display or both, each a choice of three, the bars scaled to the largest figure shown; an outdated figure, measured before the preset's code changed, is dimmed with a clock, and a new or edited preset carries an icon in front of its name, each explained on hover; while there are any, the new ones come first, then the edited ones, each a group of its own that folds, and the others below, folded until opened (the page keeps what was folded); an edited one has one line per machine and display (unlabelled), its edited figure, whose bar shows the change against the pushed one: a tick where that ends, the stretch it adds hatched red or what it saves outlined green, and under the figure the change in green (▼ less) or red (▲ more), also as a share, the pushed figure on hover; until the edit is measured, the pushed figure stands in, labelled so; an edited preset counts its cursor shader too, and a line on top says how many presets this Mac has not measured as they are now and about how long that takes (the names on hover), with a button that copies the `--fill` run that measures just that), from its runs (a switch on the preview, shown on hover as a video player's controls, where a green dot marks the display Ghostty is on, or a bar's icon or the bar itself, picks the display): a battery gauge for a load the slider sets, in battery time or what the Mac draws (a time / power switch), its charge followed, as in the list's bars, by what the effect drains and then what its accents do (while off, only their figure, where it fits), the loss written inside the battery, the gauge full at what that load gives with effects off, so an effect's drain shows as its share of that time at any load (idle to heavy, "light" being 7.2 W, `--light-w`), the presets with their extra power (new ones first, then edited ones, then the others, set a little apart), the picked display's bar in full and the others shown quieter, each on a line of its own; under the run's floor the gauge says at most what the floor would take, as the readings cannot tell less from nothing (the floor: the highest round of any preset whose rounds also reached effects off, at least 0.05 W, or, for a run whose cheapest round stays above 0.3 W with the monitors or 0.1 W built-in (one costly preset alone), the run before's; one noisy preset raises it for the whole display, as VHS's −0.09 to 0.81 W did on the M4 Pro's built-in display on 7 December 2026, where a rerun of the light presets alone (`--presets vhs aoc crt-color --rounds 5`) brought it to 0.3 W, while on the monitors the same rerun raised it from 0.05 to 0.19 W and so stayed out of the page: a run's floor is only as good as its worst round; the list and the Measurements tab show such a figure as "<0.3 W" with a hatched bar, explained on hover); and its cost beside it, yellow from 3 W and red from 8 W (an FX switch, an Accents switch, which does nothing while effects are off; a bar shows in orange what accents add, hatched while off), and the chosen one running live on a fake terminal whose content follows the load: a tmux window with nvim in it at every load, the cursor where the work is (a shell beside a README; editing beside `ruff --watch`; beside a dev server and tests; beside a build and htop; a 2×2 with btop, a build and service logs). That terminal is a maximized Ghostty window on the built-in display (`WINDOW` in the page: the screen in points, less menu and title bar) at the font size Ghostty's windows get on the display the switch picks (`display_font_sizes()`), scaled to the card's area so it has about as many cells as there, on either display, as a point looks about as large on the 1440p monitor and the font keeps its size when the display changes; − and + step the size as Cmd − and Cmd + do, kept per display, and the size between them resets it. The switch also sets the preview's pixel scale (1× for the monitors, 2× for the built-in display; the effects run at that scale and a last pass lays its pixels onto the screen's as sharp squares, alike at any browser zoom), so a preset looks as it does there; the preview's rows are the cursor's height 8% taller, rounded as the shaders round it, so they find the rows as in Ghostty. The row Ghostty runs carries a green dot. Picking a row or a switch previews: Apply, beside the FX and Accents switches and, for an edited preset, the version switch (the pencil: on, the edited files; off, as pushed; it applies at once) at the head of the list (the display, the font size and the load slider are on the preview, shown on hover as a video player's controls) and dimmed while there is nothing to apply, lights up, a switch set otherwise than in Ghostty is dashed, and Apply opens `hammerspoon://ghostty-fx?preset=…&version=…&accents=…`, which Hammerspoon hands to `ghostty-fx` (the browser asks once whether the page may open Hammerspoon). It opens on what Ghostty runs, the display and the accents, and follows them: `ghostty-fx` writes them to `~/.config/ghostty/fx-state.js`, which the page loads as a script every 2 seconds (a page from a file may load scripts from files, but not read them). While `measure` runs, `ghostty-fx` says so there (`GHOSTTY_FX_MEASURING=on`), as does the run's progress (`~/.config/ghostty/fx-measure.js`, also while it pauses), and the page holds its preview, which would use the GPU (its play button gone), and opens a third tab, Measuring (⌥⌘3; the tabs take ⌥⌘1, ⌥⌘2 and ⌥⌘3, as the browser keeps ⌘1 and ⌘2 for its own tabs, a vim extension the plain digits, and macOS ⌘M), with the run's progress, the time left and when it ends at that pace, its readings as the scene's pane shows them, each round in a column of its own, side by side as the width allows (with `--setup both`, each display's under a heading) and, while paused, why (nothing on it moves meanwhile: under Ghostty's translucent window each frame of the browser's would make WindowServer redo the blur, which the quiet check reads as GPU power); Preview and Measurements stay at hand, and the tab closes when the run ends. `measure` waits for the page before its quiet check. The preview and the polling also stop while the page's tab is in the background. The preview runs the same shader chains in WebGL2 (GLSL ES; `WEBGL_FIXES` in `shader.py` lists the few int-to-float spots it patches), with the terminal's colors converted to Display P3 as Ghostty hands them to shaders, so the glow markers work.

Across Macs, watts don't compare: each Mac clocks its GPU its own way. GPU cycles come closer but don't match either. On the fixed scene (7 December 2026) the M4 Pro counted 15 to 45% more cycles than the M5 Pro for most presets, the same only for Bloom and VHS with the monitors and for Game CRT and Thermal with accents on the built-in display (666 and 673, 702 and 715 million a second). For the same cycles the M4 Pro draws more on the built-in display (Game CRT with accents 10.5 W against 7.1 W), and mostly less with the monitors. Compare presets within one Mac.

The last runs (M4 Pro, 7 December 2026, paired runs on the fixed scene, on AC), GPU power over effects off, which the headers carry per preset:

- External (two 1440p monitors at 1×, 60 Hz): the GPU stays near its lowest clock (338 MHz, up to about 520 MHz for Matrix, Game CRT and Thermal with accents), so power barely tells the presets apart: everything adds 0.07 W (Color CRT) to 0.93 W (Game CRT with accents). How busy the GPU is shows more: effects off 35%, the presets add 1 (Color CRT) to 37 points (Thermal with accents).
- Built-in (3024 × 1964 at 120 Hz: about three times the pixels per second): the busy share hardly moves from effects off's 60%; the clock does instead, from 570 MHz to about 1.5 GHz, and power with it. Without accents the presets add under 0.3 W (Color CRT and Advent of Code; the floor of the light presets' rerun, which also measured VHS at 0.36 W) to 3.5 W (Matrix; Thermal 3.4 W, Bloom 3.3 W). With accents Advent of Code adds 1.6 W, VHS 1.9 W, Amber CRT 2.3 W, Acid 2.5 W, Matrix 7.2 W, Thermal 7.7 W and Game CRT 10.5 W. Hence accents off there in Game CRT, Thermal and Matrix (3.6 W over its plain), on in the others; on the M5 Pro Matrix's accents add 1.8 W and stay on.
- Against the 5 December runs (an unfixed scene and older shaders): on the built-in display Acid's accents went from 17 W to 2.5 W and Game CRT's from 15.8 W to 10.5 W, while Matrix's rose from 1.6 W to 7.2 W, the scene and the shaders changed both, so these say what it costs now, not why it changed.

A GPU at its limit, as the earlier accents kept it (Amber CRT and Matrix 21 to 23 W, VHS 15 W), also drops frames (the display's 8.3 ms per frame are not enough), so Ghostty stutters and lags a little when typing, other apps that draw with the GPU can stutter, and the Mac warms up. The display, not the power source, makes the difference: on AC with the built-in display alone (`tools/power-builtin-ac.json`, 4 December 2026) effects off keeps the GPU 53% busy at 1.1 W, and the earlier accents added as much as on battery (Advent of Code 24.5 W, VHS 14.3 W, Thermal 23.5 W; without them 0.15, 0.18 and 4.0 W). `tools/power-aoc-builtin.json` adds Advent of Code without some of its parts (the lights, snow and stars cost nothing measurable), and `tools/power-aoc-external.json` showed that the screen's content counts too (Advent of Code's earlier accents took 2.4 W one day, 1.26 W in the full run).
