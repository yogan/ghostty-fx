// Demo Plasma: a part of Demo, built into demo.glsl by tools/demo-combine.py.
// It still runs alone (PART in demo.glsl is the way to hold one part).
// Marked text: what the apps mark glows or stands out (see "Marked text"
// below); ACCENTS false leaves it out, as when running light.
// An oldschool palette plasma (own shader): folds of deep blue and garnet
// lift into iridescent silk, with slim contours passing through the crests.
// Its 90 s showing passes through six color themes, 15 s each, blending into
// the next: silk, aurora, magma, arctic, acid, royal. Marked text takes the
// bright colors along the edge of each.

const int PART = 2; // this part alone (demo.glsl holds all five, PART 0, or one)
const float SHOW = 90.0; // a show, here the plasma's alone (demo.glsl: all five parts')
const float TUNNEL_SCENE = 0.0; // demo.glsl: the tunnel's showing, before this one
const float LOOP = 600.0; // the wrapped clock: every rate below runs a whole number of times in it
const float TAU = 6.2831853;

// ---------- The scene ----------
const bool PLASMA_FOLDS = true; // finer waves folding through the silk
const bool PLASMA_RIBS = true; // glints along its crests

const float PLASMA_SCENE = 90.0; // seconds of the plasma's showing in Demo, and its loop alone
// Themes, each 7 colors: shade (cold, warm), silk (warm, cold), ember (two,
// shifting), the crests' cold. Each holds an equal share of the showing and
// blends into the next over the last PLASMA_THEME_BLEND seconds of it; in
// the show the last holds to the wipe, alone it blends back into the first.
const int PLASMA_THEME_COUNT = 6;
const float PLASMA_THEME_BLEND = 3.0;
const vec3 PLASMA_THEMES[42] = vec3[](
    // 1 silk: deep blue and garnet, teal and coral
    vec3(0.073, 0.021, 0.071), vec3(0.026, 0.046, 0.134),
    vec3(0.56, 0.11, 0.25), vec3(0.11, 0.40, 0.54),
    vec3(0.80, 0.36, 0.32), vec3(0.77, 0.55, 0.25), vec3(0.32, 0.69, 0.65),
    // 2 aurora: emerald and violet, mint and lilac
    vec3(0.012, 0.050, 0.040), vec3(0.040, 0.024, 0.110),
    vec3(0.06, 0.44, 0.30), vec3(0.36, 0.15, 0.58),
    vec3(0.55, 0.88, 0.62), vec3(0.78, 0.58, 0.96), vec3(0.36, 0.82, 0.88),
    // 3 magma: orange and magenta, gold and hot pink
    vec3(0.080, 0.016, 0.020), vec3(0.060, 0.012, 0.070),
    vec3(0.66, 0.22, 0.05), vec3(0.52, 0.07, 0.38),
    vec3(0.96, 0.72, 0.26), vec3(0.96, 0.40, 0.56), vec3(0.98, 0.58, 0.24),
    // 4 arctic: steel blue and pale cyan, ice and silver
    vec3(0.016, 0.030, 0.070), vec3(0.040, 0.052, 0.080),
    vec3(0.08, 0.22, 0.62), vec3(0.12, 0.52, 0.70),
    vec3(0.76, 0.88, 0.98), vec3(0.72, 0.74, 0.94), vec3(0.72, 0.92, 0.98),
    // 5 acid: lime and teal, chartreuse
    vec3(0.010, 0.045, 0.045), vec3(0.040, 0.048, 0.012),
    vec3(0.32, 0.56, 0.04), vec3(0.03, 0.44, 0.42),
    vec3(0.86, 0.96, 0.30), vec3(0.60, 0.98, 0.50), vec3(0.50, 0.95, 0.70),
    // 6 royal: bronze and deep navy, champagne gold
    vec3(0.050, 0.030, 0.012), vec3(0.016, 0.024, 0.090),
    vec3(0.54, 0.34, 0.10), vec3(0.10, 0.18, 0.50),
    vec3(0.98, 0.84, 0.52), vec3(0.90, 0.66, 0.30), vec3(0.62, 0.72, 0.96)
);

vec3 plasmaKey(int k, int a, int b, float f) {
    return mix(PLASMA_THEMES[a * 7 + k], PLASMA_THEMES[b * 7 + k], f);
}

// The theme on screen (a), the next (b) and how far the blend into it is (f),
// by the showing's clock (from before its start during the wipe into it).
void plasmaTheme(out int a, out int b, out float f) {
    float seq = PART == 0 ? mod(iTime, SHOW) - TUNNEL_SCENE : mod(iTime, PLASMA_SCENE);
    float share = PLASMA_SCENE / float(PLASMA_THEME_COUNT);
    float at = clamp(seq, 0.0, PLASMA_SCENE - 0.001) / share;
    a = int(at);
    b = (a + 1) % PLASMA_THEME_COUNT;
    f = smoothstep(1.0 - PLASMA_THEME_BLEND / share, 1.0, fract(at));
    if (PART == 0 && b == 0) f = 0.0;
}

vec3 scenePlasma(vec2 cp, vec2 res, float T, float chunk) {
    vec2 p = (cp - 0.5 * res) / res.y;
    float phase = TAU * T / LOOP;
    float slow = 18.0 * phase;
    vec2 drift = 0.2 * vec2(sin(slow), cos(22.0 * phase));
    float orbit = length(p + drift + vec2(0.42, -0.07));
    float opposing = length(p - drift - vec2(0.48, 0.22));
    float fold = 0.72 * sin(p.x * 4.3 + 2.5 * p.y + 38.0 * phase)
               + 0.59 * sin(7.0 * p.y - 32.0 * phase);
    float field = fold + sin(9.5 * orbit - 63.0 * phase)
                + 0.64 * sin(12.0 * opposing + 51.0 * phase);
    if (PLASMA_FOLDS) field += 0.33 * sin(9.0 * p.x - 8.5 * p.y + 1.32 * fold + 86.0 * phase);

    float heat = 0.5 + 0.5 * sin(field * 1.43 + 0.8 * sin(27.0 * phase));
    float cold = 0.5 + 0.5 * sin(4.2 * p.x - 2.0 * p.y + field + slow);
    float lightShift = 0.5 + 0.5 * sin(40.0 * phase - 3.4 * p.x + 2.5 * p.y);
    int ta, tb;
    float tf;
    plasmaTheme(ta, tb, tf);
    vec3 shade = mix(plasmaKey(0, ta, tb, tf), plasmaKey(1, ta, tb, tf), cold);
    vec3 silk = mix(plasmaKey(2, ta, tb, tf), plasmaKey(3, ta, tb, tf), cold);
    vec3 ember = mix(plasmaKey(4, ta, tb, tf), plasmaKey(5, ta, tb, tf), lightShift);
    vec3 ridge = mix(ember, plasmaKey(6, ta, tb, tf), cold);
    vec3 color = mix(shade, silk, 0.65 * heat * heat);
    color = mix(color, ridge, 0.38 * smoothstep(0.82, 1.0, heat));
    if (PLASMA_RIBS) {
        float contour = abs(fract(field * 0.65 + 0.3) - 0.5);
        float aa = min(0.10, 15.0 * chunk / res.y);
        float light = (1.0 - smoothstep(0.014, 0.021 + aa, contour)) * heat * heat;
        float echo = 1.0 - smoothstep(0.003, 0.027 + 0.5 * aa, abs(contour - 0.088));
        color += (ridge - shade) * (0.23 * light + echo * heat * 0.055);
    }
    return color * (1.0 - 0.35 * smoothstep(0.34, 1.34, length(p)));
}

// ---------- The demo's frame ----------
// Text the apps mark (tmux, fish, nvim, Claude's statusline) comes in a
// color of its own (themes/demo), nvim's functions in their scheme's, moved a few
// steps in blue, which looks the same: see "Marked text" in fx/README.md. tools/shader.py check keeps MARKERS in step
// with the hex in their comments. ACCENTS false leaves all of it out.
// Match the color line from the background to a marker, then use adjacent
// stems to recover the coverage at softer edges.
const bool ACCENTS = true;
const int MARKER_COUNT = 2;
const vec3 MARKERS[MARKER_COUNT] = vec3[](
    vec3(240.63, 191.45, 84.24), // #fabd38 = yellow #fabd2f: marked in the theme
    vec3(184.54, 186.90, 74.83)  // #b8bb2f = green #b8bb26: functions in nvim
);
// One pixel of the opaque screen from bobs. Alpha holds the line mask.
vec4 markTexel(vec2 p) {
    ivec2 size = ivec2(iResolution.xy) - 1;
    return texelFetch(iChannel0, clamp(ivec2(floor(p)), ivec2(0), size), 0);
}

// Off the line from the background to a marker, at most (in 0..1): rounding
// leaves under one step of 255; a theme color's few steps of blue, at half
// coverage, still over two.
const float MARK_OFF_LINE = 1.8 / 255.0;

// The theme colors the markers imitate, in the same order (as in cursor/power.glsl).
const vec3 MIMICS[MARKER_COUNT] = vec3[](
    vec3(240.63, 191.45, 79.43), // #fabd2f yellow
    vec3(184.54, 186.90, 70.32)  // #b8bb26 green
);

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
        vec3 c = markTexel(at + side * vec2(k < 2 ? 5.0 : 10.0, 1.0)).rgb;
        if (dot(c, vec3(1.0)) < dot(panel, vec3(1.0))) panel = c;
    }
    vec3 q = p - panel;
    return offLine(q, MIMICS[i] / 255.0 - panel) < offLine(q, MARKERS[i] / 255.0 - panel);
}

// Whether a pixel is a marker's color blended with the background: on the line
// between them, at least half covered (so rounding can't hide the few steps of
// blue that tell a marker from its theme color). A letter's stems and its soft
// edges, also on thin strokes, which have no pixel of the marker's own color.
float markerCoverage(vec4 P, vec2 at) {
    vec3 bg = iBackgroundColor;
    vec3 d = P.rgb - bg;
    if (dot(d, d) < 0.0025) return 0.0;
    for (int i = 0; i < MARKER_COUNT; i++) {
        vec3 e = MARKERS[i] / 255.0 - bg;
        float a = dot(d, e) / max(dot(e, e), 1e-5);
        if (a >= 0.5 && a <= 1.02 && length(d - a * e) < MARK_OFF_LINE) return isMimic(P.rgb, i, at) ? 0.0 : min(a, 1.0);
    }
    return 0.0;
}

// ---------- end of marked text ----------

// Screen pixels per point: 1 on a 1x monitor, 2 on Retina, so that sizes in
// pixels (given for 1x) look the same on both. Ghostty does not say; the
// cursor does, keeping the font's height (1.32 em; an underline's from its
// width, 0.6 em), against a reference between the sizes Ghostty's windows get
// on each display: 29 pixels on a monitor at 22 pt, 45 on Retina at 17 pt (see
// Font size per display in fx/README.md). Rounded, so a few steps larger or
// smaller change nothing; 2 while the cursor gives no size.
const vec2 FONT_EM = vec2(0.6364, 1.273); // a letter's width and line height, in em
const float CURSOR_HEIGHT_1X = 17.5 * FONT_EM.y;
float pixelScale() {
    // by the rectangle's shape: wider than tall is an underline (the style
    // switches before the rectangle does, as on nvim's r)
    float h = iCurrentCursor.z > iCurrentCursor.w ? iCurrentCursor.z * FONT_EM.y / FONT_EM.x : iCurrentCursor.w;
    if (h < 8.0 || h > 300.0) return 2.0;
    return max(1.0, floor(h / CURSOR_HEIGHT_1X + 0.5));
}

// ---------- The demo's frame (the same in every Demo preset) ----------
const float DEMO_PIXEL = 2.0; // a chunky pixel, in pixels of a 1x screen
const float SCANLINE = 0.12; // a faint dark line under each chunky pixel
const float CELL_HEIGHT = 1.05; // adjust-cell-height in demo.glsl's header

float lum(vec3 c) {
    return dot(c, vec3(0.229, 0.692, 0.079));
}

bool darkTheme() {
    return lum(iBackgroundColor) < 0.5;
}

// Ink on either theme, in screen color units. Darker app panels on dark
// themes can still carry a quiet version of the scene.
float inkOf(vec3 c) {
    vec3 bg = iBackgroundColor;
    vec3 diff = darkTheme() ? c - bg : bg - c;
    return max(0.0, max(diff.r, max(diff.g, diff.b)));
}

// Where a pixel is in a row's letters: 0 at the top of capitals, 1 at the
// baseline, roughly. Used only for the colors of marked letters.
float letterHeight(vec2 fragCoord) {
    bool under = iCurrentCursor.z > iCurrentCursor.w; // by shape, not style
    float h = under ? iCurrentCursor.z * FONT_EM.y / FONT_EM.x : iCurrentCursor.w;
    if (h < 8.0 || h > 300.0) h = 40.0;
    float row = floor(h * CELL_HEIGHT + 0.5);
    float bottom = under ? iCurrentCursor.y : iCurrentCursor.y - 0.5 * (h - row);
    return clamp((fract((fragCoord.y - bottom) / row) - 0.24) / 0.52, 0.0, 1.0);
}

// Marked coverage at q: 1 on a marker's own color; on text beside one, how
// far the pixel is from the background against the marker; else 0.
const vec2 BESIDE[4] = vec2[](vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0));
float markCover(vec2 q, vec4 P, float ink) {
    if (ink < 0.054) return 0.0;
    float own = markerCoverage(P, q);
    if (own > 0.0) return own;
    // Full strokes that aren't markers stay their native color, even when
    // they touch a marked glyph. The neighbour pass is for the blends only.
    if (ink > 0.59) return 0.0;
    for (int i = 0; i < 4; i++) {
        vec4 n = markTexel(q + BESIDE[i]);
        float k = markerCoverage(n, q + BESIDE[i]);
        if (k > 0.0) return min(k * ink / max(inkOf(n.rgb), 0.1), 1.0);
    }
    return 0.0;
}

// Finish the cursor pass's blur vertically. The horizontal spread fills the
// spacing between letters; the soft falloff leaves the scene to show between lines.
float linePlate(vec2 p, float ps) {
    vec2 uv = p / iResolution.xy;
    vec2 dy = vec2(0.0, 1.7 * ps / iResolution.y);
    float sum = 0.0;
    for (int i = -4; i <= 4; i++) {
        sum += texture(iChannel0, uv + float(i) * dy).a * (1.0 - abs(float(i)) / 5.0);
    }
    return sum / 5.0;
}

// Light a scene adds past the cap below, for a highlight that must outshine
// the rest of it (the glenz's glare); calmed under text as the scene is.
// No other part adds any.
vec3 demoGlare = vec3(0.0);
void demoAddGlare(vec3 light) {
    demoGlare += light;
}

// Cap the scene's luma and peaks. All background pixels in a line share the
// same smooth envelope; the ink itself never enters the local shading math.
vec3 demoFrame(vec2 p, float ps, vec3 fx, vec3 col, float ink) {
    vec3 base = vec3(0.023, 0.025, 0.038);
    float peak = max(fx.r, max(fx.g, fx.b));
    fx *= min(1.0, min(0.48 / max(peak, 0.001), 0.30 / max(lum(fx), 0.001)));
    float preserve = smoothstep(0.024, 0.22, ink);
    if (preserve >= 1.0) return col;
    float density = peak > 0.022 ? linePlate(p, ps) : 0.0;
    float calm = 1.0 / (1.0 + 22.0 * density + 70.0 * density * density);
    vec3 panel = clamp((col - iBackgroundColor) * 0.24, -0.017, 0.022);
    vec3 back = darkTheme() ? mix(vec3(0.044, 0.047, 0.065), base + fx, calm) + panel + demoGlare * calm
                            : col * (0.98 - 0.13 * calm) + fx * (0.16 * calm);
    return mix(back, col, preserve);
}

// The cursor pass already drew the copper and the letter under a block.
// That dark letter must not be mistaken for a hole in the background.
bool inDemoCursor(vec2 p) {
    vec4 c = iCurrentCursor;
    return iCursorVisible != 0 && all(greaterThanEqual(p, c.xy - vec2(0.0, c.w)))
        && all(lessThan(p, c.xy + vec2(c.z, 0.0)));
}

// ---------- This part's marked text ----------
// Each theme's: two edge colors a wave runs between, and the tops' light.
const vec3 PLASMA_MARKS[18] = vec3[](
    vec3(1.0, 0.65, 0.67), vec3(1.0, 0.80, 0.61), vec3(1.0, 0.95, 0.83), // silk: coral, gold
    vec3(0.62, 1.0, 0.78), vec3(0.86, 0.72, 1.0), vec3(0.92, 1.0, 0.96), // aurora: mint, lilac
    vec3(1.0, 0.74, 0.40), vec3(1.0, 0.56, 0.70), vec3(1.0, 0.94, 0.78), // magma: gold, hot pink
    vec3(0.70, 0.90, 1.0), vec3(0.80, 0.82, 1.0), vec3(0.95, 0.98, 1.0), // arctic: ice, silver
    vec3(0.82, 1.0, 0.45), vec3(0.55, 1.0, 0.80), vec3(0.96, 1.0, 0.82), // acid: lime, mint
    vec3(1.0, 0.85, 0.52), vec3(0.94, 0.72, 0.42), vec3(1.0, 0.96, 0.84) // royal: champagne, bronze
);
vec3 plasmaMark(int k, int a, int b, float f) {
    return mix(PLASMA_MARKS[a * 3 + k], PLASMA_MARKS[b * 3 + k], f);
}

vec3 markColor(vec2 p, float T) {
    int a, b;
    float f;
    plasmaTheme(a, b, f);
    float h = letterHeight(p);
    float wave = 0.5 + 0.5 * sin(p.x / iResolution.x * 9.0 - TAU * 33.0 * T / LOOP);
    vec3 edge = mix(plasmaMark(0, a, b, f), plasmaMark(1, a, b, f), wave);
    return mix(edge, plasmaMark(2, a, b, f), 1.0 - h * h);
}

// ---------- Standalone entry point ----------
void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    vec2 res = iResolution.xy;
    float ps = pixelScale();
    float T = mod(iTime, LOOP);
    vec4 src = markTexel(fragCoord);
    vec3 col = src.rgb;
    if (inDemoCursor(fragCoord)) {
        fragColor = vec4(col, 1.0);
        return;
    }
    float ink = inkOf(col);
    float chunk = DEMO_PIXEL * ps;
    vec2 cell = floor(fragCoord / chunk);
    vec3 fx = scenePlasma((cell + 0.5) * chunk, res, T, chunk);
    fx *= 1.0 - SCANLINE * smoothstep(chunk - 1.5 * ps, chunk - 0.5 * ps, fragCoord.y - cell.y * chunk);
    vec3 outc = demoFrame(fragCoord, ps, fx, col, ink);
    if (ACCENTS) {
        float k = markCover(fragCoord, src, ink);
        if (k > 0.0) {
            vec3 mark = markColor(fragCoord, T);
            outc = mix(outc, darkTheme() ? mark : mark * 0.30, k);
        }
    }
    fragColor = vec4(clamp(outc, 0.0, 1.0), 1.0);
}
