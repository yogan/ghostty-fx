// ghostty-fx: Amber CRT
// ghostty-fx-config: cursor-style = block
// ghostty-fx-cursor: cursor/power.glsl
// Power: 604 mW of GPU more than effects off: about 8% less time on
// battery for a Mac that otherwise draws 7.2 W (M4 Pro, December 2026; see
// fx/README.md, Battery cost).
// Original shader collected from: https://www.shadertoy.com/view/WsVSzV
// Licensed under Shadertoy's default since the original creator didn't provide any license. (CC BY NC SA 3.0)
// Slight modifications were made to give a green-ish effect.

// This shader was modified by April Hall (arithefirst)
// Sourced from https://github.com/m-ahdal/ghostty-shaders/blob/main/retro-terminal.glsl
// Amber variant for ghostty-fx: monochrome amber phosphor, like an old
// amber terminal (luminance mapped to amber, so syntax colors become shades),
// with phosphor bloom (sampling pattern from bloom.glsl by qwerasd205),
// more curvature and stronger scanlines than crt-color.
// Changes made (bettercrt):
// - Removed tint
// - Made the boundaries match ghostty's background color

float warp = 0.35; // simulate curvature of CRT monitor (crt-color: 0.25)
float scan = 0.50; // simulate darkness between scanlines
const float SCAN_STRENGTH = 0.45; // crt-color: 0.25
const float SCAN_SIZE = 2.0; // line thickness and spacing, 1.0 = crt-color

const vec3 AMBER = vec3(1.0, 0.69, 0.0);
const vec3 SCREEN = vec3(0.035, 0.02, 0.0); // unlit phosphor; the effect is opaque on purpose
const float BLOOM_STRENGTH = 0.06; // glow around bright text
const float BLOOM_RADIUS = 2.0; // in pixels, scales the sample spiral
const float BLOOM_THRESHOLD = 0.2; // only brighter pixels glow

// Analog imperfections of an older tube than Green Monochrome's:
const float ROLL_STRENGTH = 0.05; // brighter band rolling down the screen
const float ROLL_SPEED = 0.05; // screens per second (green: 0.08)
const float HUM_STRENGTH = 0.06; // wide, darker mains-hum bar drifting up
const float HUM_SPEED = 0.02; // screens per second
const float SMEAR = 0.35; // limited bandwidth: bright text trails off to the right
const float SMEAR_PX = 3.0; // trail length in pixels
const float FLICKER = 0.02; // brightness flicker
const float FLICKER_SPEED = 6.0; // random changes per second
const float VIGNETTE = 0.4; // how much darker the very edge is, following the curvature
const float VIGNETTE_WIDTH = 0.15; // fading band, as a fraction of the screen

// Golden spiral samples, [x, y, weight], weight is inverse of distance (from bloom.glsl).
const vec3[24] samples = {
  vec3(0.1693761725038636, 0.9855514761735895, 1),
  vec3(-1.333070830962943, 0.4721463328627773, 0.7071067811865475),
  vec3(-0.8464394909806497, -1.51113870578065, 0.5773502691896258),
  vec3(1.554155680728463, -1.2588090085709776, 0.5),
  vec3(1.681364377589461, 1.4741145918052656, 0.4472135954999579),
  vec3(-1.2795157692199817, 2.088741103228784, 0.4082482904638631),
  vec3(-2.4575847530631187, -0.9799373355024756, 0.3779644730092272),
  vec3(0.5874641440200847, -2.7667464429345077, 0.35355339059327373),
  vec3(2.997715703369726, 0.11704939884745152, 0.3333333333333333),
  vec3(0.41360842451688395, 3.1351121305574803, 0.31622776601683794),
  vec3(-3.167149933769243, 0.9844599011770256, 0.30151134457776363),
  vec3(-1.5736713846521535, -3.0860263079123245, 0.2886751345948129),
  vec3(2.888202648340422, -2.1583061557896213, 0.2773500981126146),
  vec3(2.7150778983300325, 2.5745586041105715, 0.2672612419124244),
  vec3(-2.1504069972377464, 3.2211410627650165, 0.2581988897471611),
  vec3(-3.6548858794907493, -1.6253643308191343, 0.25),
  vec3(1.0130775986052671, -3.9967078676335834, 0.24253562503633297),
  vec3(4.229723673607257, 0.33081361055181563, 0.23570226039551587),
  vec3(0.40107790291173834, 4.340407413572593, 0.22941573387056174),
  vec3(-4.319124570236028, 1.159811599693438, 0.22360679774997896),
  vec3(-1.9209044802827355, -4.160543952132907, 0.2182178902359924),
  vec3(3.8639122286635708, -2.6589814382925123, 0.21320071635561041),
  vec3(3.3486228404946234, 3.4331800232609, 0.20851441405707477),
  vec3(-2.8769733643574344, 3.9652268864187157, 0.20412414523193154)
  };

// Terminal content over the terminal's background color: cells with the default
// background come through transparent, so without this they turn black,
// while apps that paint their own background (OpenCode, nvim) look lit.
vec4 screen(vec2 uv) {
    vec4 c = texture(iChannel0, uv);
    return vec4(c.rgb + iBackgroundColor * (1.0 - c.a), 1.0);
}

// Smooth random value in [-1, 1] over time, for an irregular flicker.
float flickerNoise(float t) {
    float i = floor(t);
    float f = fract(t);
    float a = fract(sin(i * 12.9898) * 43758.5453);
    float b = fract(sin((i + 1.0) * 12.9898) * 43758.5453);
    return mix(a, b, f * f * (3.0 - 2.0 * f)) * 2.0 - 1.0;
}

// Darker toward the edges of the curved screen (uv is the warped position):
// full brightness inside, fading over the outer VIGNETTE_WIDTH to 1 - strength.
float vignette(vec2 uv, float strength) {
    vec2 e = min(clamp(uv, 0.0, 1.0), 1.0 - clamp(uv, 0.0, 1.0)); // distance to nearest edges
    float inside = smoothstep(0.0, VIGNETTE_WIDTH, e.x) * smoothstep(0.0, VIGNETTE_WIDTH, e.y);
    return mix(1.0 - strength, 1.0, inside);
}

float lum(vec3 c) {
    return dot(c, vec3(0.299, 0.587, 0.114));
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    // squared distance from center
    vec2 uv = fragCoord / iResolution.xy;
    vec2 dc = abs(0.5 - uv);
    dc *= dc;

    // warp the fragment coordinates
    uv.x -= 0.5; uv.x *= 1.0 + (dc.y * (0.3 * warp)); uv.x += 0.5;
    uv.y -= 0.5; uv.y *= 1.0 + (dc.x * (0.4 * warp)); uv.y += 0.5;

    // determine if we are drawing in a scanline (from the warped position, so
    // the lines bend with the screen)
    float apply = abs(sin(uv.y * iResolution.y / SCAN_SIZE) * SCAN_STRENGTH * scan);

    // monochrome amber: brightness of the original color
    vec4 src = screen(uv);
    float l = pow(lum(src.rgb), 0.8) * 1.2;

    // bloom: add brightness of nearby bright pixels
    vec2 stepUV = vec2(BLOOM_RADIUS) / iResolution.xy;
    float glow = 0.0;
    for (int i = 0; i < 24; i++) {
        float sl = lum(screen( uv + samples[i].xy * stepUV).rgb);
        if (sl > BLOOM_THRESHOLD) glow += sl * samples[i].z;
    }
    l += glow * BLOOM_STRENGTH;

    // smear: each pixel picks up a fading copy of what is left of it
    float trail = 0.0;
    for (int i = 1; i <= 3; i++) {
        vec2 o = vec2(float(i) * SMEAR_PX / 3.0 / iResolution.x, 0.0);
        trail = max(trail, lum(screen(uv - o).rgb) * (1.0 - float(i) / 4.0));
    }
    l = max(l, trail * SMEAR * 1.2);

    // rolling refresh band, mains hum bar, flicker
    float band = 1.0 - fract(uv.y + iTime * ROLL_SPEED);
    float hum = 0.5 + 0.5 * sin((uv.y - iTime * HUM_SPEED) * 6.2832);
    l *= 1.0 + ROLL_STRENGTH * smoothstep(0.85, 1.0, band)
             - HUM_STRENGTH * hum
             + FLICKER * flickerNoise(iTime * FLICKER_SPEED);

    // mix the amber color with the scanline intensity
    fragColor = vec4(mix(SCREEN + AMBER * l, vec3(0.0), apply) * vignette(uv, VIGNETTE), 1.0);
}
