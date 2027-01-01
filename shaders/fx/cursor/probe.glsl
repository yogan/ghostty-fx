// ghostty-fx cursor: probe (Singularity)
// A pale ceramic probe with blue flight lights and a warm engine. A bar is
// its antenna, an underline its keel. Short moves fire the thrusters; jumps
// warp the engine wake toward the black hole and finish in a landing flash.
// Hands the text to singularity.glsl as a premultiplied layer without its
// background (the wake as light with no cover), so that it can bend it. Alpha holds
// two things, 16 steps each: the cover (above), and how much text is to both sides, the
// first half of the dark shadow along words (as in cursor/bobs.glsl).

// A letter's width and line height, in em; ghostty-fx puts in the preset's font's.
const vec2 FONT_EM = vec2(0.6, 1.32);
const float CURSOR_HEIGHT_1X = 18.0 * FONT_EM.y;
float pixelScale() {
    // by the rectangle's shape: wider than tall is an underline (the style
    // switches before the rectangle does, as on nvim's r)
    float h = iCurrentCursor.z > iCurrentCursor.w ? iCurrentCursor.z * FONT_EM.y / FONT_EM.x : iCurrentCursor.w;
    if (h < 8.0 || h > 300.0) return 2.0;
    return max(1.0, floor(h / CURSOR_HEIGHT_1X + 0.5));
}

// The four pixels of a 2x2 block share the reads of a blur: each reads every eighth
// pixel along, from its own start, and between two pixels, so that together they miss
// none. A gap would show a thin line (an indent guide) as a row of copies.
vec2 blockSide(vec2 fragCoord) { // per axis: +1 if the neighbour is after this pixel
    vec2 p = mod(floor(fragCoord), 2.0);
    return vec2(p.x == (dFdx(p.x) > 0.0 ? 0.0 : 1.0) ? 1.0 : -1.0, p.y == (dFdy(p.y) > 0.0 ? 0.0 : 1.0) ? 1.0 : -1.0);
}
float blockMean(float v, vec2 side) {
    v += 0.5 * side.x * dFdx(v);
    return v + 0.5 * side.y * dFdy(v);
}
float blockStart(vec2 side) { // -3, -1, 1 or 3 pixels from the block's middle
    return -side.x - 2.0 * side.y;
}

// Where the gas is bright enough to darken it along words: 1 there, 0 away from it;
// p from the hole's middle, in its shadow's radii. Alike in singularity.glsl and here.
float nearGas(vec2 p) {
    float x = p.x / 2.2, x4 = x * x * x * x;
    float high = min(0.5 + 1.5 / (1.0 + x4), 2.0 * (4.9 - abs(p.x)));
    float dark = smoothstep(0.92, 0.85, length(p)) * smoothstep(0.32, 0.45, abs(p.y - 0.17)); // the hole itself
    return smoothstep(0.0, 0.25, high - abs(p.y + 0.08)) * (1.0 - dark);
}
const float SIDE_MAX = 0.5; // as in singularity.glsl
const float LOOP = 600.0;
const float TAU = 6.2831853;
const vec3 BLUE = vec3(0.23, 0.73, 1.0);
const vec3 RED = vec3(1.0, 0.24, 0.075);
const vec3 WHITE = vec3(0.84, 0.96, 1.0);

float sq(float x) { return x * x; }
float gauss(float x) { return exp(-x * x); }

vec2 center(vec4 c) {
    return c.xy + vec2(c.z, -c.w) * 0.5;
}

vec3 overBackground(vec4 p) {
    return p.rgb + iBackgroundColor * (1.0 - p.a);
}

bool paint(inout vec4 color, vec2 p, vec4 c, float fh, float age) {
    vec2 local = (p - vec2(c.x, c.y - c.w)) / c.zw;
    if (any(lessThan(local, vec2(0.0))) || any(greaterThanEqual(local, vec2(1.0)))) return false;
    vec2 at = vec2(c.x + 0.5 * min(c.z, 2.0), c.y - c.w + min(1.0, 0.5 * c.w));
    vec4 corner = texture(iChannel0, at / iResolution.xy);
    vec3 fill = overBackground(corner);
    if (distance(fill, iBackgroundColor) < 0.20 ||
        min(distance(fill, iCursorColor), distance(fill, iCurrentCursorColor.rgb)) > 0.34) return false;
    bool block = c.z <= c.w && c.z > 0.3 * fh;
    if (iFocus == 0 && block) {
        // without focus: the outline in the flight lights' blue, the box empty
        vec2 rim = min(local, 1.0 - local) * c.zw;
        if (min(rim.x, rim.y) > max(1.0, fh / 22.0) || distance(overBackground(color), fill) > 0.15) return false;
        color = vec4(mix(BLUE, WHITE, 0.25), 1.0);
        return true;
    }
    vec3 from = block ? iCursorText : iBackgroundColor;
    vec3 axis = fill - from;
    vec3 shown = overBackground(color);
    float k = clamp(dot(shown - from, axis) / max(dot(axis, axis), 1e-4), 0.0, 1.0);
    if (distance(shown, from + k * axis) > 0.18) return false;

    float clock = TAU * mod(iTime, LOOP) / LOOP;
    float glow = 0.77 + 0.17 * cos(127.0 * clock);
    float flash = exp(-12.0 * max(age, 0.0));
    float face = block || c.z > c.w ? local.x : local.y;
    vec3 enamel = mix(vec3(0.39, 0.65, 0.80), WHITE, 0.49 + 0.28 * face + 0.12 * glow);
    if (block) {
        // A crisp bright hull, etched in the outer pixels so the letter's
        // dark strokes and their original antialiasing can be recovered.
        float side = max(0.0, 1.0 - min(local.x, 1.0 - local.x) * c.z * 0.62);
        float cap = 1.0 - smoothstep(0.5, 2.4, local.y * c.w);
        float engine = 1.0 - smoothstep(0.0, 2.0, (1.0 - local.y) * c.w);
        enamel = mix(enamel, BLUE + vec3(0.14), max(side * 0.58, cap * 0.68));
        enamel = mix(enamel, vec3(1.0, 0.54, 0.22), engine * (0.50 + 0.46 * flash));
        enamel = mix(vec3(0.018, 0.026, 0.050), enamel, k);
    } else {
        float emitter = gauss((face - 0.16) * 7.0) * (0.55 + 0.45 * flash);
        enamel = mix(BLUE, WHITE, 0.20 + 0.80 * emitter);
        enamel = mix(shown, enamel, k);
    }
    color = vec4(clamp(enamel, 0.0, 1.0), 1.0);
    return true;
}

vec3 sparks(vec2 q, float fh, float age) {
    if (age > 0.63 || dot(q, q) > sq(2.6 * fh)) return vec3(0.0);
    vec2 p = q / fh;
    vec3 light = vec3(0.0);
    for (int i = 0; i < 3; i++) {
        float s = float(i) - 1.0;
        vec2 d = p - vec2(-0.15 + s * (0.23 + 0.46 * age), 0.41 + age * (2.4 - 0.68 * s * s));
        vec2 v = vec2(d.x + 0.25 * s * d.y, d.y) / vec2(0.033, 0.056 + 0.25 * age);
        float core = exp(-dot(v, v));
        light += core * mix(WHITE, RED, 0.29 + 0.70 * age);
    }
    return light * smoothstep(0.0, 0.045, age) * sq(1.0 - age / 0.63);
}

vec3 wake(vec2 frag, vec2 from, vec2 to, float len, float fh, float age) {
    const float FLIGHT = 0.19;
    const float LIFE = 1.38;
    if (age > LIFE) return vec3(0.0);
    vec2 dir = (to - from) / len;
    vec2 across = vec2(-dir.y, dir.x);
    vec2 local = frag - from;
    float along = dot(local, dir);
    float y = dot(local, across);
    if (along < -4.0 || along > len + 5.0 || abs(y) > min(4.0 * fh, len * 0.25) + 1.7 * fh) return vec3(0.0);

    float progress = smoothstep(0.0, FLIGHT, age);
    float front = len * progress;
    if (along > front + 0.26 * fh) return vec3(0.0);
    float u = clamp(along / len, 0.0, 1.0);
    vec2 res = iResolution.xy;
    vec2 hole = res * vec2(mix(0.60, 0.66, smoothstep(1.0, 2.2, res.x / res.y)), 0.52); // as in singularity.glsl
    vec2 path = from + (to - from) * u;
    vec2 gravity = hole - path;
    float strength = 1.0 - smoothstep(0.12, 0.95, length(gravity) / res.y);
    float tug = clamp(dot(gravity, across) / (res.y * 0.32), -1.0, 1.0);
    y -= 4.0 * u * (1.0 - u) * min(4.0 * fh, len * 0.25) * tug;
    float stretch = (0.06 + 0.24 * strength) * fh * smoothstep(0.0, 0.28, u);
    float head = gauss((front - along) / (fh * (0.17 + 0.67 * strength))) * gauss(y / (fh * 0.068));
    float braid = sin(along / (fh * (0.23 + 0.35 * strength)) - age * 8.0);
    float ion = 0.67 + 0.33 * braid;
    float thin = max(0.85, fh * (0.052 - 0.025 * age / LIFE));
    float fringes = gauss((y - stretch) / thin) * ion + gauss((y + stretch) / thin) * (1.34 - ion);
    float base = gauss(y / (fh * 0.095)) * (0.17 + 0.58 * sq(braid));
    float fade = 1.0 - smoothstep(0.09, LIFE, age);
    float taper = smoothstep(-1.0, 0.55 * fh, along) * smoothstep(-0.16 * fh, 0.4 * fh, front - along);
    vec3 tint = mix(BLUE, RED, sq(strength) * 0.89);
    return fade * (WHITE * head * (1.0 - smoothstep(FLIGHT, FLIGHT + 0.10, age))
         + tint * taper * (base + 0.38 * fringes + 0.09 * gauss(y / (fh * 0.40))));
}

// How much of a pixel is text (or another panel) rather than background.
float ink(vec3 shown) {
    float dark = 1.0 - smoothstep(0.32, 0.59, dot(iBackgroundColor, vec3(0.25, 0.65, 0.10)));
    return mix(1.0, smoothstep(0.026, 0.19, distance(shown, iBackgroundColor)), dark);
}

// The text to both sides, 0 to 1, where singularity.glsl has gas bright enough to
// darken: the gaps between letters filled, softly fading out past the words' ends.
// What is dimmer than any text counts as none. One pixel's share: see blockMean().
float beside(vec2 fragCoord, vec2 side) {
    vec2 res = iResolution.xy;
    vec2 hole = res * vec2(mix(0.60, 0.66, smoothstep(1.0, 2.2, res.x / res.y)), 0.52); // as in singularity.glsl
    if (nearGas((fragCoord - hole) / min(res.y * 0.175, res.x * 0.2)) <= 0.0) return 0.0;
    int n = pixelScale() < 1.5 ? 1 : 2;
    float middle = fragCoord.x + 0.5 * side.x, wide = 8.0 * float(n + 1);
    float sum = 0.0;
    for (int i = -n; i <= n; i++) {
        float x = 8.0 * float(i) + blockStart(side);
        vec4 there = texture(iChannel0, vec2(middle + x, fragCoord.y) / res);
        sum += smoothstep(0.10, 0.32, distance(overBackground(there), iBackgroundColor)) * (1.0 - abs(x) / wide);
    }
    return sum / float(n + 1);
}

// Both in alpha, in 16 steps each.
float packed(float cover, float side) {
    return (16.0 * floor(clamp(cover, 0.0, 1.0) * 15.0 + 0.5) + floor(clamp(side / SIDE_MAX, 0.0, 1.0) * 15.0 + 0.5)) / 255.0;
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 to = blockSide(fragCoord);
    float side = blockMean(beside(fragCoord, to), to);
    vec4 color = texelFetch(iChannel0, ivec2(fragCoord), 0);
    vec3 light = vec3(0.0);
    vec4 c = iCurrentCursor;
    if (iCursorVisible != 0 && min(c.z, c.w) > 0.0) {
        float fh = c.z > c.w ? c.z * FONT_EM.y / FONT_EM.x : c.w;
        float age = iTime - iTimeCursorChange;
        if (paint(color, fragCoord, c, fh, age)) {
            fragColor = vec4(color.rgb, packed(color.a, side));
            return;
        }
        vec4 old = iPreviousCursor;
        vec2 cc = center(c), pc = center(old);
        vec2 move = cc - pc;
        if (age >= 0.0 && age < 1.38 && min(old.z, old.w) > 0.0 && dot(move, move) > 1.0) {
            bool type = abs(move.x) < 2.0 * fh && abs(move.y) < 0.31 * fh;
            bool wrap = move.x < -5.0 * fh && abs(move.y) < 2.4 * fh;
            if (type || wrap) {
                light += sparks(fragCoord - (type ? pc : cc), fh, age);
            } else {
                light += wake(fragCoord, pc, cc, length(move), fh, age);
                vec2 d = (fragCoord - cc) / fh;
                if (age > 0.10 && dot(d, d) < 5.0) {
                    float a = age - 0.10;
                    float detonate = smoothstep(0.0, 0.085, a) * exp(-6.0 * a);
                    light += WHITE * detonate * (gauss(length(d) * 2.3) + 0.55 * gauss((length(d) - 3.2 * a) * 21.0));
                }
            }
        }
    }
    vec3 shown = overBackground(color);
    float cover = ink(shown);
    fragColor = vec4(min(shown * cover + light * (1.0 - cover), 1.0), packed(cover, side));
}
