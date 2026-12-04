// ghostty-fx cursor: teleport (Bloom)
// Longer jumps: the cursor dissolves into sparkles where it was, and beams in
// where it lands, with a column of light that collapses onto the cell. Typing
// only gives the new cell a quick shimmer. Runs before Bloom, which makes the
// sparkles glow.

const float DURATION = 0.35; // seconds
const float SHIMMER_DURATION = 0.12; // for short moves (typing)
const float SPARKLE_SIZE = 2.0; // in screen pixels
const float BEAM_HEIGHT = 5.0; // in cell heights, at the start
const float STRENGTH = 0.9;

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

// Twinkling sparkles inside a box, `amount` of them lit (0..1).
float sparkles(vec2 q, vec2 center, vec2 halfSize, float amount) {
    if (sdBox(q, center, halfSize) > 0.0) return 0.0;
    vec2 cell = floor(q / (SPARKLE_SIZE * pixelScale()));
    float r = hash(cell + floor(mod(iTime, 600.0) * 40.0));
    return step(1.0 - amount, r);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    fragColor = texture(iChannel0, fragCoord / iResolution.xy);

    float t = iTime - iTimeCursorChange;
    vec4 c = iCurrentCursor;
    vec4 p = iPreviousCursor;
    if (iCursorVisible == 0 || min(c.z, c.w) <= 0.0 || min(p.z, p.w) <= 0.0 || t < 0.0 || t >= DURATION) return;
    vec2 cc = c.xy + vec2(c.z, -c.w) * 0.5;
    vec2 pc = p.xy + vec2(p.z, -p.w) * 0.5;
    float jump = distance(cc, pc);
    if (jump < 0.5) return;

    vec3 col = iCurrentCursorColor.rgb;
    float a = 0.0;
    vec2 cellHalf = vec2(max(c.z, c.w * 0.5), c.w) * 0.5; // a bar cursor still gets a cell

    if (jump < c.w * 2.0) {
        // typing: quick shimmer on the new cell
        if (t > SHIMMER_DURATION) return;
        float k = 1.0 - t / SHIMMER_DURATION;
        a = sparkles(fragCoord, cc, cellHalf * 1.3, 0.25 * k) * k;
    } else {
        if (t > DURATION) return;
        float k = t / DURATION; // 0 -> 1

        // old place: dissolve, fewer sparkles over time, drifting up (Ghostty's
        // y axis points down on macOS)
        vec2 drift = vec2(0.0, -k * c.w * 0.8);
        a = max(a, sparkles(fragCoord - drift, pc, cellHalf * (1.0 + k), 0.6 * (1.0 - k)) * (1.0 - k));

        // new place: a column of light collapsing onto the cell
        float h = mix(BEAM_HEIGHT, 0.5, k) * c.w;
        float beam = 1.0 - smoothstep(0.0, 2.0, sdBox(fragCoord, cc, vec2(cellHalf.x * 0.8, h)));
        beam *= 0.35 * (1.0 - k) * (0.6 + 0.4 * sin(fragCoord.y * 0.8 + iTime * 30.0));
        // and sparkles materializing in the cell
        float spark = sparkles(fragCoord, cc, cellHalf * 1.2, 0.5 * (1.0 - k));
        a = max(a, max(beam, spark * (1.0 - k)));
    }

    a = clamp(a * STRENGTH, 0.0, 1.0);
    fragColor.rgb = min(fragColor.rgb + col * a, 1.0);
    fragColor.a = max(max(fragColor.a, a), max(fragColor.r, max(fragColor.g, fragColor.b)));
}
