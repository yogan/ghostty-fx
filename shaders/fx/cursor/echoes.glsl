// ghostty-fx cursor: rainbow echoes (Acid)
// On every move, a chain of hollow rainbow outlines follows the cursor to its
// new place, each a little late, larger and wobblier than the one before, and
// fades out. Runs before Acid, which adds its glow to them.

const int ECHOES = 6;
const float DURATION = 0.8; // seconds, for the last echo
const float LAG = 0.05; // seconds between echoes
const float GROW = 0.7; // each echo larger than the previous, relative
const float LINE = 1.5; // outline width, in screen pixels
const float STRENGTH = 0.8;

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

vec3 hsv2rgb(vec3 c) {
    vec3 p = abs(fract(c.xxx + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
    return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

float sdBox(vec2 p, vec2 c, vec2 h) {
    vec2 d = abs(p - c) - h;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    fragColor = texture(iChannel0, fragCoord / iResolution.xy);

    float t = iTime - iTimeCursorChange;
    if (t > DURATION + LAG * float(ECHOES)) return;

    vec4 c = iCurrentCursor;
    vec4 p = iPreviousCursor;
    if (iCursorVisible == 0 || min(c.z, c.w) <= 0.0 || min(p.z, p.w) <= 0.0 || t < 0.0) return;
    vec2 cc = c.xy + vec2(c.z, -c.w) * 0.5;
    vec2 pc = p.xy + vec2(p.z, -p.w) * 0.5;
    if (distance(cc, pc) < 0.5) return;
    float fh = c.z > c.w ? c.z * FONT_EM.y / FONT_EM.x : c.w; // the font's height, by the rectangle's shape (an underline is a few pixels tall)
    vec2 halfSize = vec2(max(c.z, c.w * 0.5), c.w) * 0.5;

    vec3 light = vec3(0.0);
    // The echoes lie along the path, at most this far out (largest box,
    // wobble and outline): pixels beyond skip them.
    vec2 ab = cc - pc;
    vec2 toPath = fragCoord - pc;
    float fromPath = length(toPath - ab * clamp(dot(toPath, ab) / dot(ab, ab), 0.0, 1.0));
    float reach = length(halfSize) * (1.0 + GROW * float(ECHOES - 1)) * 1.1 + fh * 0.15 + LINE * pixelScale() + 2.0;
    for (int i = 0; i < (fromPath < reach ? ECHOES : 0); i++) {
        float fi = float(i);
        float te = t - fi * LAG; // this echo's own time
        if (te < 0.0) continue;
        float k = clamp(te / DURATION, 0.0, 1.0);
        // ease out toward the new position
        vec2 pos = mix(pc, cc, 1.0 - pow(1.0 - min(k * 2.0, 1.0), 3.0));
        // wobble and grow
        pos += vec2(sin(iTime * 9.0 + fi * 1.3), cos(iTime * 7.0 + fi)) * fh * 0.15 * fi / float(ECHOES);
        vec2 h = halfSize * (1.0 + GROW * fi) * (1.0 + 0.1 * sin(iTime * 12.0 + fi));
        float edge = 1.0 - smoothstep(LINE * pixelScale() * 0.5, LINE * pixelScale() * 0.5 + 1.0, abs(sdBox(fragCoord, pos, h)));
        float fade = (1.0 - k) * (1.0 - fi / float(ECHOES + 1));
        vec3 col = hsv2rgb(vec3(fract(fi / float(ECHOES) + iTime * 0.5), 0.9, 1.0));
        light += col * edge * fade;
    }

    light = clamp(light * STRENGTH, 0.0, 1.0);
    float a = max(light.r, max(light.g, light.b));
    fragColor.rgb = min(fragColor.rgb + light, 1.0);
    fragColor.a = max(max(fragColor.a, a), max(fragColor.r, max(fragColor.g, fragColor.b)));
}
