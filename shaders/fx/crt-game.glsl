// ghostty-fx: Game CRT
// ghostty-fx-font: Mother Slab FX; 2x 18 pt; 1x 24 pt; file fonts/MotherSlabFX.ttf
// ghostty-fx-theme: themes/crt-game
// ghostty-fx-accent: orange
// ghostty-fx-config: cursor-style = block
// ghostty-fx-cursor: cursor/grain.glsl
// ghostty-fx-variants: Plain: ACCENTS=false, lighter
// Power (GPU over effects off; M5 Pro, December 2026; code 4887df19; see fx/README.md, Battery cost):
// external 0.45 W, Plain 0.21 W; built-in 2.36 W, Plain 0.96 W.
// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):
// external 0.93 W, Plain 0.44 W; built-in 10.5 W, Plain 1.53 W.
// Marked text: what the apps mark glows or stands out (see "Marked text"
// below); ACCENTS false leaves it out (its Plain variant). Marked text is lit like a game's highlighted menu entry:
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
// On a 1x monitor, whose edges are far wider: how flat it stays toward the
// middle (1 = as on Retina), and its spread there; the middle stays as bright
#define VIGNETTE_FLAT_1X 2.0
#define VIGNETTE_SPREAD_1X 0.3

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
// and now and then they glitch, for a spell: time runs in slots (so many
// seconds each, about), and some of them (the chance) hold a spell, at a
// random point in the slot and from very short to about a second long
// (shortest, longest; short ones more often), so spells come at very
// different intervals; between them the ghosts only float
const float MARK_GHOST_SPELL_SLOT = 1.6;
const float MARK_GHOST_SPELL_CHANCE = 0.3;
const float MARK_GHOST_SPELL_SHORTEST = 0.06;
const float MARK_GHOST_SPELL_LONGEST = 1.1;
// in a spell, each moment (so many per second, on average, at no beat) a
// share of the ghosts snaps off to a spot nearby and holds it (how far, in
// steps of the spread; the share, on average), and another share jitters
// through it (how far; its share)
const float MARK_GHOST_JUMP = 1.4;
const float MARK_GHOST_JUMP_RATE = 7.0;
const float MARK_GHOST_JUMP_SHARE = 0.5;
const float MARK_GHOST_JITTER = 0.3;
const float MARK_GHOST_JITTER_SHARE = 0.25;
// and some of the jittering ones (their share) flare up to so many times as
// bright, flickering
const float MARK_GHOST_FLARE_SHARE = 0.5;
const float MARK_GHOST_FLARE = 3.0;
// which of the bloom's taps, nearest first, make ghosts: from the second,
// as the nearest sits so close it reads as a blurred copy of the text, and
// how fast the farther ones fade: a ghost's weight is the tap's to this power
const int MARK_GHOST_FIRST = 1;
const int MARK_GHOSTS = 18;
const float MARK_GHOST_FADE = 2.0;

// On a jump (a long move, not typing), ghosts of the text around where the
// cursor lands blip out there, jittering, some flaring up, and fade: with or
// without marked text, as the text's own colors. For so long (seconds), so
// far around the new cell (across, and up and down, in cell heights), so
// many of them (of the bloom's taps, from the second, so their copies sit
// apart), how strong, how far they jitter (in steps of the spread), and the
// share that flares up to so many times as bright.
const float JUMP_GHOST_TIME = 0.4;
const vec2 JUMP_GHOST_REACH = vec2(7.0, 1.6);
const int JUMP_GHOSTS = 10;
const float JUMP_GHOST_STRENGTH = 1.8;
const float JUMP_GHOST_JITTER = 0.5;
const float JUMP_GHOST_FLARE_SHARE = 0.35;
const float JUMP_GHOST_FLARE = 3.0;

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
// The ghosts' glitches for a moment: a jump's direction and what decides it
// (x, y, -1 to 1; z, 0 to 1), from a small integer hash (PCG's output step).
// Drawn once per pixel, not per ghost: each ghost takes its own turn of it,
// as working it out for all 17 cost them a third more.
vec3 glitch(float n) {
    uint h = uint(n) * 747796405u + 2891336453u;
    h = ((h >> ((h >> 28u) + 4u)) ^ h) * 277803737u;
    h ^= h >> 22u;
    return vec3(float(h & 1023u), float((h >> 10u) & 1023u), float(h >> 22u)) / vec3(511.5, 511.5, 1023.0) - vec3(1.0, 1.0, 0.0);
}

vec4 screen(vec2 uv) {
    vec4 c = texture(iChannel0, uv);
    return vec4(c.rgb, 1.0);
}

// ---------- Marked text ----------
// Text the apps mark (tmux, fish, nvim, Claude's statusline): the theme draws it
// in an orange of its own, nvim's functions in a blue of theirs, and the cursor
// stage tags both (MARKERS in cursor/grain.glsl). ACCENTS false leaves all of it out.
const bool ACCENTS = true;
// One pixel of the screen, unfiltered, as Ghostty drew it (premultiplied).
vec4 markTexel(vec2 p) {
    ivec2 size = ivec2(iResolution.xy) - 1;
    return texelFetch(iChannel0, clamp(ivec2(floor(p)), ivec2(0), size), 0);
}

// The preceding cursor stage tagged exact stems in its unfiltered alpha.
bool isMarker(vec4 pixel) {
    return pixel.a > 0.999;
}

// ---------- end of marked text ----------


// Screen pixels per point: 1 on a 1x monitor, 2 on Retina, so that sizes in
// pixels (given for 1x) look the same on both. Ghostty does not say; the
// cursor does, keeping the font's height (1.32 em; an underline's from its
// width, 0.6 em), against a reference between the sizes Ghostty's windows get
// on each display: 29 pixels on a monitor at 22 pt, 45 on Retina at 17 pt (see
// Font size per display in fx/README.md). Rounded, so a few steps larger or
// smaller change nothing; 2 while the cursor gives no size.
const vec2 FONT_EM = vec2(0.6, 1.212); // a letter's width and line height, in em
const float CURSOR_HEIGHT_1X = 20.0 * FONT_EM.y;
float pixelScale() {
    // by the rectangle's shape: wider than tall is an underline (the style
    // switches before the rectangle does, as on nvim's r)
    float h = iCurrentCursor.z > iCurrentCursor.w ? iCurrentCursor.z * FONT_EM.y / FONT_EM.x : iCurrentCursor.w;
    if (h < 8.0 || h > 300.0) return 2.0;
    return max(1.0, floor(h / CURSOR_HEIGHT_1X + 0.5));
}

// The four pixels of a 2x2 block share their work through the screen-space
// derivatives: which neighbour is after this pixel, per axis,
// and the sum of a value over the block.
vec2 blockSide(vec2 fragCoord) { // per axis: +1 if the neighbour is after this pixel
    vec2 p = mod(floor(fragCoord), 2.0);
    float sx = (p.x == (dFdx(p.x) > 0.0 ? 0.0 : 1.0)) ? 1.0 : -1.0;
    float sy = (p.y == (dFdy(p.y) > 0.0 ? 0.0 : 1.0)) ? 1.0 : -1.0;
    return vec2(sx, sy);
}

vec3 quadSum(vec3 v, vec2 fragCoord) {
    vec2 s = blockSide(fragCoord);
    vec3 pair = 2.0 * v + s.x * dFdx(v);
    return 2.0 * pair + s.y * dFdy(pair);
}

vec4 quadSum4(vec4 v, vec2 fragCoord) {
    vec2 s = blockSide(fragCoord);
    vec4 pair = 2.0 * v + s.x * dFdx(v);
    return 2.0 * pair + s.y * dFdy(pair);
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
    float marked = ACCENTS && isMarker(markTexel(uv * iResolution.xy)) ? 1.0 : 0.0;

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
    if (ps < 1.5 && VIGNETTE_SPREAD > 0.0) {
        vec2 edge = 1.0 - pow(1.0 - 4.0 * vignette, vec2(VIGNETTE_FLAT_1X)); // 0 at the edge, 1 in the middle
        falloff = pow(edge.x * edge.y, VIGNETTE_SPREAD_1X) * pow(1.0 / 16.0, VIGNETTE_SPREAD);
    }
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

    // this moment's glitches, and this frame's jitter, shared by the ghosts
    float gt = mod(iTime, 600.0);
    // on two clocks, half the ghosts each, at a tempo that drifts (never
    // backwards: the wobbles together stay under the rate), so the moments
    // come at no beat
    // whether a spell is on: this slot's chance, start and length
    float slot = gt / MARK_GHOST_SPELL_SLOT + 0.3 * sin(gt * 0.9);
    vec3 spell = glitch(floor(slot) + 1777.0);
    float len = mix(MARK_GHOST_SPELL_SHORTEST, MARK_GHOST_SPELL_LONGEST, pow(spell.y * 0.5 + 0.5, 2.0)) / MARK_GHOST_SPELL_SLOT;
    float start = (spell.x * 0.5 + 0.5) * max(1.0 - len, 0.0);
    float on = spell.z < MARK_GHOST_SPELL_CHANCE && fract(slot) > start && fract(slot) < start + len ? 1.0 : 0.0;
    float ca = gt * MARK_GHOST_JUMP_RATE + 0.6 * sin(gt * 1.7) + 0.3 * sin(gt * 4.3 + 1.0);
    float cb = gt * MARK_GHOST_JUMP_RATE * 0.77 + 0.6 * sin(gt * 1.3 + 2.0) + 0.3 * sin(gt * 3.7);
    vec3 jumpA = glitch(floor(ca)), jumpB = glitch(floor(cb) + 3571.0);
    vec3 jitterG = glitch(floor(gt * 40.0) + 7919.0);
    // the ghosts a 2x2 block shares: each of its pixels reads every fourth,
    // from its own place in the block on
    vec2 bc = mod(floor(fragCoord), 2.0);
    int mine = int(bc.x + 2.0 * bc.y);
    vec3 ghosts = vec3(0.0);
    // the bloom, shared alike: each pixel of the block a quarter of the
    // points, the block adding them up (-21% plain offline, the same to the eye)
    vec4 bloom = vec4(0.0);
    for (int k = 0; k < 6; k++) {
        int i = 4 * k + mine;
        vec3 bloomSample = bloomSamples[i];
        vec4 neighbor = screen( uv + bloomSample.xy * step);
        float luminance = 0.299 * neighbor.r + 0.587 * neighbor.g + 0.114 * neighbor.b;

        bloom += luminance * bloomSample.z * neighbor * BLOOM_STRENGTH;
    }
    fragColor += quadSum4(bloom, fragCoord);
    // marked text's ghosts: each of the nearer taps on a marked stem
    // adds one, in its color, the tap drifting on a small circle at a
    // pace and phase of its own (sine and cosine of one angle, which the
    // GPU works out together), now and then snapping off or jittering
    // The four pixels of a 2x2 block read a quarter of them each, and the
    // block adds them up: a ghost shows in 2-pixel steps, the same to the
    // eye, for a quarter of the reads (-35% offline). Each pixel
    // loops over its own share alone: pixels run in step, so skipping the
    // others' would cost as much as reading them.
    for (int k = 0; k < (MARK_GHOSTS - MARK_GHOST_FIRST + 3) / 4; k++) {
        int i = MARK_GHOST_FIRST + 4 * k + mine;
        if (!ACCENTS || i >= MARK_GHOSTS) break;
        vec3 bloomSample = bloomSamples[i];
        float f = float(i);
        float a = gt * MARK_GHOST_SPEED * (1.0 + 0.13 * f) + f * 2.1;
        vec2 drift = vec2(sin(a), cos(a)) * MARK_GHOST_DRIFT;
        // its own turn of the moment's glitch: whether it jumps or
        // jitters (a share of the ghosts each moment), and which way: the
        // moment's direction turned by the tap's own
        vec3 g = (i & 1) == 0 ? jumpA : jumpB;
        // each moment its mood: calm, a few jumps, or many jumping, and
        // jitter the more the fewer jump
        float mood = fract(g.z * 31.7), pick = fract(g.z + f * 0.618);
        bool jumps = pick < on * MARK_GHOST_JUMP_SHARE * (0.1 + 1.8 * mood);
        bool jitters = pick > 1.0 - on * MARK_GHOST_JITTER_SHARE * (1.9 - 1.8 * mood);
        vec2 o = jumps ? g.xy * MARK_GHOST_JUMP : jitters ? jitterG.xy * MARK_GHOST_JITTER : vec2(0.0);
        // some of the jittering ones flare up, flickering with the jitter
        float flare = jitters && fract(pick * 13.1) < MARK_GHOST_FLARE_SHARE
                    ? mix(1.0, MARK_GHOST_FLARE, jitterG.z) : 1.0;
        // (the tap's weight, 1 over its distance, keeps far ghosts' jumps as short)
        o *= bloomSample.z;
        drift += o.x * bloomSample.xy + o.y * vec2(-bloomSample.y, bloomSample.x);
        vec2 tap = uv + (bloomSample.xy + drift) * step;
        vec4 P = markTexel(tap * iResolution.xy);
        if (isMarker(P)) ghosts += flare * P.rgb * pow(bloomSample.z, MARK_GHOST_FADE);
    }
    if (ACCENTS) {
        fragColor.rgb += quadSum(ghosts, fragCoord) * MARK_BLOOM;
    }


    // the jump's ghosts: only for a moment, and only around the new cell, so
    // the rest of the time and screen they cost a comparison
    float jt = iTime - iTimeCursorChange;
    vec4 cur = iCurrentCursor, prev = iPreviousCursor;
    vec2 cc = cur.xy + vec2(cur.z, -cur.w) * 0.5, pc = prev.xy + vec2(prev.z, -prev.w) * 0.5;
    float fh = cur.z > cur.w ? cur.z * FONT_EM.y / FONT_EM.x : cur.w; // the font's height, by the rectangle's shape (an underline is a few pixels tall)
    float near = 1.0 - length((uv * iResolution.xy - cc) / (fh * JUMP_GHOST_REACH));
    if (jt >= 0.0 && jt < JUMP_GHOST_TIME && iCursorVisible != 0 && cur.w > 0.0 && prev.w > 0.0
        && length(cc - pc) >= fh * 2.0 && near > 0.0) {
        float k = jt / JUMP_GHOST_TIME;
        float fade = smoothstep(0.0, 0.12, k) * (1.0 - k) * (1.0 - k) * smoothstep(0.0, 0.5, near);
        vec3 jg = glitch(floor(mod(iTime, 600.0) * 40.0) + 4441.0); // this frame's jitter
        vec3 add = vec3(0.0);
        for (int i = 1; i <= JUMP_GHOSTS; i++) {
            vec3 b = bloomSamples[i];
            float f = float(i);
            vec2 o = jg.xy * JUMP_GHOST_JITTER * b.z * (0.5 + fract(f * 0.618));
            vec2 tap = uv + (b.xy + o.x * b.xy + o.y * vec2(-b.y, b.x)) * step;
            vec4 P = screen(tap);
            // text, not the cursor's block, which would ghost as blocks
            vec2 inCursor = abs(tap * iResolution.xy - cc) - vec2(cur.z, cur.w) * 0.5;
            float ink = smoothstep(0.08, 0.3, distance(P.rgb, iBackgroundColor)) * (max(inCursor.x, inCursor.y) > 2.0 * ps ? 1.0 : 0.0);
            float flare = fract(jg.z * 7.0 + f * 0.37) < JUMP_GHOST_FLARE_SHARE
                        ? mix(1.0, JUMP_GHOST_FLARE, fract(jg.z * 13.0 + f * 0.71)) : 1.0;
            add += P.rgb * ink * pow(b.z, MARK_GHOST_FADE) * flare;
        }
        fragColor.rgb += add * JUMP_GHOST_STRENGTH * fade;
    }

    fragColor = clamp(fragColor, 0.0, 1.0);
#endif


    // Set background opacity
    fragColor = vec4(fragColor.rgb * fragColor.a * BACKGROUND_OPACITY, BACKGROUND_OPACITY);
}
