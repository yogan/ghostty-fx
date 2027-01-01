// Demo Metaballs: a part of Demo, built into demo.glsl by tools/demo-combine.py.
// It still runs alone (PART in demo.glsl is the way to hold one part).
// Marked text: what the apps mark glows or stands out (see "Marked text"
// below); ACCENTS false leaves it out, as when running light.
// Six liquid-metal bobs (own shader) on the dark, each wandering its own
// uneven path, merging and splitting, the whole group drifting slowly
// across the screen. A signed field and its analytic gradient give each
// blob a colored rim and a bright reflection; a soft glow of their colors
// surrounds them. Its 80 s showing passes through eight themes, most of
// three metals, three of two, one of four (chrome, acid, magma, prism, ice,
// lagoon, obsidian, candy); marked text and the cursor take each theme's foils.

const int PART = 5; // this part alone (demo.glsl holds all five, PART 0, or one)
const float SHOW = 60.0; // a show, here the bobs' alone (demo.glsl: all five parts')
const float TUNNEL_SCENE = 0.0; // demo.glsl: the earlier parts' showings, before this one
const float PLASMA_SCENE = 0.0;
const float GLENZ_SCENE = 0.0;
const float ROTOZOOM_SCENE = 0.0;
const float LOOP = 600.0; // the wrapped clock: every rate below runs a whole number of times in it
const float TAU = 6.2831853;

// ---------- The scene ----------
const bool META_SATELLITES = true; // the two smallest bobs
const bool META_REFLECTION = true; // narrow foil highlights across the liquid
const float META_GLOW = 0.32; // the glow around the bobs, in their colors, for a bob of radius 0.2
const float META_HALO = 1.45; // how far a bob's glow reaches, against its radius

const float METABALLS_SCENE = 80.0; // seconds of the bobs' showing in Demo, and its loop alone

// Seconds into the showing (from before its start during the wipe into it).
float metaClock() {
    float seq = PART == 0 ? mod(iTime, SHOW) - TUNNEL_SCENE - PLASMA_SCENE - GLENZ_SCENE - ROTOZOOM_SCENE
                          : mod(iTime, METABALLS_SCENE);
    return clamp(seq, 0.0, METABALLS_SCENE - 0.001);
}

// Themes, each 8 colors: up to four metals' bodies, then their foils (rim
// and highlights). Most have three metals (the fourth repeats the third),
// some two (the third and fourth repeat the first and second), one four.
// The theme on screen, the next and the blend as in the glenz: in the show
// the last holds to the wipe, alone it blends back.
const int META_THEME_COUNT = 8;
const float META_THEME_BLEND = 3.0;
const vec3 META_THEMES[64] = vec3[](
    // chrome: blue, red, gold
    vec3(0.12, 0.29, 0.49), vec3(0.59, 0.14, 0.19), vec3(0.52, 0.38, 0.08), vec3(0.52, 0.38, 0.08),
    vec3(0.29, 0.87, 1.0), vec3(1.0, 0.51, 0.24), vec3(1.0, 0.88, 0.45), vec3(1.0, 0.88, 0.45),
    // acid: green and violet
    vec3(0.10, 0.44, 0.14), vec3(0.34, 0.13, 0.54), vec3(0.10, 0.44, 0.14), vec3(0.34, 0.13, 0.54),
    vec3(0.62, 1.0, 0.40), vec3(0.82, 0.56, 1.0), vec3(0.62, 1.0, 0.40), vec3(0.82, 0.56, 1.0),
    // magma: magenta, orange, deep violet
    vec3(0.58, 0.08, 0.38), vec3(0.64, 0.28, 0.04), vec3(0.22, 0.10, 0.52), vec3(0.22, 0.10, 0.52),
    vec3(1.0, 0.44, 0.84), vec3(1.0, 0.78, 0.30), vec3(0.58, 0.52, 1.0), vec3(0.58, 0.52, 1.0),
    // prism, the rare four: ruby, emerald, sapphire, amber
    vec3(0.58, 0.10, 0.22), vec3(0.06, 0.44, 0.24), vec3(0.10, 0.18, 0.58), vec3(0.60, 0.42, 0.06),
    vec3(1.0, 0.48, 0.56), vec3(0.46, 1.0, 0.62), vec3(0.48, 0.62, 1.0), vec3(1.0, 0.84, 0.36),
    // ice: deep blue and silver
    vec3(0.08, 0.16, 0.56), vec3(0.42, 0.45, 0.52), vec3(0.08, 0.16, 0.56), vec3(0.42, 0.45, 0.52),
    vec3(0.46, 0.62, 1.0), vec3(0.95, 0.97, 1.0), vec3(0.46, 0.62, 1.0), vec3(0.95, 0.97, 1.0),
    // lagoon: turquoise, coral, indigo
    vec3(0.02, 0.38, 0.36), vec3(0.62, 0.22, 0.14), vec3(0.12, 0.08, 0.42), vec3(0.12, 0.08, 0.42),
    vec3(0.36, 1.0, 0.88), vec3(1.0, 0.62, 0.46), vec3(0.48, 0.42, 1.0), vec3(0.48, 0.42, 1.0),
    // obsidian: black glass and gold, the glass shown by its steel rims alone
    vec3(0.06, 0.06, 0.09), vec3(0.56, 0.40, 0.06), vec3(0.06, 0.06, 0.09), vec3(0.56, 0.40, 0.06),
    vec3(0.70, 0.76, 0.90), vec3(1.0, 0.86, 0.40), vec3(0.70, 0.76, 0.90), vec3(1.0, 0.86, 0.40),
    // candy: pink, mint, lemon
    vec3(0.62, 0.20, 0.40), vec3(0.12, 0.48, 0.36), vec3(0.56, 0.50, 0.10), vec3(0.56, 0.50, 0.10),
    vec3(1.0, 0.60, 0.82), vec3(0.52, 1.0, 0.80), vec3(1.0, 0.96, 0.50), vec3(1.0, 0.96, 0.50)
);

vec3 metaThemeColor(int i) {
    float share = METABALLS_SCENE / float(META_THEME_COUNT);
    float at = metaClock() / share;
    int a = int(at);
    int b = (a + 1) % META_THEME_COUNT;
    float f = smoothstep(1.0 - META_THEME_BLEND / share, 1.0, fract(at));
    if (PART == 0 && b == 0) f = 0.0;
    return mix(META_THEMES[a * 8 + i], META_THEMES[b * 8 + i], f);
}

// Each bob's path: two sines across and two down, at their own rates (whole
// turns in LOOP, none shared, so the dance never repeats within a showing),
// bent as if the group held them by gravity: fast through the middle,
// slowing early as they climb away from the rest, turning slowly out there;
// its radius, a slow breath, and which of the four metals it is (two of
// each of the first two, so two- and three-metal themes stay balanced).
const int META_BOBS = 6;
const vec4 META_RATE[META_BOBS] = vec4[](
    vec4(14.0, 37.0, 19.0, 28.0), vec4(17.0, 32.0, 11.0, 40.0), vec4(22.0, 10.0, 26.0, 35.0),
    vec4(25.0, 43.0, 16.0, 8.0), vec4(-29.0, 20.0, 34.0, -13.0), vec4(-32.0, 18.0, 23.0, 44.0)
);
const vec4 META_PHASE[META_BOBS] = vec4[](
    vec4(0.0, 1.3, 2.1, 0.4), vec4(2.4, 0.2, 4.0, 1.7), vec4(4.1, 3.3, 0.9, 5.2),
    vec4(1.2, 5.0, 3.4, 2.6), vec4(3.3, 2.2, 5.6, 0.8), vec4(5.4, 4.4, 1.6, 3.9)
);
const vec4 META_SHAPE[META_BOBS] = vec4[]( // radius, breath rate, metal, spare
    vec4(0.30, 7.0, 0.0, 0.0), vec4(0.24, 8.0, 1.0, 0.0), vec4(0.19, 5.0, 2.0, 0.0),
    vec4(0.15, 10.0, 3.0, 0.0), vec4(0.10, 4.0, 1.0, 0.0), vec4(0.075, 6.0, 0.0, 0.0)
);

// Compact smooth fields give the surface and gradient in a single sum. A
// wider, weaker one, heavier for a larger bob, gives its glow: a bigger
// bob, or several joined, glows wider and stronger.
vec3 metaBob(vec2 p, vec2 center, float radius, out float strength, out float glow) {
    vec2 delta = p - center;
    float d2 = dot(delta, delta);
    float support = max(0.0, 1.0 - d2 / (radius * radius));
    strength = support * support;
    float halo = max(0.0, 1.0 - d2 / (META_HALO * META_HALO * radius * radius));
    glow = halo * halo * halo * radius / 0.2;
    return vec3(strength, delta * (-4.0 * support / (radius * radius)));
}

vec3 sceneMetaballs(vec2 cp, vec2 res, float T, float chunk) {
    vec2 p = (cp - 0.5 * res) / res.y;
    float phase = TAU * T / LOOP;
    float pixel = chunk / res.y;
    // the group drifts slowly about a point a little right of the middle
    vec2 center = vec2(clamp(res.x / res.y * 0.07, 0.0, 0.18)
                           + 0.10 * sin(5.0 * phase + 0.6) + 0.04 * sin(13.0 * phase + 2.0),
                       0.04 * sin(8.0 * phase + 1.1) + 0.025 * sin(18.0 * phase + 4.2));
    p -= center;

    vec3 field = vec3(0.0);
    vec4 metals = vec4(0.0); // each metal's share of the field
    vec4 glows = vec4(0.0); // and of the glow
    int count = META_SATELLITES ? META_BOBS : META_BOBS - 2;
    for (int i = 0; i < count; i++) {
        vec4 r = META_RATE[i] * phase + META_PHASE[i];
        // wide paths, so the bobs mostly keep apart and meet now and then
        vec2 at = vec2(0.40 * sin(r.x) + 0.14 * sin(r.y), 0.23 * sin(r.z) + 0.09 * cos(r.w));
        // gravity: how far out it is (0 in the middle, 1 at the rim) runs
        // through sin(r·90°), steep in the middle, flat at the rim, so a bob
        // slows long before it turns back and falls in faster
        float reach = min(length(at / vec2(0.54, 0.32)) / 1.2, 1.0);
        at *= 0.75 * sin(1.5707963 * reach) / max(reach, 0.001);
        vec4 shape = META_SHAPE[i];
        float radius = shape.x * (1.0 + 0.10 * sin(shape.y * phase + META_PHASE[i].x));
        float s, g;
        field += metaBob(p, at, radius, s, g);
        vec4 which = vec4(equal(vec4(shape.z), vec4(0.0, 1.0, 2.0, 3.0)));
        metals += s * which;
        glows += g * which;
    }
    float glow = dot(glows, vec4(1.0));
    if (glow <= 0.0) return vec3(0.0);
    mat4x3 body = mat4x3(metaThemeColor(0), metaThemeColor(1), metaThemeColor(2), metaThemeColor(3));
    vec3 halo = body * glows / glow;
    vec3 color = halo * min(glow, 2.0) * META_GLOW;
    if (field.x < 0.3) return color;
    vec4 share = metals / max(field.x, 0.001);
    vec3 tint = body * share;

    float aa = clamp(length(field.yz) * pixel * 0.68, 0.012, 0.15);
    float mask = smoothstep(0.55 - aa, 0.55 + aa, field.x);
    if (mask <= 0.0) return color;

    vec3 foil = mat4x3(metaThemeColor(4), metaThemeColor(5), metaThemeColor(6), metaThemeColor(7)) * share;
    vec3 n = normalize(vec3(-field.yz * 0.20, max(0.1, (field.x - 0.48) * 2.4)));
    float diffuse = max(0.0, dot(n, vec3(-0.44, -0.69, 0.58)));
    float rim = 1.0 - smoothstep(0.03, 0.54, n.z);
    vec3 liquid = tint * (0.25 + 0.59 * diffuse) + foil * rim * (0.12 + 0.23 * diffuse);
    if (META_REFLECTION) {
        float shine = n.y + 0.22 * n.x + 0.15 * sin(31.0 * phase + p.x * 6.4);
        float stripe = 1.0 - smoothstep(0.024, 0.16, abs(shine + 0.38));
        float specular = pow(max(0.0, dot(n, vec3(-0.35, -0.49, 0.798))), 23.0);
        liquid += foil * (0.15 * stripe + 0.31 * specular);
    }
    return mix(color, liquid, mask);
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
vec3 markColor(vec2 p, float T) {
    // the theme's foils running along the line, pale at the letters' tops
    float light = 0.5 + 0.5 * sin(p.x * 0.022 - TAU * 120.0 * T / LOOP);
    vec3 foil = light < 0.5 ? mix(metaThemeColor(4), metaThemeColor(5), 2.0 * light)
                            : mix(metaThemeColor(5), metaThemeColor(6), 2.0 * light - 1.0);
    return mix(mix(foil, vec3(1.0), 0.75), foil, letterHeight(p));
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
    vec3 fx = sceneMetaballs((cell + 0.5) * chunk, res, T, chunk);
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
