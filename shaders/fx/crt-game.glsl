// ghostty-fx: Game CRT
// ghostty-fx-config: cursor-style = block
// ghostty-fx-cursor: cursor/grain.glsl
// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):
// external 0.01 W, with highlights 0.50 W; built-in 2.49 W, with highlights 9.82 W.
// Highlights: text the apps mark glows or stands out (see "Marked text"
// below); HIGHLIGHTS false leaves it out, as when running light. Marked text is lit like a game's highlighted menu entry:
// in stronger colors, with ghosts of it in its own color drifting and glitching around it.
// In-game CRT shader
// Author: sarphiv
// License: CC BY-NC-SA 4.0
// Description:
//   Shader for Ghostty with a focus on being usable while looking like a stylized CRT terminal from a modern video game.

// Based on:
//   1. https://gist.github.com/mitchellh/39d62186910dcc27cad097fed16eb882 (forces the choice of license)
//   2. https://gist.github.com/qwerasd205/c3da6c610c8ffe17d6d2d3cc7068f17f
//   3. https://gist.github.com/seanwcom/0fbe6b270aaa5f28823e053d3dbb14ca
//   4. https://www.shadertoy.com/view/ltB3zD



// Settings:
// How straight the terminal is in each axis
// (x, y) \in R^2 : x, y > 0
#define CURVE 11.5, 9.5 // was 13.0, 11.0 (lower = more curved)

// How far apart the different colors are from each other
// x \in R
#define COLOR_FRINGING_SPREAD 0.1

// How much the ghost images are spread out
// x \in R : x >= 0
#define GHOSTING_SPREAD 0.75
// How visible ghost images are
// x \in R : x >= 0
#define GHOSTING_STRENGTH 0.1

// How much of the non-linearly darkened colors are mixed in
// [0, 1]
#define DARKEN_MIX 0.4

// How far in the vignette spreads
// x \in R : x >= 0
#define VIGNETTE_SPREAD 0.4
// How bright the vignette is
// x \in R : x >= 0
#define VIGNETTE_BRIGHTNESS 20.0

// Tint all colors
// [0, 1]^3
#define TINT 0.93, 1.00, 0.96

// How visible the scan line effect is
// NOTE: Technically these are not scan lines, but rather the lack of them
// [0, 1]
#define SCAN_LINES_STRENGTH 0.20
// How bright the spaces between the lines are
// [0, 1]
#define SCAN_LINES_VARIANCE 0.35
// Pixels per scan line effect
// x \in R : x > 0
#define SCAN_LINES_PERIOD 4.0

// How visible the aperture grille is
// x \in R : x >= 0
#define APERTURE_GRILLE_STRENGTH 0.3
// Pixels per aperture grille
// x \in R : x > 0
#define APERTURE_GRILLE_PERIOD 2.0

// How much the screen flickers
// x \in R : x >= 0
#define FLICKER_STRENGTH 0.04
// How fast the screen flickers
// x \in R : x > 0
#define FLICKER_FREQUENCY 15.0

// How much noise is added to filled areas
// [0, 1]
#define NOISE_CONTENT_STRENGTH 0.25
// How much noise is added everywhere
// [0, 1]
#define NOISE_UNIFORM_STRENGTH 0.25

// How big the bloom is
// x \in R : x >= 0
#define BLOOM_SPREAD 8.0
// How visible the bloom is
// [0, 1]
#define BLOOM_STRENGTH 0.004

// Marked text: how much more saturated and brighter, and its ghosts (the
// bloom's taps on its stems)
#define MARK_SATURATION 1.2
#define MARK_BOOST 0.1
#define MARK_BLOOM 0.5
// they drift, each circling slowly at its own pace: how far, in steps
// of the bloom's spread, and how fast
const float MARK_GHOST_DRIFT = 0.3;
const float MARK_GHOST_SPEED = 0.8;
// and glitch: now and then a ghost snaps off to a spot nearby and holds it
// a moment (how far, in steps of the spread; how often it may, per second;
// the share of those moments it does), and in short bursts it jitters
// (how far; the share of time)
const float MARK_GHOST_JUMP = 0.9;
const float MARK_GHOST_JUMP_RATE = 2.5;
const float MARK_GHOST_JUMP_SHARE = 0.3;
const float MARK_GHOST_JITTER = 0.25;
const float MARK_GHOST_JITTER_SHARE = 0.12;
// which of the bloom's taps, nearest first, make ghosts: from the second,
// as the nearest sits so close it reads as a blurred copy of the text, and
// how fast the farther ones fade: a ghost's weight is the tap's to this power
const int MARK_GHOST_FIRST = 1;
const int MARK_GHOSTS = 18;
const float MARK_GHOST_FADE = 2.0;

// Backgrond opacity
// [0, 1]
#define BACKGROUND_OPACITY 1.0


// Disabled values for when the settings are not defined
#ifndef COLOR_FRINGING_SPREAD
#define COLOR_FRINGING_SPREAD 0.0
#endif

#if !defined(GHOSTING_SPREAD) || !defined(GHOSTING_STRENGTH)
#undef GHOSTING_SPREAD
#undef GHOSTING_STRENGTH
#define GHOSTING_SPREAD 0.0
#define GHOSTING_STRENGTH 0.0
#endif

#ifndef DARKEN_MIX
#define DARKEN_MIX 0.0
#endif

#if !defined(VIGNETTE_SPREAD) || !defined(VIGNETTE_BRIGHTNESS)
#undef VIGNETTE_SPREAD
#undef VIGNETTE_BRIGHTNESS
#define VIGNETTE_SPREAD 0.0
#define VIGNETTE_BRIGHTNESS 1.0
#endif

#ifndef TINT
#define TINT 1.00, 1.00, 1.00
#endif

#if !defined(SCAN_LINES_STRENGTH) || !defined(SCAN_LINES_VARIANCE) || !defined(SCAN_LINES_PERIOD)
#undef SCAN_LINES_STRENGTH
#undef SCAN_LINES_VARIANCE
#undef SCAN_LINES_PERIOD
#define SCAN_LINES_STRENGTH 0.0
#define SCAN_LINES_VARIANCE 1.0
#define SCAN_LINES_PERIOD 1.0
#endif

#if !defined(APERTURE_GRILLE_STRENGTH) || !defined(APERTURE_GRILLE_PERIOD)
#undef APERTURE_GRILLE_STRENGTH
#undef APERTURE_GRILLE_PERIOD
#define APERTURE_GRILLE_STRENGTH 0.0
#define APERTURE_GRILLE_PERIOD 1.0
#endif

#if !defined(FLICKER_STRENGTH) || !defined(FLICKER_FREQUENCY)
#undef FLICKER_STRENGTH
#undef FLICKER_FREQUENCY
#define FLICKER_STRENGTH 0.0
#define FLICKER_FREQUENCY 1.0
#endif

#if !defined(NOISE_CONTENT_STRENGTH) || !defined(NOISE_UNIFORM_STRENGTH)
#undef NOISE_CONTENT_STRENGTH
#undef NOISE_UNIFORM_STRENGTH
#define NOISE_CONTENT_STRENGTH 0.0
#define NOISE_UNIFORM_STRENGTH 0.0
#endif

#if !defined(BLOOM_SPREAD) || !defined(BLOOM_STRENGTH)
#undef BLOOM_SPREAD
#undef BLOOM_STRENGTH
#define BLOOM_SPREAD 0.0
#define BLOOM_STRENGTH 0.0
#endif

#ifndef BACKGROUND_OPACITY
#define BACKGROUND_OPACITY 1.0
#endif



// Constants:
#define PI 3.1415926535897932384626433832795
#define PHI 1.61803398874989484820459

#ifdef BLOOM_SPREAD
// Golden spiral samples used for bloom.
//   [x, y, weight] weight is inverse of distance.
const vec3[24] bloomSamples = {
    vec3( 0.1693761725038636,  0.9855514761735895,  1),
    vec3(-1.333070830962943,   0.4721463328627773,  0.7071067811865475),
    vec3(-0.8464394909806497, -1.51113870578065,    0.5773502691896258),
    vec3( 1.554155680728463,  -1.2588090085709776,  0.5),
    vec3( 1.681364377589461,   1.4741145918052656,  0.4472135954999579),
    vec3(-1.2795157692199817,  2.088741103228784,   0.4082482904638631),
    vec3(-2.4575847530631187, -0.9799373355024756,  0.3779644730092272),
    vec3( 0.5874641440200847, -2.7667464429345077,  0.35355339059327373),
    vec3( 2.997715703369726,   0.11704939884745152, 0.3333333333333333),
    vec3( 0.41360842451688395, 3.1351121305574803,  0.31622776601683794),
    vec3(-3.167149933769243,   0.9844599011770256,  0.30151134457776363),
    vec3(-1.5736713846521535, -3.0860263079123245,  0.2886751345948129),
    vec3( 2.888202648340422,  -2.1583061557896213,  0.2773500981126146),
    vec3( 2.7150778983300325,  2.5745586041105715,  0.2672612419124244),
    vec3(-2.1504069972377464,  3.2211410627650165,  0.2581988897471611),
    vec3(-3.6548858794907493, -1.6253643308191343,  0.25),
    vec3( 1.0130775986052671, -3.9967078676335834,  0.24253562503633297),
    vec3( 4.229723673607257,   0.33081361055181563, 0.23570226039551587),
    vec3( 0.40107790291173834, 4.340407413572593,   0.22941573387056174),
    vec3(-4.319124570236028,   1.159811599693438,   0.22360679774997896),
    vec3(-1.9209044802827355, -4.160543952132907,   0.2182178902359924),
    vec3( 3.8639122286635708, -2.6589814382925123,  0.21320071635561041),
    vec3( 3.3486228404946234,  3.4331800232609,     0.20851441405707477),
    vec3(-2.8769733643574344,  3.9652268864187157,  0.20412414523193154)
};
#endif



// Functions:
float gold_v2_noise(in vec2 xy, in float seed)
{
    return fract(sin(distance(xy*PHI, xy)*seed)*xy.x*xy.y);
}


// Terminal content over the terminal's background color: cells with the default
// background come through transparent, so without this they turn black,
// while apps that paint their own background (OpenCode, nvim) look lit.
// "Hash without sine" (Dave Hoskins): random for large inputs too.
vec2 hash22(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

vec4 screen(vec2 uv) {
    vec4 c = texture(iChannel0, uv);
    return vec4(c.rgb + iBackgroundColor * (1.0 - c.a), 1.0);
}

// ---------- Marked text ----------
// Text the apps mark (tmux, fish, nvim, Claude's statusline) comes in a theme
// color moved a few steps in blue, which looks the same: see "Marked text" in
// aoc.glsl, where this comes from. tools/shader.py check keeps MARKERS in step
// with the hex in their comments. HIGHLIGHTS false leaves all of it out.
// Here marked letters are told by their stems alone: a pixel in a marker's
// own color, one read where telling their soft edges takes a dozen and a
// fit to every theme color (as aoc.glsl does). The edges stay as other text.
const bool HIGHLIGHTS = true;
const int MARKER_COUNT = 5;
const vec3 MARKERS[MARKER_COUNT] = vec3[](
    vec3(178.86, 225.31, 172.27), // #a6e3a7 = green #a6e3a1: tmux session, Claude's cost and context
    vec3(206.64, 213.71, 246.93), // #cdd6fa = text #cdd6f4: tmux's active tab, fish commands
    vec3(145.85, 178.78, 238.74), // #89b4f4 = blue #89b4fa: nvim functions
    vec3(245.12, 226.81, 186.16), // #f9e2b5 = yellow #f9e2af: nvim types
    vec3(182.47, 189.70, 242.92)  // #b4bef8 = lavender #b4befe: Claude's project directory
);
// One pixel of the screen, unfiltered, as Ghostty drew it (premultiplied).
vec4 markTexel(vec2 p) {
    ivec2 size = ivec2(iResolution.xy) - 1;
    return texelFetch(iChannel0, clamp(ivec2(floor(p)), ivec2(0), size), 0);
}

// A color as one number, its channels rounded to steps of 255.
uint markKey(vec4 c) {
    uvec4 u = uvec4(clamp(c, 0.0, 1.0) * 255.0 + 0.5);
    return u.r | (u.g << 8) | (u.b << 16) | (u.a << 24);
}

// Whether a pixel is a marker's own color: fully covered by marked text.
bool isMarker(vec4 P) {
    if (P.a < 0.999) return false; // markers are opaque, glass is not
    uint k = markKey(P); // a key compare is cheaper than a color compare
    for (int i = 0; i < MARKER_COUNT; i++) {
        if (k == markKey(vec4(MARKERS[i] / 255.0, 1.0))) return true;
    }
    return false;
}

// ---------- end of marked text ----------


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

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    // Get texture coordinates; sizes in pixels are at 1x, as are the mask's
    // and the noise's coordinates
    float ps = pixelScale();
    vec2 grid = fragCoord.xy / ps;
    vec2 uv = fragCoord.xy / iResolution.xy;

#ifdef CURVE
    // Curve texture coordinates to mimic non-flat CRT monior
    uv = (uv - 0.5) * 2.0;
    uv.xy *= 1.0 + pow((abs(vec2(uv.y, uv.x)) / vec2(CURVE)), vec2(2.0));
    uv = (uv / 2.0) + 0.5;
#endif


    // marked text, by its stems (see "Marked text")
    float marked = HIGHLIGHTS && isMarker(markTexel(uv * iResolution.xy)) ? 1.0 : 0.0;

    // Retrieve colors from appropriate locations
    fragColor.r = screen( vec2(uv.x + 0.0003 * COLOR_FRINGING_SPREAD, uv.y + 0.0003 * COLOR_FRINGING_SPREAD)).x;
    fragColor.g = screen( vec2(uv.x + 0.0000 * COLOR_FRINGING_SPREAD, uv.y - 0.0006 * COLOR_FRINGING_SPREAD)).y;
    fragColor.b = screen( vec2(uv.x - 0.0006 * COLOR_FRINGING_SPREAD, uv.y + 0.0000 * COLOR_FRINGING_SPREAD)).z;
    fragColor.a = screen( uv).a;


    // Add faint ghost images
    fragColor.r += 0.04 * GHOSTING_STRENGTH * screen( GHOSTING_SPREAD * vec2(+0.025, -0.027) + uv.xy).x;
    fragColor.g += 0.02 * GHOSTING_STRENGTH * screen( GHOSTING_SPREAD * vec2(-0.022, -0.020) + uv.xy).y;
    fragColor.b += 0.04 * GHOSTING_STRENGTH * screen( GHOSTING_SPREAD * vec2(-0.020, -0.018) + uv.xy).z;


    float grey = dot(fragColor.rgb, vec3(0.299, 0.587, 0.114));
    fragColor.rgb = mix(vec3(grey), fragColor.rgb, 1.0 + MARK_SATURATION * marked) * (1.0 + MARK_BOOST * marked);

    // Quadratically darken everything
    fragColor.rgb = mix(fragColor.rgb, fragColor.rgb*fragColor.rgb, DARKEN_MIX);


    // Vignette effect
    // NOTE: Clamp necessary because of curve effect
    vec2 vignette = max(uv * (1.0 - uv), 0.0);
    float falloff = VIGNETTE_SPREAD > 0.0 ? pow(vignette.x * vignette.y, VIGNETTE_SPREAD) : 1.0;
    fragColor.rgb *= VIGNETTE_BRIGHTNESS * falloff;


    // Tint all colors
    fragColor.rgb *= vec3(TINT);


    // NOTE: At this point, RGB values may be above 1


    // Add scan lines effect
    fragColor.rgb *= mix(
        1.0,
        SCAN_LINES_VARIANCE/2.0*(1.0 + sin(2*PI* uv.y * iResolution.y/(SCAN_LINES_PERIOD * ps))),
        SCAN_LINES_STRENGTH
    );


    // Add aperture grille
    int apertureGrilleStep = int(8 * mod(grid.x, APERTURE_GRILLE_PERIOD) / APERTURE_GRILLE_PERIOD);
    float apertureGrilleMask;

    if (apertureGrilleStep < 3)
        apertureGrilleMask = 0.0;
    else if (apertureGrilleStep < 4)
        apertureGrilleMask = mod(8.0*grid.x, APERTURE_GRILLE_PERIOD) / APERTURE_GRILLE_PERIOD;
    else if (apertureGrilleStep < 7)
        apertureGrilleMask = 1.0;
    else if (apertureGrilleStep < 8)
        apertureGrilleMask = mod(-8.0*grid.x, APERTURE_GRILLE_PERIOD) / APERTURE_GRILLE_PERIOD;

    fragColor.rgb *= 1.0 - APERTURE_GRILLE_STRENGTH*apertureGrilleMask;


    // Add flicker
    fragColor *= 1.0 - FLICKER_STRENGTH/2.0*(1.0 + sin(2*PI*FLICKER_FREQUENCY*iTime));


    // Add noise
    // NOTE: Hard-coded noise distributions
    float noise = smoothstep(0.4, 0.6, gold_v2_noise(floor(grid) + 0.5, fract(iTime*0.001)));
    fragColor.rgb *= clamp(noise + 1.0 - NOISE_CONTENT_STRENGTH, 0.0, 1.0);
    fragColor.rgb = clamp(fragColor.rgb + noise * NOISE_UNIFORM_STRENGTH / 100, 0.0, 1.0);


    // NOTE: At this point, RGB values are again within [0, 1]


    // Remove output outside of screen bounds
    // if (uv.x < 0.0 || uv.x > 1.0)
    //     fragColor.rgb *= 0.0;
    // if (uv.y < 0.0 || uv.y > 1.0)
    //     fragColor.rgb *= 0.0;


#ifdef BLOOM_SPREAD
    // Add bloom
    vec2 step = BLOOM_SPREAD * ps * vec2(1.414) / iResolution.xy;

    for (int i = 0; i < 24; i++) {
        vec3 bloomSample = bloomSamples[i];
        vec4 neighbor = screen( uv + bloomSample.xy * step);
        float luminance = 0.299 * neighbor.r + 0.587 * neighbor.g + 0.114 * neighbor.b;

        fragColor += luminance * bloomSample.z * neighbor * BLOOM_STRENGTH;
        // marked text's ghosts: each of the nearer taps on a marked stem
        // adds one, in its color, the tap drifting on a small circle at a
        // pace and phase of its own (sine and cosine of one angle, which the
        // GPU works out together), now and then snapping off or jittering
        if (HIGHLIGHTS && i >= MARK_GHOST_FIRST && i < MARK_GHOSTS) {
            float f = float(i), t = mod(iTime, 600.0);
            float a = t * MARK_GHOST_SPEED * (1.0 + 0.13 * f) + f * 2.1;
            vec2 drift = vec2(sin(a), cos(a)) * MARK_GHOST_DRIFT;
            // its moment: each ghost on its own clock, so they glitch apart
            float m = floor(t * MARK_GHOST_JUMP_RATE * (0.7 + 0.06 * f) + f * 0.37);
            vec2 h = hash22(vec2(f * 7.0, m));
            if (h.x < MARK_GHOST_JUMP_SHARE)
                drift += (hash22(vec2(m, f * 13.0)) - 0.5) * 2.0 * MARK_GHOST_JUMP;
            if (h.y < MARK_GHOST_JITTER_SHARE)
                drift += (hash22(vec2(f * 3.0, floor(t * 40.0))) - 0.5) * 2.0 * MARK_GHOST_JITTER;
            vec2 tap = uv + (bloomSample.xy + drift) * step;
            vec4 P = markTexel(tap * iResolution.xy);
            if (isMarker(P)) fragColor.rgb += P.rgb * pow(bloomSample.z, MARK_GHOST_FADE) * MARK_BLOOM;
        }
    }

    fragColor = clamp(fragColor, 0.0, 1.0);
#endif


    // Set background opacity
    fragColor = vec4(fragColor.rgb * fragColor.a * BACKGROUND_OPACITY, BACKGROUND_OPACITY);
}
