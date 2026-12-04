// ghostty-fx: VHS
// ghostty-fx-cursor: cursor/glitch.glsl
// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):
// external 0.25 W, with highlights 0.71 W; built-in 0.10 W, with highlights 15.7 W.
// Highlights: text the apps mark glows or stands out (see "Marked text"
// below); HIGHLIGHTS false leaves it out, as when running light. Marked text is the VCR's on-screen display: drawn after
// the tape, so only the tube bends it (and a frame jump moves it with the
// picture), while the picture around wobbles, bleeds and smears. After the window gets focus, "PLAY ▶" shows for a few
// seconds, as when a tape starts, and "PAUSE ❚❚" after it loses focus (the
// picture keeps running: windows without focus animate too).
// Degraded VHS tape + CRT monitor effect for Ghostty
//
// Author:  Alex Brinsmead (https://github.com/abrinsmead)
// Source:  https://gist.github.com/abrinsmead/be7d2d2209d0dd3097000af369867927
// License: MIT
//
// Copyright (c) 2026 Alex Brinsmead
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.
//
// Setup:
//   1. Save to ~/.config/ghostty/shaders/vhs.glsl
//   2. Add to Ghostty config:
//        custom-shader = ~/.config/ghostty/shaders/vhs.glsl
//        custom-shader-animation = true
//   3. Reload with Cmd+Shift+, or restart Ghostty.
//
// ========== TUNABLE PARAMETERS ==========
//
// CRT_CURVE:    Screen curvature. 0.0 = flat, 0.04 = strong bend.
#define CRT_CURVE     0.02
//
// BRIGHTNESS:   Overall brightness multiplier.
#define BRIGHTNESS    1.8
//
// DISTORTION:   Wobble, jitter, tracking band, frame jump, static burst.
//               0.0 = clean signal, 1.0 = normal, 2.0 = heavy.
#define DISTORTION    1.0
//
// TAPE_WEAR:    Grain, noise, dropout, head-switch, warm shift.
//               0.0 = pristine tape, 1.0 = normal, 2.0 = trashed.
#define TAPE_WEAR     1.75
//
// COLOR_BLEED:  Chroma smearing. 0.0 = perfect color, 1.0 = normal, 2.0 = heavy.
#define COLOR_BLEED   2
//
// VIGNETTE:     Corner darkening. 0.0 = none, 0.3 = light, 0.8 = heavy.
#define VIGNETTE      0.35
//
// STATIC:       Persistent white static flecks. 0.0 = none, 0.5 = subtle, 1.0 = normal.
#define STATIC        0.9
//
// =========================================

float hash(vec2 p) {
    p = fract(p * vec2(443.8975, 397.2973));
    p += dot(p, p + 19.19);
    return fract(p.x * p.y);
}

// On-screen display
const float OSD_BRIGHTNESS = 1.15; // marked text, over its own color
const vec3 OSD_COLOR = vec3(0.95, 0.97, 1.0); // "PLAY ▶"
const float OSD_SECONDS = 4.0; // how long "PLAY ▶" and "PAUSE ❚❚" show after focus changes
const bool OSD_PAUSE = true; // "PAUSE ❚❚" when the window loses focus
const float OSD_SHADOW = 0.6; // the dark copy down and to the right, as VCRs draw it

// A 5x7 block font, a row per number (bit 4 is the left block): just what
// "PLAY ▶" and "PAUSE ❚❚" need.
const int OSD_FONT[63] = int[](
    30, 17, 17, 30, 16, 16, 16, // P
    16, 16, 16, 16, 16, 16, 31, // L
    14, 17, 17, 31, 17, 17, 17, // A
    17, 17, 10, 4, 4, 4, 4,     // Y
    16, 24, 28, 30, 28, 24, 16, // ▶
    17, 17, 17, 17, 17, 17, 14, // U
    15, 16, 16, 14, 1, 1, 30,   // S
    31, 16, 16, 30, 16, 16, 31, // E
    27, 27, 27, 27, 27, 27, 27  // ❚❚
);
const int OSD_PLAY[6] = int[](0, 1, 2, 3, -1, 4);
const int OSD_PAUSE_TEXT[7] = int[](0, 2, 5, 6, 7, -1, 8);

// Whether block b of a line of text is lit: glyphs 5 blocks wide and 7 high,
// one block apart; text 0 is "PLAY ▶", 1 "PAUSE ❚❚".
float osdBlock(ivec2 b, int text) {
    if (b.x < 0 || b.y < 0 || b.y > 6) return 0.0;
    int i = b.x / 6;
    int x = b.x - i * 6;
    if (x == 5 || i >= (text == 0 ? 6 : 7)) return 0.0;
    int g = text == 0 ? OSD_PLAY[i] : OSD_PAUSE_TEXT[i];
    if (g < 0) return 0.0;
    return float((OSD_FONT[g * 7 + b.y] >> (4 - x)) & 1);
}

// Dark gray layer under the content, so whatever shows through the
// transparent background is muted and does not compete with the tape look.
// Alpha 0 keeps the window's own transparency.
const vec4 BG_UNDERLAY = vec4(0.05, 0.05, 0.05, 0.75);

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

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 uv = fragCoord.xy / iResolution.xy;
    // the tape's noise, lines and streaks come in pixels of a 1x screen
    float ps = pixelScale();
    vec2 pix = floor(fragCoord.xy / ps) + 0.5;

    // CRT barrel distortion
    vec2 cc = uv - 0.5;
    vec2 wuv = clamp(uv + cc * (dot(cc, cc) * CRT_CURVE), 0.0, 1.0);
    vec2 tube = wuv; // where the on-screen display is: bent by the tube, not the tape

    // --- Signal distortion ---

    wuv.x += (sin(wuv.y * 40.0 + iTime * 0.5) * 0.000375
            + sin(wuv.y * 80.0 + iTime * 0.2) * 0.0001875
            + (hash(vec2(floor(pix.y), floor(mod(iTime, 600.0) * 20.0))) - 0.5) * 0.0006) * DISTORTION;

    // Tracking band
    float tracking_y = fract(iTime * 0.04);
    float band = 1.0 - smoothstep(0.0, 0.05, min(abs(wuv.y - tracking_y), 1.0 - abs(wuv.y - tracking_y)));
    float h_offset = band * (hash(vec2(floor(pix.y * 0.5), mod(iTime, 600.0) * 3.0)) - 0.5) * 0.006 * DISTORTION;

    // Static burst (5s window every ~30s)
    float burst_cycle = floor(mod(iTime, 600.0) / 30.0);
    float burst_start = hash(vec2(burst_cycle, 88.0)) * 25.0;
    float burst_time = mod(iTime, 30.0);
    bool burst_active = burst_time > burst_start && burst_time < burst_start + 5.0;

    // Frame jump (burst-only)
    float jump_seed = floor(mod(iTime, 600.0) * 2.0);
    float jump_offset = burst_active ? (hash(vec2(jump_seed, 11.3)) - 0.5) * 0.08 * DISTORTION : 0.0;

    vec2 sample_uv = fract(wuv + vec2(h_offset, jump_offset));

    // --- Color sampling (5 texture fetches) ---

    float aberr = (0.0003 + band * 0.0015) * COLOR_BLEED;
    vec3 color;
    color.r = texture(iChannel0, sample_uv + vec2(aberr, 0.0)).r;
    vec4 center = texture(iChannel0, sample_uv);
    color.g = center.g;
    color.b = texture(iChannel0, sample_uv - vec2(aberr, 0.0)).b;

    // Rightward-only neighborhood (VHS only smears right)
    float px = ps / iResolution.x;
    vec3 s_r1 = texture(iChannel0, sample_uv + vec2(px, 0.0)).rgb;
    vec3 s_r2 = texture(iChannel0, sample_uv + vec2(px * 3.0, 0.0)).rgb;

    // Color bleed
    vec3 nb = s_r1 * 0.4 + s_r2 * 0.6;
    float luma = dot(color, vec3(0.299, 0.587, 0.114));
    color = luma + mix(color - luma, nb - dot(nb, vec3(0.299, 0.587, 0.114)), 0.5 * COLOR_BLEED);

    // --- Tape artifacts ---

    if (burst_active) {
        float bm = smoothstep(0.7, 0.95, wuv.y);
        if (bm > 0.0) {
            float t = fract(fract(iTime) * 43.0);
            float pull = (hash(vec2(floor(pix.y), t * 100.0)) - 0.5) * 0.02 * DISTORTION;
            vec2 sc = vec2(floor((pix.x + pull * iResolution.x / ps) / 10.0), pix.y);
            color = mix(color, vec3(1.0), step(0.93, fract(sin(dot(sc, vec2(12.9898 + t, 78.233 + t))) * 43758.5453)) * bm * 0.4 * DISTORTION);
        }
    }

    if (jump_offset == 0.0 && wuv.y > 0.97) {
        float hs = smoothstep(0.98, 1.0, wuv.y);
        color += hs * (hash(vec2(pix.x, floor(mod(iTime, 600.0) * 15.0))) * 2.0 - 1.0) * 0.15 * TAPE_WEAR;
    }

    float dr = floor(pix.y / 3.0), dt = floor(mod(iTime, 600.0) * 10.0);
    if (hash(vec2(dr, dt)) > 1.0 - 0.003 * TAPE_WEAR) {
        float dx = hash(vec2(dr, dt + 1.0));
        if (wuv.x > dx && wuv.x < dx + hash(vec2(dr, dt + 2.0)) * 0.15)
            color = mix(color, vec3(1.0), 0.05 * TAPE_WEAR);
    }

    // --- Post-processing ---

    color *= BRIGHTNESS;

    float tg = fract(iTime);
    float cn1 = hash(pix.xy + tg * 100.0) - 0.5;
    float cn2 = hash(pix.xy + tg * 200.0) - 0.5;
    float gl = dot(color, vec3(0.299, 0.587, 0.114));
    color += (color - gl) * vec3(cn1, cn2, -cn1) * 0.15 * TAPE_WEAR;
    color += cn1 * 0.05 * TAPE_WEAR;
    color *= mix(vec3(1.0), vec3(1.03, 1.01, 0.96), TAPE_WEAR);

    vec2 vig = uv * (1.0 - uv);
    color *= mix(1.0, clamp((jump_offset != 0.0) ? vig.x * 4.0 : vig.x * vig.y * 15.0, 0.0, 1.0), VIGNETTE);

    float st = fract(tg * 20.0);
    color = mix(color, vec3(1.0), step(1.0 - 0.001 * STATIC, hash(vec2(floor(pix.x / 10.0), floor(pix.y / 2.0) + st * 500.0) + st * 77.0)) * 0.15 * STATIC);

    // keep the window's alpha (background-opacity), raised where light is added
    float alpha = center.a;
    alpha = max(alpha, clamp(max(color.r, max(color.g, color.b)), 0.0, 1.0));

    // --- On-screen display: marked text and "PLAY ▶", sharp over the tape ---
    if (HIGHLIGHTS) {
        // marked text follows the picture when the frame jumps (it is in the
        // picture), but not the tape's wobble; "PLAY ▶" stays where it is
        vec2 q = tube * iResolution.xy;
        vec2 m = fract(tube + vec2(0.0, jump_offset)) * iResolution.xy;
        float row = iCurrentCursor.w > 0.0 ? iCurrentCursor.w : 24.0;
        float shift = max(1.0, floor(row * 0.08 + 0.5));
        vec4 markBack;
        vec4 mk = markAt(m, markBack);
        float shadow = markAt(m - shift, markBack).a * (1.0 - mk.a);
        vec3 ink = mk.a > 0.0 ? mk.rgb / mk.a * OSD_BRIGHTNESS : vec3(0.0);

        float since = iTime - iTimeFocus;
        // iTimeFocus is when focus last changed, gained or lost
        bool fresh = since >= 0.0 && since < OSD_SECONDS;
        int text = !fresh ? -1 : (iFocus != 0 ? 0 : (OSD_PAUSE ? 1 : -1));
        if (text >= 0) {
            float block = max(2.0, floor(row * 0.28 + 0.5));
            vec2 origin = vec2(1.6, 1.6) * row;
            float lit = osdBlock(ivec2(floor((q - origin) / block)), text);
            float drop = osdBlock(ivec2(floor((q - origin - block * 0.5) / block)), text) * (1.0 - lit);
            ink = mix(ink, OSD_COLOR, lit);
            mk.a = max(mk.a, lit);
            shadow = max(shadow * (1.0 - lit), drop);
        }
        color = mix(color * (1.0 - OSD_SHADOW * shadow), ink, mk.a);
        alpha = max(alpha, max(mk.a, OSD_SHADOW * shadow));
    }

    // put the muting layer under it (premultiplied "over")
    fragColor = vec4(clamp(color + BG_UNDERLAY.rgb * BG_UNDERLAY.a * (1.0 - alpha), 0.0, 1.0),
                     alpha + BG_UNDERLAY.a * (1.0 - alpha));
}
