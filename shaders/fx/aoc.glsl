// ghostty-fx: Advent of Code
// ghostty-fx-config: cursor-color = #ffff66
// ghostty-fx-config: cursor-text = #0f0f23
// ghostty-fx-cursor: cursor/stars.glsl
// Advent of Code mood for December coding (own shader):
// - the background turns the site's deep navy; text keeps its own colors, so
//   syntax highlighting stays as it is, with only a soft glow in each text's
//   own color, like the site's text-shadow,
// - snow falls in three layers, only on empty background, never over text,
// - a few gold stars twinkle in the background,
// - a string of fairy lights hangs along the top edge, chasing slowly.
// Text never moves. The background stays glass, tinting what is behind the
// window navy, a little denser than Ghostty's background-opacity (BG_TINT).
// The navy and the glow only apply on a dark theme; on a light one the snow is
// drawn darker so it stays visible.

const vec3 NAVY = vec3(0.059, 0.059, 0.137); // #0f0f23
const vec3 GOLD = vec3(1.0, 1.0, 0.4); // #ffff66
const float BG_TINT = 0.25; // how far the navy tints what is behind the window:
                            // 0 = Ghostty's background-opacity, 1 = opaque
const float GLOW = 0.35; // glow around text in its own color
const float GLOW_RADIUS = 2.5; // in screen pixels
const float SNOW = 1.0; // overall snow brightness
const float STARS = 0.7; // brightness of the twinkling background stars
const float STAR_DENSITY = 0.05; // share of 96 px cells with a star
const float LIGHTS = 0.9; // fairy light brightness
const float LIGHT_SPACING = 56.0; // screen pixels between bulbs
const float WIRE_Y = 3.0; // wire's highest point, pixels below the top edge
const float SAG = 6.0; // how far the wire sags between bulbs
const float BULB = 2.6; // bulb radius
const float CHASE = 1.6; // chase steps per second

float hash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float lum(vec3 c) {
    return dot(c, vec3(0.299, 0.587, 0.114));
}

// Terminal content over the terminal's background color.
vec3 screen(vec2 uv) {
    vec4 c = texture(iChannel0, uv);
    return c.rgb + iBackgroundColor * (1.0 - c.a);
}

// One snow layer; y grows downward, so falling adds to y. The pattern repeats
// after ROWS cells, and the clock wraps exactly then, so the wrap is seamless.
float snowLayer(vec2 frag, float size, float speed, float radius, float density, float seed) {
    const float ROWS = 64.0;
    float period = ROWS * size / speed;
    float fall = speed * mod(iTime + seed * 97.0, period);
    vec2 q = vec2(frag.x, frag.y - fall);
    vec2 cell = floor(q / size);
    vec2 id = vec2(cell.x, mod(cell.y, ROWS)) + seed * 13.7;
    if (hash(id) > density) return 0.0;
    vec2 center = (cell + 0.3 + 0.4 * vec2(hash(id + 1.7), hash(id + 4.1))) * size;
    // sway with the flake's height on screen, so it is continuous over the wrap
    float onScreen = center.y + fall;
    center.x += sin(onScreen / (size * 1.7) + hash(id + 8.3) * 6.28) * size * 0.25;
    float d = distance(q, center);
    float r = radius * mix(0.7, 1.3, hash(id + 2.9));
    return (1.0 - smoothstep(r - 0.5, r + 0.7, d)) + exp(-d / (r * 1.5)) * 0.25;
}

// Four-pointed sparkle, like the site's "*" stars when they twinkle.
float sparkle(vec2 d, float size) {
    vec2 a = abs(d) / size;
    float arms = exp(-a.x * 6.0) * exp(-a.y * 0.9) + exp(-a.y * 6.0) * exp(-a.x * 0.9);
    return arms + exp(-length(d) / (size * 0.25)) * 0.6;
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    vec2 res = iResolution.xy;
    vec2 uv = fragCoord / res;
    vec4 src = texture(iChannel0, uv);
    vec3 bg = iBackgroundColor;
    vec3 col = src.rgb + bg * (1.0 - src.a);
    float dark = 1.0 - smoothstep(0.35, 0.6, lum(bg));

    // how much text there is here: 0 = background (or a panel close to it), 1 = text
    float ink = smoothstep(0.06, 0.22, distance(col, bg));
    float empty = 1.0 - ink;

    // navy background: shift what is close to the background color, never text
    col += (NAVY - bg) * empty * dark;

    // soft glow around text, in the text's own color
    vec3 glow = vec3(0.0);
    for (int i = 0; i < 12; i++) {
        float a = float(i) * 0.5236;
        vec2 dir = vec2(cos(a), sin(a)) / res;
        vec3 s1 = screen(uv + dir * GLOW_RADIUS);
        vec3 s2 = screen(uv + dir * GLOW_RADIUS * 2.2);
        glow += s1 * smoothstep(0.06, 0.22, distance(s1, bg)) * 0.6;
        glow += s2 * smoothstep(0.06, 0.22, distance(s2, bg)) * 0.3;
    }
    // Added light (dark theme), premultiplied: it adds to the glass instead of
    // being mixed into the navy, so it keeps its glow on any wallpaper.
    vec3 light = glow / 10.8 * GLOW * empty * dark;

    // snow, far to near
    float snow = snowLayer(fragCoord, 26.0, 16.0, 0.8, 0.10, 0.0) * 0.3
               + snowLayer(fragCoord, 40.0, 28.0, 1.3, 0.10, 1.0) * 0.55
               + snowLayer(fragCoord, 64.0, 45.0, 2.2, 0.09, 2.0) * 0.85;
    snow = clamp(snow * SNOW, 0.0, 1.0) * empty;
    vec3 flake = mix(vec3(0.35, 0.45, 0.6), vec3(0.85, 0.92, 1.0), dark);

    // twinkling gold stars, fixed in place
    float time = mod(iTime, 600.0);
    vec2 starCell = floor(fragCoord / 96.0);
    float star = 0.0;
    if (hash(starCell + 51.3) < STAR_DENSITY) {
        vec2 pos = (starCell + 0.2 + 0.6 * vec2(hash(starCell + 3.3), hash(starCell + 7.7))) * 96.0;
        float tw = pow(0.5 + 0.5 * sin(time * mix(0.6, 1.4, hash(starCell + 9.1)) + hash(starCell) * 6.28), 6.0);
        star = sparkle(fragCoord - pos, 3.0 + 3.0 * tw) * (0.15 + 0.85 * tw) * STARS * empty;
    }

    // fairy lights along the top edge
    float lights = 0.0; // bulb coverage
    float wire = 0.0;
    vec3 bulbs = vec3(0.0);
    vec3 wireColor = vec3(0.1, 0.35, 0.15);
    if (fragCoord.y < WIRE_Y + SAG + BULB * 2.0 + 24.0) {
        float seg = floor(fragCoord.x / LIGHT_SPACING);
        float f = fract(fragCoord.x / LIGHT_SPACING);
        float wireY = WIRE_Y + SAG * 4.0 * f * (1.0 - f);
        wire = (1.0 - smoothstep(0.4, 1.2, abs(fragCoord.y - wireY))) * 0.55;
        // the bulbs near this pixel: this segment's and its neighbours'
        for (int k = -1; k <= 1; k++) {
            float s = seg + float(k);
            vec2 pos = vec2((s + 0.5) * LIGHT_SPACING, WIRE_Y + SAG + BULB + 1.0);
            float idx = mod(s, 4.0);
            vec3 c = idx < 0.5 ? vec3(1.0, 0.2, 0.2)
                   : idx < 1.5 ? vec3(0.2, 1.0, 0.3)
                   : idx < 2.5 ? vec3(0.35, 0.55, 1.0) : GOLD;
            float tick = floor(time * CHASE);
            float on = mod(s + tick, 4.0) < 0.5 ? 0.25 : 0.7 + 0.3 * hash(vec2(s, tick));
            float d = distance(fragCoord, pos);
            float bulb = 1.0 - smoothstep(BULB - 0.5, BULB + 0.6, d);
            bulbs += c * (bulb * on + exp(-d / 7.0) * 0.45 * on);
            lights = max(lights, bulb);
        }
        wire *= (1.0 - lights) * empty;
        bulbs *= LIGHTS * empty;
        lights *= LIGHTS * empty;
    }

    // glass stays glass: empty background is a navy tint over what is behind the
    // window, a little denser than Ghostty's own; text and opaque panels keep theirs
    float base = mix(mix(src.a, 1.0, BG_TINT), src.a, max(ink, step(0.999, src.a)));
    vec4 pm = vec4(min(col, 1.0) * base, base);

    // what covers the background: the wire always, everything on a light theme
    pm = mix(pm, vec4(wireColor, 1.0), wire);
    if (dark > 0.5) {
        light += flake * snow + GOLD * star + bulbs;
    } else {
        pm = mix(pm, vec4(flake, 1.0), snow);
        pm = mix(pm, vec4(GOLD * 0.75, 1.0), clamp(star, 0.0, 1.0));
        pm = mix(pm, vec4(bulbs / max(lights, 1e-3), 1.0), lights);
    }
    light = clamp(light, 0.0, 1.0);
    pm.rgb = min(pm.rgb + light, 1.0);
    pm.a = max(pm.a, max(light.r, max(light.g, light.b)));
    fragColor = pm;
}
