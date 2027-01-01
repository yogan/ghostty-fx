Full-screen effect shaders, switched on demand with `ghostty-fx` (see
`bin/ghostty-fx`), bound in `hammerspoon/ghostty_fx.lua` to Ctrl+Shift+Cmd
and the arrows while Ghostty is frontmost: Right/Left for the next/previous
effect, Up for on/off, Down for its next variant, E for an edited effect's version. The alert, as wide for every effect,
shows the effect's name, with its variant where it has any, and under it what
that adds on this display (from its Power lines for this Mac, see Battery
cost) and, dimmed, what a lighter variant saves ("1.7 W saved") or, where that
one would start by itself, what the full effect adds ("+1.7 W for Full").
For an effect whose code differs from what is pushed (comments aside;
committed or not, as a preset counts as released only once pushed), E
switches between the edited file and the pushed one (`ghostty-fx version`,
run from a copy in `fx-run/`), for the effect at hand; a third
line says which runs ("✎ Edited version" or "Pushed version"), and the cost
line reads "not measured" while the edited file still carries the pushed
figures for this Mac. For working on an effect, `ghostty-fx parts` steps through its parts, to see what a
part adds before giving it up: each part switched off on its own (every
`const bool NAME = true` but those its variants set) and each other option of a choice
(`const int SKY = 1; // the sky: plain | gradient | clouds`, options numbered
from 0; "Parts 2: plain"), in the file's order, then the whole effect again (`next|prev|toggle|off`, or `ghostty-fx parts
COMB=false,SURGE=false` for any constants; Ctrl+Shift+Cmd
with C for the next, X for the one before, V for toggle), from a copy in `fx-run/`, for the
effect at hand; a fourth line says, briefly, what runs: "Parts N:", its
place among the steps, then the option's own words or the part left out, by
its name in words ("Parts 1: without far bokeh" for `FAR_BOKEH`, so name a
switch for the alert: two or three words);
"Parts 0:" is the effect as it is, with its options (so write the options
as short labels a glance can read, "(as now)" on the current one). An effect that names its parts
(`// ghostty-fx-parts: SEAM_LOOK`, constants apart by spaces) steps through
those alone, such as two looks to compare live while a trim is decided. The
choice holds across E, so a part can be compared in the edited version and
the pushed (or base) one; a part the version running lacks, it marks "(not
in this version)": that version runs whole there. The
cost line stays the variant's: `compare-power.py variants` has what a
part costs. The alert shows on the screen Ghostty is on.

### Variants

A preset can offer variants, in lines beside its other `ghostty-fx-` ones:

```glsl
// ghostty-fx-variants: Plain: ACCENTS=false, lighter
// ghostty-fx-variants: STAGE
```

The first names one and the constants it sets (`Open water: JELLIES=false`). The
second makes each option of a choice a variant, named as the option (Tetromino's
stages, Demo's parts), and the option it has the full effect. The full effect always comes
first. `ghostty-fx` runs a variant from a copy with its constants set
(`~/.config/ghostty/fx-run/`), in the preset's cursor too where that shares
them. A preset needs none: offer one where it is worth picking, by its look or
by what it saves.

**Which one runs:** the one picked, with Down (`ghostty-fx variant`), by name
(`ghostty-fx variant open-water`) or on the FX page. It is remembered for its
preset, on any display and power source (`fx.variants`); `ghostty-fx variant auto`
forgets it. Until one is picked the full effect starts, or the variant marked
`lighter` where that saves enough on the display at hand, by this Mac's own
figures: 1 W on battery (`LIGHTER_W` in `ghostty-fx`, about a tenth of battery
time at a light load), 3 W on a dense display on AC (`LIGHTER_DENSE_W`, about a
fifth). Without figures for both, the full effect starts.

Dense is over 400 million pixels per second, such as the built-in display
(3024 × 1964 at 120 Hz, three times a 1440p monitor at 60 Hz) or a 4K monitor,
while a Ghostty window is on such a screen (each window renders at its own
screen's size and refresh; one shader serves them all). Hammerspoon tells
`ghostty-fx power battery|ac` on unplug and plug, `display dense|normal` as
screens change or Ghostty's windows move between them, and both once at start.

**Plain** leaves marked text as any other: `ACCENTS` is false. Presets offer it
where marked text adds about 1 W or more on the built-in display (see
[Marked text](#marked-text)). In all others marked text always stands out;
their `ACCENTS` switch is for measuring.

**Measuring:** `compare-power.py` measures a preset with every variant it offers,
and keeps their figures with it. Any other constants (`abyss:COMB=false`) are an
experiment, compared in their run only.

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
`aoc.glsl` (Advent of Code's navy with snow that piles up along the bottom and
melts back to a thin base each hour by the wall clock, dipping below text,
twinkling gold stars and glass fairy lights filling the top row, all behind the
text; in the site's colors).

### Marked text

Text that apps mark, such as tmux's active tab or fish's commands, glows or
stands out in most presets. The switch for it is a constant called `ACCENTS`, its
name from before; a new one would change every shader's code, and so outdate
every measured figure. A preset finds marked text in one of two ways: by the
theme's own color for it, or by a marker.

Advent of Code draws marked text in gold (its other parts switch off one by one for measuring:
`FALLING_SNOW`, `SNOW_PILE`, `STAR_FIELD`, `FAIRY_LIGHTS`), and a glint runs out
along it from where a big or middle-sized snowflake lands on it, like light
catching tinsel. The glints read the snow's layers (`SNOW_NEAR`, `SNOW_MID`) as
the snow does, so they follow any change to it. The gold comes from its
[theme](#a-presets-own-colors), which gives it to marked text and nothing else, so
one read of the pixel tells it by its hue, on any background and in soft
edges. It rests a little dimmer than full, as a glint cannot show on a color
that is as bright as it gets. The theme's greens (strings, options, types)
and the cursor flash too; long docstrings are teal in nvim and stay calm.

Amber CRT and Matrix have themes too, and find marked text the same way, once in
the cursor stage: Amber by its blue (`isMarked` in `cursor/power.glsl`), Matrix by
its paleness (`isMarker` in `cursor/glyphs.glsl`). `MARKED_HUE` in
`tools/shader.py` has the three rules, for `check`. Game CRT's theme comes from
[a real color scheme](#a-presets-own-colors), whose colors are too many and too
close for that; its `MARKERS` hold the theme's marked color and the one for
nvim's functions.

In a preset without a theme a marker is a color of the normal look moved a few
steps in blue, which looks the same. Ghostty converts colors to Display P3
before shaders see them, so the `MARKERS` table holds the P3 value each marker
arrives as; `check` recomputes them from the hex in each comment and refuses one
closer than 4 steps to its theme color. Ghostty blends a letter's edges into its
background along a straight line (`alpha-blending = native`), so a pixel on the
line from its background to a marker is that much covered by marked text: curves
and thin strokes light up as much as straight stems, and the theme color's own
blends stay apart. Who draws in markers is up to the other apps' configs (see
Marked text in the top README); in the author's dotfiles: `.tmux.conf` (session
name, active tab), `.config/fish/conf.d/glow.fish` (commands),
`.claude/hooks/statusline.js` (project directory, cost, context), and the nvim
config (functions, types).

Marked text in other presets: VHS draws marked text as the VCR's on-screen display, sharp over the
tape, with "PLAY ▶" for a few seconds after the window gets focus; Thermal
Camera makes its letters white-hot, with heat stirring behind them; Amber CRT
and Matrix show it in bright intensity; Game CRT in stronger colors, with
ghosts of it drifting around it, glitching in spells now and then; Acid in a faster rainbow that swells slowly.
Those without a theme, and Game CRT, carry a copy of `MARKERS`, which `check` checks in every preset, and of
the detection, `isMarker`: a pixel is marked where it is a marker's color
blended with the background, on the line between them and at least half
covered, so a letter's soft edges and thin strokes count too (they often have
no pixel of the marker's own color, especially at 1×), while a theme color a
few steps of blue away does not: one read, cheap enough for every point of
the heat Thermal spreads and of Game CRT's bloom. Acid (`markAt`) and
Demo check the four pixels beside too, on text only, and take the
coverage from the screen as drawn. Amber CRT, Matrix and VHS take the pixels beside too
(`nearMarker`, five reads). Amber CRT,
Matrix and Game CRT classify stems once in the cursor pass, after drawing
the cursor. Their final stage reads the tag instead of comparing each tap with
every marker. Matrix preserves glass coverage; the other two composite over
the background before storing the tag. Treat each tagged cursor and its effect
as a pair, including when compiling the Plain variant's chain.

A theme color dimmed or thinned over surface 0, as the blue in Claude's
statusline, lands on the very line from the background to its marker, and its
letters come out ragged or too bright. A preset that detects marked text with
`isMarker` therefore looks up the panel beside each pixel found marked: copy
`isMimic` along with it, from a cursor stage such as `cursor/raindrops.glsl`.
`tests/test_marks.py` guards this in every preset, new ones too: on a screen
without marked text, `ACCENTS` on and off must look the same. A preset with a
theme is tested in its own colors.

Every effect brings its own cursor instead of the default cursor shader
(`../manga_frozen.glsl`), most in a shader of their own: `// ghostty-fx-cursor:` lines name shaders from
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
| Thermal Camera | thin bar, spot-meter crosshair, residual heat; a block (as in nvim) an orange-hot cell with its letter cold, without focus its outline in the same orange (in `thermal.glsl`) |
| Advent of Code | gold block; small gold `stars` pop out and fall on moves, long jumps leave a trail of sparkles |
| Clawd in Space | `twinkle`: a jump strews gold pixel stars along the way, each popping up as it passes and twinkling from a dot to a plus, an x and a hollow diamond; typing pops one small star above the cursor (opaque deep space in halftone dots on a plain dark gray: planets shaded by the size of their dots, all lit from the left: a ringed planet lower right, opposite it a crescent moon upper left, its dots largest along the middle of its band, shifting a little from day to day; a few lone stars and short wisps of dust, a dot or two wide, slowly turning into others, as in claude.dev's space of December 2026, now and then a shooting star; Clawd in a glass bubble helmet, in the site's own frames, roams the screen with gold stars twinkling around it, leaning into its moves, turning round with a hop, watching the cursor and keeping out of a soft bubble around it. It does not lean toward the cursor: a shader keeps no memory, so each move restarts the easing, and a lean would snap whenever a jump is followed by a keystroke; the bubble fades out at the old cell while it opens at the new, so typing barely moves it; the cursor in Clawd's terracotta; marked text bright in its own blue with a terracotta glow; variant Skating: a frozen lake at night after the skating Clawd of claude.dev's blog, firs, a tree line and mountains gliding by in two sizes of dots, the firs mirrored in the ice, Clawd in a blue bobble hat on white skates, in the site's own frames and rhythm (a few strokes, each pushing the land on, then a long glide, once a minute a spin), its trail behind it) |
| Rain | `raindrops`: the cursor a small sign in a see-through lamp-lit amber instead of the theme's color, glowing, with a faint rippling reflection (without focus its outline in the amber, glowing, the box empty); at rest a drop gathers under it and runs down; typing splashes a ring and beads, a jump slides a drop along a sagging way, leaving a thin rivulet that beads up and dries, and lands with a soft ring (Rain: a night window pane, fogged a little clearer than the glass, with beads that cling in drifting patches, flat drops that run and wipe trails, city lights smeared into tall streaks behind and rare soft lightning; marked text as neon whose light glows in the drops below; the two stages are a tagged pair, as Matrix's) |
| Synthwave | `neon`: one neon color fading slowly between the road's cyan and pink: a block a see-through pane of it over the scene, its letter glowing near white (without focus its outline in the same neon, with its glow, the box empty; a bar all tube); typing sheds cyan sparks, a jump leaves twin curved light trails (Synthwave: an opaque night drive on a winding road over rolling swells, flat out on the straights and braking into spells of bends, changing lanes to pass slower cars, under misty streetlights pooling on the wet road in the opposite neon of their shoulder; the shoulder grid fades and blurs out to the sides; a dense city in two rows wraps around the horizon, held still while it slides aside in bends, under searchlights, alternating cyan and pink neon pyramids behind it on both sides that occasionally glitch, and a striped copper sun sinks in a soft glow behind drifting clouds through a ten-minute dusk, midnight and dawn cycle with a warm golden wash while the sun rides high; at night, and now and then at dusk and dawn, light cycles race past in runs, one after another, leaning into the bends and trailing walls of light; a dark seam around letters, over the sun a soft darkness along the words too; no accents) |
| Demo | `bobs`: the cursor keeps up with the part on screen, its paint fading to the next part's during the wipe: block, bar or underline in stepped bands of the tunnel's palette, flowing plasma, two-tone glass facets with a glint, jade enamel in a gold rim, or liquid metal in the bobs' theme, the letter under a block readable (without focus its outline in the same paint, the box empty); typing pops the part's sprites and a jump sends a snake of them that bursts in a ring where it lands: tiles flying toward the viewer, soft blobs floating up, glass shards, spinning diamond tiles, shaded bobs. Sprites fade behind terminal letters. |
| Abyss | the cursor a neon sign slowly changing through the jellyfish's colors: a block filled half with it, the water showing through, with a bright rim, as a jellyfish's, its letter glowing, lighting the water softly (without focus its outline as the rim, with the glow, the box empty); typing stirs plankton that sparkles and the typed line gives off faint bubbles that rise on their own, Enter and line moves stir the plankton, a jump darts a bubble along a curve, letting go bubbles that rise a long way, and lands in a bubble that swells and bursts, the water swaying harder around it for a moment (in `abyss.glsl`) (opaque deep sea, the whole screen wobbling gently as seen through water: a fan of light shafts shimmering down from the surface, marine snow in three depths lit in the shafts, plankton in drifting blooms and streaks and waves of light, jellyfish beating their way up: moon jellies, sea nettles with long spiralling arms, crystal jellies with green rim lights, crown jellies with chasing blue lights, some with little ones, each beat pushing the plankton and snow around it; far off the hazy glow of others; now and then a siphonophore, lanternfish or an anglerfish lure, and most of the time a comb jelly's running rainbows; marked text bioluminescent) |
| Singularity | `probe`: a luminous ceramic block with a crisp dark letter (without focus its outline in the flight lights' blue, the box empty); a bar is its antenna and an underline its keel; typing fires thrusters and a signal ping, a jump leaves a curved, redshifted wake and a landing flash (Singularity: opaque, Interstellar's Gargantua as it would truly look, after figure 15c of the film's paper (arXiv:1502.03808), off center: a thin accretion disk of grains and strands, torn into a soft, wavy fleece beyond its rim that streams along with it, off the arch, around the tips, across the front and back, its thickness a glowing band along its plane, brightest at the hole's left, seen from just above its plane, its far side bent over the shadow into an arch, its underside into a smaller one below, bright blue-white where it comes toward us on the left, a dim ember on the right, a hairline photon ring; both colors drift, once in ten minutes, the blue between violet and teal, the ember between rose and gold; the gas streams visibly around, much faster than it would, in a two-armed spiral wave, with hot clumps that orbit, spiral in and flash out, and every 75 s an outburst running outward; small galaxies of several kinds, in clusters, and stars drift by behind and stretch into arcs around the hole, and every 100 s a star passes right behind it and flares into a full Einstein ring; the camera holds still; the disk's images are fits to traced light rays; text in front of the hole, the cursor with it, bends outward by up to about two thirds of a row and takes on a little of the gas's color on either side, less than the gas has and drifting with it, with a soft darkness along the words that bends with them; no marked text; the two stages are a pair: the cursor's hands over the text as a premultiplied layer, in its alpha the cover and how much text is to both sides) |
| Unknown Pleasures | `trace`: a warm grey cursor, lighter than the lines (also in apps that set their own, as nvim); a focused block leaves its top and bottom edges fading in the cell it left, an underline is drawn in by the pen with a warm tip, a bar glides along the row; a jump of two rows or more, or far along the row (as between nvim's splits), draws a see-through trace in the plot's style, jagged noise and a few pulses short of its end, its tip and the stretch behind it glowing warm, then erases it from its start (Unknown Pleasures: opaque, the Joy Division cover's plot of the pulsar CP 1919 (Harold Craft's thesis, 1970), alive: eighty successive pulses stacked with hidden lines, in grey on black, seen tilted back so the stack comes toward you and fades out at the bottom edge, the nearest line as wide as the screen; drifting subpulses, scintillation and the receiver's jagged noise from the real pulsar's figures; a plotter pen draws each newest line at the back, glowing warm behind it; a seamless ten-minute loop; the lines dim over words; no accents) |
| Night Garden | `sprout`: a see-through petal-pink cursor with a soft glow; typing wakes a firefly at the letter that rises and drifts off blinking, a jump grows a tendril to the new cell that opens a blossom, Enter opens a small one (Night Garden: an opaque bioluminescent garden at night: a misty glade out of focus behind the text, moonlight in shafts through the canopy, giant mushrooms with glowing undersides in loose groups, parasols, domes, bells and cones, dark leafy boughs swaying in front from the upper corners; along the bottom six plant species grow, bloom and go on staggered 50 to 100 s cycles: unrolling fern fiddleheads, branching shrubs, weeping arches of glowing bellflowers, night-blooming lotuses, round mushrooms with raised spots and glowing gills, and broad leaves with seed plumes; none fades out, each grows back into the ground or browns, slumps and shrivels; every 100 s a great blue swallowtail crosses, sometimes two or three, lit only where a shaft of moonlight falls on it; far back large shadows pass one at a time, a strider on stilt legs, then a spider on its thread; twisting vines with curling tendrils at the margins, wisteria strands in the upper corners; swaying grasses along the bottom edge; wind gusts bow the plants, petals fall, spores rise, fireflies and small moths wander, dew glints; no accents) |
| Watcher | `gaze`: a pale phosphor block with its letter dark (a bar or underline a phosphor stroke), flickering faintly like a weak tube, in the dotted corner brackets of a reticle; typing ticks the brackets out and back, on a jump the reticle closes in on the new cell, strobing, and locks on as dotted lines fade along the new row and column, nothing marking the way there; the scene stirs around the cursor, typing sends a ring of scrambling outward and corrupts a few cells around the key, a jump bursts into a patch of corruption where it lands, Enter corrupts the row it left (Watcher: an opaque surveillance terminal gone bad, all of it drawn in a 5x7 dot-matrix font on the terminal's own cell grid, every cell's unlit dots faintly there: a huge ASCII-art eye two thirds of the screen high, in dim reds no text shares, with a sick red iris and a burning ring of # around the pupil, a dashed tracker ring and a readout of the cursor's cell under it; it follows the cursor in saccades, narrows its pupil while typing, blinks and squints, and every half minute or so something is wrong with it: it looks away, its pupil splits or turns to a slit, the iris re-renders in other scripts, a scan line passes, its rows tear, and rarely it breaks down for a second, it alone: bands of it jumping sideways in split colors, its characters scrambling; after a minute with the cursor still it grows drowsy, its lids drooping and catching themselves, and falls asleep (the readout IDLE), restless, its lids twitching and now and then dozing half open, until the cursor moves; behind it dim flow lines of hex and binary, drifting patches of characters, streams of hex and a scrolling hexdump; glitches tear rows sideways, morph characters into blocks, runes and katakana, flicker inverse cells, drop characters off the grid and about every second corrupt a ragged patch somewhere in magenta and cyan, all of it (and the cursor's stirring) in the background, never on the eye; text and the cells beside it stay clear of the scene, which is dim a few cells along its row and above and below it (only corruption comes up beside it), and an app's darker panel (btop's black) lets the scene through; no accents) |
| Aurora | `shimmer`: the cursor a see-through pane of aurora green, breathing slowly, with a soft glow, instead of the theme's color (without focus its outline in the green, with the glow, the box empty); typing leaves one soft glow of aurora light trailing over the last few letters that slowly lifts and fades once typing stops, a jump appears where it lands with a soft bloom and a glow rising there; now and then the green turns a little toward violet with the aurora (opaque, polar night over a calm lake: a sky of scattered stars of every magnitude and color, twinkling, a Milky Way arching up from a golden core behind the mountains, a dust of tiny stars split by a dark rift, blue to violet at its edges, with rose knots, now and then a satellite, a shooting star about every 40 s; two aurora curtains across the middle of the sky in a soft veil of their light, folding slowly and breaking up, sharp green edges with rays rising into magenta and violet, a broad violet wash high up, more of it now and then, folds drifting and brightening, an airglow green over the horizon, the aurora flaring up and dying down to a faint band for a while; two ranges of snowy alpine mountains, jagged peaks over concave flanks, backlit by the aurora, near silhouettes with a rim of light along their ridges, ribs of rock down the fall lines, the back range paler in the haze, a spruce forest line, the lake mirroring the mountains, their snow and the glow over the horizon, wavering on slow drifting swells and wavelets that catch the glow, green glitter under bright curtains, snowy banks with tall spruces; marked text in the aurora's colors; the two stages are a tagged pair) |
| Tetromino | `mino`: the cursor a piece of the game in the light of the stage running (aqua, amber, magenta, violet, blossom pink, arc cyan, fading to the next as a stage opens): a focused block a block of the stage's skin, see-through a little, its letter dark, the same for an app's own block cursor drawn as an inverse cell (Claude Code's); without focus the ghost piece, its outline with a soft glow, the box empty; a bar a beam of the light, an underline the floor a piece lands on, each with a faint ghost of the cell; typing locks the letter, its outline closing in and the stage's sparks flying off (bubbles, embers, red, green and blue squares, twinkles, petals, white-hot squares), Enter clears a line, a band of light running out both ways along the row left behind, a jump leaves a trail of the stage's own things, no line: bubbles rising and a ripple where it lands, flames licking up along the path and falling embers, neon frames split in red, green and blue, star dust behind a shooting star's head, petals drifting down, a stretch of crackling arc running from the old cell to the new (Tetromino: opaque, a falling-block game playing itself in a field of dark glass in the middle of the screen, the next three pieces beside it, through six stages of 100 s, each its own scenery, block skin and colors: Tide (deep water, light shafts, caustics, bubbles, a manta ray drawn in points of light; bubbles in ocean colors, breathing), Ember (a dusk desert, an orange sun in a soft glow rising from behind two rows of smooth dunes, the far one hazy, embers rising slowly and swaying in the wind, each living its own while, all wavering in the hot air; glowing coal, flames licking up from the stack), Prism (a turning kaleidoscope; neon frames), Cosmos (stars, a spiral galaxy of points, nebulae; faceted crystal), Petal (a moonlit dusk, hills, falling petals and a stream of them on the wind; paper lanterns) and Storm (clouds, slanting rain, on every clear a leader crawling down and a bolt striking beside the field, forking and forking again, the sky flashing with each stroke and now and then one far off; electric steel); now and then a piece of the stack (what is left of it, joined) lights up as one: bubbles breathing together, one coal with veins running through it, one neon sign along its edge, one crystal glowing with stars on its edge, lanterns lit one after another, arcs crackling from cell to cell; a real game, played offline by a heuristic player with a temper per stage, building wells for four-line clears, letting the stack rise and digging it down: pieces turn and slide while they fall, a faint still ghost of them below, hard- or soft-drop, flash as they lock, full rows flash, crumble from the middle and burst out to both sides as the stage's own (bubbles rising, embers, laser lines in red, green and blue, star streaks, tumbling petals, crackling sparks) while the scenery answers its own way (bubbles and embers drift a step out from the field, fresh ones coming from behind it; the kaleidoscope turns a step; stars flare up as a wave of light passes; the petals' wind gusts; Storm's bolt strikes), a four-line clear sends the stage's ring across the screen; the scenery answers every lock with a ring in the stage's look (two ripples, a warm wave, red, green and blue rings, a thin ring, a wide puff, a crackling one) that nudges its particles aside and grows livelier with the lines cleared; at a stage's end the board dissolves into sparks and the next stage opens out from the field in a ring of light; a dark seam around letters, and a block with text over it dims and greys as a whole; no accents) |

**Demo** cycles five opaque, chunky-pixel scenes (94 s, 90 s, 60 s, 60 s
and 80 s): a round
tunnel tiled in the XOR pattern, banking a little through one long bend, silk
plasma passing through six color themes (each 15 s, blending into the next; the
cursor's sprites and marked text follow), a tumbling glenz solid melting through
five shapes and four glass themes, its faces flashing in a light that sweeps
past the scenes' brightness cap and the stars warping as it changes shape, a
rotozoomer whose Art Deco tiles turn over like cards in a wave every 12 s,
through five motifs each in its own two colors (jade flower, stepped diamonds,
Greek key, Solomon's knot, chevrons), and six liquid-metal bobs of many sizes on the
dark, each glowing as large as it is, wandering its own wide, uneven path,
meeting and splitting now and then, the group drifting slowly,
passing through eight themes, most of three metals, three of two, one of four (chrome,
acid, magma, prism, ice, lagoon, obsidian, candy; the cursor and marked text follow). Each change of
scene deals a wipe from a shuffled deck of eight, none twice in a row: an iris,
checkerboard tile flip, venetian blinds, pixel burst, rising wave, copper raster
bar, two clock hands and a zipper of strips. Each scene gives marked text its own colors; a soft dark plate follows
each line of ordinary and dim text.
Its variants hold one part each, its cursor too (Down steps through them,
`ghostty-fx variant tunnel` picks one); measure or preview one the same way:
`shader.py measure demo:PART=1`, `shader.py preview demo:PART=1 out.png`. The
parts' sources are in `demo/`, outside the presets; after editing one, run
`python3 tools/demo-combine.py shaders/fx` to rebuild `demo.glsl` and sync the
parts' common frame from `demo/tunnel.glsl`. The cursor's show clock
(`cursor/bobs.glsl`) mirrors `demo.glsl`'s.

**Tetromino** looks its game up: a shader keeps no memory, so
`tools/tetromino-game.py` plays each stage's game offline (a 7-bag, drops
straight down from the spawn, line clears, a heuristic player with a temper per
stage, seeded) and writes it into the shader between its `GAME DATA` markers:
per piece its type, turn, where it lands and the rows it clears, and the board
after it, one uint a row (3 bits a cell) up to the stack's height. After
changing the player, a stage's length or a slot, run
`python3 tools/tetromino-game.py` (`--stats` shows how each stage plays,
writing nothing). Its stages' backdrops are one at a time on the screen, never
chosen per pixel: a stage chosen per pixel costs two backdrops, and macOS's
OpenGL compiler (the previews' and `bench`'s) broke on it.

`order` sets the rotation order (one id per line); shaders not listed there
come after, alphabetically. A new preset also gets its id in `order`, then its battery cost
measured with the others (see [Battery cost](#battery-cost)).

Sizes in pixels (scanlines, masks, grain, glows, flakes) are given for a 1×
screen and multiplied by `pixelScale()`: 2 on Retina, so the built-in display
shows a preset as a 1440p monitor does, not at half the size. Ghostty gives
shaders no scale; the cursor's height does, against `CURSOR_HEIGHT_1X` (26.4
pixels, or a [preset's own font's](#a-presets-own-font)), rounded, and 2 while the cursor gives none. That reference sits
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
display, and Ghostty keeps one size per window. So the Ghostty config binds
keys nobody presses, F17 to `set_font_size:17` (Retina screens) and F18 to
`set_font_size:22` (1x screens), plus F19 to `set_font_size:23` for mirroring
to a Full HD screen (a projector, read from across the room), and
`hammerspoon/ghostty_fx.lua` presses the one for a window's screen when the
window opens, when it lands on another screen and on Cmd+0 (`fitFont`); Cmd +/- in between stay. Measuring runs fit each display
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

### A preset's own font

A preset may recommend a font, in a line beside its `ghostty-fx-config` ones:

```glsl
// ghostty-fx-font: Kode Mono; 2x 17.5 pt; 1x 22.5 pt; cask font-kode-mono
const vec2 FONT_EM = vec2(0.6, 1.28); // a letter's width and line height, in em
```

The family as Ghostty names it (`ghostty +list-fonts`), a size for Retina (2x)
and one for other displays (1x), and the Homebrew cask that has it. A font in no
cask, whose license allows it, comes along instead: `file fonts/WhiteRabbitFX.ttf`,
beside its license, which `ghostty-fx` installs into `~/Library/Fonts` when first
needed. That one is made by `tools/white-rabbit/extend.py`, Game CRT's by
`tools/mother-slab/extend.py`, Advent of Code's by `tools/profont/extend.py`. After changing one,
delete the installed copy: one that is there is never replaced.
A bold face beside it, `fonts/FixedsysFX-Bold.ttf`, comes along by its name. Without
one Ghostty thickens every stroke by a fourteenth of the size, which closes the gaps
of a pixel font at a monitor's sizes, and those of any font where the effect's glow then
fills what is left (Matrix, Bloom). `tools/embolden.py` makes one: a pixel font's strokes
grow only where there is room, any other's a little to every side (sideways more, where that would close the slit in e). `tools/bold.py`
finds the fonts that Ghostty has to thicken or slant, and passes one only once it was
looked at (`look-preview.py bold`, on both displays) and listed; `tests.py` runs it.
`styles Cn Rg, Cn Bd` names the regular and the bold face where one family has
several widths, as Martian Mono's; without it Ghostty picks one of them. Italics are
upright then, which suits a font without its own too: Ghostty would slant its letters,
and a pixel font loses its grid (`crt-color.glsl`: `styles Regular, Bold`).
`projector 30 pt` may add the size for mirroring to Full HD; without it, it is
as much larger than 1x as in the Ghostty config (F19 to F18), to half a point.
When choosing a size, look at the gap below the last row too: half a point can
halve it.

The shader needs the constant `FONT_EM`, and `check` insists on it: without its
font the preset runs from a copy with JetBrains Mono's figures there. `check`
also makes sure the sizes keep 2 pt of room to where `pixelScale()` would take
one kind of display for the other. What else assumes JetBrains Mono, in the
preset and its cursor shader:

- `CURSOR_HEIGHT_1X`, where the font's rows are much lower: `20.0 * FONT_EM.y`, as
  in `matrix.glsl`, is the same for the normal font. A font used at smaller sizes
  needs less than 20 (`aoc.glsl`); preset and cursor shader have the same
- an underline cursor's height, read as `c.z * 2.2`: use `FONT_EM.y / FONT_EM.x`.
  For a grid that must meet the rows exactly, see `underlineHeight()` in
  `crt-amber.glsl`
- a font size worked out from the row (1.32 em: `gaze`, `watcher`; `glyphs` is
  done). A cursor shader names the normal font's `FONT_EM`, as several presets may
  use it, and `ghostty-fx` puts in those of the preset's font

**What a switch does** (`switch_fonts()` in `bin/ghostty-fx`): `fx.conf` gets
the font, F17 to F19 bound to its sizes, so that Hammerspoon's `fitFont` stays
right for new and moved windows and Cmd+0, and a `font-size`. Effect, font and
size change together in one reload, and each pane is resized once.

- *Windows on one kind of display:* one step, in all of 60 window changes
  measured.
- *Windows on both kinds:* one step on the 1x monitor. On Retina the new font
  can show at the old size first: in 25 to 45% of the switches (nearly all in
  one order of opening the windows), for 3 to 6 ms, at most 12 with two windows
  and 17 with four, so two refreshes at most. A reload is for all of Ghostty
  and knows one `font-size`; the second kind's size has to follow it. It is the
  1x windows that take theirs from the reload, as the moment is longer there
  (up to 90 ms) the other way round.
- *Windows zoomed with Cmd +/-:* a switch to or from a preset with a font gives
  every window its display's size, so the zoom is lost. On the kind of display
  that takes its size from the reload, such a window goes to its normal size
  first: two steps. Switches between presets without a font never touch a size.
- *Font not installed, or `ghostty-fx fonts off`:* the normal font and sizes,
  as without the line.

Sizes are set through Ghostty's Apple events, sent to its process directly.
Where macOS refuses them (Hammerspoon needs the Automation permission for
Ghostty), a plain reload changes the font and the alert says that Cmd+0 sets
the size.

A preset with a font is measured with it. Its font and sizes (not the cask) are
part of the code its figures belong to, so changing them makes the figures
outdated. The FX page's previews are drawn in it too, at its sizes, where it is
installed (else in the normal one, as in Ghostty), and the page's title bar names
it with the preset's color scheme and accent color. Its editor has the scheme's own
nvim highlights (`page_look()` in `tools/shader.py`).

### A preset's own colors

A preset may bring a theme, a table of colors by Catppuccin's names:

```glsl
// ghostty-fx-theme: themes/aoc
```

`themes/aoc` is the example: every name in `themes/catppuccin` (the normal
look's colors, by the same names), and, for one's own configs, `heading` and what
is behind a diff's lines (`removed`, `added`) and the parts that changed
(`removed_part`, `added_part`). `removed_text` and `added_text` become the
terminal's bright red and green, which difftastic draws changes in, and `selection`
is behind selected text and tig's selected line.
`check` insists on all of them. `marked` is for marked text, `type` for classes and
types, whose marker is mostly too common to stand out. `session`, tmux's session name, may be
left out and is `green` then, like its icon; so may `menu`, behind the entry picked in fish's and fzf's menus: halfway from `surface0` to `selection` then, and `menu_text`, that entry's text: `text`, in bold; so may `cpu` and `date`, the icons at the right of tmux's bar: `yellow` and `sapphire` then, toned down to one brightness, and
`warning`, `high` and `error`, for numbers that near their limit in Claude's statusline: `yellow`, `red` and halfway then. The schemes' are those of nvim's diagnostics. Dark only. For a shader
that finds marked text by its color, no other color may come near `marked`:
`check` tests that for each preset that finds it by hue.

A line `cursive comment command folder ...` in the table has the shell draw those
in italics, for a font whose italics are a hand of their own (Aurora's Victor
Mono): fish's colors by name, file names in `lsd` and `ls` (`folder`, `link`,
`program`) and the folder in Pure's `prompt` (`parse_cursive()` in
`lib/ghostty_fx_look.py`; `CURSIVE` in `tools/scheme.py`).

A line `list NAME COLOR` gives `lsd`'s folders (`folder`) or its file sizes (`small`
up to KB, `medium` for MB, `large` from GB on) a color of their own (folders are a darker blue wherever
the scene allows one, as the user is used to; `parse_list()`; `LISTS` in `tools/scheme.py`).
In every look names are the brightest in `lsd`'s lists: size and date come after
them, then permissions, owner and group (one quiet tint) and git, each dimmed to a share of them. Age is one color, stronger the more recent (`AGES`). Size has three colors, told apart at a glance, in tones of the scene that age and folders do not use; where a scene shows one color only (Amber, Thermal), three strengths (`DIM` and `listing()`).

A line `code NAME COLOR` gives code in `bat` and delta another color than the name
has elsewhere (`parse_code()`). Advent of Code has such lines: its nvim highlights
(`themes/aoc.json`) are written by hand in the site's few colors, with functions in a
soft gold and strings and types in green, which the snow's glint lights up.

**From a real color scheme.** A table alone recolors Catppuccin: the scheme's
colors, but Catppuccin's idea of what gets which. For full-color presets,
`themes/<preset>.json` therefore brings an nvim scheme's own highlights, painted
over the recolored Catppuccin (which still covers plugins the scheme leaves
out). `tools/scheme.py` takes both from the scheme's plugin, the table for all
other apps too, and prints the lines for the shader's `MARKERS`:

```sh
uv run --with moderngl --with numpy --with pillow tools/scheme.py crt-game <plugin folder> kanagawa-dragon b87848
```

The last color is marked text, picked by eye. A preset that changes brightness
much gets a line in its `FITS`: there each color is sent such that it looks like
the scheme's after the shader (Game CRT brightens about 2.6 times, so its table
is dark). The scheme's license goes beside it (`<preset>-license.txt`). What a
scheme leaves hard to read or tell apart is set there too, by scheme: `CHOICES`
for the table, `HIGHLIGHTS` for nvim, and by preset `LIFTS`, comments nearer to the
text. A preset without a `MARKERS` table needs none for its theme.

### Colors and a font to pick from

The steps, from the candidates to the live checkout: `/fx-look`
([its file](../../.claude/skills/fx-look/SKILL.md)). Its tools:

- `tools/scheme.py ... --into <folder>` makes a preset's theme from a scheme
  without touching `themes/`.
- `tools/look-preview.py shoot GROUP.json` takes real screenshots of presets in
  several color schemes and fonts, each pair of them, and writes a page to pick
  from; its docstring has the file's form.
- `tools/look-preview.py apps clawd` takes every app in a preset as it is now, in
  each variant: fish, nvim (search, selection, GLSL, markdown), delta,
  `git dshow`, bat, hunk, btop and Claude's statusline, with one overview picture.
- `tools/readable.py clawd` tells offline whether comments stay readable over it.

**What a switch does** (`lib/ghostty_fx_look.py`): Ghostty's part goes into
`fx.conf`. Everything else has the old colors replaced by the new ones, about
30 ms after Ghostty's reload, when its first frame in the new look shows (160 ms
for a shader macOS has yet to compile), so all change within a few frames. What
an app had is kept and put back, never worked out from the theme, as two colors
may become one there. A switch between presets without a theme asks no program.

What the look has to say to others is in `~/.config/ghostty/fx-theme/`:
`nvim.lua` for new nvims, a script per theme for fish, `colors.json` (normal
color to the look's, for scripts; only there while a theme is on), and
`state.json`, with what tmux had before. A theme edited while it is on shows
once `ghostty-fx theme` runs. An nvim waiting in a prompt follows when it is
answered.

- *tmux* works out some options from others as it reads its config. Reading it
  again while a theme is on therefore needs `ghostty-fx theme` behind it.
- *nvim* recompiles Catppuccin with the new palette (`lib/nvim-look.lua`).
  `:colorscheme` wipes highlights that plugins and syntax files set, so they
  are saved and put back; those of plugins loaded later are changed as they
  come. A scheme's highlights go on last, and what only Catppuccin colors in
  code (`@` groups) is cleared, so it falls back to the scheme's. A colorscheme
  other than Catppuccin is left alone.
- *bat and delta* read the same cache of themes, and delta has no setting for
  another one. So the cache itself is built anew, from the themes in bat's config
  folder with the look's colors, and again from the originals after it.
- *Files* for other apps (`file` and `look` lines in `fx-colors`, see
  [Themes](../../README.md#themes)): lines that an app changed in its copy go
  into the original at the next switch, unless that was edited too.
- *hunk's* `terminal` theme makes text white where the terminal's is too dark for
  it, as in Game CRT, and derives its bars and the cursor's row from that. So in
  a look it marks only the row's number (the words `"row" "number"` in `fx-colors`).
- *Try changes on programs of your own*, as `tests/test_look.py` does: `HOME`,
  `TMPDIR` and `TMUX_TMPDIR` in a scratch folder put the user's tmux, nvim and
  fish out of reach, but the reload signal still goes to every Ghostty.

### A preset's wallpaper and accent color

```glsl
// ghostty-fx-wallpaper: wallpapers/crt-amber
// ghostty-fx-accent: orange
```

The folder has a picture per size, `<width>x<height>.heic`: at least one for the
built-in display and one in 16:9 (`check` insists). Each display gets the one of
its shape, then of its size; one never seen connected gets 16:9.
`tools/wallpaper.py` draws the ones here, Amber CRT's through the preset's own
shader. The accent is
one of Apple's: red, orange, yellow, green, blue, purple, pink, graphite.

`lib/ghostty_fx_desktop.py` does the switch, in a process of its own once
`fx.conf` has been still for 0.8 seconds, so stepping through presets does not
blank the desktop each time. macOS can set a wallpaper only on the Spaces that
show, so it edits the settings file
(`~/Library/Application Support/com.apple.wallpaper/Store/Index.plist`) and
restarts WallpaperAgent, which reads it. That file's form is Apple's own and may
change with an update. Of several pictures of one's own it picks one for all Spaces and
displays, and notes it as `shown` in `fx-desktop/state.json`, by which Hammerspoon
knows where the menu bar needs its dark strip. macOS's own shuffle would fade from
one to the next without the gray moment, but gives each Space another one and does
not tell which. One's own settings are kept in
`~/.config/ghostty/fx-desktop/` meanwhile; `ghostty-fx desktop` applies again and
shows errors. Measuring runs leave the desktop as it is.

## Changing a shader

From the checkout's root:

```sh
python3 tools/shader.py check                         # all stages; needs glslangValidator (brew: glslang)
uv run --with moderngl --with pillow tools/shader.py preview matrix /tmp/matrix.png --move 1 0 --age 0.6
python3 tools/tests.py                                # all tests and check, each with the packages it needs
```

`check` also compares each shader's `CELL_HEIGHT` (`aoc.glsl`, `crt-amber.glsl`, `cursor/glyphs.glsl`) with `adjust-cell-height` in Ghostty's config (`~/.config/ghostty/config`), or in the preset's own header (`// ghostty-fx-config: adjust-cell-height = 12%`: one line height for both displays, picked so that whole rows fill the window): Ghostty passes shaders no cell size, so the Advent lights and Amber's scanlines find the rows from the cursor, which keeps the font's height.

`preview` renders the declared cursor → FX chain (or `off` for the default shader) on a synthetic macOS terminal: glass, opaque app panel, dim comments and a letter under the cursor. `--move RIGHT DOWN` is in cells; `--age` is seconds since the move. Try `--move 1 0` while typing and after the pause, `--move -40 1` for Enter/wrap, and `--move 20 8` for a jump. Compare `--cursor block`, `hollow` (a window without focus), `bar` and `hidden`. The preview never writes `fx.conf` or signals running terminals. A compiler pass checks GLSL; a still cannot validate Metal, native glass, actual blinking or motion timing.

- **Focus is the block's fill, a rule every preset keeps:** a filled block means the window has focus, a hollow one (Ghostty's outline, `iFocus` 0) that it has none. Draw a focused block visibly filled, see-through at most as far as Abyss's lure (`CURSOR_ALPHA`, 0.45), with its letter readable, and leave an unfocused outline an outline: an effect that inverts or fills the block's cell (Thermal) does so only while `iFocus` is set. Give the outline the focused cursor's own color and glow, the box empty (Abyss, Aurora, Rain): a preset that restyles its cursor and falls back to Ghostty's plain outline without focus looks broken there. Ghostty's outline is a pixel or two wide, so a probe one pixel into the cell (where the focused presets read the cursor's color) finds it empty: read the outline at its very corner. Ghostty draws the hollow block whatever `cursor-style` says, so a bar preset meets it too. Before committing a cursor change, compare `preview --cursor block` with `--cursor hollow`: the two must read as filled and empty at a glance. `uv run --with moderngl --with numpy --with pillow tools/cursors.py <id>` checks this rule for every variant in all four shapes, bar and underline too, in the shell's cursor color and in the one nvim sets on its lit line (`--sheet <png>` shows them all, `--scale 1` as on a monitor; all presets in a few seconds).
- **Direction and grids:** in this macOS setup increasing fragment Y goes **down**. The cursor rectangle spans `y - height` to `y`. Anchor ambient rain to screen pixels, independent of cursor position. A bar/underline rectangle is not a reliable cell-size measurement. Check that distant columns stay put on a jump and a mode switch.
- **Cursor size from its shape, never its style:** Ghostty 1.4 switches `iCurrentCursorStyle` from terminal state before `iCurrentCursor` gets the new glyph's rectangle, so for a moment they disagree: nvim's `r` (replace) reports a block style with an underline's few-pixel rectangle, or the other way round. Read the font's height as `c.z > c.w ? c.z * 2.2 : c.w` (wider than tall is an underline, a cell wide: 0.6 em of a 1.32 em row in JetBrains Mono; a [preset with its own font](#a-presets-own-font) uses its `FONT_EM`), never as `c.w` alone (an underline's is a few pixels, which shrank Thermal's heat, Pulse's glow and Grain's spray), give underline and block the same row (`floor(height * CELL_HEIGHT + 0.5)`) so a switch moves no grid, and for a grid that must stay put across the screen (Matrix's rain) take the previous cursor's exact height right after a switch to an underline, and snap it to a whole font size at the display's scale (`rainRow()` in `cursor/glyphs.glsl`): a block's height and an underline's width disagree by a fraction of a pixel, which adds up over a hundred columns, while Cmd +/- still resizes it, tell a bar by `c.z < 0.3 * height`, and compare old and new style only to notice a switch. Trusting the style once collapsed Matrix's rain into hairlines and changed every `pixelScale()`; `tools/shader.py check` refuses any `CURSORSTYLE_` in a shader. Try a mode switch in nvim (`r`, insert, visual) with every preset.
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

`bench` times each preset's whole chain (cursor stages, then the effect) on the GPU with timer queries, at three times the preview's size or on a screenshot of a real window (`--image`, which matters for effects that look at text). It defaults to an idle cursor; `--age 0.1` times the cursor animations. It reads back a pixel of every frame: a frame nobody reads may be skipped by the driver and then measures as nearly free. A single run varies by 10 to 15% even on a quiet GPU: compare trims with `--rounds 3` or more, which times the presets in turn and gives the median and the spread. `blank`, an effect that changes nothing, is the floor every effect pays. Its numbers come from OpenGL and rank presets; Ghostty renders with Metal. It refuses to run while Ghostty shows an effect, which shares the GPU: times then swing by half between runs and rank trims wrongly (Aquarelle, December 2026: two changes dropped as "no gain" on such numbers). Ask the user, `bin/ghostty-fx off` for the bench, and select their preset again afterwards (`--shared` times anyway). A trial copy is a file outside the tree, `bench trial.glsl` or `trial.glsl:CONST=value` beside the preset, its cursors from its `// ghostty-fx-cursor:` lines; keep such copies in a scratch folder, never in `shaders/fx/`, which Ghostty, `check` and other sessions read.

`measure` switches the running Ghostty through `ghostty-fx`, waits for it to settle, samples the GPU utilization macOS reports (what Activity Monitor and Stats show) and switches back. Under load macOS raises the GPU's clock, so utilization stops telling heavy effects apart near 80%: `--power` (as root, for `powermetrics`) samples the GPU's power and clock instead, the measure that counts for the battery, and the whole Mac's draw from its battery controller (which updates about once a minute: the Mac's overall draw, not a preset's). `--rounds` alternates the presets several times and adds a median per preset, as single samples vary with whatever else runs. `blank` is an effect that changes nothing, created only for the run, so the difference to it is the effect's own cost. A preset can be measured with its constants changed, `preset:NAME=value,...`, from a temporary copy: a way to try a tuning, or to see what one part of an effect costs, without editing the shader. Keep Ghostty in front and leave the Mac alone meanwhile: what other apps draw ends up in the numbers too, so `measure` leaves out samples taken while another app was in front. The effects themselves keep running in every window, focused or not. Utilization overstates small loads, since the GPU clocks down when it is lightly used. Advent of Code's glow showed that fewer screen reads do not always save power: with 12 instead of 16 wide taps the GPU ran slower for longer, at the same power.

What costs: reads of the screen texture inside per-pixel loops (glow, blur, looking for text around a pixel). Skip them where the result does not show (on text, far from text, outside a strip), sample fewer points, and avoid searches that every pixel of a column repeats. Arithmetic per pixel is cheap next to that, and so is a cursor shader that returns early while the cursor rests. A cursor animation that spends its time on every pixel of the screen should first check whether the pixel is within reach of what it draws (the stars' flight, a trail along the path): a bound that leaves out only light below half a level of 255 keeps the result identical. The 24-point bloom spirals (`bloom`, `crt-*`, `matrix`) are not that easy: half the points shows as offset copies of the letters, and probing a few points to skip uniform areas leaves dark holes next to thin glyphs. Most costly of all is telling, at every point of a loop, whether it is marked text (a vote for its background, a fit to each theme color): the glows around marked text that marked text had until December 2026 took 4 to 10 ms of GPU time per frame on the built-in display, at 120 Hz in 8.3 ms per frame. Asking only whether a point lands on a letter's stem, a marker's own color, is one read. Telling a marker by its blend with the background (on the line from the background to it, at least half covered; December 2026), so thin strokes and soft edges count too, timed the same offline, yet live on the built-in display with marked text on (M5, paired with the exact-color test) it saved 8.9 W in Thermal and 3.8 W in Acid (Acid also dropped its vote and 49-tap search), as the background, most pixels, now leaves after one test, and cost 0.3 W in Advent of Code (+23%) and 0.15 W in VHS (+9%), where more pixels now count as marked and get the glow; Amber CRT and Game CRT stayed the same. Kept everywhere for the look. Matrix read +0.5 W with marked text on, but +0.3 W without them too, where its chain runs the same code as before: about the noise of one Matrix run there, so repeat a run before calling a change of that size real.

In a large scene, arithmetic adds up after all (Abyss, December 2026, M5 Pro, bench on a built-in-sized screen): there a dependent operation on every pixel cost about 0.005 ms per frame, and some 600 of them made up most of its 4 ms. What follows from that:

- **Math on the clock alone runs per pixel too.** The GPU does not compute it once for all pixels: 40 hashes fed with `time` cost exactly as much as 40 fed with the pixel. So a part that places its objects from the clock (a jellyfish's cycle, beat and height, a layer's drift) pays for that on every pixel, also where none of it shows. Put the test that rejects most pixels first, with a conservative bound if the exact one needs more of that math: Abyss's jellyfish test left and right (one hash and a `sin`, rejecting four in five) before their exact height (a hash, an `exp`, divisions), its little ones a box from the big one's height before their loop, and its bubbles the cursor's rows before anything else, which saved 6%, every pixel identical.
- **Code costs even where it never runs — and register cliffs are super-linear.** A branch no pixel takes still raises the whole shader's register count and drops GPU occupancy across every pixel: Abyss's cursor drawing cost 0.2 ms with the cursor nowhere near, its bubbles 0.08 ms, its far jellyfish 0.09. Worse, Apple GPUs allocate registers in discrete buckets: in Synthwave (December 2026, M5 Pro built-in), pyramids (+0.21 W) and light cycles (+0.23 W) were each cheap on their own, yet compiled together jumped by +1.42 W (+129 MHz) — even on daytime frames where no cycle ran — and adding a handful of extra live variables or inlining a heavy helper three times tipped the compiler into a 60× spill cliff (2 ms to >100 ms). A part's switch (`COMB=false`) measures work and register pressure together; to tell them apart, keep the call guarded by a test no pixel passes (`if (COMB && fragCoord.y < -1e6)`). When `A + B` costs far more than `A` + `B`, shrink live ranges across `scene()` rather than cutting the look: don't hold extra `vec3` temporaries or duplicate traffic/cull loops across unrelated passes, compute neighbor/seam texture reads *after* `scene()`, and keep heavy helpers in one loop rather than unrolled copies.
- **Skip zero-weight math and share trig.** Guard expensive math that gets multiplied by zero on most pixels — flat stretches where `gHills == 0` (skipping Newton hill solves), solid wall pixels between windows (`pane == 0`, ~78% of towers), pure asphalt skipping shoulder grids, foreground `fract(lod) == 0` skipping the coarse grid octave, daytime skipping stars/searchlights — and compute value + derivative from one `sin`/`cos`/`exp` pass (Synthwave's `groundZSlope` and `roadXSlope`). Together with the register diet above, that cut Synthwave by 0.95 W built-in and 0.39 W external with zero visual change.
- **Bench at the display's size.** `bench`'s synthetic screen is 800 × 360 points, enlarged: objects sized in points (a jellyfish, a ray) cover far more of it than of a real display, so its culls look weaker and its ranking can mislead. Pass a screenshot or a blank image of the display's size with `--scale` matching its pixel scale (`--scale 2 --image` a 3456 × 2160 PNG for the built-in one).
- **Keeping text readable: spend reads where they show.** A seam or halo that darkens the effect beside letters reads the screen at a few points around each pixel, and it costs those reads times the share of pixels that runs them, so where it runs matters as much as how many points it looks at. Night Garden (December 2026, M5 Pro) widened its seam from 4 reads to 16 and lowered its brightness gate from 0.13 to 0.09, which took in most of the mist: 81% of the garden instead of 47% ran it, and the built-in display went from 3.60 to 4.75 W (+32%), while the commit read "no change" on `bench`'s small synthetic screen. The lean seam since gives each pixel only what its brightness needs: no reads where darkening would change it by less than a level (`(bright - SEAM_DARK) * fade < 1/255`), 4 wherever the garden is short of the bright plants, and all 16 with the diagonals and the outer edge only over them, where the text needs them; it looks the same, for well over half the cost offline. For a new readability treatment, from the start:
  - gate on the visible change, not on a round threshold: work out what the darkening does to a pixel of that brightness, and skip it where that is under a level;
  - scale the points with the contrast: a 4-point cross is enough where the effect is dim, the wide ring with diagonals and an outer edge only where it is bright; stop as soon as one ring finds a letter;
  - count the gate's share before benching it: a debug copy that writes the gate's input as its color (`fragColor = vec4(bright, share, 0, 1); return;`) and a count of pixels above each threshold shows what share of the screen pays;
  - bench it with real text at the display's size (`--image`, see above), never on the synthetic screen alone: it has four lines of text, and the cost of reads around letters depends on how much text there is and where.
- **Try loops rolled, and draw front to back.** Umbra (December 2026, M5 Pro, bench on a built-in-sized screen) ran 13% faster once no loop was unrolled (`for (int i = 0 + NOUNROLL; ...)`, `NOUNROLL` a 0 the compiler cannot know): unrolled, its sparks alone were 18 copies of their code. Aquarelle, the same week, gained nothing from it: whether rolling pays depends on how much code the unrolled copies add, so bench it, preset by preset. Drawing its layers front to back saved another 12%: where the near bank or the wood covers a pixel whole (`fill()` is exactly 1 inside a shape), the layers behind it are skipped, the same to the level. Folding call sites into loops (its three fog banks, two cocoons, the sign's letters) and bounding boxes around small parts gained nothing measurable.
- **Let a 2x2 block split smooth noise.** Noise that hardly differs from one pixel to the next (fog, a paper's mottling, light shafts) can be worked out once for a block: each of its four pixels does one of four, at the block's middle, and they share them through the derivatives (`blockFour()` in `aquarelle.glsl`). December 2026, M5 Pro: Aquarelle 18% less GPU, Umbra 3 to 8%, Abyss's shafts a few percent; Acid's glow, 24 reads shared the same way, a third. It pays only for four calls of the same function (different ones all run on every pixel), and not where an early exit already skips the noise (Aurora's Milky Way: nothing). Outside any branch, and before the shader reads the screen at a moving position: placed after Abyss's wobbling reads it left stripes in the letters, which `look` caught.
- **Tried in December 2026 without gain:** loops kept rolled in all the other presets (the same or slower: Matrix 19%, Synthwave 17%, Demo 12%). Synthwave's shadow along words costs its 7% only while the sun is up. Bloom with 18 points instead of 24 is 23% cheaper, but its glow gets grainy at the built-in display's size (`look`: unsure, 0.30). Aurora with a cheaper hash, 3 to 8%, would redraw its curtains and mountains. Night Garden's cost is its plants' drawing itself, none of it code that only sits there.
- **Prove a trim changes nothing** with `look` (below): it says "identical" only when every frame is at most one level apart, at the built-in display's and a monitor's size and on the synthetic terminal with the cursor moving and in each shape (block, hollow, bar, hidden).
- **Tell whether a trim shows** before anyone looks at it live: `uv run --with moderngl --with numpy --with pillow --with flip-evaluator tools/shader.py look <id>` compares the working tree with what is pushed (`--base <rev>` for another; `<id>:CONST=value` a variant against the effect as it is), on the built-in display and a monitor, with dense code, marked words, a tmux bar, a statusline and bright text on panels. It scores the difference with FLIP (NVIDIA's measure of what people see flipping between two images, at a viewing distance), each version averaged over a dozen moments, so random glitches compare by what the eye keeps of them, and says "the same to the eye", "shows", or in between "unsure"; for every change short of "identical" it writes a page beside the FX page (`look/<preset>-<time>/index.html`, `--open` opens it) that flips between before and after at each worst spot, with both side by side and where they differ, and lists it in `look/index.html`; it prints both as `file://` links. That overview shows under "To check" the comparisons of code the checkout runs now and hasn't released (a switch still in the shader counts), and moves the rest to a collapsed archive, released or dropped and changed since, whose pages go after four weeks; each `look` and the ref hook (`look-overview`) rebuild it, so accepting, dropping or releasing a trim takes it off the list. The FX page follows it live (it reloads `look/open.js`, as it does `fx-state.js`): while anything is open, its title bar links to the overview ("To check · N"), and each preset with an open comparison has an eye by its name that opens its newest page, both in a new tab. `--file <shader>` tries a shader that is not in the tree, such as a variant given up. Each side runs its own cursor stages, the base's from its revision; to try a cursor stage, give the trial effect a `// ghostty-fx-cursor:` line with the full path of the trial stage. Its thresholds come from verdicts seen live (December 2026): every trim the user could not tell apart scored at most 0.18 on the built-in display and 0.28 on a monitor, every one that showed (Bloom with fewer points, Rain's halo with fewer) at least 0.36. A largest pixel difference cannot tell them apart: Amber CRT's bloom differed by 25 levels unseen, Rain's halo by 11 seen, as offset copies of the letters in a dim halo on the dark glass. A change meant to change nothing (work skipped where it can't show) should come out "identical": every frame at most one level apart, also with the cursor moving and in each shape. Hand over only "same" or "unsure" for a live look, and add each new live verdict to the calibration beside `LOOK_SAME`. The steps around it, from benching to the user's live look: `/fx-trim`. Offline scenes need marked text in the colors the shaders' `MARKERS` tables hold, as Ghostty renders them: drawn in the theme's hex, no effect sees them as marked.

**Whether text stays readable over a preset**, before anyone looks at it live: `uv run --with moderngl --with numpy --with pillow tools/readable.py <id>` (`--base <rev>` beside an earlier version, `--sheet <png>` for a picture of each worst spot; all presets without an id, about half a minute) draws a screen of code in the comments' color of the preset's theme, in every variant, and counts the letters whose contrast to what is right around them is below 2. It follows letters that a preset bends or shifts, and names those it cannot judge (Acid sets letters off by color, not light). Its thresholds and where they come from stand in the file. A "look" there is a reason to look, not a verdict: a passing glitch or a dark corner may be meant.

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

`--setup both` measures with the monitors, then has Hammerspoon move every Ghostty window to the built-in display (it needs Accessibility access), measures there and puts the windows back, also when stopped; each display's run lands in its own folder, as the separate setups do. `watch-power.py` renews the sudo ticket every minute, so the password is asked once however long the run. Each sample is written as it is taken (`measure --partial`): a run stopped with Ctrl-C, or by losing focus, resumes where it stopped when the same command meets the same conditions (machine, displays, power source, presets, timing; kept in `tools/paired-runs/.resume/`); a preset edited since is measured again, the others keep their samples, each resumed stretch after an effects-off reading of its own. A pair whose two sides run the same shaders (nothing changed since `--baseline`) is measured once, as is a preset the baseline lacks (a new one). The run measures a fixed scene of its own (`--no-scene` measures the screen as it is): a tmux window `fx-measure` in the session it runs in, with nvim on `tools/measure-scene/scene.py` (read-only, the cursor on the p of `def parse`; the folder is its language servers' root, `pyrightconfig.json` and `ruff.toml`, so they read nothing beyond it) and beside it a listing of fixed text (`lsd.txt`) over the run's own progress (`compare-power.py follow`, a small dashboard: a title line with the display, the power source and that Ghostty and `fx-measure` stay in front; its readings as a table, each against the round's effects-off reading before it (with `--setup both`, each display's under a rule naming it; no lines for pauses, which the foot shows while they last), and the step under way; at the foot a bar and one line with where the run is, or why it pauses, and the time left and when it ends; redrawn as it changes, from what the FX page reads too), so a run on the built-in display alone shows how far it is while the scene stays in front; a run never resumes onto a changed scene (its layout and files are part of the resume key); on each display Hammerspoon gives the window that display's font size (`fitFont`, as when a window lands on a screen: 17 pt on the built-in display, 22 pt on the monitors, see [Font size per display](#font-size-per-display)) and maximizes it, and the run records the grid and refuses to resume on another; afterwards it closes the window, puts Ghostty's windows back and steps the font size back to the grid the terminal had before. Don't switch tmux windows meanwhile. `--presets crt-amber matrix` measures only those (default: every preset, and `icy`, the default cursor alone); `--presets abyss:ACCENTS=false` only without marked text, in half the time; and a *variant*, a preset with constants set as `measure` takes them (`abyss:COMB=false,ACCENTS=false`), measures what a part costs: beside the preset in the same run, `python3 tools/compare-power.py variants` lists each variant against it, in watts and GPU cycles saved (a variant is an experiment: never a profile, a trial or on the page; to keep a trim, change the shader and measure that); `python3 tools/compare-power.py plan --setup builtin` prints the cases and the minimum duration without switching anything (all presets: about 43 min a display, 85 with `both`). The run pauses while Ghostty is not in front, tmux shows another window than `fx-measure` (asking Claude a quick question in another window, say), the screen locks or the screen saver runs: the step under way is left out, the terminal and the FX page say why, and once all is back for two seconds it continues where it was, after an effects-off reading of its own (a new stretch, as a resumed run takes; `measure --pause-file`). It goes on while the pointer is on another Mac (Universal Control, which macOS at times then has in front, without windows of its own; mostly Ghostty stays in front), as long as Ghostty's window stays the topmost one here. `watch-power.py` renews the sudo ticket, keeps the Mac awake and logs start and end to `~/Library/Caches/ghostty-power-watch.log`; the terminal it was started in shows one progress line, redrawn in place, and the scene's pane and the FX page show the run's progress too. Each run writes `tools/paired-runs/<setup>/<run>/comparison.json` and `.html` (not tracked): old and new GPU watts above effects off and `saved_w`, the median of paired old minus new (negative: the new version uses more), with its range across rounds (not a confidence interval).

**What is missing:** `python3 tools/compare-power.py gaps` lists, for this Mac (`--machine "M4 Pro"` for another) and each display, every preset mode as *measured* (the profile measured the code there now), *changed* (the code changed since), *maybe changed* (a profile from before profiles recorded their shaders, and the code differs from the commit it likely measured) or *missing*, with the date of the profile it comes from, and each preset as existing, modified (changed since pushed, committed or not) or new (not pushed yet: a preset is released only once pushed). Comments and spacing don't count, so a header rewrite leaves a preset measured. `--fill` on `plan` and `run` measures, per display, only those not measured, so a new or edited preset costs a run of its own and not the whole set; a modified one is still paired against what is pushed.

**Release candidates:** presets about to be released live on the branch `fx-rc`, stacked between `main` and `fx-candidates` (`main` ← `fx-rc` ← `fx-candidates`, the live checkout on `fx-candidates`). A preset is a release candidate while its code on `fx-rc` differs from what is pushed; `fx-rc` is pushable (`origin/fx-rc`), so they can be worked on from another Mac. `python3 tools/rc.py status` shows the stack, the candidates and their trials; `rc.py promote <preset>` makes a candidate one (a commit on `fx-rc` with its shader, its cursor shaders (shared ones too), its cursor-table row (a row it shares with others needs writing by hand) and its id in `order`; `fx-candidates` rewritten on top, its tip's tree unchanged); `rc.py demote <preset>` is the reverse, to release the others without it (a commit that also changed other things stays on `fx-rc`, named in its output, for you to reword or split); `rc.py place <preset> --after <id>` sets its place in `order` in every commit of both branches (a fixup of `order` sunk into `fx-rc` conflicts with each candidate's own line); `rc.py sink [<commit>…]` moves commits from `fx-candidates` down onto `fx-rc`, `--into <fx-rc commit>` folds them into one. Both keep the old tip as `refs/backup/fx-candidates-<time>`. Releasing is `git push origin fx-rc:main`; afterwards rebase `fx-candidates` onto `main`. Getting a candidate ready moves its cost either way (optimizations and look tweaks alike), so each run of it is a *trial*: the newest paired run of it after its *base*, the newest profile with it (what its header shows), not kept as a profile yet. `python3 tools/compare-power.py trials` lists each trial beside its base, with the change; the Measurements tab shows the release candidates first, a group of their own, each line its trial, with its change against the base as an edited preset's against the pushed one (the base on hover, and in the trial's place until there is one); a trial of code changed since is outdated (the clock). `--fill` counts a candidate with a current trial as measured. To keep trials, `python3 tools/compare-power.py keep --presets aurora abyss --name aurora-abyss` writes each display's as a profile of just those presets (`tools/power-<display>-<date>-<chip>-<name>.json`), the new base; then `shader.py headers`. `keep` also points `refs/fx-base/<preset>` (local) at a commit holding the code the new base measured (the run's commit, or a snapshot of the tree where the run measured changes not committed): for a new preset with that ref, the FX page's pencil switch and `ghostty-fx version` (⌃⇧⌘E) switch between the preset as it is now and as its base measured it, as an edited preset's switch between the edit and what is pushed; once released, what is pushed takes over.

**When a run ends,** `watch-power.py` rebuilds the FX page, so its figures show there (as trials), and sends an ntfy.sh message with the results, `compare-power.py summary --since <stamp>`: per display, each preset's GPU power over effects off, against the figures kept before and, for an edited preset, its pushed version from the same rounds, better, worse or about the same (within 0.1 W), and against the 3 W budget; also one when the run stays paused for a minute after measuring began, as nothing else tells while the screen stays unlocked. The topic: `GHOSTTY_FX_NTFY`, else `git config ghostty-fx.ntfy`, else `~/.config/agent-notify/ntfy-topic`; `--no-notify` sends none.

**Updating the FX page:** the page (`~/Documents/claude-artifacts/ghostty-fx/ghostty-fx.html`, not tracked; `git config ghostty-fx.page <file>` puts it elsewhere) is built anew by a git hook whenever a commit, pull, push, checkout or rebase moves a branch or what is pushed, so it follows what counts as new, edited or released; enable it once per clone with `git config core.hooksPath .githooks` (`.githooks/reference-transaction`; its last output in `~/Library/Caches/ghostty-fx-page.log`). Edits not committed still need `shader.py page` by hand. A run stays out of the FX page until you keep it. Once a preset's change is kept, turn each display's latest run into a profile, then write the headers and the page, and commit the profiles and headers with the change:

```sh
python3 tools/compare-power.py profile --comparison tools/paired-runs/builtin/<run>/comparison.json --output tools/power-builtin-<date>.json
python3 tools/compare-power.py profile --comparison tools/paired-runs/dual-external/<run>/comparison.json --output tools/power-external-<date>.json
python3 tools/shader.py headers   # each preset's "// Power" lines, from every tools/power*.json
python3 tools/shader.py page -o ~/Documents/claude-artifacts/ghostty-fx/ghostty-fx.html
```

A profile is the run's new chains with their effects-off readings, the GPU's busy share and clock included (runs from before 6 December 2026 kept only GPU power). Each preset's cost in it (`extra`) is the median over the rounds of new minus the effects-off reading before it, as a resumed run took effects off again after a stop; it records GPU cycles too (busy share × clock, in millions a second), which compare the work across Macs whose power management clocks the GPU differently, and the measured shaders' hashes, in full and comments aside, and commit (`chains`, `codes`, `revision`), from which `gaps` tells what changed, also after a run of changes not committed yet and a header rewrite. For an edited preset, whose baseline ran other shaders, it keeps that side too (`baseline`, as `extra`, with its chains): the committed version from the same rounds, which the Measurements tab sets beside the edit. Per machine and display, the newest profile leads (within a day, the later paired run) and older ones of that machine fill the presets it lacks, so a run of only the changed presets suffices. With only one display at hand (on the road), profile that one, and say in the commit which display still shows older figures.

`measure` needs root, so the person at the Mac runs it in their own terminal, with Ghostty in front and the screen showing typical work; it keeps the display awake, shows in a terminal a bar with the step under way and the time left, and Ctrl-C stops it with what it has, then without writing the JSON, so a stopped run does not replace a full one. It first checks that the system is quiet, with effects off, up to three times a few seconds apart: the GPU under a limit per display, about twice what a run reads there with effects off (`QUIET_GPU`: 1.5 W with the monitors, 2.5 W on the built-in display, which at 120 Hz idles near 1 W), and no other app using the GPU, such as a browser playing a video (windows behind Ghostty count too: its translucent window makes WindowServer redo the blur for each of their frames; this page pauses its preview while `measure` runs and then holds still) and records whether the Mac ran on AC power or battery and whether external monitors were connected (`display`: `external`, or `builtin` with the built-in display alone). It measures each preset in full, also where `ghostty-fx` would start a lighter variant (`GHOSTTY_FX_VARIANT=full`). `all` is `off`, `blank` and every preset in the switcher's order, each with the variants it offers (`vhs:ACCENTS=false`); other cases can follow, such as `aoc:FAIRY_LIGHTS=false` (the preset with a constant changed). `off` still runs the default cursor shader (`../manga_frozen.glsl`), so each number is what a preset adds to keeping just that cursor; the cursor shader's own cost is left unmeasured, as it draws only for a moment after the cursor moves and returns early otherwise. The JSON keeps every sample, the medians, the date, the power source, the display and the battery's capacity; `tools/power-external.json` (on AC) and `tools/power-builtin.json` (on battery) are the M4 Pro's last full runs of `measure` alone, with the external monitors and on the built-in display, and `tools/power-<display>-<date>.json` the profiles of the paired runs that followed (`-m5` for the M5 Pro's), committed with the headers they produced; `headers` and `page` read every `tools/power*.json` (another Mac's too, such as `power-external-2026-12-06-m5.json` from an M5 Pro), per machine and display the newest run first (the largest of a day), and fill what it lacks from older or smaller ones of the same machine, each against its own effects off; one machine's readings never fill another's. Its `mac` readings, what the battery controller says the whole Mac draws, are no measure of a preset: on battery they lag by minutes, and on AC they include charging.

`headers` writes, after each preset's `ghostty-fx` lines, its GPU power over effects off with the external monitors and on the built-in display, the full effect and then each other variant by its name (under the run's floor as a bound, "<0.8 W", as the page shows it; the alert reads it so and shows one decimal at most, and what a variant saves beside a bound as a range, "0.8–1.6 W saved"), and replaces the lines of an earlier run: a pair of lines per machine, the newest first (`--machine` writes one machine's only); `bin/ghostty-fx` takes the pair of the Mac it runs on (else the first) for the variant it starts, by this Mac's own figures only. A pair carries the code it measured (`code <hex>`: the preset's and its cursor shader's code, comments aside) where this checkout's profiles measured exactly that on every display of the pair, the code there now or as pushed; so for an edited preset `ghostty-fx` shows each version its own figures, wherever its pair stands, and "not measured" for the edit until a run measures it (this Mac's pair stamped for other code never stands in). `page` writes the FX page, a standalone page from `tools/fx-page.html`, from every machine's runs (the list and the gauge show the Mac the page was built on; the terminal card's Measurements tab, beside Preview, shows every figure: watts, GPU busy % or GPU cycles, one machine or both and one display or both, each a choice of three, the bars scaled to the largest figure shown; an outdated figure, measured before the preset's code changed, is dimmed with a clock, and a new or edited preset carries an icon in front of its name, each explained on hover; while there are any, the new ones come first, then the edited ones, each a group of its own that folds, and the others below, folded until opened (the page keeps what was folded); an edited one has one line per machine and display (unlabelled), its edited figure, whose bar shows the change against the pushed one: a tick where that ends, the stretch it adds hatched red or what it saves outlined green, and under the figure the change in green (▼ less) or red (▲ more), also as a share, the pushed figure on hover; until the edit is measured, the pushed figure stands in, labelled so; an edited preset counts its cursor shader too, and a line on top says how many presets this Mac has not measured as they are now and about how long that takes (the names on hover), with a button that copies the `--fill` run that measures just that), from its runs (a switch on the preview, shown on hover as a video player's controls, where a green dot marks the display Ghostty is on, or a bar's icon or the bar itself, picks the display): a battery gauge for a load the slider sets, in battery time or what the Mac draws (a time / power switch), its charge followed, as in the list's bars, by what the effect drains, the loss written inside the battery, the gauge full at what that load gives with effects off, so an effect's drain shows as its share of that time at any load (idle to heavy, "light" being 7.2 W, `--light-w`), the presets with their extra power (new ones first, then edited ones, then the others, set a little apart), the picked display's bar in full and the others shown quieter, each on a line of its own; under the run's floor the gauge says at most what the floor would take, as the readings cannot tell less from nothing (the floor: the highest round of any preset whose rounds also reached effects off, at least 0.05 W, or, for a run whose cheapest round stays above 0.3 W with the monitors or 0.1 W built-in (one costly preset alone), the run before's; one noisy preset raises it for the whole display, as VHS's −0.09 to 0.81 W did on the M4 Pro's built-in display on 7 December 2026, where a rerun of the light presets alone (`--presets vhs aoc crt-color --rounds 5`) brought it to 0.3 W, while on the monitors the same rerun raised it from 0.05 to 0.19 W and so stayed out of the page: a run's floor is only as good as its worst round; the list and the Measurements tab show such a figure as "<0.3 W" with a hatched bar, explained on hover); and its cost beside it, yellow from 3 W and red from 8 W (a preset with variants shows its range, "0.7–2.4 W", the bar solid up to the lightest and hatched up to the costliest, each on hover; the Measurements tab too, where a preset opens into a line per variant; an FX switch and a menu with the preset's variants), and the chosen one running live on a fake terminal whose content follows the load: a tmux window with nvim in it at every load, the cursor where the work is (a shell beside a README; editing beside `ruff --watch`; beside a dev server and tests; beside a build and htop; a 2×2 with btop, a build and service logs). That terminal is a maximized Ghostty window on the built-in display (`WINDOW` in the page: the screen in points, less menu and title bar) at the font size Ghostty's windows get on the display the switch picks (`display_font_sizes()`), scaled to the card's area so it has about as many cells as there, on either display, as a point looks about as large on the 1440p monitor and the font keeps its size when the display changes; − and + step the size as Cmd − and Cmd + do, kept per display, and the size between them resets it. The switch also sets the preview's pixel scale (1× for the monitors, 2× for the built-in display; the effects run at that scale and a last pass lays its pixels onto the screen's as sharp squares, alike at any browser zoom), so a preset looks as it does there; the preview's rows are the cursor's height 8% taller, rounded as the shaders round it, so they find the rows as in Ghostty. The row Ghostty runs carries a green dot. Picking a row or a variant previews: Apply, beside the FX switch and the variants and, for an edited preset, the version switch (the pencil: on, the edited files; off, as pushed; it applies at once) at the head of the list (the display, the font size and the load slider are on the preview, shown on hover as a video player's controls) and dimmed while there is nothing to apply, lights up, what is set otherwise than in Ghostty is dashed, and Apply opens `hammerspoon://ghostty-fx?preset=…&version=…&variant=…`, which Hammerspoon hands to `ghostty-fx` (the browser asks once whether the page may open Hammerspoon). It opens on what Ghostty runs, the display and the variant, and follows them: `ghostty-fx` writes them to `~/.config/ghostty/fx-state.js`, which the page loads as a script every 2 seconds (a page from a file may load scripts from files, but not read them). While `measure` runs, `ghostty-fx` says so there (`GHOSTTY_FX_MEASURING=on`), as does the run's progress (`~/.config/ghostty/fx-measure.js`, also while it pauses), and the page holds its preview, which would use the GPU (its play button gone), and opens a third tab, Measuring (⌥⌘3; the tabs take ⌥⌘1, ⌥⌘2 and ⌥⌘3, as the browser keeps ⌘1 and ⌘2 for its own tabs, a vim extension the plain digits, and macOS ⌘M), with the run's progress, the time left and when it ends at that pace, its readings as the scene's pane shows them, each round in a column of its own, side by side as the width allows (with `--setup both`, each display's under a heading) and, while paused, why (nothing on it moves meanwhile: under Ghostty's translucent window each frame of the browser's would make WindowServer redo the blur, which the quiet check reads as GPU power); Preview and Measurements stay at hand, and the tab closes when the run ends. `measure` waits for the page before its quiet check. The preview and the polling also stop while the page's tab is in the background. The preview runs the same shader chains in WebGL2 (GLSL ES; `WEBGL_FIXES` in `shader.py` lists the few int-to-float spots it patches), with the terminal's colors converted to Display P3 as Ghostty hands them to shaders, so the glow markers work.

Across Macs, watts don't compare: each Mac clocks its GPU its own way. GPU cycles come closer but don't match either. On the fixed scene (7 December 2026) the M4 Pro counted 15 to 45% more cycles than the M5 Pro for most presets, the same only for Bloom and VHS with the monitors and for Game CRT and Thermal with marked text on, on the built-in display (666 and 673, 702 and 715 million a second). For the same cycles the M4 Pro draws more on the built-in display (Game CRT with marked text on 10.5 W against 7.1 W), and mostly less with the monitors. Compare presets within one Mac.

The last runs (M4 Pro, 7 December 2026, paired runs on the fixed scene, on AC), GPU power over effects off, which the headers carry per preset:

- External (two 1440p monitors at 1×, 60 Hz): the GPU stays near its lowest clock (338 MHz, up to about 520 MHz for Matrix, Game CRT and Thermal with marked text on), so power barely tells the presets apart: everything adds 0.07 W (Color CRT) to 0.93 W (Game CRT with marked text on). How busy the GPU is shows more: effects off 35%, the presets add 1 (Color CRT) to 37 points (Thermal with accents).
- Built-in (3024 × 1964 at 120 Hz: about three times the pixels per second): the busy share hardly moves from effects off's 60%; the clock does instead, from 570 MHz to about 1.5 GHz, and power with it. Without marked text the presets add under 0.3 W (Color CRT and Advent of Code; the floor of the light presets' rerun, which also measured VHS at 0.36 W) to 3.5 W (Matrix; Thermal 3.4 W, Bloom 3.3 W). With it Advent of Code adds 1.6 W, VHS 1.9 W, Amber CRT 2.3 W, Acid 2.5 W, Matrix 7.2 W, Thermal 7.7 W and Game CRT 10.5 W. Hence marked text off there in Game CRT, Thermal and Matrix (3.6 W over its plain), on in the others; on the M5 Pro Matrix's accents add 1.8 W and stay on.
- Against the 5 December runs (an unfixed scene and older shaders): on the built-in display Acid's marked text went from 17 W to 2.5 W and Game CRT's from 15.8 W to 10.5 W, while Matrix's rose from 1.6 W to 7.2 W, the scene and the shaders changed both, so these say what it costs now, not why it changed.

A GPU at its limit, as marked text kept it before (Amber CRT and Matrix 21 to 23 W, VHS 15 W), also drops frames (the display's 8.3 ms per frame are not enough), so Ghostty stutters and lags a little when typing, other apps that draw with the GPU can stutter, and the Mac warms up. The display, not the power source, makes the difference: on AC with the built-in display alone (`tools/power-builtin-ac.json`, 4 December 2026) effects off keeps the GPU 53% busy at 1.1 W, and marked text, as it was then, added as much as on battery (Advent of Code 24.5 W, VHS 14.3 W, Thermal 23.5 W; without them 0.15, 0.18 and 4.0 W). `tools/power-aoc-builtin.json` adds Advent of Code without some of its parts (the lights, snow and stars cost nothing measurable), and `tools/power-aoc-external.json` showed that the screen's content counts too (Advent of Code's marked text, as it was then, took 2.4 W one day, 1.26 W in the full run).
