// ghostty-fx: Thermal Camera
// ghostty-fx-font: Martian Mono; 2x 17 pt; 1x 22 pt; styles Cn Rg, Cn Bd; cask font-martian-mono
// ghostty-fx-theme: themes/thermal
// ghostty-fx-accent: red
// ghostty-fx-config: cursor-style = bar
// ghostty-fx-variants: Plain: ACCENTS=false, lighter
// Power (GPU over effects off; M5 Pro, December 2026; code 0e04f210; see fx/README.md, Battery cost):
// external 0.57 W, Plain 0.42 W; built-in 2.89 W, Plain 2.08 W.
// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):
// external 0.80 W, Plain 0.40 W; built-in 7.70 W, Plain 3.36 W.
// Marked text: what the apps mark glows or stands out (see "Marked text"
// below); ACCENTS false leaves it out (its Plain variant). Marked text runs hot: pale yellow letters, and heat
// stirring behind them, red areas welling up and drifting upward as warm air
// does, as around the cursor while typing.
// The terminal through an infrared camera, for ghostty-fx (own shader):
// - "ironbow" false colors: cold black/blue, through purple and orange, hot white,
// - text is hot and radiates into its surroundings,
// - slow warm blobs drift over the cool background, heat shimmer wobbles the air,
// - a spot-meter crosshair marks the cursor (a thin bar, so the letter stays
//   readable, a block cursor is inverted); where it moves, it leaves residual
//   heat that cools down,
// - low sensor resolution, sensor noise,
// - viewfinder overlay: corner brackets and a color scale.

const float SENSOR_PIXEL = 4.0; // sensor resolution of the background heat, in screen pixels
const float GLOW = 0.4; // how much heat spreads around marked text
const float TEXT_GLOW = 0.3; // and around other text: a page of prose adds up to white
const float TEXT_WARM = 0.6; // heat of text up to which it shows as it is (comments and side columns);
const float TEXT_HOT = 0.45; // how much of the heat above that shows: orange-yellow, below marked text's pale yellow
const vec2 GLOW_FROM = vec2(0.45, 0.9); // heat of text that starts to radiate, and that does so in full: side columns stay cool
const float GLOW_RADIUS = 9.0; // in screen pixels
const float AMBIENT = 0.1; // background temperature, 0 = black
const float BLOBS = 0.14; // drifting warm blobs on the background
const float SHIMMER = 0.0004; // heat shimmer, in screen sizes
const float NOISE = 0.025; // sensor noise
const float CURSOR_HEAT = 0.15; // gentle warmth around the cursor
const float BLOCK_HEAT = 0.6; // a block cursor's temperature: orange, apart from text's yellow and white
const float BLOCK_LETTER = 0.04; // the letter in a block: cold, nearly black
const float RESIDUE = 0.45; // heat left behind where the cursor was
const float COOL_DOWN = 0.6; // seconds for the residue to cool to about a third
const float RETICLE = 0.7; // opacity of the spot-meter crosshair
const float RETICLE_FOLLOW = 28.0; // how fast it tracks a cursor move (settles in about 5 / this seconds)
const float HUD = 0.35; // opacity of the viewfinder overlay
const float SCALE_ALPHA = 0.45; // opacity of the color scale
const float MARK_HEAT = 0.84; // temperature of marked text: pale yellow; 1.0, white, glares
const float STIR_HEAT = 0.2; // the heat it adds at the hottest, as the cursor's does: on text's own warmth, orange
const float STIR_REACH = 5.0; // how strongly the marked letters nearby count
const float STIR_SIZE = 22.0; // the areas' size, in pixels of a 1x screen
const float STIR_RISE = 0.9; // how fast they drift upward
const float PANEL_COOL = 0.17; // how much cooler a light panel (tmux's active tab) gets behind marked text, instead

const vec2 FONT_EM = vec2(0.6, 1.2); // a letter's width and line height, in em
// The font's height from the cursor rectangle, by its shape: wider than tall
// is an underline, a cell wide (0.6 em of a 1.32 em row); a block or bar keeps
// the font's height. Not iCurrentCursor.w alone: an underline is a few pixels.
float cursorFont() {
    vec4 r = iCurrentCursor;
    return r.z > r.w ? r.z * FONT_EM.y / FONT_EM.x : r.w;
}

// Ironbow-like palette: 0 = cold, 1 = hot.
vec3 ironbow(float t) {
    t = clamp(t, 0.0, 1.0);
    vec3 c0 = vec3(0.0, 0.0, 0.02);
    vec3 c1 = vec3(0.12, 0.0, 0.35);
    vec3 c2 = vec3(0.55, 0.0, 0.55);
    vec3 c3 = vec3(0.9, 0.25, 0.1);
    vec3 c4 = vec3(1.0, 0.65, 0.0);
    vec3 c5 = vec3(1.0, 0.95, 0.6);
    vec3 c6 = vec3(1.0, 1.0, 1.0);
    if (t < 1.0 / 6.0) return mix(c0, c1, t * 6.0);
    if (t < 2.0 / 6.0) return mix(c1, c2, t * 6.0 - 1.0);
    if (t < 3.0 / 6.0) return mix(c2, c3, t * 6.0 - 2.0);
    if (t < 4.0 / 6.0) return mix(c3, c4, t * 6.0 - 3.0);
    if (t < 5.0 / 6.0) return mix(c4, c5, t * 6.0 - 4.0);
    return mix(c5, c6, t * 6.0 - 5.0);
}

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
               mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// Slow warm blobs on the background at a point, at time t.
const float BLOB_WRAP = 3600.0;
float blobsAt(vec2 p1, float t) {
    return noise(p1 / 260.0 + vec2(t * 0.05, -t * 0.03)) * noise(p1 / 140.0 - vec2(t * 0.04, t * 0.02));
}

// Heat of the terminal content at a point: how far from the background it is.
// Inside a lit block cursor it's inverted: the block is drawn bright with the
// letter dark, so without this it would radiate as one white blob into the
// text around it (mainImage paints the cell itself). Only with focus: without
// it Ghostty draws a hollow block, an outline that radiates as text does.
bool CURSOR_LIT = false; // the cursor drawn now, not in its blink's dark phase (set in mainImage)
float heatAt(vec2 uv) {
    vec4 c = texture(iChannel0, uv);
    vec3 rgb = c.rgb + iBackgroundColor * (1.0 - c.a);
    float range = max(distance(iForegroundColor, iBackgroundColor), 0.2);
    float h = clamp(distance(rgb, iBackgroundColor) / range, 0.0, 1.0);
    vec2 q = uv * iResolution.xy;
    vec4 cur = iCurrentCursor;
    // a block by its shape (taller than wide, more than a bar): the style
    // switches before the rectangle does
    bool inCursor = CURSOR_LIT && iFocus != 0 && cur.z < cur.w && cur.z > 0.3 * cur.w
        && q.x > cur.x && q.x < cur.x + cur.z && q.y < cur.y && q.y > cur.y - cur.w;
    return inCursor ? 1.0 - h : h;
}

// 1 on a line of the given half width (in pixels), 0 elsewhere.
float line(float d, float w) {
    return 1.0 - smoothstep(w, w + 1.0, abs(d));
}

// ---------- Marked text ----------
// Text the apps mark (tmux, fish, nvim, Claude's statusline) comes in a color
// of its own (themes/thermal), nvim's functions in their scheme's, moved a few steps
// in blue, which looks the same: see "Marked text" in fx/README.md.
// tools/shader.py check keeps MARKERS in step
// with the hex in their comments. ACCENTS false leaves all of it out.
// Here marked letters are told by their stems alone: a pixel in a marker's
// own color, one read where telling their soft edges takes a dozen and a
// fit to every theme color. The edges keep the heat of
// other text, which next to it hardly shows.
const bool ACCENTS = true;
const int MARKER_COUNT = 2;
const vec3 MARKERS[MARKER_COUNT] = vec3[](
    vec3(148.59, 180.80, 232.32), // #8cb6ed = blue #8cb6ff: marked in the theme
    vec3(148.59, 180.80, 240.74)  // #8cb6f6 = blue #8cb6ff: functions in nvim
);
// One pixel of the screen, unfiltered, as Ghostty drew it (premultiplied).
vec4 markTexel(vec2 p) {
    ivec2 size = ivec2(iResolution.xy) - 1;
    return texelFetch(iChannel0, clamp(ivec2(floor(p)), ivec2(0), size), 0);
}

bool markSame(vec4 a, vec4 b) {
    vec4 d = abs(a - b) * 255.0;
    return max(max(d.x, d.y), max(d.z, d.w)) < 0.5;
}

// Off the line from the background to a marker, at most (in 0..1): rounding
// leaves under one step of 255; a theme color's few steps of blue, at half
// coverage, still over two.
const float MARK_OFF_LINE = 1.8 / 255.0;

// The colors the markers imitate, in the same order.
const vec3 MIMICS[MARKER_COUNT] = vec3[](
    vec3(148.59, 180.80, 249.18), // #8cb6ff blue
    vec3(148.59, 180.80, 249.18)  // #8cb6ff blue
);

// The screen at p (in pixels), as shown over the background.
vec3 shownAt(vec2 p) {
    vec4 P = markTexel(p);
    return P.rgb + iBackgroundColor * (1.0 - P.a);
}

// How far q lies off the line to t.
float offLine(vec3 q, vec3 t) {
    return length(q - clamp(dot(q, t) / max(dot(t, t), 1e-6), 0.0, 1.02) * t);
}

// Whether a pixel shown as p, on marker i's line from the background, is
// really the theme color it imitates over a panel: blue dimmed or thinned by a
// soft edge over surface 0 (Claude's statusline) lands on the line of the
// marked blue over the glass. The panel tells: the darkest of four pixels
// along the row, spread so that one of them misses every stroke. Only
// pixels already on a marker's line get here, so the reads cost next to nothing.
bool isMimic(vec3 p, int i, vec2 at) {
    vec3 panel = p;
    for (int k = 0; k < 4; k++) {
        float side = k % 2 == 0 ? 1.0 : -1.0;
        vec3 c = shownAt(at + side * vec2(k < 2 ? 5.0 : 10.0, 1.0));
        if (dot(c, vec3(1.0)) < dot(panel, vec3(1.0))) panel = c;
    }
    vec3 q = p - panel;
    return offLine(q, MIMICS[i] / 255.0 - panel) < offLine(q, MARKERS[i] / 255.0 - panel);
}

// Whether a pixel is a marker's color blended with the background: on the line
// between them, at least half covered (so rounding can't hide the few steps of
// blue that tell a marker from its theme color). A letter's stems and its soft
// edges, also on thin strokes, which have no pixel of the marker's own color.
bool isMarker(vec4 P, vec2 at) {
    vec3 bg = iBackgroundColor;
    vec3 d = P.rgb + bg * (1.0 - P.a) - bg; // as shown, from the background
    if (dot(d, d) < 0.0025) return false; // the background: most pixels
    for (int i = 0; i < MARKER_COUNT; i++) {
        vec3 e = MARKERS[i] / 255.0 - bg;
        float a = dot(d, e) / dot(e, e);
        if (a >= 0.5 && a <= 1.02 && length(d - a * e) < MARK_OFF_LINE) return !isMimic(bg + d, i, at);
    }
    return false;
}

// ---------- end of marked text ----------


// Screen pixels per point: 1 on a 1x monitor, 2 on Retina, so that sizes in
// pixels (given for 1x) look the same on both. Ghostty does not say; the
// cursor does, keeping the font's height (1.32 em; an underline's from its
// width, 0.6 em), against a reference between the sizes Ghostty's windows get
// on each display: 29 pixels on a monitor at 22 pt, 45 on Retina at 17 pt (see
// Font size per display in fx/README.md). Rounded, so a few steps larger or
// smaller change nothing; 2 while the cursor gives no size.
const float CURSOR_HEIGHT_1X = 18.0 * FONT_EM.y;
float pixelScale() {
    // by the rectangle's shape: wider than tall is an underline (the style
    // switches before the rectangle does, as on nvim's r)
    float h = iCurrentCursor.z > iCurrentCursor.w ? iCurrentCursor.z * FONT_EM.y / FONT_EM.x : iCurrentCursor.w;
    if (h < 8.0 || h > 300.0) return 2.0;
    return max(1.0, floor(h / CURSOR_HEIGHT_1X + 0.5));
}

// The four pixels of a 2x2 block share their work through the screen-space
// derivatives: which neighbour is after this pixel, per axis,
// and the sum of a value over the block.
vec2 blockSide(vec2 fragCoord) { // per axis: +1 if the neighbour is after this pixel
    vec2 p = mod(floor(fragCoord), 2.0);
    float sx = (p.x == (dFdx(p.x) > 0.0 ? 0.0 : 1.0)) ? 1.0 : -1.0;
    float sy = (p.y == (dFdy(p.y) > 0.0 ? 0.0 : 1.0)) ? 1.0 : -1.0;
    return vec2(sx, sy);
}

vec2 quadSum(vec2 v, vec2 fragCoord) {
    vec2 s = blockSide(fragCoord);
    vec2 pair = 2.0 * v + s.x * dFdx(v);
    return 2.0 * pair + s.y * dFdy(pair);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    vec2 res = iResolution.xy;
    float t = iTime;
    // whether the cursor is drawn now: its top-left pixel, which a filled
    // and a hollow block both cover, lit (dark while it blinks off)
    vec4 cur = iCurrentCursor;
    if (iCursorVisible != 0 && min(cur.z, cur.w) > 0.0) {
        vec4 c = texture(iChannel0, (vec2(cur.x, cur.y - cur.w) + 0.5) / res);
        float range = max(distance(iForegroundColor, iBackgroundColor), 0.2);
        CURSOR_LIT = distance(c.rgb + iBackgroundColor * (1.0 - c.a), iBackgroundColor) / range > 0.5;
    }

    // low sensor resolution; sensor pixels, glow and the noise's sizes are
    // in pixels of a 1x screen (p1)
    float ps = pixelScale();
    vec2 p = (floor(fragCoord / (SENSOR_PIXEL * ps)) + 0.5) * SENSOR_PIXEL * ps;
    vec2 p1 = p / ps;

    // Ghostty's clock counts from its start, and noise fed with it falls
    // apart after hours (its hash loses precision): noise takes clocks that
    // wrap. A jump where the shimmer wraps is lost in its wobble.
    float ts = mod(t, 600.0);
    // heat shimmer: the air wobbles a little, more where it's warmer
    vec2 shimmer = vec2(noise(p1 / 40.0 + vec2(0.0, ts * 1.5)), noise(p1 / 40.0 + vec2(ts * 1.2, 7.0))) - 0.5;
    vec2 uv = p / res + shimmer * SHIMMER;

    // heat of the content at full resolution (so text stays sharp), plus heat
    // radiating from nearby text at sensor resolution
    float heat = heatAt(fragCoord / res + shimmer * SHIMMER);
    // marked letters (their stems), and whether the pixel is text at all,
    // so the heat stirs behind text, not on it
    float marked = 0.0;
    float ink = 0.0;
    float panel = 0.0; // whether it is a light panel, surface 1 and up
    if (ACCENTS) {
        vec2 q = fragCoord + shimmer * SHIMMER * res;
        vec4 P = markTexel(q);
        marked = isMarker(P, q) ? 1.0 : 0.0;
        // Glass shows text by its coverage; an opaque pixel is text unless
        // it matches the pixels a third of a row to each side (a panel's
        // own background).
        if (P.a < 0.999) ink = P.a;
        else {
            float row = iCurrentCursor.w > 0.0 ? cursorFont() : 24.0;
            ink = markSame(P, markTexel(q + vec2(0.3, 0.12) * row)) && markSame(P, markTexel(q - vec2(0.3, 0.12) * row)) ? 0.0 : 1.0;
            if (ink == 0.0) panel = smoothstep(0.14, 0.2, distance(P.rgb, iBackgroundColor) / max(distance(iForegroundColor, iBackgroundColor), 0.2));
        }
    }
    float glow = 0.0;
    float markGlow = 0.0; // how many of the same points are on marked letters
    // A 2x2 block always lies in one sensor pixel, whose pixels all work
    // out the same glow: each takes two of the eight directions, and the
    // block adds them up (a quarter of the reads, the glow the same up to
    // rounding: -40% in either mode offline).
    vec2 cell = mod(floor(fragCoord), 2.0);
    int first = int(cell.x + 2.0 * cell.y);
    for (int k = 0; k < 2; k++) {
        int i = first + 4 * k;
        float a = float(i) * 0.785398;
        vec2 o = vec2(cos(a), sin(a)) * GLOW_RADIUS * ps / res;
        float h1 = heatAt(uv + o), h2 = heatAt(uv + o * 2.0);
        glow += smoothstep(GLOW_FROM.x, GLOW_FROM.y, h1) + 0.5 * smoothstep(GLOW_FROM.x, GLOW_FROM.y, h2);
        // whether the same points are on marked letters: a letter's stem,
        // its marker's own color, read at a pixel's center, as between pixels
        // the screen reads as a blend. A read of its own, so only where the
        // heat there is above the background's: a marked letter always is
        // (on the background, most points, it saved a third of what marked text costs).
        if (ACCENTS) {
            if (h1 > 0.0) markGlow += isMarker(texture(iChannel0, (floor((uv + o) * res) + 0.5) / res), (uv + o) * res) ? 1.0 : 0.0;
            if (h2 > 0.0) markGlow += isMarker(texture(iChannel0, (floor((uv + o * 2.0) * res) + 0.5) / res), (uv + o * 2.0) * res) ? 0.5 : 0.0;
        }
    }
    vec2 sums = quadSum(vec2(glow, markGlow), fragCoord);
    glow = sums.x / 12.0;
    markGlow = sums.y / 12.0;

    // background: ambient temperature with slow warm blobs
    // over the whole background, slow: their clock wraps hourly without a
    // jump, the blobs of one hour fading into those of the next
    float tb = mod(t, BLOB_WRAP);
    float blobs = mix(blobsAt(p1, tb), blobsAt(p1, tb - BLOB_WRAP), tb / BLOB_WRAP);

    // the cursor is the hottest spot
    vec2 cursor = iCurrentCursor.xy + vec2(iCurrentCursor.z, -iCurrentCursor.w) * 0.5;
    bool visible = iCursorVisible != 0 && min(iCurrentCursor.z, iCurrentCursor.w) > 0.0;
    vec2 prev = cursor;
    float since = max(iTime - iTimeCursorChange, 0.0);
    float cursorHeat = 0.0;
    float residue = 0.0;
    if (visible) {
        cursorHeat = exp(-distance(fragCoord, cursor) / (cursorFont() * 1.5 + 1.0));
        // Keep the letter under the cursor readable.
        vec2 cd = abs(fragCoord - cursor) - iCurrentCursor.zw * 0.5;
        cursorHeat *= smoothstep(0.0, cursorFont() * 0.3, max(cd.x, cd.y));

        // Residual heat along the path cools down after a move.
        if (min(iPreviousCursor.z, iPreviousCursor.w) > 0.0) {
            prev = iPreviousCursor.xy + vec2(iPreviousCursor.z, -iPreviousCursor.w) * 0.5;
            vec2 ab = cursor - prev;
            float onPath = clamp(dot(p - prev, ab) / max(dot(ab, ab), 1.0), 0.0, 1.0);
            float pathDist = length(p - (prev + ab * onPath));
            residue = exp(-pathDist / (cursorFont() * 0.6 + 1.0)) * mix(1.0, 0.4, onPath);
            residue *= exp(-since / COOL_DOWN) * step(0.5, length(ab));
        }
    }

    float temp = AMBIENT + BLOBS * blobs
               + 0.75 * (min(heat, TEXT_WARM) + TEXT_HOT * max(heat - TEXT_WARM, 0.0))
               + mix(TEXT_GLOW * glow, GLOW * glow, clamp(markGlow / max(glow, 1e-4), 0.0, 1.0))
               + CURSOR_HEAT * cursorHeat
               + RESIDUE * residue
               + NOISE * (hash(p1 + fract(mod(t, 600.0) * 13.0)) - 0.5);
    if (ACCENTS) {
        // Marked text: heat stirring behind it, where marked letters are
        // near, in areas that well up and drift, as at the cursor while
        // typing; it takes the place of the background only, so other text
        // stays sharp. The letters themselves pale yellow.
        // The areas' noise only where it shows: near marked letters, a few
        // pixels in a hundred, as every pixel that works it out pays for it.
        float near = clamp(markGlow * STIR_REACH, 0.0, 1.0);
        if (near > 0.0 && marked < 1.0 && ink < 1.0) {
            float stir = noise(p1 / STIR_SIZE + vec2(ts * 0.3, ts * STIR_RISE))
                       * noise(p1 / (STIR_SIZE * 1.9) - vec2(ts * 0.2, ts * STIR_RISE * 0.6));
            stir = smoothstep(0.04, 0.32, stir);
            // A light panel is orange from its own heat and the letters':
            // stirred it came close to their white, so it cools behind them.
            temp += mix(STIR_HEAT * stir, -PANEL_COOL, panel) * near * (1.0 - marked) * (1.0 - ink);
        }
        temp = mix(temp, MARK_HEAT, marked);
    }
    // a lit block cursor, painted rather than measured, so the glow of the
    // text around cannot wash it out: with focus filled, its letter cold;
    // without, Ghostty's outline in the same color, the letter as any text
    if (CURSOR_LIT && cur.z < cur.w && cur.z > 0.3 * cur.w) {
        vec2 dc = abs(fragCoord - (cur.xy + vec2(cur.z, -cur.w) * 0.5)) - cur.zw * 0.5;
        float inCell = max(dc.x, dc.y);
        if (inCell < 0.0) {
            // heat here is inverted: 1 on the letter, 0 on the block
            if (iFocus != 0) temp = mix(BLOCK_HEAT, BLOCK_LETTER, heat);
            else if (inCell > -2.0 * pixelScale()) temp = mix(temp, BLOCK_HEAT, heat);
        }
    }
    vec3 color = ironbow(temp);

    // viewfinder overlay, in screen pixels
    float s = res.y / 900.0; // scale for different window sizes
    vec2 m = vec2(40.0, 40.0) * s; // margin of the corner brackets
    vec2 len = vec2(70.0, 70.0) * s;
    float w = 1.2 * s;
    vec2 q = fragCoord;
    float hud = 0.0;
    // corner brackets
    vec2 corner = vec2(q.x < res.x * 0.5 ? m.x : res.x - m.x, q.y < res.y * 0.5 ? m.y : res.y - m.y);
    vec2 d = q - corner;
    vec2 inward = vec2(q.x < res.x * 0.5 ? 1.0 : -1.0, q.y < res.y * 0.5 ? 1.0 : -1.0);
    vec2 along = d * inward;
    hud += line(d.y, w) * step(0.0, along.x) * step(along.x, len.x);
    hud += line(d.x, w) * step(0.0, along.y) * step(along.y, len.y);
    // color scale on the right edge
    vec2 barLo = vec2(res.x - m.x - 14.0 * s, res.y * 0.3);
    vec2 barHi = vec2(res.x - m.x - 4.0 * s, res.y * 0.7);
    if (all(greaterThan(q, barLo)) && all(lessThan(q, barHi))) {
        color = mix(color, ironbow((q.y - barLo.y) / (barHi.y - barLo.y)), SCALE_ALPHA);
    }
    // ticks next to it
    if (q.x > barLo.x - 10.0 * s && q.x < barLo.x - 3.0 * s && q.y > barLo.y && q.y < barHi.y) {
        hud += line(mod(q.y - barLo.y, (barHi.y - barLo.y) / 8.0), w);
    }
    color = mix(color, vec3(1.0), clamp(hud, 0.0, 1.0) * HUD);
    if (!visible) {
        fragColor = vec4(color, 1.0);
        return;
    }

    // spot-meter crosshair around the cursor: four arms with a gap around the
    // cell, plus corner ticks, so the letter in the cell stays readable
    float ch = cursorFont();
    // the crosshair tracks to the new position like a camera's spot meter:
    // a critically damped spring, fast at first, settling without overshoot
    float kt = RETICLE_FOLLOW * since;
    float follow = 1.0 - (1.0 + kt) * exp(-kt);
    vec2 rc = fragCoord - mix(prev, cursor, follow);
    float gapX = max(iCurrentCursor.z, ch * 0.5) * 0.5 + ch * 0.6;
    float gapY = ch * 0.5 + ch * 0.4;
    float armLen = ch * 2.5;
    float ret = 0.0;
    ret += line(rc.y, w) * step(gapX, abs(rc.x)) * step(abs(rc.x), gapX + armLen);
    ret += line(rc.x, w) * step(gapY, abs(rc.y)) * step(abs(rc.y), gapY + armLen * 0.6);
    vec2 cornerD = abs(rc) - vec2(gapX, gapY);
    ret += (line(cornerD.x, w) * step(-ch * 0.25, cornerD.y) * step(cornerD.y, 0.0)
          + line(cornerD.y, w) * step(-ch * 0.25, cornerD.x) * step(cornerD.x, 0.0));
    color = mix(color, vec3(1.0), clamp(ret, 0.0, 1.0) * RETICLE);

    fragColor = vec4(color, 1.0);
}
