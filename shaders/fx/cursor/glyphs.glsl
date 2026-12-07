// ghostty-fx cursor: glyph rain (Matrix)
// "Matrix" rain on real character cells, with made-up glyphs that keep
// changing:
// - typing: the typed character forms out of flickering glyphs in its own cell;
//   from some letters a stream falls right away, now and then also in a column
//   beside them, and keeps falling while typing goes on (Ghostty gives only
//   the last keystroke, so on forward steps the letters before are inferred,
//   CADENCE apart, as in AoC's star wake),
// - short moves along the line (word jumps, completions): a few of the
//   characters passed drip down the same way, one after the other, nothing
//   around them; long ones (Enter, Home) behave like typing,
// - one line up or down (j/k, wrapping, Enter): like typing, plus a small
//   version of the jump impact below (a shader can't know where lines end, so
//   it can't tell which cells were passed),
// - bigger jumps: the rain's glyphs along the way scramble, changing fast, from
//   where the cursor was to where it lands, and in some of the columns crossed
//   a drop runs down from the way, one column after the other, so all motion
//   stays vertical, as the rain's; it "hits" where it lands: a splash of glyphs
//   around the new cell, and a ring spreading outward to its left, right and
//   below (never above), closest first, each then falling as a new stream,
// - all the time: a faint rain across the whole screen, only on empty
//   background, never over text (cursor streams too). Background an app paints
//   darker than the theme's (btop's black) counts as empty and is let through
//   as the theme's, so the rain runs on across it. It follows the film (1999 opening, after
//   frame-by-frame analyses by matrix.watch and carlnewton/digital-rain-analysis):
//   glyphs never move, a string grows one row per tick and is erased from the
//   top by an invisible deletion string, some strings only become visible lower
//   down, about one in five has a bright leading glyph (now and then all of
//   those stammer together, holding a tick), and glyphs change in
//   place all on the same frame, with a short cross-dissolve. Short fragments
//   also turn up in the middle, grow a few rows and are erased again. The
//   rain swells and thins slowly, without a noticeable rhythm (fill()). Strings
//   fall slower than the film's (a row per frame, 24 rows a second).
// Ghostty's shader y axis points down on macOS, so rows count downward.
// The rain stays dimmer than glowing marked text; only fresh cursor glyphs,
// for their first moments, and some leading glyphs far from any text come out
// in a marker color (see MARKERS), so Matrix draws them pale, near white, with
// a glow, as in the film.
// Runs before Matrix, which turns everything into green phosphor.

const float FORM = 0.3; // seconds a forming cell flickers
const float DRIP_DELAY = 0.08; // seconds until a character passed on a word jump starts dripping
const float DRIP_SPEED = 12.0; // rows per second, about like the background rain
const float LINE_MAX = 16.0; // same-row moves up to this many cells count as word jumps;
                             // longer ones (Enter, Home, ^A) behave like typing
const float LINE_SHARE = 0.3; // share of the characters passed that drip on line moves
const float LINE_STAGGER = 0.2; // seconds from the first to the last drip
const float RAIN_RADIUS = 9.0; // cells around the new position that get glyphs
const float SMALL_RADIUS = 3.0; // the same, for one-line moves and Enter
const float RAIN_DENSITY = 0.6; // share of columns in that area with a glyph
const float IMPACT_SPEED = 30.0; // how fast the ring spreads, in cells per second
const float HOLD = 0.12; // seconds a glyph stays put before it starts to fall
const float RAIN_SPEED = 10.0; // rows per second (each stream a bit different)
const float CELL_ASPECT = 0.43; // cell width / height of the font, for a bar cursor
const float CELL_HEIGHT = 1.08; // adjust-cell-height in config, as in aoc.glsl
const float NEW_BRIGHT = 4.0; // new streams start this much brighter than the background rain
const float NEW_SETTLE = 0.6; // seconds until they're as faint as the background rain
const float NEW_LIFE = 1.8; // seconds until they're gone
const float BG_COLUMNS = 1.0; // share of columns with background rain
const float FILL_LOW = 0.45; // share of strings that show when the rain is sparsest
const float FILL_HIGH = 1.0; // and when it's densest (see fill())
const float BG_SPEED = 13.0; // rows per second (film: 24, a row per frame)
const float BG_TAIL = 10.0; // full tail length of streams started by the cursor
const float BG_STRENGTH = 0.15; // brightness of the background rain, at a string's lower end
const float CURSOR_STRENGTH = 0.08; // brightness of cursor streams once settled
const float BG_TAIL_DIM = 0.15; // brightness at its upper end, of that
const float BG_HIGHLIGHT = 0.2; // share of strings with a bright leading glyph (film: 1 in 5)
const float BG_HIGHLIGHT_BRIGHT = 2.0; // how much brighter that leading glyph is
const float GLARE_SHARE = 0.6; // share of them that glare, pale and glowing, where no text is near
const float STAMMER = 4.0; // seconds between stammers: all highlighted strings hold a tick (divides 600)
const float BG_LATE = 0.09; // share of strings that become visible lower down (film: 9%)
const float TICKS = 8.0; // glyph change ticks per second (film: every 3 frames)
const float BUSY_TICKS = 2.0; // one glyph change per interval, on a cell-specific tick
const float CALM_TICKS = 25.0;
const float STRENGTH = 1.0;
const float FRAG_COLUMNS = 0.5; // share of columns where fragments turn up
const float FRAG_GAP = 40.0; // most rows of quiet between a column's fragments
const float TYPE_SPEED = 15.0; // rows per second of the streams typing starts
const float TYPE_TAIL = 7.0; // their full tail length
const float TYPE_LIFE = 1.4; // seconds until they're gone
const float TYPE_BRIGHT = 1.8; // they settle this much brighter than the background rain
const float TYPE_START = 2.6; // and start this much brighter, so their head stays under HEAD
const float TYPE_DELAY = 0.25; // seconds a letter's stream lags behind it
const float TYPE_SHARE = 0.5; // share of the letters typed that start one
const int TYPE_LETTERS = 10; // letters back that still have one falling (TYPE_LIFE / CADENCE)
const float CADENCE = 0.15; // seconds assumed between keystrokes, for the letters before
const float SPLASH = 0.15; // share of the columns beside a letter that get one too
const float TRAIL_SWEEP = 0.08; // seconds for a jump's scramble to pass end to end
const float TRAIL_FLASH = 0.18; // seconds the glyphs it passes keep changing
const float TRAIL_WIDTH = 1.6; // how far from the way glyphs change, in rows (varies per glyph)
const float TRAIL_BOOST = 0.3; // how much brighter they get meanwhile
const float SCRAMBLE_RATE = 30.0; // glyph changes per second while scrambling
const float SCRAMBLE_SHARE = 0.2; // share of the columns along the way that scramble, so it's no connected line
const float DROP_SHARE = 0.15; // share of the columns crossed that a drop runs down
const float DROP_STAGGER = 0.2; // seconds from the first column's drop to the last's
const float HIT_RADIUS = 3.5; // cells around a jump's landing that flash (rows count double)
const float HIT_FLASH = 0.3; // seconds they glow
const float HIT_BRIGHT = 0.45; // how bright they and the ring's glyphs appear: pale, then fading
const float HIT_DENSITY = 0.5; // share of the cells around the landing that flash
const float HEAD = 0.36; // a cursor glyph this bright is drawn as a leading glyph
const float HEAD_EDGE = 0.6; // brightness of a leading glyph's soft edge

// "Hash without sine" (Dave Hoskins): stays random for large inputs, where
// fract(sin(x) * 43758.5) breaks down on the GPU.
float hash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

const int GLYPH_COUNT = 52;
// up to 4 strokes per glyph, (x0, y0, x1, y1) in the glyph box, y down; vec4(9) = unused
const vec4 STROKES[208] = vec4[](
    vec4(0.1, 0.12, 0.9, 0.12), vec4(0.9, 0.12, 0.65, 0.42), vec4(0.5, 0.3, 0.5, 0.6), vec4(0.5, 0.6, 0.2, 0.92),
    vec4(0.85, 0.08, 0.15, 0.55), vec4(0.55, 0.35, 0.55, 0.95), vec4(9.0), vec4(9.0),
    vec4(0.5, 0.02, 0.5, 0.17), vec4(0.15, 0.2, 0.15, 0.42), vec4(0.15, 0.2, 0.85, 0.2), vec4(0.85, 0.2, 0.45, 0.95),
    vec4(0.15, 0.15, 0.85, 0.15), vec4(0.5, 0.15, 0.5, 0.85), vec4(0.05, 0.85, 0.95, 0.85), vec4(9.0),
    vec4(0.08, 0.3, 0.92, 0.3), vec4(0.62, 0.05, 0.62, 0.95), vec4(0.62, 0.35, 0.12, 0.85), vec4(0.62, 0.95, 0.45, 0.88),
    vec4(0.15, 0.3, 0.85, 0.3), vec4(0.85, 0.3, 0.8, 0.92), vec4(0.8, 0.92, 0.62, 0.85), vec4(0.48, 0.05, 0.2, 0.95),
    vec4(0.15, 0.3, 0.85, 0.25), vec4(0.08, 0.6, 0.92, 0.55), vec4(0.45, 0.05, 0.6, 0.95), vec4(9.0),
    vec4(0.4, 0.05, 0.1, 0.45), vec4(0.35, 0.2, 0.85, 0.2), vec4(0.85, 0.2, 0.3, 0.95), vec4(9.0),
    vec4(0.35, 0.05, 0.08, 0.5), vec4(0.25, 0.3, 0.92, 0.3), vec4(0.62, 0.3, 0.35, 0.95), vec4(9.0),
    vec4(0.15, 0.15, 0.85, 0.15), vec4(0.85, 0.15, 0.85, 0.85), vec4(0.15, 0.85, 0.85, 0.85), vec4(9.0),
    vec4(0.05, 0.35, 0.95, 0.35), vec4(0.3, 0.08, 0.3, 0.6), vec4(0.72, 0.08, 0.72, 0.5), vec4(0.72, 0.5, 0.35, 0.95),
    vec4(0.15, 0.12, 0.35, 0.25), vec4(0.1, 0.4, 0.3, 0.53), vec4(0.1, 0.9, 0.9, 0.25), vec4(9.0),
    vec4(0.15, 0.15, 0.8, 0.15), vec4(0.8, 0.15, 0.1, 0.92), vec4(0.5, 0.55, 0.9, 0.92), vec4(9.0),
    vec4(0.05, 0.4, 0.9, 0.32), vec4(0.9, 0.32, 0.65, 0.6), vec4(0.3, 0.08, 0.3, 0.85), vec4(0.3, 0.85, 0.85, 0.85),
    vec4(0.15, 0.15, 0.3, 0.45), vec4(0.85, 0.1, 0.3, 0.95), vec4(9.0), vec4(9.0),
    vec4(0.4, 0.05, 0.1, 0.45), vec4(0.35, 0.2, 0.85, 0.2), vec4(0.85, 0.2, 0.3, 0.95), vec4(0.3, 0.5, 0.7, 0.65),
    vec4(0.75, 0.05, 0.25, 0.18), vec4(0.08, 0.45, 0.92, 0.45), vec4(0.5, 0.12, 0.5, 0.7), vec4(0.5, 0.7, 0.25, 0.95),
    vec4(0.08, 0.15, 0.2, 0.4), vec4(0.4, 0.12, 0.5, 0.37), vec4(0.9, 0.12, 0.35, 0.95), vec4(9.0),
    vec4(0.2, 0.1, 0.8, 0.1), vec4(0.05, 0.38, 0.95, 0.38), vec4(0.5, 0.38, 0.5, 0.65), vec4(0.5, 0.65, 0.25, 0.95),
    vec4(0.35, 0.05, 0.35, 0.95), vec4(0.35, 0.4, 0.85, 0.6), vec4(9.0), vec4(9.0),
    vec4(0.05, 0.35, 0.95, 0.35), vec4(0.55, 0.05, 0.55, 0.6), vec4(0.55, 0.6, 0.2, 0.95), vec4(9.0),
    vec4(0.2, 0.2, 0.8, 0.2), vec4(0.05, 0.8, 0.95, 0.8), vec4(9.0), vec4(9.0),
    vec4(0.15, 0.15, 0.85, 0.15), vec4(0.85, 0.15, 0.15, 0.92), vec4(0.3, 0.45, 0.85, 0.85), vec4(9.0),
    vec4(0.5, 0.02, 0.5, 0.17), vec4(0.15, 0.18, 0.85, 0.18), vec4(0.85, 0.18, 0.1, 0.7), vec4(0.5, 0.45, 0.5, 0.95),
    vec4(0.85, 0.08, 0.6, 0.6), vec4(0.6, 0.6, 0.15, 0.95), vec4(9.0), vec4(9.0),
    vec4(0.35, 0.25, 0.08, 0.85), vec4(0.62, 0.2, 0.95, 0.85), vec4(9.0), vec4(9.0),
    vec4(0.25, 0.05, 0.25, 0.85), vec4(0.25, 0.85, 0.9, 0.85), vec4(0.25, 0.45, 0.85, 0.3), vec4(9.0),
    vec4(0.12, 0.15, 0.88, 0.15), vec4(0.88, 0.15, 0.3, 0.95), vec4(9.0), vec4(9.0),
    vec4(0.05, 0.6, 0.35, 0.3), vec4(0.35, 0.3, 0.95, 0.8), vec4(9.0), vec4(9.0),
    vec4(0.05, 0.3, 0.95, 0.3), vec4(0.5, 0.05, 0.5, 0.95), vec4(0.3, 0.5, 0.1, 0.8), vec4(0.7, 0.5, 0.9, 0.8),
    vec4(0.08, 0.2, 0.9, 0.2), vec4(0.9, 0.2, 0.45, 0.65), vec4(0.3, 0.5, 0.65, 0.92), vec4(9.0),
    vec4(0.25, 0.1, 0.75, 0.22), vec4(0.25, 0.4, 0.7, 0.52), vec4(0.2, 0.7, 0.8, 0.88), vec4(9.0),
    vec4(0.45, 0.05, 0.12, 0.85), vec4(0.12, 0.85, 0.9, 0.78), vec4(0.65, 0.5, 0.92, 0.92), vec4(9.0),
    vec4(0.8, 0.08, 0.15, 0.95), vec4(0.25, 0.35, 0.85, 0.8), vec4(9.0), vec4(9.0),
    vec4(0.15, 0.15, 0.85, 0.15), vec4(0.05, 0.45, 0.95, 0.45), vec4(0.45, 0.15, 0.45, 0.85), vec4(0.45, 0.85, 0.9, 0.85),
    vec4(0.05, 0.38, 0.92, 0.25), vec4(0.92, 0.25, 0.7, 0.5), vec4(0.3, 0.08, 0.5, 0.95), vec4(9.0),
    vec4(0.15, 0.25, 0.75, 0.25), vec4(0.75, 0.25, 0.75, 0.82), vec4(0.05, 0.82, 0.95, 0.82), vec4(9.0),
    vec4(0.15, 0.12, 0.85, 0.12), vec4(0.85, 0.12, 0.85, 0.88), vec4(0.2, 0.5, 0.85, 0.5), vec4(0.15, 0.88, 0.85, 0.88),
    vec4(0.2, 0.1, 0.8, 0.1), vec4(0.12, 0.35, 0.85, 0.35), vec4(0.85, 0.35, 0.35, 0.95), vec4(9.0),
    vec4(0.25, 0.1, 0.25, 0.6), vec4(0.75, 0.05, 0.75, 0.6), vec4(0.75, 0.6, 0.4, 0.95), vec4(9.0),
    vec4(0.35, 0.1, 0.3, 0.6), vec4(0.3, 0.6, 0.08, 0.92), vec4(0.6, 0.08, 0.6, 0.88), vec4(0.6, 0.88, 0.95, 0.6),
    vec4(0.25, 0.08, 0.25, 0.88), vec4(0.25, 0.88, 0.9, 0.45), vec4(9.0), vec4(9.0),
    vec4(0.15, 0.15, 0.85, 0.15), vec4(0.85, 0.15, 0.85, 0.85), vec4(0.15, 0.85, 0.85, 0.85), vec4(0.15, 0.15, 0.15, 0.85),
    vec4(0.15, 0.15, 0.15, 0.4), vec4(0.15, 0.15, 0.85, 0.15), vec4(0.85, 0.15, 0.4, 0.95), vec4(9.0),
    vec4(0.12, 0.2, 0.35, 0.4), vec4(0.15, 0.9, 0.9, 0.25), vec4(9.0), vec4(9.0),
    vec4(0.3, 0.2, 0.5, 0.05), vec4(0.5, 0.05, 0.5, 0.95), vec4(9.0), vec4(9.0),
    vec4(0.15, 0.1, 0.85, 0.1), vec4(0.85, 0.1, 0.4, 0.45), vec4(0.4, 0.45, 0.85, 0.65), vec4(0.85, 0.65, 0.15, 0.92),
    vec4(0.65, 0.05, 0.1, 0.65), vec4(0.1, 0.65, 0.9, 0.65), vec4(0.65, 0.3, 0.65, 0.95), vec4(9.0),
    vec4(0.85, 0.1, 0.2, 0.1), vec4(0.2, 0.1, 0.18, 0.45), vec4(0.18, 0.45, 0.8, 0.55), vec4(0.8, 0.55, 0.2, 0.92),
    vec4(0.15, 0.1, 0.85, 0.1), vec4(0.85, 0.1, 0.4, 0.95), vec4(9.0), vec4(9.0),
    vec4(0.15, 0.1, 0.85, 0.1), vec4(0.85, 0.1, 0.15, 0.9), vec4(0.15, 0.9, 0.85, 0.9), vec4(9.0),
    vec4(0.1, 0.5, 0.9, 0.5), vec4(0.5, 0.15, 0.5, 0.85), vec4(9.0), vec4(9.0)
);

const float STROKE = 0.12; // stroke width, share of the glyph box height (at least 1 px)
const float GLOW = 0.3; // the glow around a glyph's strokes, of their brightness
const float TWINKLE = 3.0; // times a second a glyph's brightness changes, so the rain glitters
const float TWINKLE_RANGE = 0.45; // by up to this share, up or down

// A katakana-like glyph (half of them mirrored, like the film's): coverage
// 0..1 of the pixel at gp (0..1 inside the glyph box), anti-aliased. box is
// the glyph box in pixels, so strokes keep a smooth edge at any resolution.
float glyph(vec2 gp, vec2 id, vec2 box) {
    int g = int(hash(id * 7.31) * float(GLYPH_COUNT)) * 4;
    if (hash(id + 3.1) < 0.5) gp.x = 1.0 - gp.x;
    vec2 p = gp * box;
    float w = max(1.0, box.y * STROKE);
    float d = 1e3;
    for (int i = 0; i < 4; i++) {
        vec4 s = STROKES[g + i];
        if (s.x > 2.0) break;
        vec2 a = s.xy * box, ab = s.zw * box - a, ap = p - a;
        float h = clamp(dot(ap, ab) / dot(ab, ab), 0.0, 1.0);
        // a brush stroke: pressed at its start, thinner toward its end
        d = min(d, length(ap - ab * h) - 0.5 * w * (1.2 - 0.45 * h));
    }
    // the stroke, and a soft glow hugging it: gone within about a stroke's
    // width, so the glyph glows, not the box it sits in (Matrix's bloom adds
    // the wider halo, following the strokes)
    float halo = max(0.0, 1.0 - max(d, 0.0) / (0.5 + 1.2 * w));
    return max(clamp(0.5 - d, 0.0, 1.0), GLOW * halo * halo);
}

// Brightness of a falling stream at `row` (rows count downward): head at
// `head`, a fading tail above it (smaller rows), nothing above `top`.
float stream(float row, float head, float tail, float top) {
    if (row < top) return 0.0;
    float above = floor(head) - row;
    if (above < 0.0 || above > tail) return 0.0;
    return above < 0.5 ? 1.5 : 1.0 - above / (tail + 1.0); // the head is brightest
}

// Whether the theme is dark: then text is what's brighter than the background.
bool darkTheme() {
    return dot(iBackgroundColor, vec3(0.299, 0.587, 0.114)) < 0.5;
}

// The terminal's content over its background color, and how much text there is
// (0 = empty background). In a dark theme only what's brighter than the
// background counts, so a darker panel an app paints is empty too.
float ink(vec4 s) {
    vec3 rgb = s.rgb + iBackgroundColor * (1.0 - s.a);
    float range = max(distance(iForegroundColor, iBackgroundColor), 0.2);
    vec3 diff = darkTheme() ? max(rgb - iBackgroundColor, 0.0) : rgb - iBackgroundColor;
    return clamp(length(diff) / range, 0.0, 1.0);
}

// A stream started by the cursor: falls like the background rain, from
// `startRow` at time 0, with its tail growing to full length. Starts bright and
// settles to the background rain's faintness, then fades out.
float newStream(float row, float startRow, float tt, float speed) {
    if (tt < 0.0 || tt > NEW_LIFE) return 0.0;
    float head = startRow + tt * speed;
    float tail = min(BG_TAIL, floor(tt * speed));
    float b = stream(row, head, tail, startRow);
    float glow = mix(NEW_BRIGHT, 1.0, smoothstep(0.0, NEW_SETTLE, tt));
    return b * glow * CURSOR_STRENGTH / STRENGTH * (1.0 - smoothstep(NEW_LIFE * 0.6, NEW_LIFE, tt));
}

// A stream started by typing: like newStream, but faster and shorter-lived,
// with a shorter tail, starting late and only a little brighter than the rain.
float typeStream(float row, float startRow, float tt, float speed) {
    if (tt < 0.0 || tt > TYPE_LIFE) return 0.0;
    float head = startRow + tt * speed;
    float tail = min(TYPE_TAIL, floor(tt * speed));
    float b = stream(row, head, tail, startRow);
    float glow = mix(TYPE_START, TYPE_BRIGHT, smoothstep(0.0, 0.4, tt));
    return b * glow * CURSOR_STRENGTH / STRENGTH * (1.0 - smoothstep(TYPE_LIFE * 0.5, TYPE_LIFE, tt));
}

// The streams typing starts at cell id: the letter just typed (cell `last`,
// absolute column `lastCol`) at time 0, and on forward steps the letters
// before, CADENCE apart, so streams keep falling while typing goes on. Only
// some letters start one, now and then also in a column beside them; which
// ones follows the letter's column, so they stay put from keystroke to keystroke.
float typingRain(vec2 id, vec2 last, float lastCol, float t, bool forward) {
    if (id.y <= last.y || id.y > last.y + 1.0 + TYPE_LIFE * TYPE_SPEED + TYPE_TAIL) return 0.0;
    float b = 0.0;
    for (int j = -1; j <= 1; j++) {
        float dx = float(j); // this column, from the letter's
        float k = last.x - (id.x - dx); // letters back
        if (k < 0.0 || k >= (forward ? float(TYPE_LETTERS) : 1.0)) continue;
        float letter = lastCol - k;
        float h = hash(vec2(letter, 5.3 + dx));
        if (h >= (dx == 0.0 ? TYPE_SHARE : SPLASH)) continue;
        float delay = TYPE_DELAY + (dx == 0.0 ? 0.0 : 0.05 + h / SPLASH * 0.15);
        float speed = TYPE_SPEED * mix(0.75, 1.15, hash(vec2(letter + dx * 3.1, 8.9)));
        b = max(b, typeStream(id.y, last.y + 1.0, t + k * CADENCE - delay, speed) * (dx == 0.0 ? 1.0 : 0.7));
    }
    return b;
}

// How full the rain is at a time, 0 sparse to 1 dense: three slow waves with
// periods that don't line up (55, 32 and 19 s, each dividing the 600 s clock,
// so there is no jump where it wraps), so it swells and thins without a
// rhythm one would notice.
float fill(float time) {
    const float TAU = 6.2831853;
    float w = 0.5 * sin(TAU * 11.0 * time / 600.0 + 1.3)
            + 0.3 * sin(TAU * 19.0 * time / 600.0 + 0.4)
            + 0.2 * sin(TAU * 31.0 * time / 600.0 + 2.1);
    return smoothstep(-0.8, 0.8, w);
}

// Background rain at a cell (rows count from the screen's top). One string per
// column at a time: it grows one row per tick, an invisible deletion string
// follows at the same pace and erases it from the top, then a gap. Every
// STAMMER seconds the highlighted strings all hold for a tick. Returns the
// brightness: 0 empty, 1 at the lower end fading to BG_TAIL_DIM at the top,
// BG_HIGHLIGHT_BRIGHT for a highlighted lead.
float backgroundRain(vec2 sid, float rows, float time) {
    float col = sid.x;
    if (hash(vec2(col, 91.7)) > BG_COLUMNS) return 0.0;
    float speed = BG_SPEED * mix(0.85, 1.15, hash(vec2(col, 12.3)));
    float len = floor(mix(8.0, rows * 0.8, hash(vec2(col, 45.6))));
    float period = rows + len + floor(hash(vec2(col, 78.9)) * rows * 0.6);
    float phase = time * speed + hash(vec2(col, 3.3)) * period;
    // which pass of the string this is, so every pass gets its own traits
    float pass = floor(phase / period);
    vec2 sp = vec2(col, pass);
    float local = phase - pass * period; // rows grown in this pass
    // how full the rain was when this pass began decides whether it shows and
    // how long it gets, so no string pops in or out on its way down
    float start = time - local / speed; // when this pass began
    float full = fill(start);
    if (hash(sp + 31.7) > mix(FILL_LOW, FILL_HIGH, full)) return 0.0;
    len = floor(len * mix(0.6, 1.0, full));
    bool highlighted = hash(sp + 7.7) < BG_HIGHLIGHT;
    // the stammer: now and then all highlighted strings hold for a tick
    // together, so each falls a row further behind the others
    if (highlighted) {
        float last = floor(time / STAMMER) * STAMMER;
        float held = max(0.0, floor(time / STAMMER) - ceil(start / STAMMER)); // stammers before the last one
        if (last >= start) local -= held + clamp((time - last) * speed, 0.0, 1.0);
    }
    float head = floor(local);
    float prefix = hash(sp + 5.5) < BG_LATE ? 1.0 + floor(hash(sp + 6.6) * 20.0) : 0.0;
    float row = sid.y;
    if (row > head || row <= head - len || row < prefix) return 0.0;
    bool lead = row == head && highlighted;
    // brightest at the lower end, fading toward the top, as in the film
    return lead ? BG_HIGHLIGHT_BRIGHT : mix(BG_TAIL_DIM, 1.0, pow(1.0 - (head - row) / len, 1.5));
}

// Fragments: short strings turning up anywhere in a column, growing one to
// four rows at the rain's pace, then erased from the top, then a gap.
float fragmentRain(vec2 sid, float rows, float time) {
    float col = sid.x;
    if (hash(vec2(col, 17.1)) > FRAG_COLUMNS) return 0.0;
    float speed = BG_SPEED * mix(0.7, 1.0, hash(vec2(col, 18.2)));
    float period = 8.0 + floor(hash(vec2(col, 19.3)) * FRAG_GAP);
    float phase = time * speed + hash(vec2(col, 20.4)) * period;
    float pass = floor(phase / period);
    float grow = floor(phase - pass * period); // rows since it turned up
    vec2 sp = vec2(col, pass);
    float len = 1.0 + floor(hash(sp + 21.5) * 4.0);
    if (grow >= 2.0 * len) return 0.0;
    if (hash(sp + 23.7) > mix(0.3, 1.0, fill(time - grow / speed))) return 0.0;
    float r = sid.y - floor(hash(sp + 22.6) * rows); // row within it
    return r >= max(0.0, grow - len + 1.0) && r <= min(grow, len - 1.0) ? 1.0 : 0.0;
}

// Pick one change tick per interval with a reproducible, cell-specific jitter.
// Even after a long hold, the preceding real change is known without a history buffer.
float changeTick(vec2 cell, float interval, float ticksPerChange) {
    float offset = floor(hash(cell + interval * 0.731) * ticksPerChange);
    return interval * ticksPerChange + offset;
}

float cellGlyph(vec2 gp, vec2 cell, float time, vec2 box) {
    // a little past the box, for the strokes' glow (the cell's margin is 0.125)
    if (any(lessThan(gp, vec2(-0.12))) || any(greaterThan(gp, vec2(1.12)))) return 0.0;
    float tick = floor(time * TICKS);
    float ticksPerChange = hash(vec2(cell.x, 33.1)) < 0.4 ? BUSY_TICKS : CALM_TICKS;
    float interval = floor(tick / ticksPerChange);
    float last = changeTick(cell, interval, ticksPerChange);
    if (last > tick) {
        interval -= 1.0;
        last = changeTick(cell, interval, ticksPerChange);
    }
    float now = glyph(gp, cell + last * 1.37, box);
    if (last == tick && fract(time * TICKS) < 0.33) {
        float before = changeTick(cell, interval - 1.0, ticksPerChange);
        return 0.5 * now + 0.5 * glyph(gp, cell + before * 1.37, box);
    }
    return now;
}

// The impact around a new cursor position (cell 0,0): in some columns within
// `radius`, on the cursor's row or below, a glyph appears, closest first,
// holds a moment, then falls as a new stream; fainter further out.
float impact(vec2 id, float seed, float t, float radius) {
    if (all(equal(id, vec2(0.0)))) return 0.0;
    if (abs(id.x) > radius || hash(vec2(id.x, seed)) >= RAIN_DENSITY) return 0.0;
    float startRow = floor(hash(vec2(id.x, seed + 2.9)) * radius * 0.5);
    float dist = length(vec2(id.x, startRow * 2.0)); // rows are about twice as tall
    if (dist > radius) return 0.0;
    float tt = t - dist / IMPACT_SPEED;
    if (tt <= 0.0) return 0.0;
    float speed = RAIN_SPEED * mix(0.6, 1.4, hash(vec2(id.x, seed + 1.3)));
    float b = newStream(id.y, startRow, max(0.0, tt - HOLD), speed);
    if (tt < HOLD && id.y == startRow) b = HIT_BRIGHT;
    float d = dist / radius;
    return b * (1.0 - d * d * 0.7);
}

// Tag marked stems after drawing the cursor so every glow tap needs only one comparison.
// Leading glyphs are drawn in the first marker's color, so they glow like it.
const int MARKER_COUNT = 5;
const vec3 MARKERS[MARKER_COUNT] = vec3[](
    vec3(178.86, 225.31, 172.27), // #a6e3a7 = green #a6e3a1: tmux session, Claude's cost and context
    vec3(206.64, 213.71, 246.93), // #cdd6fa = text #cdd6f4: tmux's active tab, fish commands
    vec3(145.85, 178.78, 238.74), // #89b4f4 = blue #89b4fa: nvim functions
    vec3(245.12, 226.81, 186.16), // #f9e2b5 = yellow #f9e2af: nvim types
    vec3(182.47, 189.70, 242.92)  // #b4bef8 = lavender #b4befe: Claude's project directory
);

// Off the line from the background to a marker, at most (in 0..1): rounding
// leaves under one step of 255; a theme color's few steps of blue, at half
// coverage, still over two.
const float MARK_OFF_LINE = 1.8 / 255.0;

// Whether a pixel is a marker's color blended with the background: on the line
// between them, at least half covered (so rounding can't hide the few steps of
// blue that tell a marker from its theme color). A letter's stems and its soft
// edges, also on thin strokes, which have no pixel of the marker's own color.
bool isMarker(vec4 P) {
    vec3 bg = iBackgroundColor;
    vec3 d = P.rgb + bg * (1.0 - P.a) - bg; // as shown, from the background
    if (dot(d, d) < 0.0025) return false; // the background: most pixels
    for (int i = 0; i < MARKER_COUNT; i++) {
        vec3 e = MARKERS[i] / 255.0 - bg;
        float a = dot(d, e) / dot(e, e);
        if (a >= 0.5 && a <= 1.02 && length(d - a * e) < MARK_OFF_LINE) return true;
    }
    return false;
}

const bool ACCENTS = true;

// Whether a cell (origin and size in pixels) holds text: a 3x4 grid of reads
// across it, fine enough for a colon or a period, so cursor glyphs keep off
// whole characters, not only off their strokes.
bool cellHasText(vec2 origin, vec2 size) {
    for (int i = 0; i < 12; i++) {
        vec2 f = vec2(0.35 + 0.15 * float(i % 3), 0.3 + 0.15 * float(i / 3));
        if (ink(texture(iChannel0, (origin + f * size) / iResolution.xy)) > 0.15) return true;
    }
    return false;
}

// Whether no text is near a background cell: thirteen reads, the cell itself
// and its neighbours, then a ring up to four columns aside and two rows up and
// down. Only the leading glyphs ask, so it costs next to nothing.
const vec2 AROUND[13] = vec2[](
    vec2(0.0, 0.0), vec2(-2.0, 0.0), vec2(2.0, 0.0), vec2(0.0, -1.0), vec2(0.0, 1.0),
    vec2(-4.0, -2.0), vec2(0.0, -2.0), vec2(4.0, -2.0), vec2(-4.0, 0.0),
    vec2(4.0, 0.0), vec2(-4.0, 2.0), vec2(0.0, 2.0), vec2(4.0, 2.0)
);
bool darkAround(vec2 sid, vec2 bgSize) {
    for (int i = 0; i < 13; i++) {
        // low, so dim text (comments) counts as text too
        if (ink(texture(iChannel0, (sid + 0.5 + AROUND[i]) * bgSize / iResolution.xy)) > 0.08) return false;
    }
    return true;
}

void addGlyph(inout vec4 color, float a) {
    // neutral, as bright as the cursor color: Matrix shades colors by hue,
    // and the rain should keep the plain green
    color.rgb = min(color.rgb + vec3(0.84) * a, 1.0);
    color.a = max(max(color.a, a), max(color.r, max(color.g, color.b)));
}

// A leading glyph at coverage `cov`: its core in a marker color, which Matrix
// draws pale and glowing (with ACCENTS), its soft edge bright.
void addHead(inout vec4 color, float cov) {
    if (ACCENTS && cov > 0.5) color = vec4(MARKERS[0] / 255.0, 1.0);
    else addGlyph(color, cov * HEAD_EDGE);
}

// The background rain's row: the font's height snapped to a whole font size
// (Ghostty steps it by points; the row is 1.32 em: 1.32 pixels a point at 1x,
// 2.64 at 2x). A block's height and an underline's width give the font's
// height a fraction of a pixel apart, which over a hundred columns would shift
// the far ones on nvim's r; snapped, both give the same row, and Cmd +/- still
// resizes the rain. The scale is guessed from 20 points, as the effects guess theirs.
const float ROW_EM = 1.32;
float rainRow(float fontHeight) {
    float step = ROW_EM * max(1.0, floor(fontHeight / (ROW_EM * 20.0) + 0.5));
    return step * max(1.0, floor(fontHeight / step + 0.5));
}

void drawCursor(out vec4 fragColor, in vec2 fragCoord)
{
    fragColor = texture(iChannel0, fragCoord / iResolution.xy);
    // A background an app paints darker than the theme's (btop's black,
    // nvim's darker panels) is let through as the theme's, like the rest.
    vec3 under0 = fragColor.rgb + iBackgroundColor * (1.0 - fragColor.a);
    if (darkTheme() && fragColor.a > 0.0 && all(lessThanEqual(under0, iBackgroundColor + 0.004)))
        fragColor = vec4(0.0);

    vec4 c = iCurrentCursor;
    vec4 p = iPreviousCursor;
    if (c.w <= 0.0) return; // no cell height for the background grid yet

    // Ghostty reports the glyph rectangle: an underline has the cell's
    // width but not its height; a bar has the height but not the width.
    bool under = iCurrentCursor.z > iCurrentCursor.w; // by shape, not style: the style switches first (nvim's r)
    float ch = under ? c.z * 2.2 : c.w; // the same font height for both shapes (1.32 em = 2.2 cell widths)
    float cw = c.z > ch * 0.3 ? c.z : ch * CELL_ASPECT;
    float time = mod(iTime, 600.0);
    float empty = 1.0 - smoothstep(0.05, 0.3, ink(fragColor));

    // The last cursor move, on the cursor's own grid. Blocks and bars are
    // centered in padded rows; an underline's bottom approximates the row
    // bottom. Keep the independent ambient grid below.
    float t = iTime - iTimeCursorChange;
    bool moved = iCursorVisible != 0 && c.z > 0.0 && min(p.z, p.w) > 0.0 && t >= 0.0
        && t <= NEW_LIFE + HOLD + RAIN_RADIUS / IMPACT_SPEED + LINE_STAGGER + float(TYPE_LETTERS) * CADENCE + TYPE_DELAY
        && distance(c.xy, p.xy) >= 0.5;
    float fontHeight = under ? c.z * 2.2 : c.w;
    vec2 size = vec2(cw, max(floor(fontHeight * CELL_HEIGHT + 0.5), 1.0));
    vec2 origin = vec2(c.x, c.y - (under ? size.y : 0.5 * (size.y + fontHeight)));
    vec2 id = floor((fragCoord - origin) / size);
    vec2 prevId = floor((p.xy + vec2(p.z, -p.w) * 0.5 - origin) / size);
    float rows = abs(prevId.y); // rows between old and new position (new = row 0)
    bool longOnRow = rows == 0.0 && abs(prevId.x) > LINE_MAX;
    bool typing = distance(c.xy, p.xy) < ch * 2.0 || rows == 1.0 || longOnRow;
    bool alongLine = !typing && rows == 0.0;
    bool jump = moved && !typing && !alongLine;
    float seed = mod(iTimeCursorChange, 600.0);

    // background rain on its own grid: anchored at the window's top-left and
    // sized from the font only (rainRow), so it never moves when the cursor
    // moves or changes shape (block, bar, underline)
    // an underline gives no height: right after a switch from a block or bar
    // (nvim's r) the previous cursor still has the exact one
    float exact = under && p.w > p.z ? p.w : ch;
    float bgRow = rainRow(exact); // snapped, so a cursor switch moves nothing
    vec2 bgSize = vec2(bgRow * CELL_ASPECT, bgRow);
    vec2 sid = floor(fragCoord / bgSize);
    float screenRows = iResolution.y / bgSize.y;
    float bg = max(backgroundRain(sid, screenRows, time), fragmentRain(sid, screenRows, time));
    if (bg > 0.0 && empty > 0.0) {
        // a jump scrambles the glyphs it passes, a little ragged
        bool lead = bg == BG_HIGHLIGHT_BRIGHT;
        float scramble = 0.0;
        if (jump) {
            vec2 a = p.xy + vec2(p.z, -p.w) * 0.5, b = c.xy + vec2(c.z, -c.w) * 0.5, ab = b - a;
            vec2 q = (sid + 0.5) * bgSize;
            float u = clamp(dot(q - a, ab) / dot(ab, ab), 0.0, 1.0);
            float reach = TRAIL_WIDTH * mix(0.4, 1.4, hash(sid + seed));
            float d = length(q - a - ab * u) / ch;
            float tt = t - u * TRAIL_SWEEP;
            if (d < reach && tt > 0.0 && tt < TRAIL_FLASH && hash(vec2(sid.x, seed + 2.2)) < SCRAMBLE_SHARE) {
                scramble = 1.0;
                bg *= 1.0 + TRAIL_BOOST * (1.0 - d / reach);
            }
        }
        vec2 gp = (fragCoord - sid * bgSize) / bgSize;
        gp = (gp - vec2(0.1, 0.1)) / vec2(0.8, 0.8);
        float cov = scramble > 0.0
            ? glyph(gp, sid + floor(time * SCRAMBLE_RATE) * 1.37, bgSize * 0.8) * step(-0.12, min(gp.x, gp.y)) * step(max(gp.x, gp.y), 1.12)
            : cellGlyph(gp, sid, time, bgSize * 0.8);
        cov *= empty;
        // each glyph a little brighter or dimmer, changing now and then: glitter
        float flick = floor(time * TWINKLE + hash(sid + 9.1) * 7.0);
        if (bg < BG_HIGHLIGHT_BRIGHT) bg *= 1.0 + TWINKLE_RANGE * (2.0 * hash(sid + flick * 1.71) - 1.0);
        // some leads glare, pale and glowing like marked text, but only away
        // from text, so they never crowd it
        if (lead && hash(sid * 0.37 + floor(time / STAMMER)) < GLARE_SHARE && darkAround(sid, bgSize)) addHead(fragColor, cov);
        else if (bg * BG_STRENGTH >= HEAD) addHead(fragColor, cov);
        else addGlyph(fragColor, clamp(cov * bg * BG_STRENGTH, 0.0, 1.0));
    }

    if (!moved) return;
    bool onCursor = all(equal(id, vec2(0.0)));
    // cells on the screen's own grid, for hashes that stay put between moves
    vec2 cellOnScreen = floor((origin + (id + 0.5) * size) / size);
    float prevCol = floor((origin.x + (prevId.x + 0.5) * size.x) / size.x);
    float bright = 0.0; // falling glyphs: only on empty background
    float form = 0.0; // the glyph forming over the character typed or landed on

    if (typing) {
        // the character typed forms in its cell, and streams fall from some
        if (all(equal(id, prevId)) && !onCursor && t < FORM) form = (1.0 - t / FORM) * (1.0 - t / FORM) * 1.2;
        bool forward = rows == 0.0 && prevId.x == -1.0;
        bright = typingRain(id, prevId, prevCol, t, forward);
        // one-line moves and Enter: a small impact at the new position
        if (rows == 1.0 || longOnRow) bright = max(bright, impact(id, seed, t, SMALL_RADIUS));
    } else if (alongLine) {
        // a few of the characters passed drip down, one after the other
        float lo = min(prevId.x, 0.0), hi = max(prevId.x, 0.0);
        bool passed = id.x >= lo && id.x <= hi && id.x != 0.0 && hash(vec2(id.x, seed)) < LINE_SHARE;
        if (passed && !onCursor) {
            float tt = t - abs(id.x - prevId.x) / max(hi - lo, 1.0) * LINE_STAGGER;
            if (tt > 0.0) {
                if (id.y == 0.0 && tt < FORM) form = (1.0 - tt / FORM) * (1.0 - tt / FORM) * 1.2;
                bright = max(bright, newStream(id.y, 1.0, tt - DRIP_DELAY, DRIP_SPEED));
            }
        }
    } else {
        // in some of the columns crossed a drop runs down from the way, one
        // column after the other, from the old column toward the new
        if (prevId.x != 0.0 && id.x != 0.0 && sign(id.x) == sign(prevId.x) && abs(id.x) < abs(prevId.x)
                && hash(vec2(cellOnScreen.x, seed + 4.4)) < DROP_SHARE) {
            float v = 1.0 - id.x / prevId.x; // 0 at the old column, 1 at the new
            float fromRow = floor(prevId.y * (1.0 - v) + 0.5);
            bright = max(bright, typeStream(id.y, fromRow + 1.0, t - v * DROP_STAGGER, TYPE_SPEED));
        }
        // the landing: the new cell forms, a bright splash around it, then the ring
        if (onCursor && t < FORM) form = (1.0 - t / FORM) * (1.0 - t / FORM) * 1.2;
        float dist = length(id * vec2(1.0, 2.0)); // rows are about twice as tall
        if (!onCursor && dist < HIT_RADIUS && hash(cellOnScreen + seed * 1.3) < HIT_DENSITY) {
            float tt = t - dist / IMPACT_SPEED;
            if (tt > 0.0) bright = max(bright, HIT_BRIGHT * (1.0 - dist / HIT_RADIUS * 0.6) * (1.0 - smoothstep(0.0, HIT_FLASH, tt)));
        }
        bright = max(bright, impact(id, seed, t, RAIN_RADIUS));
    }
    if (max(bright, form) <= 0.0) return;
    if (bright > 0.0 && cellHasText(origin + id * size, size)) bright = 0.0;
    bright *= empty;
    if (max(bright, form) <= 0.0) return;

    vec2 gp = (fragCoord - (origin + id * size)) / size;
    gp = (gp - vec2(0.1, 0.1)) / vec2(0.8, 0.8); // margin inside the cell
    // same glyph changes as the background
    float cov = cellGlyph(gp, cellOnScreen, time, size * 0.8);
    if (bright >= HEAD) addHead(fragColor, cov);
    else addGlyph(fragColor, clamp(cov * max(bright, form) * STRENGTH, 0.0, 1.0));
}

// Whether this pixel is the cursor block itself, in the cursor color (not the
// letter under it, nor the block's dark blink phase).
bool onCursorBlock(vec4 color, vec2 fragCoord) {
    vec4 c = iCurrentCursor;
    if (iCursorVisible == 0 || c.z <= 0.0) return false;
    if (fragCoord.x < c.x || fragCoord.x >= c.x + c.z || fragCoord.y < c.y - c.w || fragCoord.y >= c.y) return false;
    return color.a > 0.99 && distance(color.rgb, iCurrentCursorColor.rgb) < 0.06;
}

void mainImage(out vec4 color, in vec2 fragCoord) {
    drawCursor(color, fragCoord);
    if (!ACCENTS) return; // Plain Matrix consumes the original coverage.
    // the cursor gets the marked-text treatment: bright, pale and glowing
    if (onCursorBlock(color, fragCoord)) color = vec4(MARKERS[0] / 255.0, 1.0);
    // Reserve 255 for marked stems. Preserve RGB and all other alpha values;
    // an unmarked opaque texel loses one alpha level in this intermediate only.
    if (!isMarker(floor(clamp(color, 0.0, 1.0) * 255.0 + 0.5) / 255.0))
        color.a = min(color.a, 254.0 / 255.0);
}
