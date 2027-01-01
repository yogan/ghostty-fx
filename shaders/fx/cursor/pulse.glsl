// ghostty-fx cursor: phosphor pulse (Color CRT)
// The cursor glows softly, like a beam lingering on the phosphor; where it
// was, a faint ghost fades out. Longer moves sweep a phosphor wireframe of the
// cursor's shape (box for a block, slim frame for a bar) to the new position:
// a few outlines along the path, the leading one fastest, plus rails from the
// old cell's corners, like a 3D box being dragged across the glass. The glow follows the cursor cell's actual
// brightness, so it pulses in sync with any blinking, whether Ghostty or the
// app (like OpenCode, which draws its own cursor) makes it blink.

const float GLOW = 0.12; // brightness of the glow around the cursor
const float GLOW_RADIUS = 0.7; // in cell heights
const float GHOST = 0.3; // brightness of the ghost at the old position
const float GHOST_DECAY = 0.12; // seconds
const int WIRE_FRAMES = 4; // outlines along the path
const float WIRE_FOLLOW = 22.0; // how fast the leading outline travels (spring)
const float WIRE_LAG = 0.035; // seconds each further outline lags behind
const float WIRE_DECAY = 0.35; // seconds until the wireframe is down to about a third
const float WIRE = 0.45; // brightness of the leading outline
const float RAILS = 0.18; // brightness of the corner rails
const float WIRE_WIDTH = 1.0; // line width, in screen pixels
const float WIRE_GLOW = 4.0; // soft phosphor glow around the lines, in screen pixels
const float WIRE_START = 0.15; // brightness near the old position, relative to near the new one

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

float sdBox(vec2 p, vec2 c, vec2 h) {
    vec2 d = abs(p - c) - h;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

// A thin glowing line: core plus soft glow, for a distance in pixels.
float wire(float d) {
    float ps = pixelScale();
    float core = 1.0 - smoothstep(WIRE_WIDTH * ps * 0.5, WIRE_WIDTH * ps * 0.5 + 1.0, d);
    return core + exp(-d / (WIRE_GLOW * ps)) * 0.3;
}

// Distance to a segment; `along` is where on it (0 = a, 1 = b).
float sdSegment(vec2 p, vec2 a, vec2 b, out float along) {
    vec2 pa = p - a, ba = b - a;
    along = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-4), 0.0, 1.0);
    return length(pa - ba * along);
}

// Critically damped spring from 0 to 1.
float spring(float t, float k) {
    float kt = max(t, 0.0) * k;
    return 1.0 - (1.0 + kt) * exp(-kt);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    fragColor = texture(iChannel0, fragCoord / iResolution.xy);

    vec4 c = iCurrentCursor;
    vec4 p = iPreviousCursor;
    if (iCursorVisible == 0 || min(c.z, c.w) <= 0.0) return;
    vec2 cc = c.xy + vec2(c.z, -c.w) * 0.5;
    vec2 pc = p.xy + vec2(p.z, -p.w) * 0.5;
    vec3 col = iCurrentCursorColor.rgb;

    // how lit the cursor cell is right now: the brightest of a few points in
    // it (a block cursor's letter is dark, so one sample could hit it)
    vec3 bg = iBackgroundColor;
    float range = max(distance(iCursorColor, bg), 0.2);
    float lit = 0.0;
    for (int i = 0; i < 4; i++) {
        vec2 o = vec2(i % 2 == 0 ? -0.3 : 0.3, i < 2 ? -0.3 : 0.3) * c.zw;
        vec4 s = texture(iChannel0, (cc + o) / iResolution.xy);
        lit = max(lit, distance(s.rgb + bg * (1.0 - s.a), bg) / range);
    }
    lit = smoothstep(0.3, 0.8, lit);

    // soft glow, outside the cell only, as bright as the cell is lit
    float fh = c.z > c.w ? c.z * FONT_EM.y / FONT_EM.x : c.w; // the font's height, by the rectangle's shape (an underline is a few pixels tall)
    float d = sdBox(fragCoord, cc, c.zw * 0.5);
    float a = GLOW * lit * exp(-max(d, 0.0) / (fh * GLOW_RADIUS)) * step(0.0, d);

    // ghost at the old position
    float t = max(iTime - iTimeCursorChange, 0.0);
    bool hasPrevious = min(p.z, p.w) > 0.0;
    if (hasPrevious && distance(cc, pc) > 0.5) {
        float old = 1.0 - smoothstep(0.0, 2.0, sdBox(fragCoord, pc, p.zw * 0.5));
        // fainter on longer moves, where the wireframe fades out at the start
        float ghost = distance(cc, pc) > fh * 1.5 ? GHOST * WIRE_START * 2.0 : GHOST;
        a = max(a, old * ghost * exp(-t / GHOST_DECAY) * step(0.0, d));
    }

    // phosphor wireframe sweeping to the new position, for moves beyond typing
    vec2 ab = cc - pc;
    if (hasPrevious && length(ab) > fh * 1.5 && t < WIRE_DECAY * 5.0) {
        vec2 h = c.zw * 0.5; // the cursor's own shape: box or slim bar
        float fade = exp(-t / WIRE_DECAY);
        float w = 0.0;
        // outlines along the path, each later and fainter than the one before
        // (brighter the closer they are to the new position: a travel effect)
        for (int i = 0; i < WIRE_FRAMES; i++) {
            float fi = float(i);
            float k = spring(t - fi * WIRE_LAG, WIRE_FOLLOW);
            vec2 pos = mix(pc, cc, k);
            float edge = abs(sdBox(fragCoord, pos, h));
            float toward = mix(WIRE_START, 1.0, k * k);
            w = max(w, wire(edge) * WIRE * (1.0 - fi / float(WIRE_FRAMES)) * toward);
        }
        // rails from the old cell's corners to the leading outline's corners
        vec2 lead = mix(pc, cc, spring(t, WIRE_FOLLOW));
        // (fading out toward the old cell)
        for (int k = 0; k < 4; k++) {
            vec2 corner = vec2(k % 2 == 0 ? -h.x : h.x, k < 2 ? -h.y : h.y);
            float along;
            float rd = sdSegment(fragCoord, pc + corner, lead + corner, along);
            // `along` runs from the old cell to the leading outline; scale it to
            // the whole path, so the rails are brightest near the new position
            float pathPos = along * spring(t, WIRE_FOLLOW);
            w = max(w, wire(rd) * RAILS * mix(WIRE_START, 1.0, pathPos * pathPos));
        }
        a = max(a, w * fade * step(0.0, d));
    }

    a = clamp(a, 0.0, 1.0);
    fragColor.rgb = min(fragColor.rgb + col * a, 1.0);
    fragColor.a = max(max(fragColor.a, a), max(fragColor.r, max(fragColor.g, fragColor.b)));
}
