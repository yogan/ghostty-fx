// Demo Rotozoom: a part of Demo, built into demo.glsl by tools/demo-combine.py.
// It still runs alone (PART in demo.glsl is the way to hold one part).
// Marked text: what the apps mark glows or stands out (see "Marked text"
// below); ACCENTS false leaves it out, as when running light.
// A rotozoomer (own shader) in the Amiga tradition: a sheet of jade and
// brass Art Deco tiles rotates, glides, and zooms into its enamel inlays.
// A wave of tiles turning over like cards passes through five motifs, each
// in its own two colors, alternating like a checkerboard: a jade and teal
// flower, lapis and violet stepped diamonds, a terracotta and black Greek key,
// a slate and wine Solomon's knot, chevrons, ivory on black and steel blue on navy.
// Marked text is pale jade with a gilt edge.

const int PART = 4; // this part alone (demo.glsl holds all five, PART 0, or one)
const float SHOW = 60.0; // a show, here the rotozoomer's alone (demo.glsl: all five parts')
const float TUNNEL_SCENE = 0.0; // demo.glsl: the earlier parts' showings, before this one
const float PLASMA_SCENE = 0.0;
const float GLENZ_SCENE = 0.0;
const float LOOP = 600.0; // the wrapped clock: every rate below runs a whole number of times in it
const float TAU = 6.2831853;

// ---------- The scene ----------
const bool ROTO_SHEEN = true; // a diagonal light passing over the enamel
const int ROTO_MOTIFS = 5; // flower, stepped diamond, Greek key, Solomon's knot, chevrons; each in its own colors
const float ROTO_FLIP = 3.0; // seconds the wave of turning tiles takes to cross
const float ROTO_FLIP_SPREAD = 0.65; // of that, the wave's spread (the rest: one tile turning)
const float ROTO_KNOT_ZOOM = 2.6; // the closest zoom while the knot shows (else 1.35): its round ribbons step less on the chunky pixels

const float ROTOZOOM_SCENE = 60.0; // seconds of the rotozoomer's showing in Demo, and its loop alone

// Seconds into the showing (from before its start during the wipe into it).
float rotoClock() {
    float seq = PART == 0 ? mod(iTime, SHOW) - TUNNEL_SCENE - PLASMA_SCENE - GLENZ_SCENE
                          : mod(iTime, ROTOZOOM_SCENE);
    return clamp(seq, 0.0, ROTOZOOM_SCENE - 0.001);
}

// The motif on screen (a), the next (b), and how far the wave into it has
// come (f), over each share's last ROTO_FLIP seconds; in the show the last
// holds to the wipe, alone it turns back into the first.
void rotoStep(out int a, out int b, out float f) {
    float share = ROTOZOOM_SCENE / float(ROTO_MOTIFS);
    float at = rotoClock() / share;
    a = int(at);
    b = (a + 1) % ROTO_MOTIFS;
    f = clamp((fract(at) - 1.0 + ROTO_FLIP / share) * share / ROTO_FLIP, 0.0, 1.0);
    if (PART == 0 && b == 0) f = 0.0;
}

// How far the closest zoom holds back for the knot (motif 3): from a little
// before the wave into it until the wave out of it has passed.
float rotoKnotHold() {
    float share = ROTOZOOM_SCENE / float(ROTO_MOTIFS);
    float c = rotoClock();
    return smoothstep(3.0 * share - ROTO_FLIP - 2.0, 3.0 * share - ROTO_FLIP, c)
         * (1.0 - smoothstep(4.0 * share, 4.0 * share + 2.0, c));
}

float rotoLine(float d, float aa) {
    return 1.0 - smoothstep(0.004, 0.014 + aa, abs(d));
}

// Each motif's colors: a tile's two tones (alternating), its inlay's two, the metal.
const vec3 ROTO_THEMES[25] = vec3[](
    // jade and teal, brass
    vec3(0.028, 0.141, 0.094), vec3(0.026, 0.100, 0.119), vec3(0.10, 0.36, 0.24), vec3(0.086, 0.27, 0.32), vec3(0.52, 0.37, 0.17),
    // lapis and violet, gold
    vec3(0.020, 0.050, 0.150), vec3(0.062, 0.030, 0.120), vec3(0.10, 0.20, 0.48), vec3(0.27, 0.12, 0.42), vec3(0.58, 0.44, 0.16),
    // terracotta and black, as on Greek pottery, gold
    vec3(0.150, 0.060, 0.028), vec3(0.030, 0.022, 0.020), vec3(0.36, 0.27, 0.13), vec3(0.50, 0.19, 0.07), vec3(0.60, 0.45, 0.18),
    // slate and wine, dusty blue and rose, pewter
    vec3(0.042, 0.052, 0.068), vec3(0.075, 0.032, 0.045), vec3(0.17, 0.22, 0.30), vec3(0.32, 0.16, 0.20), vec3(0.44, 0.44, 0.47),
    // ivory on black, steel blue on navy, gold
    vec3(0.030, 0.026, 0.024), vec3(0.016, 0.026, 0.062), vec3(0.34, 0.29, 0.20), vec3(0.17, 0.25, 0.40), vec3(0.62, 0.48, 0.20)
);

// The Greek key's turns, after its start in the lower left corner: runs
// 0.12 apart, shortening by one step every second run.
const vec2 ROTO_KEY[13] = vec2[](
    vec2(0.36, -0.36), vec2(0.36, 0.36), vec2(-0.36, 0.36), vec2(-0.36, -0.24), vec2(0.24, -0.24),
    vec2(0.24, 0.24), vec2(-0.24, 0.24), vec2(-0.24, -0.12), vec2(0.12, -0.12), vec2(0.12, 0.12),
    vec2(-0.12, 0.12), vec2(-0.12, 0.0), vec2(0.0, 0.0)
);

// One tile's face: motif m, f from its middle (-0.5..0.5), which of the two tones.
vec3 rotoTile(int m, vec2 f, float aa, float alternate, out float rail) {
    vec3 tile = mix(ROTO_THEMES[m * 5], ROTO_THEMES[m * 5 + 1], alternate);
    vec3 green = mix(ROTO_THEMES[m * 5 + 2], ROTO_THEMES[m * 5 + 3], alternate);
    vec3 brass = ROTO_THEMES[m * 5 + 4];
    vec2 a = abs(f);
    float panel = max(a.x, a.y);
    float diamond = a.x + a.y;
    float octagon = max(0.83 * diamond, 1.18 * panel);
    // the face, flat up to an even gap on all four sides, in a metal frame
    float face = 1.0 - smoothstep(0.482 - aa, 0.484 + aa, panel);
    vec3 color = mix(vec3(0.010, 0.030, 0.032), tile + green * 0.22, face);
    rail = rotoLine(panel - 0.455, aa);
    float corner = 1.0 - smoothstep(0.038 - aa, 0.044 + aa, abs(a.x - 0.375) + abs(a.y - 0.375));
    float fill = 0.0, gilt = 0.0;
    if (m == 0) {
        // four lenses at the heart of an octagonal cartouche, small corner inlays
        rail = max(rail, rotoLine(octagon - 0.36, aa));
        float petal = length(vec2(panel - 0.128, min(a.x, a.y) * 1.37));
        fill = (1.0 - smoothstep(0.100 - aa, 0.100 + aa, petal)) + 0.18 * min(a.x, a.y);
        gilt = 0.26 * rotoLine(petal - 0.10, aa)
             + 0.62 * (1.0 - smoothstep(0.031 - aa, 0.039 + aa, diamond))
             + 0.36 * corner;
    } else if (m == 1) {
        // stepped diamonds, banded out from a gilt core
        float band = floor(diamond / 0.09);
        fill = diamond < 0.45 ? mod(band, 2.0) * 0.85 : 0.0;
        for (int i = 1; i <= 5; i++) rail = max(rail, 0.6 * rotoLine(diamond - 0.09 * float(i), aa));
        gilt = 0.62 * (1.0 - smoothstep(0.05 - aa, 0.05 + aa, diamond))
             + 0.36 * (1.0 - smoothstep(0.03 - aa, 0.036 + aa, max(abs(a.x - 0.40), abs(a.y - 0.40))));
    } else if (m == 2) {
        // a Greek key: one band winding in square turns from a corner to the
        // middle, band and gaps all 0.06 wide
        float key = 1.0;
        vec2 from = vec2(-0.36, -0.36);
        for (int i = 0; i < 13; i++) {
            vec2 to = ROTO_KEY[i];
            vec2 mid = 0.5 * (from + to), size = 0.5 * abs(to - from);
            vec2 d = abs(f - mid) - size;
            key = min(key, max(d.x, d.y));
            from = to;
        }
        fill = (1.0 - smoothstep(0.03 - aa, 0.03 + aa, key)) * 0.9;
    } else if (m == 3) {
        // a Solomon's knot, after Roman mosaics: a lying and a standing loop
        // linked, over and under in turn where they cross
        float dh = length(vec2(max(a.x - 0.19, 0.0), a.y)) - 0.12;
        float dv = length(vec2(a.x, max(a.y - 0.19, 0.0))) - 0.12;
        bool lyingOver = f.x * f.y > 0.0;
        float over = abs(lyingOver ? dh : dv) - 0.04;
        float under = abs(lyingOver ? dv : dh) - 0.04;
        bool onTop = over < aa;
        float band = onTop ? over : under;
        bool lying = onTop == lyingOver;
        float inside = 1.0 - smoothstep(-aa, aa, band);
        // the loop beneath darkens where the other crosses it
        float shade = onTop ? 1.0 : 0.45 + 0.55 * smoothstep(0.0, 0.03, over);
        fill = inside * shade * (lying ? 0.75 : 0.5);
        rail = max(rail, 0.5 * rotoLine(band, aa));
        gilt = inside * shade * (0.3 * (1.0 - smoothstep(0.006, 0.012 + aa, abs(lying ? dh : dv))) + (lying ? 0.0 : 0.12))
             + 0.62 * (1.0 - smoothstep(0.035 - aa, 0.035 + aa, panel));
    } else {
        // nested chevrons, running on as a zigzag across the tiles
        float v = f.y + 0.9 * a.x;
        float inner = step(panel, 0.43);
        fill = inner * mod(floor(v / 0.17 + 0.5), 2.0) * 0.85;
        rail = max(rail, 0.6 * inner * rotoLine((fract(v / 0.17 + 1.0) - 0.5) * 0.17, aa));
        gilt = 0.55 * inner * (1.0 - smoothstep(0.022 - aa, 0.022 + aa, abs(v)))
             // the next chevron toward the tip: a fine gilt line inside each edge
             + 0.45 * inner * (1.0 - smoothstep(0.006, 0.012 + aa, abs(abs(v - 0.17) - 0.055)));
    }
    color += green * 0.54 * min(fill, 1.0);
    color += brass * min(gilt, 1.0);
    return mix(color, brass * 0.47, rail);
}

vec3 sceneRotozoom(vec2 cp, vec2 res, float T, float chunk) {
    vec2 p = (cp - 0.5 * res) / res.y;
    float phase = TAU * T / LOOP;
    float turn = 12.0 * phase + 0.72 * sin(29.0 * phase);
    float nearest = mix(1.35, ROTO_KNOT_ZOOM, rotoKnotHold());
    float zoom = nearest + (5.65 - nearest) * (0.5 + 0.5 * cos(28.0 * phase - 0.7));
    mat2 spin = mat2(cos(turn), sin(turn), -sin(turn), cos(turn));
    vec2 glide = vec2(0.16 * T + 0.42 * sin(37.0 * phase), -0.12 * T + 0.4 * cos(46.0 * phase));
    vec2 q = spin * p * zoom + glide;
    vec2 id = floor(q);
    vec2 f = fract(q) - 0.5;
    float aa = max(0.005, 0.72 * zoom * chunk / res.y);
    float alternate = mod(id.x + id.y, 2.0);

    int ma, mb;
    float wave;
    rotoStep(ma, mb, wave);
    int m = ma;
    float edge = 1.0, lit = 0.0;
    if (wave > 0.0) {
        // where the tile's middle is on screen, and when the wave reaches it:
        // out from the middle, or across on a slant, in turns
        vec2 at = (id + 0.5 - glide) * spin / zoom;
        float aspect = res.x / res.y;
        float reach = ma % 2 == 0
            ? length(at) / (0.5 * length(vec2(aspect, 1.0)))
            : 0.5 + dot(at, vec2(0.86, -0.5)) / (0.86 * aspect + 0.5);
        float t = clamp((wave - ROTO_FLIP_SPREAD * clamp(reach, 0.0, 1.0)) / (1.0 - ROTO_FLIP_SPREAD), 0.0, 1.0);
        float angle = 3.14159265 * smoothstep(0.0, 1.0, t);
        edge = abs(cos(angle));
        lit = sin(angle);
        if (t >= 0.5) m = mb;
        // turning about the tile's own axis, one way then the other; its near
        // half a little larger, as if in perspective
        bool across = (ma / 2) % 2 == 1;
        float u = across ? f.y : f.x;
        float near = 1.0 + 0.35 * lit * u * (t < 0.5 ? 1.0 : -1.0);
        u /= max(edge, 1e-3);
        float v = (across ? f.x : f.y) / near;
        f = across ? vec2(v, u) : vec2(u, v);
        aa /= max(edge, 0.25);
        if (max(abs(f.x), abs(f.y)) > 0.5) {
            // past the turning tile: the dark beneath it
            return vec3(0.006, 0.016, 0.018) * (1.0 - 0.25 * smoothstep(0.55, 1.36, length(p)));
        }
    }
    float rail;
    vec3 color = rotoTile(m, f, aa, alternate, rail);
    // a turning tile: darker edge-on, a glint of brass as it passes
    color *= 0.45 + 0.55 * edge;
    color += vec3(0.10, 0.08, 0.04) * pow(lit, 6.0);
    if (ROTO_SHEEN) {
        float gloss = 0.5 + 0.5 * sin(6.4 * p.x - 4.9 * p.y + 48.0 * phase);
        color *= 0.77 + 0.28 * gloss * gloss;
        color += vec3(0.044, 0.058, 0.039) * gloss * (0.55 * rail + 0.45);
    }
    return color * (1.0 - 0.25 * smoothstep(0.55, 1.36, length(p)));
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
    float h = letterHeight(p);
    float shine = smoothstep(0.89, 1.0, 0.5 + 0.5 * sin(p.x * 0.023 - TAU * 100.0 * T / LOOP));
    vec3 jade = mix(vec3(0.91, 1.0, 0.87), vec3(0.52, 0.88, 0.68), h);
    return mix(jade, vec3(1.0, 0.94, 0.70), 0.61 * shine);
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
    vec3 fx = sceneRotozoom((cell + 0.5) * chunk, res, T, chunk);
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
