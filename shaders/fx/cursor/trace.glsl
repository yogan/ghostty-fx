// ghostty-fx cursor: pulse traces (Unknown Pleasures)
// The cursor is a warm grey, lighter than the plot's lines (cursor-color in
// Unknown Pleasures' config, and recolored here, as apps such as nvim set
// their own): a focused block filled with it, its letter black; without
// focus Ghostty's outline in the same grey.
// - any move: the cell a focused block left keeps its top and bottom edges
//   a moment, fading as an underline does; an underline is drawn in by the
//   pen from left to right, warm behind its tip, the one left fading; a bar glides to its new
//   place along the row (up to SLIDE_CELLS), elsewhere it shows at once,
// - jumps of two rows and more, or along the row further than FAR_CELLS (as
//   between nvim's split windows): besides, a pen draws a see-through trace
//   from where the cursor was to where it lands, a line as the plot's: the
//   plotter's jagged noise and a few pulses of their own, more on longer
//   ways, in the latter part of the way but short of its end; its tip glows
//   warm, as the plot's pen, and so does the stretch just behind it; then
//   the trace fades from its start.
// All of it behind text (never on a letter's pixels); the trace never on the
// cursor cell. Runs before Unknown Pleasures, which keeps a dark seam around
// it as around text. Returns after the one read while the cursor rests.

const float CELL_HEIGHT = 1.18; // adjust-cell-height in the preset's header
const float GHOST_TIME = 0.4; // seconds what a cursor left takes to fade
const float GHOST_ALPHA = 0.6; // how solid it starts
const float EDGE = 0.05; // a block's edges left, in font heights (at least a pixel)
const float PEN_IN = 0.2; // seconds for the pen to draw an underline
const float SLIDE = 0.08; // seconds a bar glides to its new place
const float SLIDE_CELLS = 8.0; // along the row up to this far
const float FAR_CELLS = 16.0; // a move along the row this long is a jump, with a trace
const float TRACE_DRAW = 0.32; // seconds for the pen to reach the new cell
const float TRACE_LIFE = 0.5; // seconds until the trace is gone
const float TRACE_ALPHA = 0.55; // how solid the trace is: the plot shows through
const float TRACE_NOISE = 0.09; // its noise, in font heights, as the plot's lines
const float NOISE_STEP = 2.7; // pixels of a 1x screen between its samples, as the plot's halfway back
const float NOISE_PULSE = 1.4; // how much more noise on a pulse, as the plot's
const float HILL_RISE = 1.6; // the tallest pulse on it, in font heights
const int HILLS = 4; // the most pulses on it
const float LINE_W = 1.0; // in pixels of a 1x screen
const vec3 INK = vec3(0.62, 0.58, 0.50); // as Unknown Pleasures' pen tip, PEN_HOT
const vec3 CURSOR = vec3(0.706, 0.686, 0.635); // the block, #b4afa2 as in Unknown Pleasures' config
const vec3 HOT = vec3(0.95, 0.88, 0.74); // the pen's glow and what it has just drawn, as the plot's
const float PEN_GLOW = 5.0; // the pen tip's glow, in pixels of a 1x screen, as the plot's
const float AFTERGLOW = 0.3; // of the trace's length behind the pen that still glows, fading off
const float FRESH_W = 0.7; // how much thicker it is there

// Screen pixels per point: 1 on a 1x monitor, 2 on Retina, so that sizes in
// pixels (given for 1x) look the same on both. Ghostty does not say; the
// cursor does, keeping the font's height (1.32 em; an underline's from its
// width, 0.6 em), against a reference between the sizes Ghostty's windows get
// on each display: 29 pixels on a monitor at 22 pt, 45 on Retina at 17 pt (see
// Font size per display in fx/README.md). Rounded, so a few steps larger or
// smaller change nothing; 2 while the cursor gives no size.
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

// "Hash without sine" (Dave Hoskins): stays random for large inputs, where
// fract(sin(x) * 43758.5) breaks down on the GPU.
float hash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

// The receiver's noise as the plotter drew it, as Unknown Pleasures' lines:
// a random sample at every whole x, joined by straight lines; -1 to 1.
float samples(float x, float seed) {
    float i = floor(x);
    return mix(hash(vec2(i, seed)), hash(vec2(i + 1.0, seed)), x - i) * 2.0 - 1.0;
}

float sdBox(vec2 p, vec2 c, vec2 h) {
    vec2 d = abs(p - c) - h;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

// A pulse as the plot draws one, at u (in units of its half width, 0 in the
// middle), up to about 1: a broad rise and two subpulses, where and how
// strong each by its seed.
float pulse(float u, float seed) {
    if (abs(u) > 1.2) return 0.0;
    vec3 h = vec3(hash(vec2(seed, 2.0)), hash(vec2(seed, 5.1)), hash(vec2(seed, 7.3)));
    float a = (u + mix(0.05, 0.35, h.x)) / 0.15, b = (u - mix(0.0, 0.35, h.y)) / 0.13;
    float env = exp(-0.5 * u * u / 0.12);
    return env * (0.25 + mix(0.4, 0.8, h.z) * exp(-0.5 * a * a) + mix(0.8, 0.4, h.z) * exp(-0.5 * b * b));
}

// The trace's height at `along` (pixels from where it starts) on a way
// `len` long: the receiver's noise (a sample every NOISE_STEP line widths
// lw) and n pulses, each its own.
float traceHeight(float along, float len, float n, float height, float lw, float seed) {
    float scale = min(1.0, len / (6.0 * height)); // lower on short ways
    float rise = 0.0, on = 0.0; // the pulses' height, and how much of one is here
    for (int i = 0; i < HILLS; i++) {
        if (float(i) >= n) break;
        float hs = seed + float(i) * 13.7;
        float hw = min(mix(1.5, 3.0, hash(vec2(hs, 1.1))) * height, 0.12 * len);
        float at = len * mix(0.4, 0.9, hash(vec2(hs, 3.3))) - hw; // short of the end
        float u = (along - at) / hw;
        rise += HILL_RISE * height * scale * mix(0.35, 1.0, hash(vec2(hs, 4.7))) * pulse(u, hs);
        on = max(on, exp(-2.0 * u * u));
    }
    // the noise, a sample every NOISE_STEP pixels, stronger on a pulse
    return rise + TRACE_NOISE * height * (1.0 + NOISE_PULSE * on) * samples(along / (NOISE_STEP * lw), seed);
}

// The cursor in CURSOR whatever color the app asks for (nvim sets its own),
// as sprout.glsl does it: its pixels in the cursor's color take it, edges
// blended toward the letter under a block (or toward the background, beside
// a bar or an underline) keep their share of it. The color is read from the
// screen, at the rectangle's corner, as Ghostty hands colors to shaders in
// Display P3 and iCurrentCursorColor need not match it. Only while it stands
// out from the background, so a blink's dark phase recolors nothing. fill:
// how much of the block is drawn here, while it draws itself as lines.
void recolorCursor(inout vec4 color, vec2 fragCoord, float fill) {
    vec4 c = iCurrentCursor;
    if (iCursorVisible == 0 || min(c.z, c.w) <= 0.0) return;
    if (fragCoord.x < c.x || fragCoord.x >= c.x + c.z || fragCoord.y < c.y - c.w || fragCoord.y >= c.y) return;
    vec3 bg = iBackgroundColor;
    // at the very corner pixel: a block's fill there, and Ghostty's outline
    // (a pixel or two wide) without focus
    vec4 corner = texelFetch(iChannel0, ivec2(floor(c.x), floor(c.y - c.w)), 0);
    vec3 to = corner.rgb + bg * (1.0 - corner.a);
    if (distance(to, bg) < 0.25) return;
    bool under = c.z > c.w;
    float fh = under ? c.z * FONT_EM.y / FONT_EM.x : c.w;
    bool block = !under && c.z > 0.3 * fh;
    vec3 from = block ? iCursorText : bg; // what the rest of the pixel is
    vec3 shown = color.rgb + bg * (1.0 - color.a);
    vec3 line = to - from;
    float k = clamp(dot(shown - from, line) / max(dot(line, line), 1e-4), 0.0, 1.0);
    if (distance(shown, from + line * k) > 0.08 || k < 0.05) return;
    vec4 rest = max(color - k * vec4(to, 1.0), 0.0);
    color = rest + k * fill * vec4(CURSOR, 1.0); // between the stack's lines, nothing: the plot shows
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    fragColor = texture(iChannel0, fragCoord / iResolution.xy);
    vec4 c = iCurrentCursor;
    vec4 p = iPreviousCursor;
    if (min(c.z, c.w) <= 0.0) return;
    float t = iTime - iTimeCursorChange;
    // sizes from the font's height, by the rectangle's shape (wider than tall is an underline: the style switches first)
    float height = c.z > c.w ? c.z * FONT_EM.y / FONT_EM.x : c.w;
    bool block = c.z <= c.w && c.z > 0.3 * height;
    bool underline = c.z > c.w;
    bool bar = !block && !underline;
    vec2 cc = c.xy + vec2(c.z, -c.w) * 0.5;
    vec2 pc = p.xy + vec2(p.z, -p.w) * 0.5;
    vec2 move = cc - pc;
    bool moved = min(p.z, p.w) > 0.0 && length(move) >= 0.5 && t >= 0.0;
    float width = c.z < 0.3 * height || underline ? height * FONT_EM.x / FONT_EM.y : c.z; // a bar or an underline
    // an underline is drawn in by the pen; a bar glides along the row (the
    // one Ghostty drew hidden meanwhile); a block shows at once
    float fill = 1.0;
    bool glide = moved && bar && iFocus != 0 && t < SLIDE && abs(c.y - p.y) < 1.0
                 && abs(c.x - p.x) <= SLIDE_CELLS * width;
    float inkWarm = 0.0; // an underline's afterglow, behind the pen
    if (moved && underline && iFocus != 0 && t < 1.6 * PEN_IN) { // its last glow gone by then
        float behind = t / PEN_IN - (fragCoord.x - c.x) / c.z; // in cell widths
        fill = clamp(behind * 8.0, 0.0, 1.0);
        bool inCell = fragCoord.x >= c.x && fragCoord.x < c.x + c.z && fragCoord.y >= c.y - c.w && fragCoord.y < c.y;
        if (inCell && behind >= 0.0) inkWarm = pow(max(0.0, 1.0 - behind / 0.6), 2.0) * fill;
    }
    if (glide) fill = 0.0;
    recolorCursor(fragColor, fragCoord, fill);
    if (inkWarm > 0.0) fragColor.rgb = mix(fragColor.rgb, HOT, inkWarm * 0.8);
    if (glide && iCursorVisible != 0) {
        float u = t / SLIDE;
        float x = mix(p.x, c.x, 1.0 - (1.0 - u) * (1.0 - u)); // easing in
        if (fragCoord.x >= x && fragCoord.x < x + c.z && fragCoord.y >= c.y - c.w && fragCoord.y < c.y) {
            fragColor = vec4(CURSOR, 1.0);
            return;
        }
    }
    if (!moved || iCursorVisible == 0) return;
    if (t > max(TRACE_LIFE, max(PEN_IN, GHOST_TIME))) return;

    // the cursor cell itself stays as the terminal drew it
    if (sdBox(fragCoord, cc, c.zw * 0.5) < 0.0) return;
    vec3 bg = iBackgroundColor;
    vec3 under = fragColor.rgb + bg * (1.0 - fragColor.a);
    float text = smoothstep(0.1, 0.25, distance(under, bg));
    if (text >= 1.0) return;

    // the cell a block left keeps its top and bottom edges a moment, an
    // underline left all of itself, fading (a bar glides, leaving nothing)
    float ghost = 0.0;
    bool wasBlock = p.z <= p.w && p.z > 0.3 * height;
    bool wasUnderline = p.z > p.w;
    if (iFocus != 0 && (wasBlock || wasUnderline) && sdBox(fragCoord, pc, p.zw * 0.5) < 0.0) {
        float edge = max(1.0, floor(EDGE * height + 0.5));
        bool onEdge = wasUnderline || fragCoord.y < p.y - p.w + edge || fragCoord.y >= p.y - edge;
        if (onEdge) ghost = GHOST_ALPHA * (1.0 - smoothstep(0.0, GHOST_TIME, t));
    }

    float pen = 0.0;
    float warm = 0.0; // how much of the pen's glow or afterglow, in HOT
    float row = floor(height * CELL_HEIGHT + 0.5);
    float rows = floor(abs(move.y) / row + 0.5);
    if ((rows >= 2.0 || abs(move.x) > FAR_CELLS * width) && t < TRACE_LIFE) {
        // the pen's trace from the old cell to the new one
        float len = length(move);
        vec2 dir = move / len;
        vec2 up = vec2(dir.y, -dir.x);
        if (up.y > 0.0) up = -up;
        vec2 d = fragCoord - pc;
        float drawn = len * (1.0 - pow(1.0 - clamp(t / TRACE_DRAW, 0.0, 1.0), 2.0));
        float gone = len * smoothstep(TRACE_DRAW, TRACE_LIFE, t);
        float seed = mod(iTimeCursorChange, 600.0);
        float n = clamp(1.0 + floor(len / (8.0 * height)) + floor(2.0 * hash(vec2(seed, 9.9))), 1.0, float(HILLS));
        float ps = pixelScale();
        float lw0 = max(1.0, LINE_W * ps);
        // the pen runs on past the new cell, so the afterglow follows it off the end
        float u = t / TRACE_DRAW;
        float tip = len * (u < 1.0 ? 1.0 - (1.0 - u) * (1.0 - u) : 1.0 + 2.0 * (u - 1.0));
        float along, off, step;
        // its pulses rise up the screen, as the plot's do; on a steep way
        // (mostly up or down) they stand out from it sideways instead
        bool steep = abs(dir.x) < 0.35;
        if (steep) {
            along = dot(d, dir);
            off = dot(d, up); // across the way
            step = 1.0;
        } else {
            along = d.x / dir.x;
            off = -(d.y - dir.y * along); // above the way, at this column
            step = 1.0 / abs(dir.x); // a pixel across, along the way
        }
        if (along > gone && along < drawn && off > -(TRACE_NOISE * (1.0 + NOISE_PULSE) * height + 4.0 + lw0) && off < HILL_RISE * 1.3 * height + 4.0 + lw0) {
            float hl = traceHeight(along, len, n, height, lw0, seed);
            float hr = traceHeight(along + step, len, n, height, lw0, seed);
            // the line's slope on the screen, a pixel on: across the way,
            // or (rising up the screen) the way's own climb as well
            float slope = steep ? hr - hl : dir.y / abs(dir.x) - (hr - hl);
            float dist = abs(off - hl) / sqrt(1.0 + slope * slope);
            float fade = 1.0 - smoothstep(0.7 * TRACE_LIFE, TRACE_LIFE, t);
            float glowing = pow(max(0.0, 1.0 - (tip - along) / (AFTERGLOW * len)), 2.0);
            float lw = lw0 * (1.0 + FRESH_W * glowing);
            float cover = 1.0 - smoothstep(0.5 * lw - 0.5, 0.5 * lw + 0.5, dist);
            pen = mix(TRACE_ALPHA * fade, 1.0, glowing) * cover;
            warm = glowing * cover;
        }
        // the pen tip's glow while it draws
        if (t < TRACE_DRAW) {
            float r = PEN_GLOW * ps;
            vec2 on = pc + dir * drawn;
            if (length(fragCoord - on) < 3.0 * r + HILL_RISE * height) {
                float h = traceHeight(drawn, len, n, height, lw0, seed);
                vec2 at = steep ? on + up * h : on - vec2(0.0, h);
                float pd = length(fragCoord - at);
                float g = 0.9 * exp(-pd / (0.35 * r)) + 0.35 * exp(-pd / r);
                g *= 1.0 - smoothstep(0.75, 1.0, u); // it lifts off at the new cell
                pen = max(pen, g);
                warm = max(warm, g);
            }
        }
    }
    ghost *= 1.0 - text;
    pen *= 1.0 - text;
    if (ghost + pen <= 0.0) return;
    fragColor = fragColor * (1.0 - ghost) + vec4(CURSOR, 1.0) * ghost;
    fragColor = fragColor * (1.0 - pen) + vec4(mix(INK, HOT, clamp(warm, 0.0, 1.0)), 1.0) * pen;
}
