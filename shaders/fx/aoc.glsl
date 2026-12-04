// ghostty-fx: Advent of Code
// ghostty-fx-config: cursor-color = #ffff66
// ghostty-fx-config: cursor-text = #0f0f23
// ghostty-fx-cursor: cursor/stars.glsl
// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):
// external 0.12 W, with highlights 1.26 W; built-in 0.15 W, with highlights 27.6 W.
// Advent of Code mood for December coding (own shader):
// - the background turns the site's deep navy; text keeps its own colors, so
//   syntax highlighting stays as it is,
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
// - marked text glows like the site's title and keywords (HIGHLIGHTS, see
//   "Glowing text" below).

// The parts, each on its own (tools/shader.py measure and bench time them
// one by one, as in "aoc:FAIRY_LIGHTS=false"); HIGHLIGHTS, the glowing marked
// text, is below.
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
// Ghostty's adjust-cell-height (8% in ../../config): rows grow by it, while the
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
// cursor does, keeping the font's height: 1.32 em, 26.4 pixels at 1x for
// font-size 20 (an underline, from its width: 0.6 em). Rounded, so the font a
// step larger or smaller changes nothing; 2 while the cursor gives no size.
const float CURSOR_HEIGHT_1X = 26.4;
float pixelScale() {
    bool under = iCurrentCursorStyle == CURSORSTYLE_UNDERLINE;
    float h = under ? iCurrentCursor.z * 2.2 : iCurrentCursor.w;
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

// One snow layer; y grows downward, so falling adds to y. The pattern repeats
// after ROWS cells, and the clock wraps exactly then, so the wrap is seamless.
float snowLayer(vec2 frag, float size, float speed, float radius, float density, float seed) {
    const float ROWS = 64.0;
    float period = ROWS * size / speed;
    float fall = speed * mod(iTime + seed * 97.0, period);
    vec2 q = vec2(frag.x, frag.y - fall);
    vec2 cell = floor(q / size);
    vec2 id = vec2(cell.x, mod(cell.y, ROWS)) + seed * 13.7;
    if (hash(id) > density) return 0.0;
    vec2 center = (cell + 0.3 + 0.4 * vec2(hash(id + 1.7), hash(id + 4.1))) * size;
    // sway with the flake's height on screen, so it is continuous over the wrap
    float onScreen = center.y + fall;
    center.x += sin(onScreen / (size * 1.7) + hash(id + 8.3) * 6.28) * size * 0.25;
    float d = distance(q, center);
    float r = radius * mix(0.7, 1.3, hash(id + 2.9));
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
    bool under = iCurrentCursorStyle == CURSORSTYLE_UNDERLINE;
    float h = under ? iCurrentCursor.z * 2.2 : iCurrentCursor.w;
    if (h < 8.0 || h > 300.0) return vec2(FALLBACK_ROW, 4.0);
    float row = under ? h : floor(h * CELL_HEIGHT + 0.5);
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

// Glowing text, as on the site, whose green title and bright keywords have a
// text-shadow in their own color: only for text the apps mark (tmux, fish,
// nvim, Claude's statusline). A shader sees only pixels, so the marking is by
// color: a marker is a theme color moved a few steps in blue, which looks the
// same. Ghostty converts colors to Display P3 before shaders see them, so
// MARKERS holds what each marker arrives as; tools/shader.py check recomputes
// them from the hex in each comment, and that they stay apart from the color
// they imitate. Ghostty blends a letter's edges into its background along a
// straight line, so a pixel on the line from its background to a marker is
// that much covered by marked text: round letters and thin strokes glow as
// much as straight stems. The few steps keep the marker's line apart from
// its theme color's, also for half covered pixels.
// The glow is nearly all of this effect's cost: on an M4 Pro's built-in
// display, on battery, 27.6 W of GPU over effects off with it and 0.09 W
// without (aoc:HIGHLIGHTS=false; see fx/README.md, Battery cost). false
// switches it off, and the compiler leaves all of it out.
const bool HIGHLIGHTS = true;
const int MARKER_COUNT = 5;
const vec3 MARKERS[MARKER_COUNT] = vec3[](
    vec3(178.86, 225.31, 172.27), // #a6e3a7 = green #a6e3a1: tmux session, Claude's cost and context
    vec3(206.64, 213.71, 246.93), // #cdd6fa = text #cdd6f4: tmux's active tab, fish commands
    vec3(145.85, 178.78, 238.74), // #89b4f4 = blue #89b4fa: nvim functions
    vec3(245.12, 226.81, 186.16), // #f9e2b5 = yellow #f9e2af: nvim types
    vec3(182.47, 189.70, 242.92)  // #b4bef8 = lavender #b4befe: Claude's project directory
);
const float MARK_FIT = 1.2; // how far off the line a pixel may be, in steps of 255
const float MARK_MIN = 0.3; // coverage below which a marker and its theme color look alike
// Like the site's two shadows (0 0 2px, 0 0 5px at its 13px font): a tight
// glow, in pixels, and a wider soft one, in rows.
const float GLOW_NEAR = 1.0; // sigma of the tight glow, in pixels
const float GLOW_FAR = 0.11; // sigma of the wide glow, in rows
const float GLOW_NEAR_GAIN = 0.45; // strength of the tight glow
const float GLOW_FAR_GAIN = 0.6; // strength of the wide glow
const float TEXT_LUM = 0.65; // a letter's brightness where it covers a pixel
// The tight glow reads the 21 pixels of a 5x5 square but its corners: exact,
// and sharp at the edge of a letter. The wide one reads a spiral that covers
// its disc evenly; the four pixels of a 2x2 block read different taps of it
// and add them up (see quadSum), so each pixel gets four times as many: dense
// enough that a letter's copies merge, without the grain a random pattern
// leaves, and its blocks don't show in a glow this soft.
const int FAR_TAPS = 16;

// One texel, unfiltered. Ghostty's texel rows run the same way as its
// fragment coordinates (checked live against texture() at texel centers).
vec4 texel(vec2 p) {
    ivec2 size = ivec2(iResolution.xy) - 1;
    return texelFetch(iChannel0, clamp(ivec2(floor(p)), ivec2(0), size), 0);
}

// Marked coverage of the pixel P over its background B (both premultiplied,
// as they come): rgb is the marker's color times its coverage, a the coverage;
// zero where P is no blend of B and a marker. line[i] is marker i minus B,
// over its length squared, set up once per pixel.
vec4 marked(vec4 P, vec4 B, vec4 line[MARKER_COUNT]) {
    vec4 best = vec4(0.0);
    vec4 q = P - B;
    // Over glass, alpha alone gives the coverage, the same for every marker
    // (they are opaque): most pixels end here.
    if (B.a < 0.999 && q.a < MARK_MIN * (1.0 - B.a)) return best;
    for (int i = 0; i < MARKER_COUNT; i++) {
        vec4 d = vec4(MARKERS[i] / 255.0, 1.0) - B;
        float c = dot(q, line[i]);
        if (c < MARK_MIN || c > 1.02 || c <= best.a) continue;
        vec4 off = (q - c * d) * 255.0;
        if (dot(off, off) < MARK_FIT * MARK_FIT) best = vec4(MARKERS[i] / 255.0 * min(c, 1.0), min(c, 1.0));
    }
    return best;
}

bool same(vec4 a, vec4 b) {
    vec4 d = abs(a - b) * 255.0;
    return max(max(d.x, d.y), max(d.z, d.w)) < 0.5;
}

// Whether a pixel is a marker's own color: fully covered by marked text.
bool isMarker(vec4 P) {
    if (P.a < 0.999) return false; // markers are opaque, glass is not
    for (int i = 0; i < MARKER_COUNT; i++) {
        vec4 d = abs(P - vec4(MARKERS[i] / 255.0, 1.0)) * 255.0;
        if (max(max(d.x, d.y), max(d.z, d.w)) < 1.0) return true;
    }
    return false;
}

// The sum of a value over the 2x2 block of pixels the GPU shades together,
// from the differences to the neighbours it keeps for derivatives. Which of a
// pair a pixel is comes from the parity of its coordinate, whichever way the
// blocks are aligned. Ghostty's Metal gives each row its own derivative
// (checked live: a block sum of a non-linear value came out exact). Call it
// outside branches that differ between pixels, so all four take part.
vec2 blockSide(vec2 fragCoord) { // per axis: +1 if the neighbour is after this pixel
    vec2 p = mod(floor(fragCoord), 2.0);
    float sx = (p.x == (dFdx(p.x) > 0.0 ? 0.0 : 1.0)) ? 1.0 : -1.0;
    float sy = (p.y == (dFdy(p.y) > 0.0 ? 0.0 : 1.0)) ? 1.0 : -1.0;
    return vec2(sx, sy);
}
vec4 quadSum(vec4 v, vec2 fragCoord) {
    vec2 s = blockSide(fragCoord);
    vec4 pair = 2.0 * v + s.x * dFdx(v);
    return 2.0 * pair + s.y * dFdy(pair);
}

// The glow's light at a pixel, premultiplied: the marked text blurred by two
// gaussians, the tight one from the pixels around, the wide one from a
// spiral that this pixel and the three others of its 2x2 block read a share
// of. A letter's background is the color most of the wide taps show (a
// panel's fill, or the empty glass), so a glow works on panels too; taps of
// that color are skipped, which is most of them. The glow lies behind text,
// as on the site: a pixel shows as much of it as its letter leaves uncovered,
// so letters stay sharp.
vec3 glowLight(vec2 fragCoord, float row, vec4 P) {
    float ps = pixelScale(); // the tight glow's taps are pixels of a 1x screen
    vec2 p = mod(floor(fragCoord), 2.0);
    float slot = p.x + 2.0 * p.y;
    // The wide taps: tap j of the block's spiral lies at angle j times the
    // golden angle and radius reach * sqrt((j + 0.5) / n), so this pixel's
    // taps (j = 4i + slot) turn by four golden angles from one to the next,
    // and their weights, exp(-3.125 (j + 0.5) / n) at that radius, shrink
    // by the same factor each: no sine, cosine or exp per tap.
    const float N = 4.0 * float(FAR_TAPS);
    const float TURN = 4.0 * 2.39996;
    const mat2 STEP = mat2(cos(TURN), sin(TURN), -sin(TURN), cos(TURN));
    const float SHRINK = exp(-3.125 * 4.0 / N);
    float reach = 2.5 * GLOW_FAR * row;
    vec2 dir = vec2(cos(slot * 2.39996), sin(slot * 2.39996));
    float w = exp(-3.125 * (slot + 0.5) / N);
    vec4 taps[FAR_TAPS];
    float weight[FAR_TAPS];
    // the background: a majority vote over the wide taps, in which the
    // marker's own color takes no part (bold marked text can fill most taps)
    vec4 B = P;
    int votes = 0;
    for (int i = 0; i < FAR_TAPS; i++) {
        float r = reach * sqrt((4.0 * float(i) + slot + 0.5) / N);
        taps[i] = texel(fragCoord + r * dir);
        weight[i] = w;
        dir = STEP * dir;
        w *= SHRINK;
        // a tap like the candidate is no marker, as the candidate never is
        if (votes > 0 && same(taps[i], B)) {
            votes++;
        } else if (!isMarker(taps[i])) {
            if (votes == 0) {
                B = taps[i];
                votes = 1;
            } else {
                votes--;
            }
        }
    }
    vec4 line[MARKER_COUNT];
    for (int i = 0; i < MARKER_COUNT; i++) {
        vec4 d = vec4(MARKERS[i] / 255.0, 1.0) - B;
        line[i] = d / max(dot(d, d), 1e-6);
    }
    vec4 far = vec4(0.0); // rgb: marked color, a: the weights
    for (int i = 0; i < FAR_TAPS; i++) {
        far.a += weight[i];
        if (!same(taps[i], B)) far.rgb += marked(taps[i], B, line).rgb * weight[i];
    }
    // Where none of the block's wide taps (64, about ten of them within three
    // pixels) found marked text, none is close enough for the tight glow
    // either: the block skips it, all four pixels together.
    far = quadSum(far, fragCoord);
    vec4 near = vec4(0.0, 0.0, 0.0, 1.0);
    if (far.r + far.g + far.b > 0.0) {
        near.a = 0.0;
        for (int y = -2; y <= 2; y++) {
            for (int x = -2; x <= 2; x++) {
                if (abs(x) == 2 && abs(y) == 2) continue;
                vec2 o = vec2(x, y);
                float wn = exp(-0.5 * dot(o, o) / (GLOW_NEAR * GLOW_NEAR));
                near.a += wn;
                vec4 t = texel(fragCoord + o * ps);
                if (!same(t, B)) near.rgb += marked(t, B, line).rgb * wn;
            }
        }
    }
    vec3 glow = near.rgb / near.a * GLOW_NEAR_GAIN + far.rgb / far.a * GLOW_FAR_GAIN;
    vec3 back = B.rgb + iBackgroundColor * (1.0 - B.a);
    vec3 own = P.rgb + iBackgroundColor * (1.0 - P.a);
    float cover = clamp((lum(own) - lum(back)) / max(TEXT_LUM - lum(back), 0.1), 0.0, 1.0);
    // light added to a lighter panel washes it out instead of glowing
    float panel = 1.0 - smoothstep(0.08, 0.35, lum(back));
    return glow * (1.0 - cover) * mix(0.35, 1.0, panel);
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
    // the glow reads the text as Ghostty drew it, before the navy changes the
    // blends; at the top level, so the whole 2x2 block shares its taps
    vec3 glow = HIGHLIGHTS && dark > 0.5 ? glowLight(fragCoord, rowGrid().x, src) : vec3(0.0);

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
        snow = snowLayer(f1, 26.0, 16.0, 0.8, 0.10, 0.0) * 0.3
             + snowLayer(f1, 40.0, 28.0, 1.3, 0.10, 1.0) * 0.55
             + snowLayer(f1, 64.0, 45.0, 2.2, 0.09, 2.0) * 0.85;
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
            float w = radius.x * (1.0 - 0.25 * smoothstep(0.0, -radius.y, q.y));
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
    pm.rgb = min(pm.rgb + light, 1.0);
    pm.a = max(pm.a, max(light.r, max(light.g, light.b)));
    fragColor = pm;
}
