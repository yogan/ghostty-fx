// ghostty-fx cursor: glyph rain (Matrix)
// "Matrix" rain on real character cells, with made-up glyphs that keep
// changing:
// - typing: the typed character forms out of flickering glyphs in its own cell;
//   when typing pauses (or the cursor jumps away), a new stream falls from the
//   last one like the background rain, starting brighter and settling into it,
// - short moves along the line (word jumps, completions): a few of the
//   characters passed drip down the same way, one after the other, nothing
//   around them; long ones (Enter, Home) behave like typing,
// - one line up or down (j/k, wrapping, Enter): like typing, plus a small
//   version of the jump impact below (a shader can't know where lines end, so
//   it can't tell which cells were passed),
// - bigger jumps: the new cursor cell forms, and the jump "hits": glyphs
//   appear to its left, right and below (never above) in a ring spreading
//   outward, closest first, each then falling as a new stream,
// - all the time: a faint rain across the whole screen, only on empty
//   background, never over text. It follows the film (1999 opening, after
//   frame-by-frame analyses by matrix.watch and carlnewton/digital-rain-analysis):
//   glyphs never move, a string grows one row per tick and is erased from the
//   top by an invisible deletion string, some strings only become visible lower
//   down, about one in five has a bright leading glyph, and glyphs change in
//   place all on the same frame, with a short cross-dissolve.
// Ghostty's shader y axis points down on macOS, so rows count downward.
// Runs before Matrix, which turns everything into green phosphor.

const float FORM = 0.3; // seconds a forming cell flickers
const float DRIP_DELAY = 0.5; // after typing stops, seconds until the last character's stream starts
const float DRIP_SPEED = 6.0; // rows per second, about like the background rain (film: a screen in 6.7 s)
const float LINE_MAX = 16.0; // same-row moves up to this many cells count as word jumps;
                             // longer ones (Enter, Home, ^A) behave like typing
const float LINE_SHARE = 0.3; // share of the characters passed that drip on line moves
const float LINE_STAGGER = 0.2; // seconds from the first to the last drip
const float RAIN_RADIUS = 10.0; // cells around the new position that get glyphs
const float SMALL_RADIUS = 3.0; // the same, for one-line moves and Enter
const float RAIN_DENSITY = 0.6; // share of columns in that area with a glyph
const float IMPACT_SPEED = 30.0; // how fast the ring spreads, in cells per second
const float HOLD = 0.12; // seconds a glyph stays put before it starts to fall
const float RAIN_SPEED = 5.0; // rows per second (each stream a bit different)
const float CELL_ASPECT = 0.43; // cell width / height of the font, for a bar cursor
const float CELL_HEIGHT = 1.08; // adjust-cell-height in config, as in aoc.glsl
const float NEW_BRIGHT = 4.0; // new streams start this much brighter than the background rain
const float NEW_SETTLE = 1.0; // seconds until they're as faint as the background rain
const float NEW_LIFE = 2.5; // seconds until they're gone
const float BG_COLUMNS = 0.4; // share of columns with background rain
const float BG_FALL_TIME = 6.7; // seconds a string takes from top to bottom (film)
const float BG_TAIL = 10.0; // full tail length of streams started by the cursor
const float BG_STRENGTH = 0.08; // brightness of the background rain
const float BG_HIGHLIGHT = 0.2; // share of strings with a bright leading glyph (film: 1 in 5)
const float BG_HIGHLIGHT_BRIGHT = 3.5; // how much brighter that leading glyph is
const float BG_LATE = 0.09; // share of strings that become visible lower down (film: 9%)
const float TICKS = 8.0; // glyph change ticks per second (film: every 3 frames)
const float BUSY_TICKS = 2.0; // one glyph change per interval, on a cell-specific tick
const float CALM_TICKS = 25.0;
const float STRENGTH = 1.0;

// "Hash without sine" (Dave Hoskins): stays random for large inputs, where
// fract(sin(x) * 43758.5) breaks down on the GPU.
float hash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

// A made-up 5x7 glyph: 1 where a dot is lit. gp is 0..1 inside the cell.
float glyph(vec2 gp, vec2 id) {
    vec2 g = floor(gp * vec2(5.0, 7.0));
    if (any(lessThan(g, vec2(0.0))) || any(greaterThan(g, vec2(4.0, 6.0)))) return 0.0;
    // mirror half of the glyphs, like the original's mirrored katakana
    float mirror = step(0.5, hash(id + 3.1));
    g.x = mix(g.x, 4.0 - g.x, mirror);
    float bit = hash(id * 7.31 + g * vec2(1.13, 2.71));
    // denser in the middle columns, so they read as strokes, not noise
    float bias = 0.42 + 0.12 * (1.0 - abs(g.x - 2.0) / 2.0);
    return step(1.0 - bias, bit);
}

// Brightness of a falling stream at `row` (rows count downward): head at
// `head`, a fading tail above it (smaller rows), nothing above `top`.
float stream(float row, float head, float tail, float top) {
    if (row < top) return 0.0;
    float above = floor(head) - row;
    if (above < 0.0 || above > tail) return 0.0;
    return above < 0.5 ? 1.5 : 1.0 - above / (tail + 1.0); // the head is brightest
}

// The terminal's content over its background color, and how much text there is
// (0 = empty background).
float ink(vec4 s) {
    vec3 rgb = s.rgb + iBackgroundColor * (1.0 - s.a);
    float range = max(distance(iForegroundColor, iBackgroundColor), 0.2);
    return clamp(distance(rgb, iBackgroundColor) / range, 0.0, 1.0);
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
    return b * glow * BG_STRENGTH / STRENGTH * (1.0 - smoothstep(NEW_LIFE * 0.6, NEW_LIFE, tt));
}

// Background rain at a cell (rows count from the screen's top). One string per
// column at a time: it grows one row per tick, an invisible deletion string
// follows at the same pace and erases it from the top, then a gap. Returns the
// brightness: 0 empty, 1 body, BG_HIGHLIGHT_BRIGHT for a highlighted lead.
float backgroundRain(vec2 sid, float rows, float time) {
    float col = sid.x;
    if (hash(vec2(col, 91.7)) > BG_COLUMNS) return 0.0;
    float speed = rows / BG_FALL_TIME * mix(0.9, 1.1, hash(vec2(col, 12.3)));
    float len = floor(mix(4.0, rows * 0.6, hash(vec2(col, 45.6))));
    float period = rows + len + floor(hash(vec2(col, 78.9)) * rows);
    float head = floor(mod(time * speed + hash(vec2(col, 3.3)) * period, period));
    // which pass of the string this is, so every pass gets its own traits
    float pass = floor((time * speed + hash(vec2(col, 3.3)) * period) / period);
    vec2 sp = vec2(col, pass);
    float prefix = hash(sp + 5.5) < BG_LATE ? 1.0 + floor(hash(sp + 6.6) * 20.0) : 0.0;
    float row = sid.y;
    if (row > head || row <= head - len || row < prefix) return 0.0;
    bool lead = row == head && hash(sp + 7.7) < BG_HIGHLIGHT;
    return lead ? BG_HIGHLIGHT_BRIGHT : 1.0;
}

// Pick one change tick per interval with a reproducible, cell-specific jitter.
// Even after a long hold, the preceding real change is known without a history buffer.
float changeTick(vec2 cell, float interval, float ticksPerChange) {
    float offset = floor(hash(cell + interval * 0.731) * ticksPerChange);
    return interval * ticksPerChange + offset;
}

float cellGlyph(vec2 gp, vec2 cell, float time) {
    if (any(lessThan(gp, vec2(0.0))) || any(greaterThanEqual(gp, vec2(1.0)))) return 0.0;
    float tick = floor(time * TICKS);
    float ticksPerChange = hash(vec2(cell.x, 33.1)) < 0.4 ? BUSY_TICKS : CALM_TICKS;
    float interval = floor(tick / ticksPerChange);
    float last = changeTick(cell, interval, ticksPerChange);
    if (last > tick) {
        interval -= 1.0;
        last = changeTick(cell, interval, ticksPerChange);
    }
    float now = glyph(gp, cell + last * 1.37);
    if (last == tick && fract(time * TICKS) < 0.33) {
        float before = changeTick(cell, interval - 1.0, ticksPerChange);
        return 0.5 * now + 0.5 * glyph(gp, cell + before * 1.37);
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
    if (tt < HOLD && id.y == startRow) b = NEW_BRIGHT * BG_STRENGTH / STRENGTH * 1.5;
    float d = dist / radius;
    return b * (1.0 - d * d * 0.7);
}

void addGlyph(inout vec4 color, float a) {
    color.rgb = min(color.rgb + iCurrentCursorColor.rgb * a, 1.0);
    color.a = max(max(color.a, a), max(color.r, max(color.g, color.b)));
}

void drawCursor(out vec4 fragColor, in vec2 fragCoord)
{
    fragColor = texture(iChannel0, fragCoord / iResolution.xy);

    vec4 c = iCurrentCursor;
    vec4 p = iPreviousCursor;
    if (c.w <= 0.0) return; // no cell height for the background grid yet

    // Ghostty reports the glyph rectangle: an underline has the cell's
    // width but not its height; a bar has the height but not the width.
    bool under = iCurrentCursorStyle == CURSORSTYLE_UNDERLINE;
    float ch = under ? max(c.w, c.z / CELL_ASPECT) : c.w;
    float cw = c.z > ch * 0.3 ? c.z : ch * CELL_ASPECT;
    float time = mod(iTime, 600.0);

    // background rain on its own grid: anchored at the window's top-left and
    // sized from the line height only, so it never moves when the cursor
    // moves or changes shape (block vs bar)
    vec2 bgSize = vec2(ch * CELL_ASPECT, ch);
    vec2 sid = floor(fragCoord / bgSize);
    float bg = backgroundRain(sid, iResolution.y / bgSize.y, time);
    if (bg > 0.0) {
        float empty = 1.0 - smoothstep(0.05, 0.3, ink(fragColor));
        vec2 gp = (fragCoord - sid * bgSize) / bgSize;
        gp = (gp - vec2(0.1, 0.1)) / vec2(0.8, 0.8);
        if (empty > 0.0) {
            float a = clamp(cellGlyph(gp, sid, time) * bg * BG_STRENGTH * empty, 0.0, 1.0);
            addGlyph(fragColor, a);
        }
    }

    float t = iTime - iTimeCursorChange;
    if (iCursorVisible == 0 || c.z <= 0.0 || min(p.z, p.w) <= 0.0 || t < 0.0) return;
    if (t > NEW_LIFE + DRIP_DELAY + HOLD + RAIN_RADIUS / IMPACT_SPEED + LINE_STAGGER) return;
    if (distance(c.xy, p.xy) < 0.5) return;
    // Blocks and bars are centered in padded rows; an underline's bottom
    // approximates the row bottom. Keep the independent ambient grid above.
    float fontHeight = under ? c.z * 2.2 : c.w;
    float row = floor(fontHeight * CELL_HEIGHT + 0.5);
    vec2 size = vec2(cw, max(row, 1.0));
    vec2 origin = vec2(c.x, c.y - (under ? size.y : 0.5 * (size.y + fontHeight)));
    vec2 id = floor((fragCoord - origin) / size);
    vec2 prevId = floor((p.xy + vec2(p.z, -p.w) * 0.5 - origin) / size);
    bool onCursor = all(equal(id, vec2(0.0)));

    float rows = abs(prevId.y); // rows between old and new position (new = row 0)
    bool longOnRow = rows == 0.0 && abs(prevId.x) > LINE_MAX;
    bool typing = distance(c.xy, p.xy) < ch * 2.0 || rows == 1.0 || longOnRow;
    bool alongLine = !typing && rows == 0.0;
    float bright = 0.0;
    float seed = mod(iTimeCursorChange, 600.0);

    if (typing || alongLine) {
        // the cell this column's drip starts from: the typed character (or the
        // cell left), or one of the characters passed along the line
        float srcRow = 0.0;
        bool passed = false;
        float order = 0.0; // 0 = first passed, 1 = last, for the stagger
        if (typing) {
            passed = id.x == prevId.x;
            srcRow = prevId.y;
        } else {
            float lo = min(prevId.x, 0.0), hi = max(prevId.x, 0.0);
            passed = id.x >= lo && id.x <= hi && id.x != 0.0;
            srcRow = 0.0;
            order = abs(id.x - prevId.x) / max(hi - lo, 1.0);
        }
        if (passed && !typing) passed = hash(vec2(id.x, srcRow + seed)) < LINE_SHARE;

        if (passed && !onCursor) {
            float start = typing ? 0.0 : order * LINE_STAGGER;
            float tt = t - start;
            if (tt > 0.0) {
                // the character forms in its cell
                if (id.y == srcRow && tt < FORM) {
                    float k = tt / FORM;
                    bright = (1.0 - k) * (1.0 - k) * 1.2;
                }
                // once typing pauses, a new stream falls from it, like the
                // background rain (the next keystroke starts over, so nothing
                // hangs below the cursor while typing)
                bright = max(bright, newStream(id.y, srcRow + 1.0, tt - DRIP_DELAY, DRIP_SPEED));
            }
        }
        // one-line moves and Enter: a small impact at the new position
        if (rows == 1.0 || longOnRow) bright = max(bright, impact(id, seed, t, SMALL_RADIUS));
    } else {
        // the cell left (the last typed character) starts its stream right away
        if (id.x == prevId.x) bright = max(bright, newStream(id.y, prevId.y + 1.0, t, DRIP_SPEED));
        // the new cursor cell forms
        if (onCursor && t < FORM) {
            float k = t / FORM;
            bright = (1.0 - k) * (1.0 - k) * 1.2;
        }
        bright = max(bright, impact(id, seed, t, RAIN_RADIUS));
    }
    if (bright <= 0.0) return;

    vec2 gp = (fragCoord - (origin + id * size)) / size;
    gp = (gp - vec2(0.1, 0.1)) / vec2(0.8, 0.8); // margin inside the cell
    // same glyph changes as the background
    vec2 cellOnScreen = floor((origin + (id + 0.5) * size) / size);
    float a = clamp(cellGlyph(gp, cellOnScreen, time) * bright * STRENGTH, 0.0, 1.0);
    addGlyph(fragColor, a);
}

// Tag marked stems after drawing the cursor so every glow tap needs only one comparison.
const int MARKER_COUNT = 5;
const vec3 MARKERS[MARKER_COUNT] = vec3[](
    vec3(178.86, 225.31, 172.27), // #a6e3a7 = green #a6e3a1: tmux session, Claude's cost and context
    vec3(206.64, 213.71, 246.93), // #cdd6fa = text #cdd6f4: tmux's active tab, fish commands
    vec3(145.85, 178.78, 238.74), // #89b4f4 = blue #89b4fa: nvim functions
    vec3(245.12, 226.81, 186.16), // #f9e2b5 = yellow #f9e2af: nvim types
    vec3(182.47, 189.70, 242.92)  // #b4bef8 = lavender #b4befe: Claude's project directory
);

// A color as one number, its channels rounded to steps of 255.
uint markKey(vec4 c) {
    uvec4 u = uvec4(clamp(c, 0.0, 1.0) * 255.0 + 0.5);
    return u.r | (u.g << 8) | (u.b << 16) | (u.a << 24);
}

// Whether a pixel is a marker's own color: fully covered by marked text.
bool isMarker(vec4 P) {
    if (P.a < 0.999) return false; // markers are opaque, glass is not
    uint k = markKey(P); // a key compare is cheaper than a color compare
    for (int i = 0; i < MARKER_COUNT; i++) {
        if (k == markKey(vec4(MARKERS[i] / 255.0, 1.0))) return true;
    }
    return false;
}

const bool ACCENTS = true;
void mainImage(out vec4 color, in vec2 fragCoord) {
    drawCursor(color, fragCoord);
    if (!ACCENTS) return; // Plain Matrix consumes the original coverage.
    // Reserve 255 for marked stems. Preserve RGB and all other alpha values;
    // an unmarked opaque texel loses one alpha level in this intermediate only.
    if (!isMarker(floor(clamp(color, 0.0, 1.0) * 255.0 + 0.5) / 255.0))
        color.a = min(color.a, 254.0 / 255.0);
}
