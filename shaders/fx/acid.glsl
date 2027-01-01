// ghostty-fx: Acid
// ghostty-fx-cursor: cursor/echoes.glsl
// ghostty-fx-variants: Plain: ACCENTS=false, lighter
// Power (GPU over effects off; M5 Pro, December 2026; code f305c26e; see fx/README.md, Battery cost):
// external 0.52 W, with accents 0.59 W; built-in 2.53 W, with accents 3.77 W.
// Power (GPU over effects off; M4 Pro, December 2026; code f305c26e; see fx/README.md, Battery cost):
// external 0.32 W, with accents 0.34 W; built-in 1.92 W, with accents 2.51 W.
// Accents: text the apps mark glows or stands out (see "Marked text"
// below); ACCENTS false leaves it out, as when running light. Marked text trips harder: fully saturated rainbow bands
// racing through its letters, swelling slowly.
// Psychedelic rainbow for ghostty-fx (own shader):
// - a dark rainbow plasma flowing behind the text,
// - text in bright rainbow colors, shifted against the plasma so it stays readable,
// - the screen breathes and warps gently,
// - an RGB split that swells and ebbs with the warp,
// - rings pulsing out from the cursor.

const float WARP = 0.006; // how far the screen warps, in screen sizes
const float WARP_SPEED = 0.6;
const float FLOW_SPEED = 0.25; // how fast the plasma flows
const float HUE_SPEED = 0.04; // how fast all colors cycle, in rounds per second
const float BG_BRIGHTNESS = 0.2; // plasma brightness behind the text
const float TEXT_RAINBOW = 1.2; // rainbows across the screen width in the text
const float TEXT_SATURATION = 0.55; // lower = more readable, higher = more acid
const float SPLIT = 0.0012; // RGB split, in screen widths
const float RINGS = 0.08; // brightness of the rings around the cursor
const float GLOW = 0.7; // neon glow around text
const float GLOW_RADIUS = 3.5; // in screen pixels
const float BLEED = 2.0; // colors bleed sideways, in screen pixels
const float MARK_HUE_SPEED = 0.6; // how fast the bands race through marked text, in rounds per second
const float MARK_BANDS = 9.0; // rainbows across the screen width in marked text

vec3 hsv2rgb(vec3 c) {
    vec3 p = abs(fract(c.xxx + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
    return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

// The clock wraps at 600 s (long uptimes make sin of a large iTime fall
// apart): every rate is rounded to whole turns in that time, so nothing
// jumps at the wrap. w(r): the angular rate r (radians a second), rounded.
const float LOOP = 600.0;
const float TAU = 6.2831853;
float w(float r) {
    return TAU * floor(r * LOOP / TAU + 0.5) / LOOP;
}
// and a rate in turns a second, rounded the same way
float turns(float r) {
    return floor(r * LOOP + 0.5) / LOOP;
}

float plasma(vec2 p, float t, float speed) {
    float v = sin(p.x * 3.1 + t * w(speed))
            + sin(p.y * 4.3 - t * w(speed * 1.3))
            + sin((p.x + p.y) * 2.3 + t * w(speed * 0.7))
            + sin(length(p - vec2(0.5 * sin(t * w(speed * 0.3)), 0.4 * cos(t * w(speed * 0.4)))) * 6.0 - t * w(speed * 1.1));
    return v * 0.25; // -1 .. 1
}

// Terminal content over the terminal's background color.
vec3 screen(vec2 uv) {
    vec4 c = texture(iChannel0, uv);
    return c.rgb + iBackgroundColor * (1.0 - c.a);
}

// ---------- Marked text ----------
// Text the apps mark (tmux, fish, nvim, Claude's statusline) comes in a theme
// color moved a few steps in blue, which looks the same: see "Marked text" in
// aoc.glsl, where this comes from. tools/shader.py check keeps MARKERS in step
// with the hex in their comments. ACCENTS false leaves all of it out.
// Here a pixel is marked where it, or on text one pixel to a side (five reads,
// and only on text), is a marker's color blended with the background: on the
// line between them, as a letter's soft edge is, at least half covered (so the
// rounding can't hide the few steps of blue that tell a marker from its theme
// color). Thin strokes and the outer letters' edges have no pixel of a
// marker's own color, so its exact color alone would miss them. The coverage
// comes from how far the pixel is from the background against the marker.
// Taken where the warp reads the screen, so the rainbow stays on the letters.
const bool ACCENTS = true;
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

// Off the line from the background to a marker, at most (in 0..1): rounding
// leaves under one step of 255; a theme color's few steps of blue, at half
// coverage, still over two.
const float MARK_OFF_LINE = 1.8 / 255.0;

// Which marker a pixel is blended from (its color over the background, on the
// line between them, at least half covered), or 0 for none; its coverage in a.
int markerOf(vec4 P, out float a) {
    vec3 bg = iBackgroundColor;
    vec3 d = P.rgb + bg * (1.0 - P.a) - bg; // as shown, from the background
    for (int i = 0; i < MARKER_COUNT; i++) {
        vec3 e = MARKERS[i] / 255.0 - bg;
        a = dot(d, e) / dot(e, e);
        if (a >= 0.5 && a <= 1.02 && length(d - a * e) < MARK_OFF_LINE) return i + 1;
    }
    a = 0.0;
    return 0;
}

// Marked coverage at screen position p (pixels), where the warp reads the
// screen: whether a marker blends into the pixel there or one to a side (five
// reads, and only on text) decides; how much, the letter as drawn there
// (shown: the screen filtered at p), against that marker, so the rainbow has
// the letters' smooth edges.
const vec2 BESIDE[4] = vec2[](vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0));
float markAt(vec2 p, vec3 shown) {
    vec3 bg = iBackgroundColor;
    float ink = distance(shown, bg), a;
    if (ink < 0.04) return 0.0;
    int m = markerOf(markTexel(p), a);
    for (int i = 0; m == 0 && i < 4; i++) m = markerOf(markTexel(p + BESIDE[i]), a);
    if (m == 0) return 0.0;
    return clamp(ink / max(distance(MARKERS[m - 1] / 255.0, bg), 0.05), 0.0, 1.0);
}
// ---------- end of marked text ----------

// Screen pixels per point: 1 on a 1x monitor, 2 on Retina, so that sizes in
// pixels (given for 1x) look the same on both. Ghostty does not say; the
// cursor does, keeping the font's height (1.32 em; an underline's from its
// width, 0.6 em), against a reference between the sizes Ghostty's windows get
// on each display: 29 pixels on a monitor at 22 pt, 45 on Retina at 17 pt (see
// Font size per display in fx/README.md). Rounded, so a few steps larger or
// smaller change nothing; 2 while the cursor gives no size.
const float CURSOR_HEIGHT_1X = 26.4;
float pixelScale() {
    // by the rectangle's shape: wider than tall is an underline (the style
    // switches before the rectangle does, as on nvim's r)
    float h = iCurrentCursor.z > iCurrentCursor.w ? iCurrentCursor.z * 2.2 : iCurrentCursor.w;
    if (h < 8.0 || h > 300.0) return 2.0;
    return max(1.0, floor(h / CURSOR_HEIGHT_1X + 0.5));
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    vec2 res = iResolution.xy;
    vec2 uv = fragCoord / res;
    float t = mod(iTime, LOOP);
    float ps = pixelScale(); // glow and bleed are in pixels of a 1x screen

    // breathing warp
    float breathe = 0.5 + 0.5 * sin(t * w(WARP_SPEED * 0.7));
    vec2 warp = vec2(sin(uv.y * 7.0 + t * w(WARP_SPEED)), cos(uv.x * 5.0 - t * w(WARP_SPEED * 1.3)));
    vec2 wuv = uv + warp * WARP * (0.4 + 0.6 * breathe);

    // RGB split that swells with the breathing
    vec2 split = vec2(SPLIT * (0.3 + 0.7 * breathe), 0.0);
    vec3 cr = screen(wuv + split);
    vec3 cg = screen(wuv);
    vec3 cb = screen(wuv - split);
    vec3 bg = iBackgroundColor;

    // how much "ink" there is per channel: 0 = background, 1 = full text color
    float range = max(distance(iForegroundColor, bg), 0.2);
    vec3 ink = clamp(vec3(distance(cr, bg), distance(cg, bg), distance(cb, bg)) / range, 0.0, 1.0);

    // rainbow plasma field
    vec2 p = (fragCoord - 0.5 * res) / res.y * 2.0;
    float field = plasma(p, t, FLOW_SPEED * 4.0);
    float hue = fract(field + t * turns(HUE_SPEED));

    vec3 back = hsv2rgb(vec3(hue, 0.9, 1.0)) * BG_BRIGHTNESS;
    // text: a rainbow running along the lines, offset from the plasma behind it
    float textHue = fract(hue + 0.5 + uv.x * TEXT_RAINBOW - uv.y * 0.3 - t * turns(HUE_SPEED * 3.0));
    vec3 textRainbow = hsv2rgb(vec3(textHue, TEXT_SATURATION, 1.0));
    vec3 text = mix(textRainbow, max(cg, textRainbow * 0.6), 0.25);

    vec3 color = vec3(
        mix(back.r, text.r, ink.r),
        mix(back.g, text.g, ink.g),
        mix(back.b, text.b, ink.b));

    // marked text: its own, faster rainbow
    float marked = ACCENTS ? markAt(wuv * res, cg) : 0.0;
    float markHue = fract(uv.x * MARK_BANDS - uv.y * 2.0 - t * turns(MARK_HUE_SPEED) + 0.15 * sin(t * w(1.7) + uv.y * 30.0));
    // a slow, wide swell along them, as smooth as the plasma
    float shimmer = 0.15 * sin(t * w(1.2) + uv.x * 6.0);
    vec3 trippy = hsv2rgb(vec3(markHue, 1.0, 1.0)) * (1.1 + shimmer);
    color = mix(color, trippy, marked);

    // neon glow: light from nearby text, in two rings, tinted by the rainbow
    float glow = 0.0;
    for (int i = 0; i < 12; i++) {
        float a = float(i) * 0.5236;
        vec2 dir = vec2(cos(a), sin(a)) * ps / res;
        glow += distance(screen(wuv + dir * GLOW_RADIUS), bg) / range * 0.6;
        glow += distance(screen(wuv + dir * GLOW_RADIUS * 2.2), bg) / range * 0.3;
    }
    glow = clamp(glow / 10.8, 0.0, 1.0);
    vec3 glowColor = hsv2rgb(vec3(fract(textHue + 0.08), 0.9, 1.0));
    color += glowColor * glow * GLOW * (1.0 - 0.6 * ink.g);
    // color bleed: red smears one way, blue the other, like an overdriven signal
    float inkL = clamp(distance(screen(wuv - vec2(BLEED * ps, 0.0) / res), bg) / range, 0.0, 1.0);
    float inkR = clamp(distance(screen(wuv + vec2(BLEED * ps, 0.0) / res), bg) / range, 0.0, 1.0);
    color += vec3(1.0, 0.2, 0.6) * inkL * 0.15 * (1.0 - ink.g)
           + vec3(0.2, 0.6, 1.0) * inkR * 0.15 * (1.0 - ink.g);

    // rings pulsing out from the cursor
    if (iCursorVisible != 0 && min(iCurrentCursor.z, iCurrentCursor.w) > 0.0) {
        vec2 cursor = iCurrentCursor.xy + vec2(iCurrentCursor.z, -iCurrentCursor.w) * 0.5;
        float d = distance(fragCoord, cursor) / res.y;
        float ring = pow(0.5 + 0.5 * sin(d * 60.0 - t * w(4.0)), 6.0) * exp(-d * 3.0);
        color += hsv2rgb(vec3(fract(hue + 0.25), 0.8, 1.0)) * ring * RINGS * (1.0 - ink.g);
    }

    fragColor = vec4(color, 1.0);
}
