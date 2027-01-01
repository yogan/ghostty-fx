// ghostty-fx cursor: shimmer (Aurora)
// The cursor is a see-through pane of aurora green (CURSOR) instead of the
// theme's color, lit from within: brightest along its lower edge, as a
// curtain is, a little violet toward its top, breathing slowly; the letter
// under a block is dark as the night. Around it:
// - a soft glow in its color, following how lit the cursor cell is, so it
//   blinks with it, whoever makes it blink,
// - in a window without focus, Ghostty's hollow block: its outline in the
//   same green as a rim of light, the same glow around it and a faint one
//   just inside, the box itself left empty, so focus stays plain to see,
// - typing: one soft glow of aurora light trails behind the cursor over the
//   last few letters, green at its foot and violet above, with faint rays
//   fixed on the screen; it holds while typing goes on and, once it stops,
//   slowly lifts and fades. Enter, a wrap or Home let one rise where the
//   cursor lands,
// - jumps (anything else): no trail, it appears where it lands with a soft
//   bloom and a glow rising there,
// - now and then, for a minute or two, its green turns a little toward
//   violet, as the aurora does (violetDrift).
// All of it behind text (never on a letter's pixels). Aurora needs its light
// apart from text: over empty background this stage hands it on as color
// without coverage (rgb above alpha, a pixel no app draws), which Aurora
// lays over its scene, glass lit from within, instead of seeing text there
// (see "Cursor light" in aurora.glsl); treat the two as a pair. Everything is
// bounded to where it can reach, so pixels elsewhere stop after one read.

const float CELL_HEIGHT = 1.12; // adjust-cell-height in the preset's header
const vec3 CURSOR = vec3(0.3, 1.0, 0.62); // aurora green
const vec3 VIOLET = vec3(0.55, 0.3, 1.0);
const float PANE = 0.72; // a block cursor's light: the night shows through the rest
const float BAR = 0.95; // a bar's or an underline's, thin, so brighter
const float GLOW = 0.2; // the glow around it at its edge
const float GLOW_RADIUS = 0.3; // its falloff, in font heights
const float RIM_GLOW = 0.14; // without focus: the glow just inside the outline
const float RIM_GLOW_RADIUS = 0.08; // its falloff, in font heights: the middle stays dark

// typing
const float WAKE_HOLD = 0.35; // seconds it holds after a key, so steady typing keeps it steady
const float WAKE_LIFE = 3.0; // seconds until it is gone
const float WAKE_LENGTH = 3.0; // how far back it trails, in cells (its falloff)
const float WAKE_HEIGHT = 1.4; // how high it reaches, in font heights (its falloff)
const float WAKE_RISE = 0.8; // how far it lifts as it fades, in font heights
const float WAKE = 0.4; // its brightness at its foot
const float CADENCE = 0.15; // seconds assumed between keystrokes

// jumps
const float LAND_LIFE = 0.8; // seconds the bloom where it lands takes to fade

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

// "Hash without sine" (Dave Hoskins): stays random for large inputs, where
// fract(sin(x) * 43758.5) breaks down on the GPU.
float hash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

// Smooth noise along a line, for rays.
float noise1(float x, float seed) {
    float i = floor(x), f = fract(x);
    return mix(hash(vec2(i, seed)), hash(vec2(i + 1.0, seed)), f * f * (3.0 - 2.0 * f));
}

float sdBox(vec2 p, vec2 c, vec2 h) {
    vec2 d = abs(p - c) - h;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

// How much the aurora leans to violet now (as violetDrift in aurora.glsl):
// now and then, for a minute or two, the cursor's green turns a little
// toward it.
float violetDrift(float time) {
    float a = 6.2831853 * time / 600.0;
    return smoothstep(0.55, 0.95, 0.5 + 0.35 * sin(a + 2.0) + 0.15 * sin(3.0 * a + 0.5));
}

float inkOf(vec3 c) {
    return smoothstep(0.06, 0.22, distance(c, iBackgroundColor));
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

// The typing glow: anchored at the cursor's foot `at`, trailing back the way
// the cursor came (`back`: -1 left, 1 right, 0 both ways), lifting by `lift`.
vec3 wake(vec2 q, vec2 at, float back, float cw, float fh, float lift, float ps, float time) {
    float dx = q.x - at.x;
    float s = back == 0.0 ? abs(dx) : dx * back; // how far behind the cursor
    float across = smoothstep(-1.2 * cw, 0.4 * cw, s) * exp(-max(s, 0.0) / (WAKE_LENGTH * cw * (back == 0.0 ? 0.6 : 1.0)));
    float up = at.y - lift - q.y; // above its foot: positive (y grows downward)
    float foot = smoothstep(-0.5 * fh, 0.3 * fh, up);
    float high = max(up, 0.0) / (WAKE_HEIGHT * fh);
    float rise = exp(-high * 1.6) + 0.5 * exp(-high * 7.0);
    // faint rays, fixed on the screen so they keep still while typing, drifting slowly
    float rays = noise1(q.x / (3.0 * ps) + time * 0.4, 3.0);
    rays = 0.7 + 0.6 * rays * rays;
    vec3 green = mix(CURSOR, VIOLET, 0.45 * violetDrift(time));
    vec3 col = mix(green, VIOLET, smoothstep(0.1, 0.9, high));
    return col * across * foot * rise * mix(1.0, rays, smoothstep(0.0, 0.4, high));
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    vec4 src = texture(iChannel0, fragCoord / iResolution.xy);
    fragColor = src;
    vec4 c = iCurrentCursor;
    vec4 p = iPreviousCursor;
    if (min(c.z, c.w) <= 0.0) return;

    float ps = pixelScale();
    bool under = c.z > c.w; // by shape, not style: the style switches first (nvim's r)
    float fh = under ? c.z * FONT_EM.y / FONT_EM.x : c.w; // the font's height for every shape
    float cw = c.z > fh * 0.3 ? c.z : fh * FONT_EM.x / FONT_EM.y; // a bar gives no width: a cell's, from the font
    vec2 cc = c.xy + vec2(c.z, -c.w) * 0.5;
    vec2 pc = p.xy + vec2(p.z, -p.w) * 0.5;
    float t = iTime - iTimeCursorChange;
    float time = mod(iTime, 600.0);
    float seed = mod(iTimeCursorChange, 600.0);
    vec3 bg = iBackgroundColor;
    vec3 tint = mix(CURSOR, VIOLET, 0.45 * violetDrift(time)); // the cursor's green, now and then toward violet

    // where anything can show: around the cursor, or along a move still under way
    vec2 move = cc - pc;
    bool moved = iCursorVisible != 0 && min(p.z, p.w) > 0.0 && t >= 0.0 && length(move) >= 0.5
        && t < WAKE_LIFE;
    float d = sdBox(fragCoord, cc, c.zw * 0.5);
    float glowReach = fh * GLOW_RADIUS * 4.6; // beyond, under half a level of 255
    // a move's light: the glow around where it lands
    bool near = d < glowReach
              || (moved && abs(fragCoord.x - cc.x) < 8.0 * WAKE_LENGTH * cw
                  && fragCoord.y > c.y - (WAKE_RISE + 5.0 * WAKE_HEIGHT) * fh && fragCoord.y < c.y + fh);
    if (!near) return;

    vec3 shown = src.rgb + bg * (1.0 - src.a);
    float ink = inkOf(shown);
    vec3 light = vec3(0.0);
    vec4 kept = ink > 0.0 ? src : vec4(0.0); // empty background hands on nothing but the light

    // ---- the cursor: a see-through pane, its glow ----
    // without focus a block is hollow, an outline: how lit it is, read at
    // its very corner, as the points inside the cell are empty
    bool hollow = iFocus == 0 && !under && c.z > 0.3 * fh;
    vec2 probe = hollow ? vec2(c.x + 0.5, c.y - c.w + 0.5) : vec2(c.x + 0.5 * min(c.z, 2.0), c.y - c.w + 1.0);
    float lit = 0.0;
    if (d < glowReach) {
        if (hollow) {
            vec4 o = texture(iChannel0, probe / iResolution.xy);
            lit = smoothstep(0.3, 0.8, distance(o.rgb + bg * (1.0 - o.a), bg) / max(distance(iCursorColor, bg), 0.2));
        } else lit = cursorLit(cc, c);
    }
    bool inRect = iCursorVisible != 0 && fragCoord.x >= c.x && fragCoord.x < c.x + c.z
               && fragCoord.y >= c.y - c.w && fragCoord.y < c.y;
    if (inRect) {
        // its color read from the screen at the rectangle's corner (Ghostty
        // hands colors in Display P3, iCurrentCursorColor need not match it),
        // only while it stands out, so a blink's dark phase changes nothing
        vec4 corner = texture(iChannel0, probe / iResolution.xy);
        vec3 to = corner.rgb + bg * (1.0 - corner.a);
        if (distance(to, bg) >= 0.25) {
            bool block = !under && c.z > 0.3 * fh && !hollow; // an outline is drawn as a bar is
            vec3 from = block ? iCursorText : bg; // what the rest of the pixel is
            vec3 line = to - from;
            float k = clamp(dot(shown - from, line) / max(dot(line, line), 1e-4), 0.0, 1.0);
            if (distance(shown, from + line * k) < 0.08 && k >= 0.05) {
                vec2 q = (fragCoord - vec2(c.x, c.y - c.w)) / c.zw; // 0..1 across, y down
                vec3 pane = tint * PANE;
                if (block) {
                    // brightest at its lower edge, a little violet toward the
                    // top, even across, breathing slowly (100 breaths in 600 s)
                    float breath = 0.92 + 0.08 * sin(6.2831853 * 100.0 * time / 600.0);
                    pane = (mix(tint, VIOLET, 0.2 * (1.0 - q.y)) * PANE * (0.75 + 0.25 * q.y)
                         + tint * 0.35 * smoothstep(0.82, 1.0, q.y)) * breath;
                } else {
                    pane = tint * BAR;
                }
                // the letter under a block: dark as the night, the scene's light kept
                // off it, unless the theme's cursor text is not
                vec4 letter = (1.0 - k) * vec4(from * inkOf(from), 1.0);
                vec4 rest = block ? letter : max(src - k * vec4(to, 1.0), 0.0);
                fragColor = rest + vec4(k * pane, 0.0);
                return;
            }
        }
    }
    if (d > 0.0 && lit > 0.0) light += tint * GLOW * lit * exp(-d / (fh * GLOW_RADIUS));
    if (hollow && inRect && lit > 0.0) light += tint * RIM_GLOW * lit * exp(d / (fh * RIM_GLOW_RADIUS));

    // ---- moves: typing leaves a glow, a jump blooms where it lands ----
    if (moved) {
        bool typing = abs(move.y) < 0.5 && abs(move.x) < fh * 1.5;
        // Enter, a wrap or Home: back to the line's start, a line down or on
        // the same one; a glow where it lands, nothing flying back across
        float row = fh * CELL_HEIGHT;
        bool newline = move.x < 0.0 && abs(move.y) < 1.5 * row && (abs(move.y) >= 0.5 || -move.x > 16.0 * cw);
        // the glow holds a moment, so steady typing keeps it steady, then lifts and fades
        float a = clamp((t - WAKE_HOLD) / (WAKE_LIFE - WAKE_HOLD), 0.0, 1.0);
        float env = (1.0 - a) * (1.0 - a);
        float lift = WAKE_RISE * fh * a * (2.0 - a);
        if (typing || newline) {
            float back = newline ? 0.0 : -sign(move.x);
            light += wake(fragCoord, vec2(cc.x, c.y), back, cw, fh, lift, ps, time) * WAKE * env * (newline ? 0.8 : 1.0);
        } else {
            // a jump: no trail across the screen, it simply appears where it
            // lands, with a soft bloom, and a glow rising there
            float size = clamp(length(move) / (8.0 * fh), 0.45, 1.0); // smaller for short moves
            // the landing: a soft bloom, and a glow rising where it landed
            float age = t;
            if (age > 0.0) {
                float dc = distance(fragCoord, cc);
                float b = age / LAND_LIFE;
                if (b < 1.0) light += tint * 0.3 * size * exp(-dc / (0.45 * fh)) * (1.0 - b) * (1.0 - b) * smoothstep(0.0, 0.08, age);
                float a3 = clamp((age - 0.1) / (WAKE_LIFE - 0.1), 0.0, 1.0);
                light += wake(fragCoord, vec2(cc.x, c.y), 0.0, cw, fh, WAKE_RISE * fh * a3 * (2.0 - a3), ps, time)
                       * WAKE * 0.9 * smoothstep(0.0, 0.25, age) * (1.0 - a3) * (1.0 - a3);
            }
        }
    }

    // behind text: none on a letter's pixels
    light *= 1.0 - ink;
    if (max(light.r, max(light.g, light.b)) < 0.5 / 255.0) return;
    fragColor = kept + vec4(light, 0.0);
}
