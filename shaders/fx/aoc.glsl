// ghostty-fx: Advent of Code
// ghostty-fx-font: ProFont FX; 2x 14.5 pt; 1x 21 pt; file fonts/ProFontFX.ttf
// ghostty-fx-config: cursor-color = #ffff66
// ghostty-fx-config: cursor-text = #0f0f23
// ghostty-fx-cursor: cursor/stars.glsl
// ghostty-fx-theme: themes/aoc
// ghostty-fx-wallpaper: wallpapers/aoc
// ghostty-fx-accent: green
// Power (GPU over effects off; M5 Pro, December 2026; code c612b757; see fx/README.md, Battery cost):
// external 0.15 W; built-in 0.67 W.
// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):
// external 0.34 W; built-in 1.55 W.
// Advent of Code mood for December coding (own shader):
// - the background is the site's deep navy and text has its colors, from the
//   theme (themes/aoc); without it the shader turns the background navy,
// - snow falls in three layers, only on empty background, never over text,
// - the snow piles up in drifts along the bottom edge over a winter cycle:
//   it grows for most of an hour, rests, then melts back to a thin base and
//   starts again (a shader keeps no state, so the pile is a function of the
//   clock: the wall clock, so every window shows the same pile at the same
//   time); its surface dips below text, so a status line stays readable,
// - a few gold stars twinkle in the background,
// - a string of fairy lights hangs along the top edge, chasing slowly, sized
//   to the top row (tmux's status bar): glass bulbs, frosted behind dim tab
//   pills, out where text, icons or bright pills are.
// Text never moves. The background stays glass, tinting what is behind the
// window navy, a little denser than Ghostty's background-opacity (BG_TINT).
// The navy only applies on a dark theme; on a light one the snow is
// drawn darker so it stays visible.
// - marked text is gold, and a glint runs along it where a snowflake lands
//   on it, like light catching tinsel (ACCENTS, see
//   "Marked text" below).

// The parts, each on its own (tools/shader.py measure and bench time them
// one by one, as in "aoc:FAIRY_LIGHTS=false"); ACCENTS, the marked text,
// is below.
const bool FALLING_SNOW = true;
const bool SNOW_PILE = true;
const bool STAR_FIELD = true;
const bool FAIRY_LIGHTS = true;
const vec3 NAVY = vec3(0.059, 0.059, 0.137); // #0f0f23
const vec3 GOLD = vec3(1.0, 1.0, 0.4); // #ffff66
const float BG_TINT = 0.25; // how far the navy tints what is behind the window:
                            // 0 = Ghostty's background-opacity, 1 = opaque
const float SNOW = 1.0; // overall snow brightness
// The pile along the bottom: its height in rows, and its cycle in seconds;
// the three add up to an hour, so it melts down just before each full hour.
const float PILE = 0.8; // tallest drift, in row heights
const float PILE_GROW = 2400.0; // from bare to full
const float PILE_REST = 900.0; // full
const float PILE_MELT = 300.0; // from full back to the base
const float PILE_KEEP = 0.25; // the base melting leaves, as a share of full
const float PILE_CLEAR = 4.0; // pixels the snow stays below text
const float STARS = 0.7; // brightness of the twinkling background stars
const float STAR_DENSITY = 0.05; // share of 96 px cells with a star
const float LIGHTS = 0.9; // fairy light brightness
const float CHASE = 1.6; // chase steps per second
// The lights fill the top row (tmux's status bar): sizes are in row heights,
// measured from the cursor, so they follow the font size.
const float FALLBACK_ROW = 44.0; // row height in pixels while the cursor gives none
// Ghostty's adjust-cell-height (8% in the Ghostty config): rows grow by it, while the
// cursor keeps the font's height, centered in its cell. Keep it in step:
// tools/shader.py check compares the two.
const float CELL_HEIGHT = 1.08;
const float LIGHT_SPACING = 1.5; // between bulbs
const float WIRE_Y = 0.05; // wire's highest point, below the row's top
const float SAG = 0.16; // how far the wire sags between bulbs
const float BULB = 0.15; // bulb half-width
const float BULB_TALL = 0.2; // bulb half-height
const float BULB_Y = 0.54; // bulb center, below the row's top
const float FROST = 0.4; // how much of a bulb shows through a dim tab pill

// Screen pixels per point: 1 on a 1x monitor, 2 on Retina, so that sizes in
// pixels (given for 1x) look the same on both. Ghostty does not say; the
// cursor does, keeping the font's height (1.32 em; an underline's from its
// width, 0.6 em), against a reference between the sizes Ghostty's windows get
// on each display: 29 pixels on a monitor at 22 pt, 45 on Retina at 17 pt (see
// Font size per display in fx/README.md). Rounded, so a few steps larger or
// smaller change nothing; 2 while the cursor gives no size.
const vec2 FONT_EM = vec2(0.6667, 1.38); // a letter's width and line height, in em
const float CURSOR_HEIGHT_1X = 16.5 * FONT_EM.y;
float pixelScale() {
    // by the rectangle's shape: wider than tall is an underline (the style
    // switches before the rectangle does, as on nvim's r)
    float h = iCurrentCursor.z > iCurrentCursor.w ? iCurrentCursor.z * FONT_EM.y / FONT_EM.x : iCurrentCursor.w;
    if (h < 8.0 || h > 300.0) return 2.0;
    return max(1.0, floor(h / CURSOR_HEIGHT_1X + 0.5));
}

float hash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float lum(vec3 c) {
    return dot(c, vec3(0.299, 0.587, 0.114));
}

// Terminal content over the terminal's background color.
vec3 screen(vec2 uv) {
    vec4 c = texture(iChannel0, uv);
    return c.rgb + iBackgroundColor * (1.0 - c.a);
}

// The snow's layers, far to near: the size of a flake's cell and how fast it
// falls (in pixels of a 1x screen, per second), the share of cells with a
// flake, and a seed. The snow and the glints its flakes start (snowGlint)
// both read them here, so they agree on where every flake is.
const vec4 SNOW_FAR = vec4(26.0, 16.0, 0.10, 0.0);
const vec4 SNOW_MID = vec4(40.0, 28.0, 0.10, 1.0);
const vec4 SNOW_NEAR = vec4(64.0, 45.0, 0.09, 2.0);
// The radius of their flakes, which vary by a third around it (flakeRadius).
const float FLAKE_FAR = 0.8;
const float FLAKE_MID = 1.3;
const float FLAKE_NEAR = 2.2;
// The pattern repeats after this many cells, and each layer's clock wraps
// exactly then, so the wrap is seamless.
const float SNOW_ROWS = 64.0;

// How far a layer has fallen; y grows downward, so falling adds to y.
float snowFall(vec4 layer) {
    return layer.y * mod(iTime + layer.w * 97.0, SNOW_ROWS * layer.x / layer.y);
}

// The flake of a layer's cell (its id), if the cell has one, and its center
// before it sways.
vec2 flakeId(vec2 cell, vec4 layer) {
    return vec2(cell.x, mod(cell.y, SNOW_ROWS)) + layer.w * 13.7;
}
vec2 flakeCenter(vec2 cell, vec2 id, vec4 layer) {
    return (cell + 0.3 + 0.4 * vec2(hash(id + 1.7), hash(id + 4.1))) * layer.x;
}

float flakeRadius(vec2 id, float radius) {
    return radius * mix(0.7, 1.3, hash(id + 2.9));
}

// The sway, with the flake's height on screen, so it is continuous over the wrap.
float flakeSway(float onScreen, vec2 id, vec4 layer) {
    return sin(onScreen / (layer.x * 1.7) + hash(id + 8.3) * 6.28) * layer.x * 0.25;
}

// One snow layer, its flakes of about this radius.
float snowLayer(vec2 frag, vec4 layer, float radius) {
    float fall = snowFall(layer);
    vec2 q = vec2(frag.x, frag.y - fall);
    vec2 cell = floor(q / layer.x);
    vec2 id = flakeId(cell, layer);
    if (hash(id) > layer.z) return 0.0;
    vec2 center = flakeCenter(cell, id, layer);
    center.x += flakeSway(center.y + fall, id, layer);
    float d = distance(q, center);
    float r = flakeRadius(id, radius);
    // in pixels of a 1x screen (frag too), its edge as sharp as the screen allows
    float aa = 1.0 / pixelScale();
    return (1.0 - smoothstep(r - 0.5 * aa, r + 0.7 * aa, d)) + exp(-d / (r * 1.5)) * 0.25;
}

// Height of one terminal row and where the rows start (the top padding), from
// the cursor. Block and bar keep the font's height, centered in a cell that
// adjust-cell-height made taller: the row is that height scaled and rounded to
// whole pixels as Ghostty does, exact, so the top found from any row agrees.
// An underline is a cell wide, its bottom a rough row edge.
vec2 rowGrid() {
    bool under = iCurrentCursor.z > iCurrentCursor.w; // by shape, not style: see pixelScale()
    float h = under ? iCurrentCursor.z * FONT_EM.y / FONT_EM.x : iCurrentCursor.w;
    if (h < 8.0 || h > 300.0) return vec2(FALLBACK_ROW, 4.0);
    float row = floor(h * CELL_HEIGHT + 0.5); // the same row for every shape, so a switch moves nothing
    float bottom = under ? iCurrentCursor.y : iCurrentCursor.y - 0.5 * (h - row);
    float top = mod(bottom, row);
    if (top > 0.5 * row) top -= row;
    return vec2(row, max(top, 0.0));
}

// How much content covers a bulb and its halo: any text, icon or bright panel
// there switches the whole bulb off, so it never sits on a glyph like a badge.
// Dim panels (inactive tabs) stay below the threshold and only dim it.
float covered(vec2 pos, vec2 radius) {
    vec3 bg = iBackgroundColor;
    vec2 res = iResolution.xy;
    float c = smoothstep(0.3, 0.5, distance(screen(pos / res), bg));
    for (int i = 0; i < 8; i++) {
        float a = float(i) * 0.7854;
        vec2 dir = vec2(cos(a), sin(a)) * radius * 0.6;
        c = max(c, smoothstep(0.3, 0.5, distance(screen((pos + dir) / res), bg)));
        c = max(c, smoothstep(0.3, 0.5, distance(screen((pos + dir * 1.9) / res), bg)));
    }
    return c;
}

// Smooth 1D value noise, for the outline of the drifts.
float noise1(float x) {
    float i = floor(x), f = fract(x);
    return mix(hash(vec2(i, 7.1)), hash(vec2(i + 1.0, 7.1)), f * f * (3.0 - 2.0 * f));
}

// How full the pile is, PILE_KEEP to 1, from the seconds since midnight: it grows quickly at first, then slows as it
// gets deep, rests, and melts back to its base, so the cycle joins up.
float pileFill(float t) {
    float cycle = mod(t, PILE_GROW + PILE_REST + PILE_MELT);
    if (cycle < PILE_GROW) return mix(PILE_KEEP, 1.0, sqrt(cycle / PILE_GROW));
    if (cycle < PILE_GROW + PILE_REST) return 1.0;
    float m = (cycle - PILE_GROW - PILE_REST) / PILE_MELT;
    return mix(1.0, PILE_KEEP, smoothstep(0.0, 1.0, m));
}

// Whether a color is text (or an icon) rather than background or a panel.
float textness(vec3 c) {
    return smoothstep(0.2, 0.35, distance(c, iBackgroundColor));
}
bool isText(vec3 c) {
    return textness(c) > 0.5;
}

// Text in the bottom row stays above the snow: how high the snow may lie at
// column x, given the drift's own height top. Text is looked for in columns on
// a fixed screen grid; each one found holds the snow below it in a round
// hollow (a parabola, so no corners). The hollows are joined by a soft
// minimum, a mean weighted toward the lowest, so neighbouring letters make one
// smooth trough without peaks between them, and the drift's surface blends
// into it smoothly. Panels (a status line's fill, a dim segment, its arrow
// glyphs) don't count as text, only what stands out from the background.
float textFloor(float x, float top, vec2 grid) {
    float ps = pixelScale(); // the sizes are in pixels of a 1x screen
    float STEP = 6.0 * ps; // grid spacing, in pixels
    float WIDTH = 20.0 * ps; // how wide the hollows are, in pixels
    float SOFT = 6.0 * ps; // how softly hollows join each other, in pixels
    float BLEND = 12.0 * ps; // how softly the surface blends into them
    vec3 bg = iBackgroundColor;
    vec2 res = iResolution.xy;
    float sum = 0.0, weight = 0.0;
    float g0 = floor(x / STEP) * STEP;
    // a hollow only stops counting where it lies past the blend above the
    // drift, so it fades out instead of dropping away at a step
    float reach = top + PILE_CLEAR * ps + BLEND + 1.0;
    // Text in the last row ends where the font puts descenders and the
    // baseline, so a few heights in the lower half of that row find its
    // lowest pixels; no need to search every pixel up from the bottom.
    float row = grid.x;
    float lastRow = res.y - grid.y - floor((res.y - grid.y) / row) * row; // its bottom
    const int HEIGHTS = 7;
    const float AT[HEIGHTS] = float[](0.03, 0.11, 0.19, 0.25, 0.31, 0.4, 0.5); // in rows
    for (int i = -8; i <= 8; i++) {
        float g = g0 + float(i) * STEP + 1.0;
        float dx = x - g;
        float side = dx * dx / (2.0 * WIDTH);
        if (side > reach) continue;
        for (int k = 0; k < HEIGHTS; k++) {
            float h = lastRow + AT[k] * row;
            if (h + side > reach) break;
            if (isText(screen(vec2(g, res.y - h) / res))) {
                float c = h - PILE_CLEAR * ps + side;
                float w = exp(-c / SOFT);
                sum += c * w;
                weight += w;
                break;
            }
        }
    }
    float floor_ = weight > 0.0 ? sum / weight : 1e4;
    // smooth minimum of the drift and the hollows
    float d = clamp(0.5 + 0.5 * (floor_ - top) / BLEND, 0.0, 1.0);
    return max(mix(floor_, top, d) - BLEND * d * (1.0 - d), 0.0);
}

// Four-pointed sparkle, like the site's "*" stars when they twinkle.
float sparkle(vec2 d, float size) {
    vec2 a = abs(d) / size;
    float arms = exp(-a.x * 6.0) * exp(-a.y * 0.9) + exp(-a.y * 6.0) * exp(-a.x * 0.9);
    return arms + exp(-length(d) / (size * 0.25)) * 0.6;
}

// Marked text: text the apps mark (tmux, fish, nvim, Claude's statusline)
// lights up. A shader sees only pixels, so the marking is by color: the
// preset's theme (themes/aoc) draws marked text, and nothing else, in the
// site's gold, whose hue tells it on any background, soft edges too. Without
// the theme only what an app draws in such a gold lights up. false switches
// it off, and the compiler leaves all of it out.
const bool ACCENTS = true;

// One texel, unfiltered. Ghostty's texel rows run the same way as its
// fragment coordinates (checked live against texture() at texel centers).
vec4 texel(vec2 p) {
    ivec2 size = ivec2(iResolution.xy) - 1;
    return texelFetch(iChannel0, clamp(ivec2(floor(p)), ivec2(0), size), 0);
}

// A glint runs along marked letters, like light catching tinsel, a few letters
// out from where a big flake lands on them, the larger the flake the farther,
// and a fainter, shorter one from a middle-sized flake (or,
// GLINT_ON_SNOW false, sweeping across the screen every few seconds). Gold is
// as bright as red and green get, so a glint cannot add to it: it rests a
// little dimmer and warmer, and flashes to white. The theme's greens (strings,
// options, types) and the cursor flash too. Only the pixel itself is read.
const float GLINT_MID = 0.45; // a middle-sized flake's, against a big one's
const vec3 GOLD_REST = vec3(0.06, 0.17, 0.2); // how much dimmer gold rests
const float GOLD_FLASH = 0.5; // the gold, of #ffff66's, that flashes in full: functions in nvim have a soft one
const bool GLINT_ON_SNOW = true;
const float GLINT_REACH = 14.0; // how far it runs out from where a flake lands, in radii of the flake: 2 to 4 letters for a big one, 1 to 2 for a middle-sized one
const float GLINT_BAND = 3.5; // its width, in those radii
const float GLINT_TIME = 0.7; // how long it runs, in seconds
const float GLINT_EVERY = 7.0; // without snow: seconds from one sweep to the next
const float GLINT_WIDTH = 0.035; // its width, in screen widths

// The glint at a marked pixel from a layer's flakes that landed on its row
// in the last GLINT_TIME. Its own column of flakes and the one on each side
// are as far as a glint reaches; each holds at most one that crossed the
// row's top since, found from the clock, as snowLayer draws it. A flake lands
// where the row above leaves it room, on empty background; otherwise it has
// met other text already. y0 is the row's top and fx the pixel's x, in pixels
// of a 1x screen.
float snowGlint(float y0, float fx, vec4 layer, float radius) {
    float ps = pixelScale();
    float fall = snowFall(layer);
    float glint = 0.0;
    for (int k = -1; k <= 1; k++) {
        float cx = floor(fx / layer.x) + float(k);
        for (int j = -1; j <= 1; j++) {
            vec2 cell = vec2(cx, floor((y0 - fall) / layer.x) + float(j));
            vec2 id = flakeId(cell, layer);
            if (hash(id) > layer.z) continue;
            vec2 c = flakeCenter(cell, id, layer);
            float since = (c.y + fall - y0) / layer.y;
            if (since < 0.0 || since > GLINT_TIME) continue;
            float x = c.x + flakeSway(y0, id, layer); // where it landed
            vec4 above = texel(vec2(x, y0 - 2.0) * ps);
            if (distance(above.rgb + iBackgroundColor * (1.0 - above.a), iBackgroundColor) > 0.1) continue;
            float d = abs(fx - x) / flakeRadius(id, radius);
            float fade = 1.0 - since / GLINT_TIME;
            // it starts fast and slows down to where it ends
            float offset = (d - GLINT_REACH * (1.0 - fade * fade)) / GLINT_BAND;
            glint = max(glint, exp(-offset * offset) * fade
                             + exp(-d / 3.0) * exp(-since * 8.0));
        }
    }
    return min(glint, 1.0);
}

vec3 litText(vec2 fragCoord, vec4 P, inout vec3 col) {
    vec3 shown = P.rgb + iBackgroundColor * (1.0 - P.a);
    // red and green alike, and more than blue: 0.504 for #ffff66 in P3
    float gold = (min(shown.r, shown.g) - shown.b - 2.0 * abs(shown.r - shown.g)) / 0.504;
    gold = gold < 0.1 ? 0.0 : min(gold, 1.0);
    // the greens (strings, options, types): bright, and well over red and blue,
    // which leaves out teal and the dark green behind headings
    float green = smoothstep(0.08, 0.2, shown.g - max(shown.r, shown.b)) * smoothstep(0.25, 0.4, shown.g);
    if (max(gold, green) <= 0.0) return vec3(0.0);
    float glint;
    if (GLINT_ON_SNOW && FALLING_SNOW) {
        float ps = pixelScale();
        vec2 grid = rowGrid();
        float y0 = (grid.y + floor((fragCoord.y - grid.y) / grid.x) * grid.x) / ps; // the row's top
        float fx = fragCoord.x / ps;
        glint = max(snowGlint(y0, fx, SNOW_NEAR, FLAKE_NEAR),
                    GLINT_MID * snowGlint(y0, fx, SNOW_MID, FLAKE_MID));
    } else {
        float x = fragCoord.x / iResolution.x + 0.3 * fragCoord.y / iResolution.y;
        float at = fract(iTime / GLINT_EVERY) * 1.8 - 0.4;
        float offset = (x - at) / GLINT_WIDTH;
        glint = exp(-offset * offset);
    }
    glint = min(glint, 1.0);
    // the cursor, small as it is, flashes longer
    vec4 c = iCurrentCursor;
    if (iCursorVisible != 0 && fragCoord.x >= c.x && fragCoord.x < c.x + c.z
        && fragCoord.y >= c.y - c.w && fragCoord.y < c.y) glint = sqrt(glint);
    col *= 1.0 - GOLD_REST * gold * (1.0 - glint);
    return (1.0 - col) * max(min(gold / GOLD_FLASH, 1.0), green) * glint;
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    vec2 res = iResolution.xy;
    vec2 uv = fragCoord / res;
    vec4 src = texture(iChannel0, uv);
    vec3 bg = iBackgroundColor;
    vec3 col = src.rgb + bg * (1.0 - src.a);
    vec3 col0 = col; // before the navy shift
    float dark = 1.0 - smoothstep(0.35, 0.6, lum(bg));
    vec3 glow = vec3(0.0);
    if (ACCENTS && dark > 0.5) glow = litText(fragCoord, src, col);

    // how much text there is here: 0 = background (or a panel close to it), 1 = text
    float ink = smoothstep(0.06, 0.22, distance(col, bg));
    float empty = 1.0 - ink;

    // navy background: shift what is close to the background color, never text
    col += (NAVY - bg) * empty * dark;

    // Added light (dark theme), premultiplied: it adds to the glass instead of
    // being mixed into the navy, so it keeps its glow on any wallpaper.
    vec3 light = vec3(0.0);

    // snow, far to near
    // (not on text, where it would be hidden anyway)
    float snow = 0.0;
    // flakes and stars in pixels of a 1x screen
    vec2 f1 = fragCoord / pixelScale();
    if (FALLING_SNOW && empty > 0.001) {
        snow = snowLayer(f1, SNOW_FAR, FLAKE_FAR) * 0.3
             + snowLayer(f1, SNOW_MID, FLAKE_MID) * 0.55
             + snowLayer(f1, SNOW_NEAR, FLAKE_NEAR) * 0.85;
    }
    vec3 flake = mix(vec3(0.35, 0.45, 0.6), vec3(0.85, 0.92, 1.0), dark);

    // the pile along the bottom: drifts of a fixed shape that rise and sink as
    // a whole, white on top, a cold blue shade deeper in; it is solid: flakes
    // and stars behind it don't shine through
    float pile = 0.0;
    float solid = 0.0; // where the pile is, whatever its own opacity
    vec3 pileColor = flake;
    float rowH = rowGrid().x;
    float depth = res.y - fragCoord.y; // pixels above the bottom edge
    if (SNOW_PILE && depth < PILE * rowH + 2.0) {
        float x = fragCoord.x / rowH;
        float shape = 0.3 + 0.55 * noise1(x / 4.0) + 0.15 * noise1(x * 1.3 + 4.0);
        float top = PILE * rowH * shape * pileFill(iDate.w);
        top = textFloor(fragCoord.x, top, rowGrid());
        // where text leaves no room, no snow at all rather than a sliver
        pile = (1.0 - smoothstep(top - 1.0, top + 0.5, depth)) * smoothstep(0.5, 2.5, top);
        float below = clamp((top - depth) / max(top, 1.0), 0.0, 1.0); // 0 at the surface
        vec3 shade = mix(vec3(0.55, 0.65, 0.85), vec3(0.3, 0.4, 0.6), dark);
        pileColor = mix(flake, shade, smoothstep(0.0, 1.0, below) * 0.6)
                  * (1.0 + 0.15 * (1.0 - smoothstep(0.0, 2.0, top - depth))); // lit crust
        // on everything but text: panels and their arrows get snow evenly
        pile *= 1.0 - textness(col0);
        solid = pile;
        pile *= 0.9;
    }
    // falling flakes end at the pile's surface
    snow = clamp(snow * SNOW, 0.0, 1.0) * empty * (1.0 - solid);

    // twinkling gold stars, fixed in place
    float time = mod(iTime, 600.0);
    vec2 starCell = floor(f1 / 96.0);
    float star = 0.0;
    if (STAR_FIELD && hash(starCell + 51.3) < STAR_DENSITY) {
        vec2 pos = (starCell + 0.2 + 0.6 * vec2(hash(starCell + 3.3), hash(starCell + 7.7))) * 96.0;
        float tw = pow(0.5 + 0.5 * sin(time * mix(0.6, 1.4, hash(starCell + 9.1)) + hash(starCell) * 6.28), 6.0);
        star = sparkle(f1 - pos, 3.0 + 3.0 * tw) * (0.15 + 0.85 * tw) * STARS * empty * (1.0 - solid);
    }

    // fairy lights along the top edge, filling the top row. Each bulb is lit
    // glass: tinted body, hot core, rim and a window highlight. Where the bar
    // is open (background, or the status bar's darker fill) it shows as it is;
    // behind a raised, dim panel (an inactive tab pill) it shows through
    // frosted glass, dimmer and blurred; text, icons and bright panels hide it.
    float lights = 0.0; // bulb coverage
    float wire = 0.0;
    vec3 bulbs = vec3(0.0);
    vec3 wireColor = vec3(0.1, 0.35, 0.15);
    vec3 capColor = wireColor;
    vec2 grid = rowGrid();
    float row = grid.x;
    float spacing = LIGHT_SPACING * row;
    vec2 radius = vec2(BULB, BULB_TALL) * row;
    if (FAIRY_LIGHTS && fragCoord.y < grid.y + row * 1.3) {
        float strong = smoothstep(0.3, 0.5, distance(col0, bg));
        float raised = smoothstep(0.01, 0.04, (lum(col0) - lum(bg)) * (dark > 0.5 ? 1.0 : -1.0));
        float open = (1.0 - raised) * (1.0 - strong);
        float frost = raised * (1.0 - strong) * FROST;
        vec3 sharp = vec3(0.0), blurred = vec3(0.0);
        vec2 p = vec2(fragCoord.x, fragCoord.y - grid.y); // from the row's top
        float seg = floor(p.x / spacing);
        float f = fract(p.x / spacing);
        float wireY = (WIRE_Y + SAG * 4.0 * f * (1.0 - f)) * row;
        float thick = max(0.6, 0.025 * row);
        wire = (1.0 - smoothstep(thick - 0.4, thick + 0.6, abs(p.y - wireY))) * 0.55;
        float socket = 0.0;
        // the bulbs near this pixel: this segment's and its neighbours'
        for (int k = -1; k <= 1; k++) {
            float s = seg + float(k);
            vec2 pos = vec2((s + 0.5) * spacing, BULB_Y * row);
            float idx = mod(s, 4.0);
            vec3 c = idx < 0.5 ? vec3(1.0, 0.2, 0.2)
                   : idx < 1.5 ? vec3(0.2, 1.0, 0.3)
                   : idx < 2.5 ? vec3(0.35, 0.55, 1.0) : GOLD;
            float tick = floor(time * CHASE);
            float lit = mod(s + tick, 4.0) < 0.5 ? 0.0 : 0.7 + 0.3 * hash(vec2(s, tick));
            // a slightly tall bulb, narrowing to the top like a drop
            vec2 q = p - pos;
            float d = length(q);
            // beyond this a bulb adds next to nothing: skip it, and with it
            // the reads that test whether content covers it
            float reach = 1.0 - smoothstep(4.0, 5.0, d / radius.y);
            if (reach <= 0.0) continue;
            float free = (1.0 - covered(pos + vec2(0.0, grid.y), radius)) * reach;
            float w = radius.x * (1.0 - 0.25 * smoothstep(0.0, radius.y, -q.y));
            vec2 n = vec2(q.x / w, q.y / radius.y); // 1 on the outline
            float r = length(n);
            float bulb = 1.0 - smoothstep(1.0 - 0.5 / w, 1.0 + 0.7 / w, r);
            // the glass: colored body brightest inside, a near-white core while
            // lit, a fresnel rim, and the reflection of a window top left
            float body = 0.18 + lit * (0.5 + 0.5 * (1.0 - r * r));
            vec3 glass = c * body
                       + mix(c, vec3(1.0), 0.65) * exp(-r * r * 4.5) * lit * 0.9
                       + mix(c, vec3(1.0), 0.5) * smoothstep(0.7, 1.0, r) * 0.22;
            vec2 h = n - vec2(-0.38, -0.45);
            glass += vec3(1.0) * exp(-(h.x * h.x * 45.0 + h.y * h.y * 14.0)) * 0.85;
            h = n - vec2(0.32, 0.55);
            glass += vec3(0.8) * exp(-dot(h, h) * 55.0) * 0.25;
            float halo = exp(-d / (radius.y * 1.4)) * 0.45 + exp(-d / (radius.y * 0.5)) * 0.25;
            sharp += (glass * bulb + c * halo * lit) * free;
            // seen through frosted glass: a soft, wide blob with a whitish scatter
            float soft = exp(-dot(n, n) * 0.35) * 0.8 + exp(-d / (radius.y * 2.5)) * 0.4;
            blurred += mix(c, vec3(1.0), 0.2) * soft * (0.15 + lit) * free;
            lights = max(lights, bulb * free * open);
            // its socket, a small cap from the wire down to the bulb
            float top = (WIRE_Y + SAG) * row - thick;
            float cw = radius.x * 0.5;
            float sock = (1.0 - smoothstep(cw - 0.5, cw + 0.5, abs(q.x)))
                       * smoothstep(top - 0.5, top + 0.5, p.y)
                       * (1.0 - smoothstep(-0.5, 0.5, p.y - (pos.y - radius.y * 0.75)));
            if (sock * free > socket) {
                socket = sock * free;
                // round: lit in the middle, dark at the sides, with two ridges
                float x = q.x / cw;
                capColor = wireColor * (0.6 + 0.9 * (1.0 - x * x))
                         * (0.85 + 0.15 * sin((p.y - top) / max(1.0, 0.04 * row)));
            }
        }
        // a frozen grain in the frost, so it reads as glass and not as a blur
        float grain = 0.8 + 0.4 * hash(floor(fragCoord));
        bulbs = (sharp * open + blurred * frost * grain) * LIGHTS;
        float cover = max(wire * (1.0 - lights), socket) * open;
        capColor = mix(wireColor, capColor, socket * open / max(cover, 1e-3));
        wire = cover;
        lights *= LIGHTS;
    }

    // glass stays glass: empty background is a navy tint over what is behind the
    // window, a little denser than Ghostty's own; text and opaque panels keep theirs
    float base = mix(mix(src.a, 1.0, BG_TINT), src.a, max(ink, step(0.999, src.a)));
    vec4 pm = vec4(min(col, 1.0) * base, base);

    // what covers the background: the wire always, everything on a light theme
    pm = mix(pm, vec4(capColor, 1.0), wire);
    if (dark > 0.5) {
        light += flake * snow + GOLD * star + bulbs + pileColor * pile + glow;
    } else {
        pm = mix(pm, vec4(flake, 1.0), snow);
        pm = mix(pm, vec4(pileColor, 1.0), pile);
        pm = mix(pm, vec4(GOLD * 0.75, 1.0), clamp(star, 0.0, 1.0));
        pm = mix(pm, vec4(bulbs / max(lights, 1e-3), 1.0), lights);
    }
    light = clamp(light, 0.0, 1.0);
    pm.rgb = clamp(pm.rgb + light, 0.0, 1.0);
    pm.a = max(pm.a, max(pm.r, max(pm.g, pm.b)));
    fragColor = pm;
}
