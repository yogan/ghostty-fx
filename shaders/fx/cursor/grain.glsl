// ghostty-fx cursor: grain trail (Game CRT)
// On a move, a cloud of glittering signal grain sprays along the path: fine
// specks that flicker in the CRT's fringe colors, densest where the cursor
// left and settling quickly. Typing only sheds a few specks off the old cell.
// Runs before Game CRT, which curves and tints them with the picture.

const float DURATION = 0.45; // seconds until the grain has settled
const float DENSITY = 0.22; // share of specks lit at the start
const float SPREAD = 0.9; // how far grain scatters off the path, in cell heights
const float SPECK = 2.0; // speck size, in screen pixels
const float STRENGTH = 0.75;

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

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    fragColor = texture(iChannel0, fragCoord / iResolution.xy);

    float t = iTime - iTimeCursorChange;
    if (t > DURATION) return;

    vec4 c = iCurrentCursor;
    vec4 p = iPreviousCursor;
    if (iCursorVisible == 0 || min(c.z, c.w) <= 0.0 || min(p.z, p.w) <= 0.0 || t < 0.0) return;
    vec2 cc = c.xy + vec2(c.z, -c.w) * 0.5;
    vec2 pc = p.xy + vec2(p.z, -p.w) * 0.5;
    vec2 ab = cc - pc;
    if (length(ab) < 0.5) return;

    // distance to the path, and where along it (0 = old cell, 1 = new cell)
    float s = clamp(dot(fragCoord - pc, ab) / dot(ab, ab), 0.0, 1.0);
    float d = length(fragCoord - (pc + ab * s));
    float k = t / DURATION;

    // the cloud: wider and denser near the old cell, thinning toward the new one
    float width = c.w * SPREAD * (1.2 - 0.7 * s) * (0.6 + 0.6 * k);
    float cloud = exp(-pow(d / width, 2.0)) * (1.0 - s * 0.7);
    // typing: just the old cell's surroundings
    if (length(ab) < c.w * 2.0) cloud *= 0.5;

    // flickering specks, each its own fringe color
    vec2 cell = floor(fragCoord / (SPECK * pixelScale()));
    float frame = floor(mod(iTime, 600.0) * 45.0);
    float r = hash(cell + frame);
    float lit = step(1.0 - DENSITY * cloud * (1.0 - k), r);
    float hue = hash(cell * 1.7 + frame * 0.37);
    vec3 col = hue < 0.33 ? vec3(1.0, 0.45, 0.4) : hue < 0.66 ? vec3(0.45, 1.0, 0.6) : vec3(0.5, 0.65, 1.0);
    col = mix(col, iCurrentCursorColor.rgb, 0.4);

    float a = clamp(lit * STRENGTH * (1.0 - k * k), 0.0, 1.0);
    fragColor.rgb = min(fragColor.rgb + col * a, 1.0);
    fragColor.a = max(max(fragColor.a, a), max(fragColor.r, max(fragColor.g, fragColor.b)));
}
