// ghostty-fx: Thermal Camera
// ghostty-fx-config: cursor-style = bar
// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):
// external 0.29 W, with highlights 1.11 W; built-in 4.12 W, with highlights 26.6 W.
// Highlights: text the apps mark glows or stands out (see "Marked text"
// below); HIGHLIGHTS false leaves it out, as when running light. Marked text runs hot: white-hot letters in an orange halo
// of the heat they radiate, kept cooler than the letters so they stay
// readable on bright panels too.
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
const float GLOW = 0.9; // how much heat spreads around text
const float GLOW_RADIUS = 9.0; // in screen pixels
const float AMBIENT = 0.1; // background temperature, 0 = black
const float BLOBS = 0.14; // drifting warm blobs on the background
const float SHIMMER = 0.0004; // heat shimmer, in screen sizes
const float NOISE = 0.025; // sensor noise
const float CURSOR_HEAT = 0.15; // gentle warmth around the cursor
const float RESIDUE = 0.45; // heat left behind where the cursor was
const float COOL_DOWN = 0.6; // seconds for the residue to cool to about a third
const float RETICLE = 0.7; // opacity of the spot-meter crosshair
const float RETICLE_FOLLOW = 28.0; // how fast it tracks a cursor move (settles in about 5 / this seconds)
const float HUD = 0.35; // opacity of the viewfinder overlay
const float SCALE_ALPHA = 0.45; // opacity of the color scale
const float MARK_HEAT = 1.0; // temperature of marked text: white-hot
const float MARK_HALO = 0.64; // temperature it radiates around it: orange, so the letters stand out
const float MARK_GLOW = 3.0; // how far the halo holds before fading out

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

// Heat of the terminal content at a point: how far from the background it is.
// Inside a block cursor it's inverted: the block is drawn bright with the letter
// dark, so without this the cell turns into one white blob.
float heatAt(vec2 uv) {
    vec4 c = texture(iChannel0, uv);
    vec3 rgb = c.rgb + iBackgroundColor * (1.0 - c.a);
    float range = max(distance(iForegroundColor, iBackgroundColor), 0.2);
    float h = clamp(distance(rgb, iBackgroundColor) / range, 0.0, 1.0);
    vec2 q = uv * iResolution.xy;
    vec4 cur = iCurrentCursor;
    bool inCursor = iCursorVisible != 0 && iCurrentCursorStyle == CURSORSTYLE_BLOCK
        && q.x > cur.x && q.x < cur.x + cur.z && q.y < cur.y && q.y > cur.y - cur.w;
    return inCursor ? 1.0 - h : h;
}

// 1 on a line of the given half width (in pixels), 0 elsewhere.
float line(float d, float w) {
    return 1.0 - smoothstep(w, w + 1.0, abs(d));
}

// ---------- Marked text ----------
// Text the apps mark (tmux, fish, nvim, Claude's statusline) comes in a theme
// color moved a few steps in blue, which looks the same: see "Glowing text" in
// aoc.glsl, where this comes from. tools/shader.py check keeps MARKERS in step
// with the hex in their comments. HIGHLIGHTS false leaves all of it out.
const bool HIGHLIGHTS = true;
const int MARKER_COUNT = 5;
const vec3 MARKERS[MARKER_COUNT] = vec3[](
    vec3(178.86, 225.31, 172.27), // #a6e3a7 = green #a6e3a1: tmux session, Claude's cost and context
    vec3(206.64, 213.71, 246.93), // #cdd6fa = text #cdd6f4: tmux's active tab, fish commands
    vec3(145.85, 178.78, 238.74), // #89b4f4 = blue #89b4fa: nvim functions
    vec3(245.12, 226.81, 186.16), // #f9e2b5 = yellow #f9e2af: nvim types
    vec3(182.47, 189.70, 242.92)  // #b4bef8 = lavender #b4befe: Claude's project directory
);
// the theme's colors (Catppuccin Mocha), as they arrive: a blend that one of
// them explains as well as a marker is plain text, not marked. Overlay 2, the
// tmux tab numbers, is nearly text #cdd6f4 dimmed, so its edges over the bar
// sit on the line to the text marker; the theme colors alone missed that.
const int THEME_COUNT = 26;
const vec3 THEMES[THEME_COUNT] = vec3[](
    vec3(241.45, 224.74, 220.75), // #f5e0dc rosewater
    vec3(235.98, 206.37, 205.71), // #f2cdcd flamingo
    vec3(236.99, 195.98, 228.83), // #f5c2e7 pink
    vec3(197.08, 167.40, 241.61), // #cba6f7 mauve
    vec3(228.93, 144.11, 167.80), // #f38ba8 red
    vec3(224.04, 163.24, 172.51), // #eba0ac maroon
    vec3(239.38, 181.96, 141.78), // #fab387 peach
    vec3(245.12, 226.81, 180.91), // #f9e2af yellow
    vec3(178.86, 225.31, 167.04), // #a6e3a1 green
    vec3(165.46, 223.96, 213.08), // #94e2d5 teal
    vec3(156.08, 217.88, 232.71), // #89dceb sky
    vec3(135.70, 196.94, 232.14), // #74c7ec sapphire
    vec3(145.85, 178.78, 244.37), // #89b4fa blue
    vec3(181.83, 189.68, 249.02), // #b4befe lavender
    vec3(206.64, 213.71, 241.39), // #cdd6f4 text
    vec3(187.45, 193.74, 219.57), // #bac2de subtext1
    vec3(167.27, 172.77, 197.68), // #a6adc8 subtext0
    vec3(148.09, 152.81, 175.86), // #9399b2 overlay2
    vec3(127.91, 131.84, 153.98), // #7f849c overlay1
    vec3(108.72, 111.87, 132.16), // #6c7086 overlay0
    vec3(88.54, 90.90, 110.28), // #585b70 surface2
    vec3(69.36, 70.93, 88.47), // #45475a surface1
    vec3(49.18, 49.97, 66.60), // #313244 surface0
    vec3(30.00, 30.00, 44.81), // #1e1e2e base
    vec3(24.00, 24.00, 36.02), // #181825 mantle
    vec3(17.00, 17.00, 26.24) // #11111b crust
);
const float MARK_FIT = 1.2; // how far off the line a pixel may be, in steps of 255
const float MARK_MIN = 0.3; // coverage below which a marker and its theme color look alike
// where markAt looks for a letter's background, in rows: along its own row,
// as the line the cursor is on (and other panels) can have another background
// than the rows above and below
const int MARK_TAPS = 12;
const vec2 MARK_RING[MARK_TAPS] = vec2[](
    vec2(0.3, 0.12), vec2(-0.3, -0.12), vec2(0.6, -0.12), vec2(-0.6, 0.12),
    vec2(0.9, 0.12), vec2(-0.9, -0.12), vec2(1.2, -0.12), vec2(-1.2, 0.12),
    vec2(1.5, 0.12), vec2(-1.5, -0.12), vec2(1.8, -0.12), vec2(-1.8, 0.12)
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

// A color as one number, its channels rounded to steps of 255: equal for
// two colors markSame takes as the same, short of rounding at a half step.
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

// How well the best theme color explains q, a pixel minus its background B,
// as a blend: the squared distance to its line, in steps of 255.
float themeFit(vec4 q, vec4 B) {
    float fit = 1e9;
    for (int i = 0; i < THEME_COUNT; i++) {
        vec4 t = vec4(THEMES[i] / 255.0, 1.0) - B;
        float c = clamp(dot(q, t) / max(dot(t, t), 1e-6), 0.0, 1.0);
        vec4 off = (q - c * t) * 255.0;
        fit = min(fit, dot(off, off));
    }
    return fit;
}

// Marked coverage of the pixel P over its background B: rgb is the marker's
// color times its coverage, a the coverage; zero where P is no blend of B and
// a marker. Ghostty blends a letter's edges into its background along a
// straight line, so edges and thin strokes count as much as stems.
// The lines from the background to each marker, and their scale for the
// coverage, for the background markAt found last: markOver takes that same
// background (a glow's taps use the B of the pixel they glow for), so they
// are worked out once per markAt instead of once per tap.
vec4 markLine[MARKER_COUNT];
vec4 markScale[MARKER_COUNT];

void markLines(vec4 B) {
    for (int i = 0; i < MARKER_COUNT; i++) {
        markLine[i] = vec4(MARKERS[i] / 255.0, 1.0) - B;
        markScale[i] = markLine[i] / max(dot(markLine[i], markLine[i]), 1e-6);
    }
}

vec4 markOver(vec4 P, vec4 B) {
    vec4 best = vec4(0.0);
    // the background itself, as most taps of a glow are: nothing to fit
    if (markSame(P, B)) return best;
    vec4 q = P - B;
    // over glass, alpha alone gives the coverage (markers are opaque)
    if (B.a < 0.999 && q.a < MARK_MIN * (1.0 - B.a)) return best;
    for (int i = 0; i < MARKER_COUNT; i++) {
        vec4 d = markLine[i];
        float c = dot(q, markScale[i]);
        if (c < MARK_MIN || c > 1.02 || c <= best.a) continue;
        vec4 off = (q - c * d) * 255.0;
        if (dot(off, off) >= MARK_FIT * MARK_FIT || themeFit(q, B) <= dot(off, off)) continue;
        best = vec4(MARKERS[i] / 255.0 * min(c, 1.0), min(c, 1.0));
    }
    return best;
}

// Whether a pixel of a marker's own color lies within reach pixels of p:
// marked letters have solid stems, while a blend of two other colors (the
// bottom edge of a tmux tab over the pane below, say) can pass for a marker's
// edge but has none beside it. Nearest first, so stems return at once.
bool markAnchored(vec2 p, int reach) {
    for (int r = 0; r <= reach; r++) {
        for (int y = -r; y <= r; y++) {
            for (int x = -r; x <= r; x++) {
                if (max(abs(x), abs(y)) != r) continue;
                if (isMarker(markTexel(p + vec2(x, y)))) return true;
            }
        }
    }
    return false;
}

// markOver for a glow's or bloom's filtered tap at screen position p (in
// pixels), over the background B of the pixel it glows for. A tap that blurs
// into marked text is near its stems, so one pixel of reach keeps it cheap.
vec4 markTap(vec2 p, vec4 B) {
    vec4 m = markOver(texture(iChannel0, p / iResolution.xy), B);
    return m.a > 0.0 && markAnchored(p, 1) ? m : vec4(0.0);
}

// Marked text at screen position p (in pixels, any fraction), as markOver,
// and in B the background of the letters there: the color that most of the
// pixels left and right of p show, markers left out (the glass, or the panel
// an app paints). The most frequent one, not a majority: in dense text at 1x,
// fewer than half of them can be background.
// The coverage comes from the screen filtered at p, as a preset that warps
// the screen reads it, so marked letters line up with the rest and keep
// smooth edges: a filtered pixel of marked text is a blend of the marker and
// B too. An edge too faint to tell from the theme color (below MARK_MIN)
// counts when a pixel beside it is marked. A glow or bloom passes B to
// markTap for its own filtered taps, for the same reason.
vec4 markAt(vec2 p, out vec4 B) {
    float row = iCurrentCursor.w > 0.0 ? iCurrentCursor.w : 24.0;
    vec2 px = 1.0 / iResolution.xy;
    vec4 P = texture(iChannel0, p * px);
    // Most of the screen is background: where the pixel and the two nearest
    // taps of the vote show the same color, and it is no marker, that is the
    // background, and nothing is marked here. Three reads instead of twelve.
    B = P;
    if (markSame(P, markTexel(p + MARK_RING[0] * row)) && markSame(P, markTexel(p + MARK_RING[1] * row))
        && !isMarker(P)) {
        markLines(B);
        return vec4(0.0);
    }
    // The vote, in one pass and three slots (Misra-Gries): a tap of a slot's
    // color counts for it, another takes an empty slot, or else counts
    // against all three. A color on more than a quarter of the taps keeps
    // its slot, and the slot with the most wins. No arrays and no pairs: a
    // vote over all pairs spent most of markAt's time.
    uint k0 = 0u, k1 = 0u, k2 = 0u;
    int n0 = 0, n1 = 0, n2 = 0;
    vec4 c0 = vec4(0.0), c1 = vec4(0.0), c2 = vec4(0.0);
    for (int i = 0; i < MARK_TAPS; i++) {
        vec4 t = markTexel(p + MARK_RING[i] * row);
        if (isMarker(t)) continue;
        uint k = markKey(t);
        if (n0 > 0 && k == k0) n0++;
        else if (n1 > 0 && k == k1) n1++;
        else if (n2 > 0 && k == k2) n2++;
        else if (n0 == 0) { k0 = k; c0 = t; n0 = 1; }
        else if (n1 == 0) { k1 = k; c1 = t; n1 = 1; }
        else if (n2 == 0) { k2 = k; c2 = t; n2 = 1; }
        else { n0--; n1--; n2--; }
    }
    B = n0 >= n1 && n0 >= n2 ? c0 : (n1 >= n2 ? c1 : c2);
    markLines(B);
    if (markSame(P, B)) return vec4(0.0);
    vec4 m = markOver(P, B);
    if (m.a > 0.0) return markAnchored(p, 3) ? m : vec4(0.0);
    // a faint edge: how far P lies toward the marker of a marked neighbour.
    // Only a pixel near a marker's line at low coverage can be one, so
    // other text (most of it) skips reading the neighbours.
    vec4 q = P - B;
    bool faint = false;
    for (int i = 0; i < MARKER_COUNT; i++) {
        float c = clamp(dot(q, markScale[i]), 0.0, MARK_MIN);
        vec4 off = (q - c * markLine[i]) * 255.0;
        faint = faint || (c > 0.0 && dot(off, off) < 4.0 * MARK_FIT * MARK_FIT);
    }
    if (!faint) return vec4(0.0);
    for (int i = 0; i < 4; i++) {
        vec2 o = vec2(i == 0 ? 1.0 : (i == 1 ? -1.0 : 0.0), i == 2 ? 1.0 : (i == 3 ? -1.0 : 0.0));
        vec4 n = markOver(texture(iChannel0, (p + o) * px), B);
        if (n.a <= 0.0) continue;
        vec4 d = vec4(n.rgb / n.a, 1.0) - B;
        float c = clamp(dot(q, d) / max(dot(d, d), 1e-6), 0.0, MARK_MIN);
        vec4 off = (q - c * d) * 255.0;
        if (dot(off, off) < 4.0 * MARK_FIT * MARK_FIT && c > m.a && themeFit(q, B) > dot(off, off)) m = vec4(n.rgb / n.a * c, c);
    }
    return m.a > 0.0 && markAnchored(p, 3) ? m : vec4(0.0);
}
// ---------- end of marked text ----------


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

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    vec2 res = iResolution.xy;
    float t = iTime;

    // low sensor resolution; sensor pixels, glow and the noise's sizes are
    // in pixels of a 1x screen (p1)
    float ps = pixelScale();
    vec2 p = (floor(fragCoord / (SENSOR_PIXEL * ps)) + 0.5) * SENSOR_PIXEL * ps;
    vec2 p1 = p / ps;

    // heat shimmer: the air wobbles a little, more where it's warmer
    vec2 shimmer = vec2(noise(p1 / 40.0 + vec2(0.0, t * 1.5)), noise(p1 / 40.0 + vec2(t * 1.2, 7.0))) - 0.5;
    vec2 uv = p / res + shimmer * SHIMMER;

    // heat of the content at full resolution (so text stays sharp), plus heat
    // radiating from nearby text at sensor resolution
    float heat = heatAt(fragCoord / res + shimmer * SHIMMER);
    vec4 markBack;
    float marked = HIGHLIGHTS ? markAt(fragCoord + shimmer * SHIMMER * res, markBack).a : 0.0;
    float glow = 0.0;
    float markGlow = 0.0; // the same from marked text only
    for (int i = 0; i < 8; i++) {
        float a = float(i) * 0.785398;
        vec2 o = vec2(cos(a), sin(a)) * GLOW_RADIUS * ps / res;
        glow += heatAt(uv + o) + 0.5 * heatAt(uv + o * 2.0);
    }
    // the same from marked text (shared over a 2x2 block, as in other presets,
    // the halo it pulls toward orange shows the block's dots)
    if (HIGHLIGHTS) {
        for (int i = 0; i < 8; i++) {
            float a = float(i) * 0.785398;
            vec2 o = vec2(cos(a), sin(a)) * GLOW_RADIUS * ps / res;
            markGlow += markTap((uv + o) * iResolution.xy, markBack).a
                      + 0.5 * markTap((uv + o * 2.0) * iResolution.xy, markBack).a;
        }
    }
    glow /= 12.0;
    markGlow /= 12.0;

    // background: ambient temperature with slow warm blobs
    float blobs = noise(p1 / 260.0 + vec2(t * 0.05, -t * 0.03)) * noise(p1 / 140.0 - vec2(t * 0.04, t * 0.02));

    // the cursor is the hottest spot
    vec2 cursor = iCurrentCursor.xy + vec2(iCurrentCursor.z, -iCurrentCursor.w) * 0.5;
    bool visible = iCursorVisible != 0 && min(iCurrentCursor.z, iCurrentCursor.w) > 0.0;
    vec2 prev = cursor;
    float since = max(iTime - iTimeCursorChange, 0.0);
    float cursorHeat = 0.0;
    float residue = 0.0;
    if (visible) {
        cursorHeat = exp(-distance(fragCoord, cursor) / (iCurrentCursor.w * 1.5 + 1.0));
        // Keep the letter under the cursor readable.
        vec2 cd = abs(fragCoord - cursor) - iCurrentCursor.zw * 0.5;
        cursorHeat *= smoothstep(0.0, iCurrentCursor.w * 0.3, max(cd.x, cd.y));

        // Residual heat along the path cools down after a move.
        if (min(iPreviousCursor.z, iPreviousCursor.w) > 0.0) {
            prev = iPreviousCursor.xy + vec2(iPreviousCursor.z, -iPreviousCursor.w) * 0.5;
            vec2 ab = cursor - prev;
            float onPath = clamp(dot(p - prev, ab) / max(dot(ab, ab), 1.0), 0.0, 1.0);
            float pathDist = length(p - (prev + ab * onPath));
            residue = exp(-pathDist / (iCurrentCursor.w * 0.6 + 1.0)) * mix(1.0, 0.4, onPath);
            residue *= exp(-since / COOL_DOWN) * step(0.5, length(ab));
        }
    }

    float temp = AMBIENT + BLOBS * blobs
               + 0.75 * heat + GLOW * glow
               + CURSOR_HEAT * cursorHeat
               + RESIDUE * residue
               + NOISE * (hash(p1 + fract(mod(t, 600.0) * 13.0)) - 0.5);
    if (HIGHLIGHTS) {
        // Marked text: an orange halo around it, cooler than the letters
        // (a panel behind them included), and the letters white-hot on it.
        // The halo takes the place of the background only: other text in it
        // keeps its own heat, so dim text next to marked text stays sharp.
        vec2 q = fragCoord + shimmer * SHIMMER * res;
        vec4 own = texture(iChannel0, q / res);
        float range = max(distance(iForegroundColor, iBackgroundColor), 0.2);
        float ownHeat = distance(own.rgb + iBackgroundColor * (1.0 - own.a), iBackgroundColor) / range;
        float backHeat = distance(markBack.rgb + iBackgroundColor * (1.0 - markBack.a), iBackgroundColor) / range;
        float ink = smoothstep(0.03, 0.15, abs(ownHeat - backHeat));
        float near = clamp(markGlow * MARK_GLOW, 0.0, 1.0);
        temp = mix(temp, MARK_HALO, near * (1.0 - marked) * (1.0 - ink));
        temp = mix(temp, MARK_HEAT, marked);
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
    float ch = iCurrentCursor.w;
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
