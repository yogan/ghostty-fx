// ghostty-fx cursor: probe (Singularity)
// A pale ceramic probe with blue flight lights and a warm engine. A bar is
// its antenna, an underline its keel. Short moves fire the thrusters; jumps
// warp the engine wake toward the black hole and finish in a landing flash.
// Hands the text to singularity.glsl as a premultiplied layer without its
// background (the wake as light with no cover), so that it can bend it.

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

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec4 color = texelFetch(iChannel0, ivec2(fragCoord), 0);
    vec3 light = vec3(0.0);
    vec4 c = iCurrentCursor;
    if (iCursorVisible != 0 && min(c.z, c.w) > 0.0) {
        float fh = c.z > c.w ? c.z * 2.2 : c.w;
        float age = iTime - iTimeCursorChange;
        if (paint(color, fragCoord, c, fh, age)) {
            fragColor = color;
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
    fragColor = vec4(min(shown * cover + light * (1.0 - cover), 1.0), cover);
}
