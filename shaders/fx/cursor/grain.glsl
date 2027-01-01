// ghostty-fx cursor: grain trail (Game CRT)
// On a move, a cloud of glittering signal grain sprays along the path: fine
// specks that flicker in the CRT's fringe colors and fly apart in every
// direction as they fade, where the cursor was first and where it lands last,
// so the spraying runs along the path as the cursor did. Typing only sheds a
// few specks off the old cell.
// Runs before Game CRT, which curves and tints them with the picture.

const float DURATION = 0.45; // seconds until a spot's grain has settled, typing
const float DENSITY = 0.22; // share of specks lit at the start, typing
const float JUMP_DURATION = 0.28; // the same on a jump: quicker, and sparser
const float JUMP_DENSITY = 0.15;
const float LAG = 0.14; // seconds the new cell sprays after the old one, on a jump
const float SPREAD = 0.9; // how far grain scatters off the path, in cell heights
const float SPECK_CELL = 3.0; // one speck at most per cell this wide, in points
const float SPECK_RADIUS = 1.0; // its soft dot, in points: on Retina rounder than a 1x pixel
const float FLY = 1.6; // how far the specks fly apart by the end, in their distances to the path
const float STRENGTH = 0.75;

// Screen pixels per point: 1 on a 1x monitor, 2 on Retina, so that sizes in
// pixels (given for 1x) look the same on both. Ghostty does not say; the
// cursor does, keeping the font's height (1.32 em; an underline's from its
// width, 0.6 em), against a reference between the sizes Ghostty's windows get
// on each display: 29 pixels on a monitor at 22 pt, 45 on Retina at 17 pt (see
// Font size per display in fx/README.md). Rounded, so a few steps larger or
// smaller change nothing; 2 while the cursor gives no size.
// A letter's width and line height, in em; ghostty-fx puts in the preset's font's.
const vec2 FONT_EM = vec2(0.6, 1.32);
const float CURSOR_HEIGHT_1X = 20.0 * FONT_EM.y;
float pixelScale() {
    // by the rectangle's shape: wider than tall is an underline (the style
    // switches before the rectangle does, as on nvim's r)
    float h = iCurrentCursor.z > iCurrentCursor.w ? iCurrentCursor.z * FONT_EM.y / FONT_EM.x : iCurrentCursor.w;
    if (h < 8.0 || h > 300.0) return 2.0;
    return max(1.0, floor(h / CURSOR_HEIGHT_1X + 0.5));
}

// "Hash without sine" (Dave Hoskins): stays random for large inputs, where
// fract(sin(x) * 43758.5) breaks down on the GPU.
float hash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

void drawCursor(out vec4 fragColor, in vec2 fragCoord)
{
    fragColor = texture(iChannel0, fragCoord / iResolution.xy);

    float t = iTime - iTimeCursorChange;
    if (t > max(DURATION, JUMP_DURATION + LAG)) return;

    vec4 c = iCurrentCursor;
    vec4 p = iPreviousCursor;
    if (iCursorVisible == 0 || min(c.z, c.w) <= 0.0 || min(p.z, p.w) <= 0.0 || t < 0.0) return;
    vec2 cc = c.xy + vec2(c.z, -c.w) * 0.5;
    vec2 pc = p.xy + vec2(p.z, -p.w) * 0.5;
    vec2 ab = cc - pc;
    if (length(ab) < 0.5) return;
    float fh = c.z > c.w ? c.z * FONT_EM.y / FONT_EM.x : c.w; // the font's height, by the rectangle's shape (an underline is a few pixels tall)

    // where along the path (0 = old cell, 1 = new cell), and this spot's own
    // time: on a jump each spot sprays LAG later the nearer the new cell it is
    float s = clamp(dot(fragCoord - pc, ab) / dot(ab, ab), 0.0, 1.0);
    bool typing = length(ab) < fh * 2.0;
    float k = typing ? t / DURATION : (t - s * LAG) / JUMP_DURATION;
    if (k < 0.0 || k > 1.0) return;

    // the cloud: wider and denser near the old cell, thinning toward the new one
    float width = fh * SPREAD * (1.2 - 0.7 * s);
    vec2 v = fragCoord - (pc + ab * s); // from the path, out to this pixel

    // Specks in three layers, each flying apart at its own speed: a pixel
    // looks back to where its specks started, nearer the path by how far they
    // have flown, so each flies straight out from the path, each its own way.
    // The pattern is the move's own (seeded by when it began), fixed while it
    // flies: specks keep their color and only twinkle.
    float ps = pixelScale(), size = SPECK_CELL * ps, radius = SPECK_RADIUS * ps;
    float seed = floor(mod(iTimeCursorChange, 600.0) * 60.0);
    float frame = floor(mod(iTime, 600.0) * 45.0);
    float lit = 0.0;
    vec3 col = vec3(0.0);
    for (int i = 0; i < 3; i++) {
        float fi = float(i);
        float grow = 1.0 + FLY * k * (0.45 + 0.55 * fi); // the farther layers fly faster
        vec2 q = pc + ab * s + v / grow; // where this layer's speck here started
        float cloud = exp(-pow(length(v) / grow / (width * 0.6), 2.0)) * (typing ? (1.0 - s * 0.7) * 0.5 : 1.0 - s * 0.4);
        vec2 cell = floor(q / size) + fi * 101.0;
        if (hash(cell + seed) >= (typing ? DENSITY : JUMP_DENSITY) * 1.4 * cloud) continue;
        // its own spot in the cell, and its dot, as large at any distance
        vec2 at = (floor(q / size) + 0.2 + 0.6 * vec2(hash(cell + seed + 17.0), hash(cell + seed + 43.0))) * size;
        float dot_ = 1.0 - smoothstep(radius * 0.5, radius, length(q - at) * grow);
        float twinkle = 0.75 + 0.25 * hash(cell + vec2(37.0, 91.0) * frame);
        if (dot_ * twinkle <= lit) continue;
        lit = dot_ * twinkle;
        float hue = hash(cell * 1.7 + seed * 0.37);
        col = hue < 0.33 ? vec3(1.0, 0.45, 0.4) : hue < 0.66 ? vec3(0.45, 1.0, 0.6) : vec3(0.5, 0.65, 1.0);
    }
    col = mix(col, iCurrentCursorColor.rgb, 0.4);

    // on a jump the older grain, toward the old cell, fades early
    float fade = typing ? 1.0 - k * k : (1.0 - k) * (1.0 - k);
    float a = clamp(lit * STRENGTH * fade, 0.0, 1.0);
    fragColor.rgb = min(fragColor.rgb + col * a, 1.0);
    fragColor.a = max(max(fragColor.a, a), max(fragColor.r, max(fragColor.g, fragColor.b)));
}

// Tag marked stems after drawing the cursor so every glow tap needs only one
// comparison. The theme (themes/crt-game) draws marked text in an orange of its
// own, and nvim's functions in their scheme's blue, moved a few steps.
const int MARKER_COUNT = 2;
const vec3 MARKERS[MARKER_COUNT] = vec3[](
    vec3(174.79, 122.83, 80.28), // #b87848 = peach #6d544a: marked in the theme
    vec3(82.10, 86.81, 103.46)   // #515769 = blue #515760: functions in nvim
);

// Off the line from the background to a marker, at most (in 0..1): rounding
// leaves under one step of 255; a theme color's few steps of blue, at half
// coverage, still over two.
const float MARK_OFF_LINE = 1.8 / 255.0;

// The theme's colors nearest to the markers, in the same order.
const vec3 MIMICS[MARKER_COUNT] = vec3[](
    vec3(105.09, 84.98, 75.54), // #6d544a peach
    vec3(82.10, 86.81, 95.15)   // #515760 blue
);

// The screen at p (in pixels), as shown over the background.
vec3 shownAt(vec2 p) {
    vec4 P = texture(iChannel0, p / iResolution.xy);
    return P.rgb + iBackgroundColor * (1.0 - P.a);
}

// How far q lies off the line to t.
float offLine(vec3 q, vec3 t) {
    return length(q - clamp(dot(q, t) / max(dot(t, t), 1e-6), 0.0, 1.02) * t);
}

// Whether a pixel shown as p, on marker i's line from the background, is
// really the theme color near it over a panel, dimmed or thinned by a soft
// edge, which can land on that line too. The panel tells: the darkest of four pixels
// along the row, spread so that one of them misses every stroke. Only
// pixels already on a marker's line get here, so the reads cost next to nothing.
bool isMimic(vec3 p, int i, vec2 fragCoord) {
    vec3 panel = p;
    for (int k = 0; k < 4; k++) {
        float side = k % 2 == 0 ? 1.0 : -1.0;
        vec3 c = shownAt(fragCoord + side * vec2(k < 2 ? 5.0 : 10.0, 1.0));
        if (dot(c, vec3(1.0)) < dot(panel, vec3(1.0))) panel = c;
    }
    vec3 q = p - panel;
    return offLine(q, MIMICS[i] / 255.0 - panel) < offLine(q, MARKERS[i] / 255.0 - panel);
}

// Whether a pixel is a marker's color blended with the background: on the line
// between them, at least half covered (so rounding can't hide the few steps of
// blue that tell a marker from its theme color). A letter's stems and its soft
// edges, also on thin strokes, which have no pixel of the marker's own color.
bool isMarker(vec4 P, vec2 fragCoord) {
    vec3 bg = iBackgroundColor;
    vec3 d = P.rgb + bg * (1.0 - P.a) - bg; // as shown, from the background
    if (dot(d, d) < 0.0025) return false; // the background: most pixels
    for (int i = 0; i < MARKER_COUNT; i++) {
        vec3 e = MARKERS[i] / 255.0 - bg;
        float a = dot(d, e) / dot(e, e);
        if (a >= 0.5 && a <= 1.02 && length(d - a * e) < MARK_OFF_LINE) return !isMimic(bg + d, i, fragCoord);
    }
    return false;
}

const bool ACCENTS = true;
void mainImage(out vec4 color, in vec2 fragCoord) {
    drawCursor(color, fragCoord);
    // This preset's final image is opaque. Composite before filtering and
    // use the spare alpha channel as a tag, not as output coverage.
    color = floor(clamp(color, 0.0, 1.0) * 255.0 + 0.5) / 255.0;
    float tag = ACCENTS && isMarker(color, fragCoord) ? 1.0 : 254.0 / 255.0;
    color = vec4(color.rgb + iBackgroundColor * (1.0 - color.a), tag);
}
