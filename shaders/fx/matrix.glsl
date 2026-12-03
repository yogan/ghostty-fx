// ghostty-fx: Matrix
// ghostty-fx-config: cursor-style = block
// ghostty-fx-cursor: cursor/glyphs.glsl
// Power: 597 mW of GPU more than effects off: about 8% less time on
// battery for a Mac that otherwise draws 7.2 W (M4 Pro, December 2026; see
// fx/README.md, Battery cost).
// Original shader collected from: https://www.shadertoy.com/view/WsVSzV
// Licensed under Shadertoy's default since the original creator didn't provide any license. (CC BY NC SA 3.0)
// Slight modifications were made to give a green-ish effect.

// This shader was modified by April Hall (arithefirst)
// Sourced from https://github.com/m-ahdal/ghostty-shaders/blob/main/retro-terminal.glsl
// Matrix for ghostty-fx (formerly "Retro Terminal", then "Green Monochrome"):
// the Amber CRT shader with a green phosphor
// and a later, flatter tube: less curvature, finer scanlines, less bloom, and
// a little of the window's transparency left. Monochrome: luminance mapped to
// green, so syntax colors become shades.
// Changes made (bettercrt):
// - Removed tint
// - Made the boundaries match ghostty's background color

float warp = 0.15; // simulate curvature of CRT monitor (crt-color: 0.25, crt-amber: 0.35)
float scan = 0.50; // simulate darkness between scanlines
const float SCAN_STRENGTH = 0.35; // crt-color: 0.25, crt-amber: 0.45
const float SCAN_SIZE = 1.5; // line thickness and spacing, 1.0 = crt-color, crt-amber: 2.0

const vec3 PHOSPHOR = vec3(0.25, 1.0, 0.45); // green, slightly toward yellow
const float BRIGHTNESS = 0.85; // crt-amber: 1.2
const float BLACK_LEVEL = 0.07;
const float TEXT_GAMMA = 0.65; // below 1 lifts dim text (comments) away from the background rain // input brightness that stays black: higher = more contrast

// Analog imperfections, all subtle:
const float ROLL_STRENGTH = 0.04; // brighter band slowly rolling down the screen
const float ROLL_SPEED = 0.08; // screens per second
const float FLICKER = 0.015; // brightness flicker
const float FLICKER_SPEED = 6.0; // random changes per second
const float VIGNETTE = 0.3; // how much darker the very edge is, following the curvature
const float VIGNETTE_WIDTH = 0.15; // fading band, as a fraction of the screen
const vec3 SCREEN = vec3(0.0, 0.003, 0.0015); // unlit phosphor
const float BG_ALPHA = 0.97; // how solid the background is; 1.0 = opaque
const float BLOOM_STRENGTH = 0.05; // glow around bright text (crt-amber: 0.06)
const float BLOOM_RADIUS = 2.2; // in pixels, scales the sample spiral
const float BLOOM_THRESHOLD = 0.2; // only brighter pixels glow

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
vec3 screen(vec4 c) {
    return c.rgb + iBackgroundColor * (1.0 - c.a);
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

    // monochrome green: brightness of the original color
    vec4 src = texture(iChannel0, uv);
    float l = pow(max(lum(screen(src)) - BLACK_LEVEL, 0.0) / (1.0 - BLACK_LEVEL), TEXT_GAMMA) * BRIGHTNESS;

    // bloom: add brightness of nearby bright pixels
    vec2 stepUV = vec2(BLOOM_RADIUS) / iResolution.xy;
    float glow = 0.0;
    for (int i = 0; i < 24; i++) {
        float sl = lum(screen(texture(iChannel0, uv + samples[i].xy * stepUV)));
        if (sl > BLOOM_THRESHOLD) glow += sl * samples[i].z;
    }
    l += glow * BLOOM_STRENGTH;

    // mix the amber color with the scanline intensity
    // rolling refresh band and flicker
    float band = 1.0 - fract(uv.y + iTime * ROLL_SPEED);
    l *= 1.0 + ROLL_STRENGTH * smoothstep(0.85, 1.0, band) + FLICKER * flickerNoise(iTime * FLICKER_SPEED);

    vec3 rgb = mix(SCREEN + PHOSPHOR * l, vec3(0.0), apply) * vignette(uv, VIGNETTE);

    // a bit see-through where the terminal background is, solid where text and
    // glow are (premultiplied alpha)
    float a = max(mix(BG_ALPHA, 1.0, src.a), clamp(max(rgb.r, max(rgb.g, rgb.b)), 0.0, 1.0));
    fragColor = vec4(rgb * a, a);
}
