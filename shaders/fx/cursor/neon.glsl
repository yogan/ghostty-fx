// ghostty-fx cursor: neon (Synthwave)
// The cursor is one neon color, fading slowly between the road's cyan and
// its pink. A block is a pane of it, the scene showing a
// little through, even to its edges, its letter glowing near white; Synthwave paints it, as it needs the scene behind (this stage tags
// the cell with the letter's shape). Without focus it is hollow: the tube
// alone, its glow, the box empty. A bar or underline is a single bright tube. The glow follows the terminal's
// blink, and the light swells gently when shown.
// - typing sends a fast cyan echo and two little sparks from the letter;
// - jumps draw two bent ribbons of light, a pink one and a cyan one, behind
//   a white spark. A soft pulse spreads when it lands.
// Drawn here, before Synthwave: the effect takes the light as content (an
// opaque preset, it lays the scene behind it). Everything is bounded to the
// area it can reach, so pixels elsewhere stop after the one read.

const float GLOW = 0.3; // the glow around the cursor at its edge
const float GLOW_RADIUS = 0.3; // its falloff, in font heights
const vec3 TUBE_CORE = vec3(1.0, 0.75, 0.92); // the tube's light, a pink nearly white
const vec3 CYAN = vec3(0.3, 0.95, 1.0);
const vec3 GRID_BLUE = vec3(0.11, 0.78, 0.94); // Synthwave's road edges: left
const vec3 NEON_PINK = vec3(1.0, 0.3, 0.7); // and right
const float CURSOR_FADE = 8.0; // seconds from cyan to pink and back (it divides LOOP)
const float RIM_GLOW = 0.16; // without focus: the glow just inside the outline
const float RIM_GLOW_RADIUS = 0.08; // its falloff, in font heights: the middle stays dark
const float LOOP = 600.0;

// typing
const float ECHO_TIME = 0.4; // seconds an echo spreads
const float ECHO_GROW = 0.9; // how far, in font heights

// jumps
const float FLY = 0.16; // seconds the streak takes from the old position to the new
const float STREAK_LIFE = 0.45; // seconds it takes to fade, from where it began
const float FRINGE = 2.0; // the color fringes' offset, in pixels of a 1x screen
const float LAND_TIME = 0.5;

const vec3 CURSOR = vec3(1.0, 0.3, 0.7);
// The lit block is handed to Synthwave tagged by this alpha, only in the
// block's rectangle: red is how much of the pixel is fill rather than letter,
// green how lit the tube is now. Synthwave paints it over its scene.
const float BLOCK_TAG = 254.0 / 255.0;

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

// The cursor's neon now: one color, fading slowly from the road's cyan to
// its pink and back, once every CURSOR_FADE seconds.
vec3 neonNow(float time) {
    return mix(GRID_BLUE, NEON_PINK, 0.5 - 0.5 * cos(6.2831853 * time / CURSOR_FADE));
}

float sdBox(vec2 p, vec2 c, vec2 h) {
    vec2 d = abs(p - c) - h;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

// How lit the cursor cell is now: the brightest of a few points in it (a
// block cursor's letter is dark, so one point could hit it), as pulse.glsl.
float cursorLit(vec2 cc, vec4 c) {
    vec3 bg = iBackgroundColor;
    float range = max(distance(iCursorColor, bg), 0.2);
    float lit = 0.0;
    for (int i = 0; i < 4; i++) {
        vec2 o = vec2(i % 2 == 0 ? -0.3 : 0.3, i < 2 ? -0.3 : 0.3) * c.zw;
        vec4 s = texture(iChannel0, (cc + o) / iResolution.xy);
        lit = max(lit, distance(s.rgb + bg * (1.0 - s.a), bg) / range);
    }
    return smoothstep(0.3, 0.8, lit);
}

// Read the actual fill at the corner (the uniform need not be in P3).
// Recover the glyph's coverage from its blend with that fill, so even its
// antialiased edges stay solid. A block owns the whole cell in either phase,
// so the caller stops here even when the dark phase has no fill to recolor.
// Without focus a block is hollow, Ghostty's outline, a pixel or two wide:
// read at its very corner and drawn as a bar's tube is, the box left empty.
bool paintCursor(inout vec4 color, vec2 fragCoord, vec4 c, bool block, bool hollow, float lit, vec3 neon) {
    if (fragCoord.x < c.x || fragCoord.x >= c.x + c.z || fragCoord.y < c.y - c.w || fragCoord.y >= c.y) return false;
    if (block && abs(color.a - BLOCK_TAG) < 0.5 / 255.0) color = vec4(color.rgb / color.a, 1.0);
    vec3 bg = iBackgroundColor;
    vec2 probe = hollow ? vec2(c.x + 0.5, c.y - c.w + 0.5) : vec2(c.x + 0.5 * min(c.z, 2.0), c.y - c.w + 1.0);
    vec4 corner = texture(iChannel0, probe / iResolution.xy);
    vec3 to = corner.rgb + bg * (1.0 - corner.a);
    if (distance(to, bg) < 0.25) return block;
    if (block && (corner.a < 0.99 || min(distance(to, iCursorColor), distance(to, iCurrentCursorColor.rgb)) > 0.26)) return true;
    vec3 from = block ? iCursorText : bg; // what the rest of the pixel is
    vec3 shown = color.rgb + bg * (1.0 - color.a);
    vec3 line = to - from;
    float k = clamp(dot(shown - from, line) / max(dot(line, line), 1e-4), 0.0, 1.0);
    if (block) {
        color = vec4(vec3(k, lit, 0.0) * BLOCK_TAG, BLOCK_TAG);
        return true;
    }
    if (distance(shown, from + line * k) > 0.08 || k < 0.05) return false;
    vec4 rest = max(color - k * vec4(to, 1.0), 0.0);
    color = rest + k * vec4(mix(neon, vec3(1.0), 0.1 * lit), 1.0);
    return true;
}

// A rectangle's outline at p, the cursor's spread by `grow` (pixels): a thin
// line with a soft glow.
float outline(vec2 p, vec2 cc, vec2 half_, float grow, float ps) {
    float d = abs(sdBox(p, cc, half_ + grow));
    return exp(-d * d / (0.8 * ps * ps)) + 0.25 * exp(-d / (2.5 * ps));
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    fragColor = texture(iChannel0, fragCoord / iResolution.xy);
    vec4 c = iCurrentCursor;
    vec4 p = iPreviousCursor;
    if (iCursorVisible == 0 || min(c.z, c.w) <= 0.0) return;

    bool under = c.z > c.w; // by shape, not style: the style switches first (nvim's r)
    bool block = !under && c.z > 0.3 * c.w;
    bool hollow = block && iFocus == 0;
    float time = mod(iTime, LOOP);
    float lit = 0.84 + 0.16 * cos(time * (6.2831853 / 4.0));
    vec3 neon = neonNow(time);
    if (paintCursor(fragColor, fragCoord, c, block && !hollow, hollow, lit, neon)) return;

    float ps = pixelScale();
    float fh = under ? c.z * FONT_EM.y / FONT_EM.x : c.w; // the font's height for every shape
    float cw = c.z > fh * 0.3 ? c.z : fh * FONT_EM.x / FONT_EM.y; // a bar gives no width: a cell's, from the font
    vec2 cc = c.xy + vec2(c.z, -c.w) * 0.5;
    vec2 pc = p.xy + vec2(p.z, -p.w) * 0.5;
    float t = iTime - iTimeCursorChange;
    vec3 bg = iBackgroundColor;
    float ink = smoothstep(0.06, 0.22, distance(fragColor.rgb + bg * (1.0 - fragColor.a), bg));

    vec3 light = vec3(0.0);

    // the glow around it, as lit as the cursor is
    float d = sdBox(fragCoord, cc, c.zw * 0.5);
    float glowReach = fh * GLOW_RADIUS * 4.6; // beyond, under half a level of 255
    if (d < glowReach) {
        // how lit the cursor is: a hollow one read at its corner, as its inside is empty
        float on = 0.0;
        if (hollow) {
            vec4 o = texture(iChannel0, vec2(c.x + 0.5, c.y - c.w + 0.5) / iResolution.xy);
            on = smoothstep(0.3, 0.8, distance(o.rgb + bg * (1.0 - o.a), bg) / max(distance(iCursorColor, bg), 0.2));
        } else on = cursorLit(cc, c);
        if (d > 0.0) light += neon * GLOW * lit * on * exp(-d / (fh * GLOW_RADIUS)) * (1.0 - ink);
        else if (hollow) light += neon * RIM_GLOW * lit * on * exp(d / (fh * RIM_GLOW_RADIUS)) * (1.0 - ink);
    }

    vec2 move = cc - pc;
    bool moved = min(p.z, p.w) > 0.0 && t >= 0.0 && length(move) >= 0.5
        && t < max(ECHO_TIME, FLY + max(STREAK_LIFE, LAND_TIME + 0.1));
    if (moved) {
        bool typing = abs(move.y) < 0.5 && abs(move.x) < fh * 1.5;
        bool newline = move.x < 0.0 && abs(move.y) < 2.5 * fh && (abs(move.y) >= 0.5 || -move.x > 16.0 * cw);
        vec2 half_ = vec2(0.5 * cw, 0.5 * fh);
        if (typing || newline) {
            // an echo of the outline, spreading from the cell just typed
            if (t < ECHO_TIME && d < ECHO_GROW * fh + 3.0 * ps + cw) {
                float k = t / ECHO_TIME;
                vec2 at = newline ? cc : vec2(min(c.x, p.x) + 0.5 * cw, cc.y);
                float grow = ECHO_GROW * fh * (1.0 - (1.0 - k) * (1.0 - k));
                float fade = smoothstep(0.0, 0.12, k) * (1.0 - k) * (1.0 - k);
                vec2 spark = fragCoord - at;
                spark.x = abs(spark.x) - (0.44 * cw + 0.45 * grow);
                spark.y += 0.24 * fh + 0.74 * grow;
                float bead = exp(-dot(spark, spark) / (2.7 * ps * ps));
                float echo = block ? 0.0 : outline(fragCoord, at, half_, grow, ps);
                light += CYAN * (echo * 0.68 + bead) * fade * (1.0 - 0.78 * ink);
            }
        } else {
            // Both rails curve into a single spark at the front of the streak.
            float len = length(move);
            vec2 dir = move / len;
            vec2 side = vec2(-dir.y, dir.x);
            vec2 toPath = fragCoord - pc;
            float along = dot(toPath, dir);
            float perp = dot(toPath, side);
            float k = smoothstep(0.0, FLY, t);
            float head = len * (1.0 - (1.0 - k) * (1.0 - k));
            if (along > 0.0 && along < head + 5.0 * ps && abs(perp) < 1.0 * fh) {
                float path = clamp(along / len, 0.0, 1.0);
                float turn = 4.0 * path * (1.0 - path) * min(0.44 * fh, 0.13 * len);
                perp -= turn;
                float since = t - FLY * (1.0 - sqrt(1.0 - path));
                float fade = 1.0 - smoothstep(0.0, STREAK_LIFE, since);
                float outside = head - along;
                float near = exp(-abs(outside) / (3.5 * fh));
                float w = mix(0.74, 1.6, near) * ps;
                float f = FRINGE * ps + turn * 0.17;
                vec2 atHead = vec2(outside / (4.5 * ps), perp / (1.55 * ps));
                float core = exp(-dot(atHead, atHead)) * (1.0 - smoothstep(FLY, FLY + 0.1, t));
                float pink = exp(-(perp - f) * (perp - f) / (w * w));
                float cyan = exp(-(perp + f) * (perp + f) / (w * w));
                float halo = exp(-abs(perp) / (0.18 * fh)) * 0.15;
                float extent = smoothstep(-4.5 * ps, 3.0 * ps, outside) * smoothstep(0.0, 5.0 * ps, along);
                light += (TUBE_CORE * core + (CURSOR * pink + CYAN * cyan + CURSOR * halo) * extent * 0.65)
                       * fade * (0.4 + 0.6 * near) * (1.0 - 0.83 * ink);
            }
            // landing: a soft pulse outside the block, where it can't compete
            // with the letter; a thinner echo around the bar or underline.
            float age = t - FLY;
            if (age > 0.0 && age < LAND_TIME && d > 0.0 && d < 1.2 * fh + 3.0 * ps) {
                float a = age / LAND_TIME;
                float grow = 0.6 * fh * (1.0 - (1.0 - a) * (1.0 - a));
                float rim = block ? exp(-abs(d - grow) / (3.0 * ps)) : outline(fragCoord, cc, half_, grow, ps);
                light += mix(CURSOR, CYAN, a) * rim * smoothstep(0.0, 0.12, a) * (1.0 - a) * (1.0 - a)
                       * (block ? 0.28 : 0.74) * (1.0 - 0.88 * ink);
            }
        }
    }

    if (max(light.r, max(light.g, light.b)) <= 0.0) return;
    fragColor.rgb = min(fragColor.rgb + light, 1.0);
    fragColor.a = max(fragColor.a, max(fragColor.r, max(fragColor.g, fragColor.b)));
}
