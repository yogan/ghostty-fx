// ghostty-fx cursor: teleport (Bloom)
// Longer jumps: the cursor dissolves into sparkles where it was, and beams in
// where it lands, with a column of light that collapses onto the cell. Typing
// only gives the new cell a quick soft glow. Runs before Bloom, which makes the
// sparkles glow.

const float DURATION = 0.35; // seconds
const float SHIMMER_DURATION = 0.12; // for short moves (typing)
const float SPARKLE_CELL = 3.0; // one sparkle at most per cell this wide, in points
const float SPARKLE_RADIUS = 1.2; // its soft dot, in points
const float GLOW_WIDTH = 4.0; // typing's glow around the cell, in points
const float BEAM_HEIGHT = 5.0; // in cell heights, at the start
const float STRENGTH = 0.9;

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

float sdBox(vec2 p, vec2 c, vec2 h) {
    vec2 d = abs(p - c) - h;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

// Twinkling sparkles inside a box, `amount` of them lit (0..1): soft round
// dots, each somewhere in its own cell, so they neither line up in a grid nor
// show their pixels (Bloom glows them, and would glow squares as squares).
float sparkles(vec2 q, vec2 center, vec2 halfSize, float amount) {
    if (sdBox(q, center, halfSize) > 0.0) return 0.0;
    float ps = pixelScale(), size = SPARKLE_CELL * ps;
    vec2 cell = floor(q / size);
    float seed = floor(mod(iTime, 600.0) * 40.0);
    if (hash(cell + seed) < 1.0 - amount) return 0.0;
    vec2 at = (cell + 0.2 + 0.6 * vec2(hash(cell + seed + 17.0), hash(cell + seed + 43.0))) * size;
    float r = SPARKLE_RADIUS * ps;
    return 1.0 - smoothstep(r * 0.3, r, distance(q, at));
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    fragColor = texture(iChannel0, fragCoord / iResolution.xy);

    float t = iTime - iTimeCursorChange;
    vec4 c = iCurrentCursor;
    vec4 p = iPreviousCursor;
    if (iCursorVisible == 0 || min(c.z, c.w) <= 0.0 || min(p.z, p.w) <= 0.0 || t < 0.0 || t >= DURATION) return;
    // An underline is cell-wide but only a stroke tall. Use the font height
    // inferred from its width, including when leaving an underline behind.
    float height = c.z > c.w ? c.z * FONT_EM.y / FONT_EM.x : c.w;
    float oldHeight = p.z > p.w ? p.z * FONT_EM.y / FONT_EM.x : p.w;
    vec2 cc = c.xy + vec2(c.z, -height) * 0.5;
    vec2 pc = p.xy + vec2(p.z, -oldHeight) * 0.5;
    float jump = distance(cc, pc);
    if (jump < 0.5) return;

    vec3 col = iCurrentCursorColor.rgb;
    float a = 0.0;
    vec2 cellHalf = vec2(max(c.z, c.w * 0.5), height) * 0.5; // a bar cursor still gets a cell

    if (jump < height * 2.0) {
        // typing: a quick soft glow around the new cell, fading out
        if (t > SHIMMER_DURATION) return;
        float k = 1.0 - t / SHIMMER_DURATION;
        float d = sdBox(fragCoord, cc, cellHalf);
        a = 0.45 * k * k * (1.0 - smoothstep(0.0, GLOW_WIDTH * pixelScale(), max(d, 0.0)));
    } else {
        if (t > DURATION) return;
        float k = t / DURATION; // 0 -> 1

        // old place: dissolve, fewer sparkles over time, drifting up (Ghostty's
        // y axis points down on macOS)
        vec2 drift = vec2(0.0, -k * oldHeight * 0.8);
        vec2 oldHalf = vec2(max(p.z, p.w * 0.5), oldHeight) * 0.5;
        a = max(a, sparkles(fragCoord - drift, pc, oldHalf * (1.0 + k), 0.6 * (1.0 - k)) * (1.0 - k));

        // new place: a column of light collapsing onto the cell
        float h = mix(BEAM_HEIGHT, 0.5, k) * height;
        float ps = pixelScale();
        float beam = 1.0 - smoothstep(0.0, 2.0 * ps, sdBox(fragCoord, cc, vec2(cellHalf.x * 0.8, h)));
        beam *= 0.35 * (1.0 - k) * (0.6 + 0.4 * sin(fragCoord.y * 0.8 / ps + mod(iTime, 600.0) * 30.0));
        // and sparkles materializing in the cell
        float spark = sparkles(fragCoord, cc, cellHalf * 1.2, 0.5 * (1.0 - k));
        a = max(a, max(beam, spark * (1.0 - k)));
    }

    a = clamp(a * STRENGTH, 0.0, 1.0);
    fragColor.rgb = min(fragColor.rgb + col * a, 1.0);
    fragColor.a = max(max(fragColor.a, a), max(fragColor.r, max(fragColor.g, fragColor.b)));
}
