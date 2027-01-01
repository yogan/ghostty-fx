// ghostty-fx: VHS
// ghostty-fx-font: VT323 FX; 2x 23 pt; 1x 32 pt; styles Regular, Bold; file fonts/VT323FX.ttf
// ghostty-fx-theme: themes/vhs
// ghostty-fx-accent: pink
// ghostty-fx-config: font-feature = -liga
// ghostty-fx-config: adjust-cell-height = 12%
// ghostty-fx-cursor: cursor/glitch.glsl
// ghostty-fx-variants: Plain: ACCENTS=false, lighter
// Power (GPU over effects off; M5 Pro, December 2026; code 4f85630b; see fx/README.md, Battery cost):
// external 0.32 W, Plain 0.12 W; built-in 1.61 W, Plain 0.58 W.
// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):
// external 0.40 W, Plain 0.14 W; built-in 1.89 W, Plain 0.36 W.
// Marked text: what the apps mark glows or stands out (see "Marked text"
// below); ACCENTS false leaves it out (its Plain variant). Marked text is the VCR's on-screen display: drawn after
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
// Text the apps mark (tmux, fish, nvim, Claude's statusline) comes in a color
// of its own (themes/vhs), nvim's functions in their scheme's, moved a few steps
// in blue, which looks the same: see "Marked text" in fx/README.md.
// tools/shader.py check keeps MARKERS in step
// with the hex in their comments. ACCENTS false leaves all of it out.
// Here marked letters are told by their stems and the pixels beside them:
// a marker's own color there or a pixel to a side, five reads where telling
// their soft edges takes a dozen and a fit to every theme color.
const bool ACCENTS = true;
const int MARKER_COUNT = 2;
const vec3 MARKERS[MARKER_COUNT] = vec3[](
    vec3(78.80, 158.68, 162.57), // #24a1a4 = teal #24a1ad: marked in the theme
    vec3(78.80, 158.68, 179.22)  // #24a1b6 = teal #24a1ad: functions in nvim
);
// One pixel of the screen, unfiltered, as Ghostty drew it (premultiplied).
vec4 markTexel(vec2 p) {
    ivec2 size = ivec2(iResolution.xy) - 1;
    return texelFetch(iChannel0, clamp(ivec2(floor(p)), ivec2(0), size), 0);
}

// Off the line from the background to a marker, at most (in 0..1): rounding
// leaves under one step of 255; a theme color's few steps of blue, at half
// coverage, still over two.
const float MARK_OFF_LINE = 1.8 / 255.0;

// The colors the markers imitate, in the same order.
const vec3 MIMICS[MARKER_COUNT] = vec3[](
    vec3(78.80, 158.68, 170.88), // #24a1ad teal
    vec3(78.80, 158.68, 170.88)  // #24a1ad teal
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
// which tells the marker.
bool isMarker(vec4 P, inout int which) {
    vec3 bg = iBackgroundColor;
    vec3 d = P.rgb + bg * (1.0 - P.a) - bg; // as shown, from the background
    if (dot(d, d) < 0.0025) return false; // the background: most pixels
    for (int i = 0; i < MARKER_COUNT; i++) {
        vec3 e = MARKERS[i] / 255.0 - bg;
        float a = dot(d, e) / dot(e, e);
        if (a >= 0.5 && a <= 1.02 && length(d - a * e) < MARK_OFF_LINE) { which = i; return true; }
    }
    return false;
}

// Whether p (in pixels) is on marked text or beside it: a marker's own color
// there or one pixel to a side. The panel is looked up once, for the first
// such pixel; once for each cost a tenth more GPU time, and marked and
// ordinary letters don't touch.
bool nearMarker(vec2 p) {
    int i = -1;
    vec2 at = p;
    if (!isMarker(markTexel(at), i)) {
        at = p + vec2(1.0, 0.0);
        if (!isMarker(markTexel(at), i)) {
            at = p - vec2(1.0, 0.0);
            if (!isMarker(markTexel(at), i)) {
                at = p + vec2(0.0, 1.0);
                if (!isMarker(markTexel(at), i)) {
                    at = p - vec2(0.0, 1.0);
                    if (!isMarker(markTexel(at), i)) return false;
                }
            }
        }
    }
    return !isMimic(shownAt(at), i, at);
}

// ---------- end of marked text ----------

// Screen pixels per point: 1 on a 1x monitor, 2 on Retina, so that sizes in
// pixels (given for 1x) look the same on both. Ghostty does not say; the
// cursor does, keeping the font's height (1.32 em; an underline's from its
// width, 0.6 em), against a reference between the sizes Ghostty's windows get
// on each display: 29 pixels on a monitor at 22 pt, 45 on Retina at 17 pt (see
// Font size per display in fx/README.md). Rounded, so a few steps larger or
// smaller change nothing; 2 while the cursor gives no size.
const vec2 FONT_EM = vec2(0.4, 1.0); // a letter's width and line height, in em
const float CURSOR_HEIGHT_1X = 26.4;
float pixelScale() {
    // by the rectangle's shape: wider than tall is an underline (the style
    // switches before the rectangle does, as on nvim's r)
    float h = iCurrentCursor.z > iCurrentCursor.w ? iCurrentCursor.z * FONT_EM.y / FONT_EM.x : iCurrentCursor.w;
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
    if (ACCENTS) {
        // marked text follows the picture when the frame jumps (it is in the
        // picture), but not the tape's wobble; "PLAY ▶" stays where it is
        vec2 q = tube * iResolution.xy;
        vec2 m = fract(tube + vec2(0.0, jump_offset)) * iResolution.xy;
        float height = iCurrentCursor.z > iCurrentCursor.w ? iCurrentCursor.z * FONT_EM.y / FONT_EM.x : iCurrentCursor.w;
        float row = height > 0.0 ? height : 24.0;
        float shift = max(1.0, floor(row * 0.08 + 0.5));
        // on and beside the letters, the pixels as Ghostty drew them, edges
        // and all, sharp over the tape; their shadow where such a pixel is
        // up and to the left
        vec4 mk = vec4(0.0);
        if (nearMarker(m)) {
            vec4 P = markTexel(m);
            mk = vec4(P.rgb / max(P.a, 1e-3), P.a); // over the tape, glass and all
        }
        float shadow = (nearMarker(m - shift) ? 1.0 : 0.0) * (1.0 - mk.a);
        vec3 ink = mk.rgb * OSD_BRIGHTNESS;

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
