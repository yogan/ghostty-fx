// ghostty-fx cursor: gold pixel stars (Clawd in Space)
// A jump strews little gold stars along the way, drawn as pixel art: each
// pops up as the jump passes, a dot growing to a plus, an x and a hollow
// diamond, and goes out; typing pops one small star above the cursor.

const float FLY = 0.3; // seconds the jump takes to strew them, end to end
const float TWINKLE = 0.75; // seconds a star lives
const float TYPING_TWINKLE = 0.45; // for the small typing star
const float STRIDE = 1.1; // between stars, in font heights
const int MAX_STARS = 28; // stars at most along a long jump
const float STAR_PIXEL = 3.0; // one pixel of a star, in pixels of a 1x screen
const vec3 GOLD = vec3(0.98, 0.82, 0.47);

// Screen pixels per point: 1 on a 1x monitor, 2 on Retina, so that sizes in
// pixels (given for 1x) look the same on both. Ghostty does not say; the
// cursor does, keeping the font's height (1.32 em; an underline's from its
// width, 0.6 em), against a reference between the sizes Ghostty's windows get
// on each display: 29 pixels on a monitor at 22 pt, 45 on Retina at 17 pt (see
// Font size per display in fx/README.md). Rounded, so a few steps larger or
// smaller change nothing; 2 while the cursor gives no size.
// A letter's width and line height, in em; ghostty-fx puts in the preset's font's.
const vec2 FONT_EM = vec2(0.6, 1.32);
const float CURSOR_HEIGHT_1X = 18.6 * FONT_EM.y;
float pixelScale() {
    // by the rectangle's shape: wider than tall is an underline (the style
    // switches before the rectangle does, as on nvim's r)
    float h = iCurrentCursor.z > iCurrentCursor.w ? iCurrentCursor.z * FONT_EM.y / FONT_EM.x : iCurrentCursor.w;
    if (h < 8.0 || h > 300.0) return 2.0;
    return max(1.0, floor(h / CURSOR_HEIGHT_1X + 0.5));
}

float hash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float sdBox(vec2 p, vec2 c, vec2 h) {
    vec2 d = abs(p - c) - h;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

// A star at life f (0..1), g its pixel from the star's middle: 1 where lit.
float star(vec2 g, float f) {
    vec2 d = abs(g);
    float s = d.x + d.y;
    if (f < 0.15) return float(s == 0.0);
    if (f < 0.4) return float(s <= 1.0);
    if (f < 0.6) return float(d.x == d.y && d.x <= 1.0);
    if (f < 0.8) return float(s == 1.0);
    if (f < 1.0) return float(s == 0.0) * 0.6;
    return 0.0;
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    fragColor = texture(iChannel0, fragCoord / iResolution.xy);

    float t = iTime - iTimeCursorChange;
    vec4 c = iCurrentCursor;
    vec4 p = iPreviousCursor;
    if (t < 0.0 || t > FLY + TWINKLE) return;
    if (iCursorVisible == 0 || min(c.z, c.w) <= 0.0 || min(p.z, p.w) <= 0.0) return;
    vec2 cc = c.xy + vec2(c.z, -c.w) * 0.5;
    vec2 pc = p.xy + vec2(p.z, -p.w) * 0.5;
    vec2 move = cc - pc;
    float len = length(move);
    if (len < 0.5) return;
    // the cursor cell itself stays as the terminal drew it
    if (sdBox(fragCoord, cc, c.zw * 0.5) < 0.0) return;

    float cell = c.z > c.w ? c.z * FONT_EM.y / FONT_EM.x : c.w; // the font's height, by the rectangle's shape
    float px = STAR_PIXEL * pixelScale();
    bool typing = abs(move.y) < 0.5 && abs(move.x) < cell * 1.5;
    float lit = 0.0;

    if (typing) {
        if (t > TYPING_TWINKLE) return;
        vec2 at = cc + vec2(sign(move.x) * cell * 0.35, -cell * 0.75);
        vec2 g = floor((fragCoord - at) / px + 0.5);
        if (max(abs(g.x), abs(g.y)) > 1.0) return;
        lit = star(g, t / TYPING_TWINKLE) * 0.85;
    } else {
        vec2 dir = move / len;
        vec2 side = vec2(-dir.y, dir.x);
        vec2 toPath = fragCoord - pc;
        float along = dot(toPath, dir);
        float across = dot(toPath, side);
        float reach = cell * 0.5 + px * 2.0;
        if (abs(across) > reach || along < -reach || along > len + reach) return;
        float n = clamp(floor(len / (STRIDE * cell)), 1.0, float(MAX_STARS));
        float stride = len / n;
        float seed = mod(iTimeCursorChange, 600.0);
        float k0 = floor(along / stride);
        for (int j = -1; j <= 1; j++) {
            float k = k0 + float(j);
            if (k < 0.0 || k > n - 1.0) continue;
            float age = t - (k + 1.0) / n * FLY;
            if (age < 0.0 || age > TWINKLE) continue;
            vec2 at = pc + dir * (k + 0.5) * stride + side * (hash(vec2(k, seed)) - 0.5) * cell * 0.8;
            vec2 g = floor((fragCoord - at) / px + 0.5);
            if (max(abs(g.x), abs(g.y)) > 1.0) continue;
            lit = max(lit, star(g, age / TWINKLE));
        }
    }
    if (lit <= 0.0) return;
    fragColor.rgb = mix(fragColor.rgb, GOLD, lit);
    fragColor.a = max(fragColor.a, lit);
}
