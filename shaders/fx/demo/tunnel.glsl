// Demo Tunnel: a part of Demo, built into demo.glsl by tools/demo-combine.py.
// It still runs alone (PART in demo.glsl is the way to hold one part).
// Marked text: what the apps mark glows or stands out (see "Marked text"
// below); ACCENTS false leaves it out, as when running light.
// A flight down a round tube tiled in the classic XOR pattern (own shader):
// rows of tiles in a 16-colour palette rush past, the tube banks a little and
// turns without end, its far end always round the corner. In its 94 s
// showing stretches of it turn into copper bars, flipping tiles, plasma and
// dots. Marked text is
// pale blue chrome.
// This file also owns the shared frame. Run tools/demo-combine.py shaders/fx
// after editing it or any Demo scene.

const int PART = 1; // this part alone (demo.glsl holds all five, PART 0, or one)
const float SHOW = 94.0; // a show, here the tunnel's alone (demo.glsl: all five parts')
const float LOOP = 600.0; // the wrapped clock: every rate below runs a whole number of times in it
const float TAU = 6.2831853;

// ---------- The scene ----------
const float TUNNEL_FLY = 0.75; // tile repeats per second toward the viewer (times 600 a whole number)
const float TUNNEL_TEXELS = 16.0; // XOR texture size, per repeat
const float TUNNEL_AROUND = 4.0; // texture repeats around (whole: no seam where the angle wraps)
const float TUNNEL_TWIST = 0.26; // repeats around per repeat of depth, on average (it swings by a third)
const float TUNNEL_SPIN = 1.0 / 60.0; // repeats around per second (times 600 a whole number)
const float TUNNEL_SEAM = 0.08; // the dark seam around each tile, of its size
const float TUNNEL_BRIGHT = 0.50; // the wall at its brightest, near the viewer
const float TUNNEL_TURN = 0.10; // how hard the tube turns (C below), on average; it swings by a third
const float TUNNEL_FALLOFF = 0.35; // the light from the camera: brightness 1 / (1 + this * depth^2), depth in tile repeats
const vec3 TUNNEL_HAZE = vec3(0.030, 0.022, 0.060); // what the far wall sinks into
const float TUNNEL_SHUTTER = 0.025; // motion blur: seconds of flight a frame smears
const bool TUNNEL_SHINE = true; // glazed tiles: a gloss band along the tube, light bleeding into the seams

// Sixteen entries over four cyclic keys (violet, magenta, amber, blue).
const vec3 TUNNEL_KEYS[4] = vec3[](
    vec3(0.30, 0.10, 0.66), vec3(0.88, 0.20, 0.60), vec3(0.98, 0.60, 0.20), vec3(0.16, 0.52, 0.96)
);
// Sections: in a showing (and so in Demo's tunnel part as alone), the plain
// tunnel for TUNNEL_PLAIN seconds, then copper bars, flipping tiles, plasma
// and dots for TUNNEL_EFFECT seconds each with TUNNEL_GAP seconds of the plain
// tunnel between them, and the plain tunnel again to the end. A stretch of the
// wall ramps into an effect and out again, on screen from when it shows
// clearly in the distance (TUNNEL_SECTION_LEAD rows ahead) until it has passed
// the camera; the flip, by the clock, as long. A switched-off effect leaves
// its time plain.
const bool TUNNEL_COPPER = true; // copper bars rushing through the tiles
const bool TUNNEL_FLIP = true; // waves of tiles turning over to their backs
const bool TUNNEL_PLASMA = true; // a plasma glowing through the tiles
const bool TUNNEL_DOTS = true; // the tiles shrink to round dots and grow back
const float TUNNEL_SCENE = 94.0; // seconds of the tunnel's showing in Demo, and its loop alone
const float TUNNEL_PLAIN = 8.0; // seconds of the plain tunnel at the start and the end
const float TUNNEL_EFFECT = 15.0; // seconds each effect is on screen
const float TUNNEL_GAP = 6.0; // seconds of the plain tunnel between them
const float TUNNEL_SECTION_RAMP = 30.0; // rows
const float TUNNEL_SECTION_LEAD = 32.0; // two repeats of depth
// The section at rows of the showing's wall (rows from where the camera was
// at its start), which effect, 0..3: copper, flip, plasma, dots (else none),
// and its ramp in, full stretch and ramp out, 0..1.
float tunnelSection(float rows, out float which) {
    float rate = TUNNEL_FLY * TUNNEL_TEXELS; // rows a second
    float x = rows - TUNNEL_SECTION_LEAD - rate * TUNNEL_PLAIN;
    which = floor(x / (rate * (TUNNEL_EFFECT + TUNNEL_GAP)));
    if (which < 0.0 || which > 3.0) return 0.0;
    x -= which * rate * (TUNNEL_EFFECT + TUNNEL_GAP);
    float span = rate * TUNNEL_EFFECT - TUNNEL_SECTION_LEAD;
    return smoothstep(0.0, TUNNEL_SECTION_RAMP, x)
        * (1.0 - smoothstep(span - TUNNEL_SECTION_RAMP, span, x));
}
const float TUNNEL_FRONT_SPEED = 1.6; // repeats of depth per second
const float TUNNEL_FLIP_AT = TUNNEL_PLAIN + TUNNEL_EFFECT + TUNNEL_GAP; // the flip's start in the showing
// The flip in time: a front from behind the camera spreads it into the
// distance, and a second one pushes it out past the far end, gone after
// TUNNEL_EFFECT seconds. 0..1 at a depth in repeats, soft over that many
// repeats, at seconds into the showing.
float tunnelFront(float deep, float seq, float soft) {
    float local = seq - TUNNEL_FLIP_AT;
    float span = TUNNEL_EFFECT - 4.0 / TUNNEL_FRONT_SPEED; // the second front clears the view (4 repeats) in time
    return smoothstep(0.0, soft, local * TUNNEL_FRONT_SPEED - deep)
        * smoothstep(0.0, soft, deep - (local - span) * TUNNEL_FRONT_SPEED);
}
float tunnelHash(float p) {
    p = fract(p * 0.1031);
    p *= p + 33.33;
    p *= p + p;
    return fract(p);
}

vec3 tunnelPalette(float t) {
    float f = floor(fract(t) * 16.0) / 4.0;
    int i = int(floor(f));
    return mix(TUNNEL_KEYS[i], TUNNEL_KEYS[(i + 1) % 4], fract(f));
}

// A tube that keeps turning: the cross-section at depth z projects to a
// circle of radius r = k / z whose center has moved C / r toward the turn
// (the axis bending away by z squared, seen in perspective). Its far end is
// always behind the inner wall: a pixel (x toward the turn, y across) sees
// the nearest wall, the largest root of
//     r^4 - (x^2 + y^2) r^2 + 2 C x r - C^2 = 0,
// at least 0.41 sqrt(C) deep (at the inner wall's silhouette), so there is
// no vanishing point to alias. Solved by Ferrari's method: the resolvent
// cubic's largest root in closed form, the term q / sqrt(2m) from the
// perfect square (no division near x = 0), then one Newton step.
// dr: how fast r changes across the screen, for the footprint.
float tunnelNearest(float x, float y, float C, out float dr) {
    float P = x * x + y * y;
    float q = 2.0 * C * x;
    float b = 0.25 * P * P + C * C; // the cubic m^3 - P m^2 + b m - q^2 / 8
    float pd = b - P * P / 3.0;
    float qd = -2.0 * P * P * P / 27.0 + P * b / 3.0 - q * q / 8.0;
    float disc = 0.25 * qd * qd + pd * pd * pd / 27.0;
    float t;
    if (disc > 0.0) {
        float s = sqrt(disc);
        float a = -0.5 * qd + s, c = -0.5 * qd - s;
        t = sign(a) * pow(abs(a), 1.0 / 3.0) + sign(c) * pow(abs(c), 1.0 / 3.0);
    } else {
        float k = sqrt(-pd / 3.0);
        t = 2.0 * k * cos(acos(clamp(-qd / (2.0 * k * k * k), -1.0, 1.0)) / 3.0);
    }
    float m = max(t + P / 3.0, 1e-9);
    float root = sqrt(2.0 * m);
    float ratio = 2.0 * (q >= 0.0 ? 1.0 : -1.0) * sqrt((m - 0.5 * P) * (m - 0.5 * P) + C * C);
    float r = 0.0;
    float d1 = -2.0 * m + 2.0 * P - 2.0 * ratio;
    float d2 = -2.0 * m + 2.0 * P + 2.0 * ratio;
    if (d1 >= 0.0) r = 0.5 * (root + sqrt(d1));
    if (d2 >= 0.0) r = max(r, 0.5 * (sqrt(d2) - root));
    float slope = (4.0 * r * r - 2.0 * P) * r + 2.0 * C * x;
    float f = ((r * r - P) * r + 2.0 * C * x) * r - C * C;
    if (abs(slope) > 1e-6 && abs(f / slope) < 0.05 * r) r -= f / slope;
    slope = (4.0 * r * r - 2.0 * P) * r + 2.0 * C * x;
    dr = length(vec2(2.0 * C * r - 2.0 * x * r * r, -2.0 * y * r * r)) / max(abs(slope), 1e-5);
    return r;
}

vec3 sceneTunnel(vec2 cp, vec2 res, float T, float chunk) {
    vec2 p = (cp - 0.5 * res) / res.y;
    float phase = TAU * T / LOOP;
    // a shallow roll, the camera a little off the axis, and a turn that
    // never ends: it swings around, tightening and easing
    float bank = 0.22 * sin(11.0 * phase) + 0.08 * sin(23.0 * phase + 1.0);
    mat2 roll = mat2(cos(bank), sin(bank), -sin(bank), cos(bank));
    p = roll * p;
    vec2 axis = vec2(min(0.20, 0.10 * res.x / res.y) * sin(17.0 * phase + 0.6), 0.07 * sin(23.0 * phase - 0.4));
    float heading = 15.0 * phase + 1.2 * sin(7.0 * phase);
    vec2 toward = vec2(cos(heading), sin(heading));
    float turn = TUNNEL_TURN * (1.0 + 0.33 * sin(13.0 * phase));
    vec2 q = p - axis;
    float dr;
    float r = tunnelNearest(dot(q, toward), dot(q, vec2(-toward.y, toward.x)), turn, dr);
    vec2 radial = q - toward * (turn / r);

    float depth = 0.5 / r;
    float twist = TUNNEL_TWIST * (1.0 + 0.33 * sin(5.0 * phase));
    float u = depth + T * TUNNEL_FLY; // a fixed tile comes toward the viewer as its depth falls
    float v = atan(radial.y, radial.x) / TAU * TUNNEL_AROUND + depth * twist + T * TUNNEL_SPIN;

    // a chunky pixel's footprint in tiles: past half a tile the pattern and
    // seams fade to their average before they can shimmer
    float pixel = chunk / res.y;
    float deeper = depth / r * dr; // depth's change per screen height
    float du = pixel * deeper * TUNNEL_TEXELS;
    float dv = pixel * (TUNNEL_AROUND / TAU / r + deeper * twist) * TUNNEL_TEXELS;
    // motion blur: the tiles a frame's shutter sweeps past, two taps a
    // quarter of it each side of the middle (a box's average for a step);
    // the smear also widens the seams' antialiasing
    float smear = TUNNEL_FLY * TUNNEL_SHUTTER * TUNNEL_TEXELS;
    float foot = max(du + 0.5 * smear, dv);
    float detail = 1.0 - smoothstep(0.25, 1.5, foot);
    // the showing's clock, and the rows of its wall: the tiles' rows, from
    // where the camera was at its start
    float seq = mod(iTime, PART == 0 ? SHOW : TUNNEL_SCENE);
    float toSeq = TUNNEL_FLY * TUNNEL_TEXELS * (seq - T);
    float which;
    float sec = tunnelSection(u * TUNNEL_TEXELS + toSeq, which);
    float flipBack = 0.0, flipOn = 0.0, glint = 0.0;
    // the effect here (the flip by the clock, as it comes and goes with
    // fronts)
    bool dotsHere = TUNNEL_DOTS && which == 3.0;
    float copper = TUNNEL_COPPER && which == 0.0 ? sec : 0.0;
    float plasmaOn = TUNNEL_PLASMA && which == 2.0 ? sec : 0.0;
    bool flipNow = TUNNEL_FLIP && abs(seq - TUNNEL_FLIP_AT - 0.5 * TUNNEL_EFFECT) < 0.5 * TUNNEL_EFFECT + 1.0;
    float face = 0.0, pattern = 0.0, dotted = 0.0;
    // the flip's state of the tile under the last tap: the taps a fraction of
    // a tile apart mostly share one
    float flipRow = -1.0e9, on = 0.0, c = 1.0, sn = 0.0;
    for (int i = 0; i < 2; i++) {
        vec2 st = vec2(u + (float(i) - 0.5) * smear / (2.0 * TUNNEL_TEXELS), v) * TUNNEL_TEXELS;
        ivec2 tx = ivec2(floor(fract(st / TUNNEL_TEXELS) * TUNNEL_TEXELS));
        vec2 e = abs(fract(st) - 0.5);
        float edge = 0.5 - max(e.x, e.y);
        if (dotsHere) {
            // the tiles shrink to round dots, each in its own time, a pulse
            // running down the dots, and grow back
            float row = floor(st.x);
            float id = mod(row, 300.0) * TUNNEL_TEXELS * TUNNEL_AROUND + mod(floor(st.y), TUNNEL_TEXELS * TUNNEL_AROUND);
            float near;
            float k = tunnelSection(row + 0.5 + toSeq + 12.0 * (tunnelHash(id) - 0.5), near);
            k = clamp(k * (0.9 + 0.1 * sin(0.7 * row - TAU * T)), 0.0, 1.0);
            edge = mix(0.5, 0.42, k) - mix(max(e.x, e.y), length(e), k);
            dotted += 0.5 * k;
        }
        float lit = 1.0;
        if (flipNow) {
            // flip ripple: waves roll over the wall all the time, a new one
            // every 1.5 s from its own seed tile on the wall in view, and
            // every tile turns over on its own as one passes (its back in the
            // opposite keys). A section starts with a front from behind the
            // camera spreading into the distance, and ends with another one
            // pushing it out past the far end: never starting in view.
            float row = floor(st.x);
            if (row != flipRow) { // both taps share a column
                flipRow = row;
                float col = mod(floor(st.y), TUNNEL_TEXELS * TUNNEL_AROUND);
                float id = mod(row, 300.0) * 64.0 + col;
                on = tunnelFront(row / TUNNEL_TEXELS - T * TUNNEL_FLY + 0.6 * tunnelHash(id + 0.37), seq, 0.6); // ragged
                if (on > 0.0) {
                    float at = T - 0.12 * tunnelHash(id + 5.1);
                    float w = floor(at / 1.5);
                    // waves older than five have passed every tile in view:
                    // the deepest (4.7 repeats, at the tightest turn) lies
                    // under 170 tiles from a seed, the sixth's front 173 out
                    float turn = w - 4.0;
                    for (int k = 0; k < 5; k++) {
                        float wk = w - float(k);
                        float h = mod(wk, 400.0) * 3.7;
                        float start = 1.5 * wk;
                        vec2 seed = vec2(floor(start * TUNNEL_FLY * TUNNEL_TEXELS) + 90.0 * tunnelHash(h), 64.0 * tunnelHash(h + 1.7));
                        vec2 dd = vec2(row - seed.x, mod(col - seed.y + 32.0, 64.0) - 32.0);
                        turn += clamp((at - start - length(dd) / 24.0) / 0.3, 0.0, 1.0);
                    }
                    float ang = 3.1415927 * turn;
                    c = cos(ang);
                    sn = sin(ang);
                }
            }
            if (on > 0.0) {
                e.x /= mix(1.0, max(abs(c), 0.03), on);
                edge = 0.5 - max(e.x, e.y);
                lit = 1.0 + 1.4 * sn * sn * on;
                flipBack += 0.5 * step(c, 0.0) * on;
                flipOn += 0.5 * on;
            }
        }
        glint += 0.5 * lit;
        face += 0.5 * smoothstep(TUNNEL_SEAM - 0.5 * foot, TUNNEL_SEAM + 0.5 * foot, edge);
        pattern += 0.5 * float(tx.x ^ tx.y) / (TUNNEL_TEXELS - 1.0);
    }
    // dots glow brighter than the tiles they were, with no glaze between them
    float light = (0.16 + 0.84 * pattern) * (1.0 + 0.6 * dotted) * glint;
    // glazed: bright tiles bleed a little light into the seams around them,
    // as a bloom would
    float seam = mix(mix(TUNNEL_SHINE ? 0.42 + 0.30 * light : 0.42, 1.0, face), face, dotted);
    if (flipNow) seam = mix(seam, mix(0.12, 1.0, face), flipOn); // the gaps near black
    float tile = mix(mix(0.50, 0.32, dotted), light * seam, detail); // 0.50: the tiles' own average, lit and seamed (0.32 as dots)

    // colors painted on the wall: a step per row of tiles, drifting by, and
    // the XOR value a few entries further on, so its nested squares show in
    // hue as well as light (the average where the pattern has faded)
    float hue = floor(u * TUNNEL_TEXELS) / (6.0 * TUNNEL_TEXELS) + T / 120.0 + 0.19 * mix(0.5, pattern, detail);
    vec3 paint = tunnelPalette(hue);
    if (flipNow) paint = mix(paint, tunnelPalette(hue + 0.5), flipBack);
    // a soft light from the top left gives the tube its body
    float facing = clamp((-radial.y - 0.5 * radial.x) / (1.118 * r), -1.0, 1.0);
    vec3 wall = paint * tile * (0.70 + 0.30 * facing) * TUNNEL_BRIGHT;
    if (plasmaOn > 0.0) {
        // plasma: sines over the tiles, one flat color per tile, cycling
        // through the palette
        float row = floor(u * TUNNEL_TEXELS), col = floor(v * TUNNEL_TEXELS);
        float a = TAU * col / (TUNNEL_TEXELS * TUNNEL_AROUND);
        float pl = sin(row * 0.23 + 140.0 * phase) + sin(3.0 * a + row * 0.11 - 100.0 * phase)
            + sin(2.0 * a - row * 0.17 + 180.0 * phase) + sin(length(vec2(6.0 * sin(a), 0.2 * row - 8.0 * sin(31.0 * phase))));
        vec3 plasma = tunnelPalette(0.5 + 0.22 * pl + T / 20.0);
        // its crests lit, its troughs dark, the XOR pattern only a trace,
        // the seams near black
        float glow = smoothstep(-2.5, 2.5, pl);
        float faces = mix(0.85, mix(0.12, mix(0.8, 1.0, pattern), face), detail);
        vec3 lit = plasma * (0.25 + 2.2 * glow * glow) * faces;
        wall = mix(wall, lit * (0.70 + 0.30 * facing) * TUNNEL_BRIGHT, plasmaOn);
    }
    if (copper > 0.0) {
        // copper bars: raster gradients in the four keys rushing toward the
        // viewer through the tiles, at twice their speed
        float b = u * TUNNEL_TEXELS / 12.0 + 1.0 * T;
        float prof = 1.0 - abs(2.0 * fract(b) - 1.0);
        prof = mix(0.5, floor(prof * 8.0 + 0.5) / 8.0, 1.0 - smoothstep(0.5, 2.0, du / 12.0 * 8.0));
        vec3 bar = tunnelPalette(floor(b) / 4.0 + 0.03);
        vec3 bars = bar * prof + vec3(0.9, 0.9, 1.0) * pow(prof, 6.0) * 0.35;
        wall = mix(wall, bars * mix(0.35, 1.25, tile) * (0.75 + 0.25 * facing) * TUNNEL_BRIGHT * 1.6, copper);
    }
    if (TUNNEL_SHINE) {
        // the glaze catches the light in a band along the tube, on the tile
        // faces only, whitening the paint
        float gloss = max(facing, 0.0);
        gloss *= gloss * gloss;
        wall += mix(paint, vec3(1.0), 0.55) * gloss * gloss * mix(0.5, face, detail) * 0.30;
    }
    // the light comes from the camera: it falls off with depth, so the far
    // wall dims into a violet haze, and grazes the inner wall where that
    // turns away out of sight (r changes fast across the screen there), so
    // it darkens toward the corner's edge, which also hides where its tiles
    // fade
    float reach = (1.0 - 0.85 * smoothstep(1.5, 7.0, dr)) / (1.0 + TUNNEL_FALLOFF * depth * depth);
    return mix(TUNNEL_HAZE, wall, reach);
}

// ---------- The demo's frame ----------
// Text the apps mark (tmux, fish, nvim, Claude's statusline) comes in a
// color of its own (themes/demo), nvim's functions in their scheme's, moved a few
// steps in blue, which looks the same: see "Marked text" in fx/README.md. tools/shader.py check keeps MARKERS in step
// with the hex in their comments. ACCENTS false leaves all of it out.
// Match the color line from the background to a marker, then use adjacent
// stems to recover the coverage at softer edges.
const bool ACCENTS = true;
const int MARKER_COUNT = 2;
const vec3 MARKERS[MARKER_COUNT] = vec3[](
    vec3(240.63, 191.45, 84.24), // #fabd38 = yellow #fabd2f: marked in the theme
    vec3(184.54, 186.90, 74.83)  // #b8bb2f = green #b8bb26: functions in nvim
);
// One pixel of the opaque screen from bobs. Alpha holds the line mask.
vec4 markTexel(vec2 p) {
    ivec2 size = ivec2(iResolution.xy) - 1;
    return texelFetch(iChannel0, clamp(ivec2(floor(p)), ivec2(0), size), 0);
}

// Off the line from the background to a marker, at most (in 0..1): rounding
// leaves under one step of 255; a theme color's few steps of blue, at half
// coverage, still over two.
const float MARK_OFF_LINE = 1.8 / 255.0;

// The theme colors the markers imitate, in the same order (as in cursor/power.glsl).
const vec3 MIMICS[MARKER_COUNT] = vec3[](
    vec3(240.63, 191.45, 79.43), // #fabd2f yellow
    vec3(184.54, 186.90, 70.32)  // #b8bb26 green
);

// How far q lies off the line to t.
float offLine(vec3 q, vec3 t) {
    return length(q - clamp(dot(q, t) / max(dot(t, t), 1e-6), 0.0, 1.02) * t);
}

// Whether a pixel shown as p, on marker i's line from the background, is
// really the theme color it imitates over a panel: blue dimmed or thinned by a
// soft edge over surface 0 (Claude's statusline) lands on the line of the
// marked blue over the glass. The panel tells: the darkest of four pixels
// along the row, spread so that one of them misses every stroke. Only
// pixels already on a marker's line get here, so the reads cost next to nothing.
bool isMimic(vec3 p, int i, vec2 at) {
    vec3 panel = p;
    for (int k = 0; k < 4; k++) {
        float side = k % 2 == 0 ? 1.0 : -1.0;
        vec3 c = markTexel(at + side * vec2(k < 2 ? 5.0 : 10.0, 1.0)).rgb;
        if (dot(c, vec3(1.0)) < dot(panel, vec3(1.0))) panel = c;
    }
    vec3 q = p - panel;
    return offLine(q, MIMICS[i] / 255.0 - panel) < offLine(q, MARKERS[i] / 255.0 - panel);
}

// Whether a pixel is a marker's color blended with the background: on the line
// between them, at least half covered (so rounding can't hide the few steps of
// blue that tell a marker from its theme color). A letter's stems and its soft
// edges, also on thin strokes, which have no pixel of the marker's own color.
float markerCoverage(vec4 P, vec2 at) {
    vec3 bg = iBackgroundColor;
    vec3 d = P.rgb - bg;
    if (dot(d, d) < 0.0025) return 0.0;
    for (int i = 0; i < MARKER_COUNT; i++) {
        vec3 e = MARKERS[i] / 255.0 - bg;
        float a = dot(d, e) / max(dot(e, e), 1e-5);
        if (a >= 0.5 && a <= 1.02 && length(d - a * e) < MARK_OFF_LINE) return isMimic(P.rgb, i, at) ? 0.0 : min(a, 1.0);
    }
    return 0.0;
}

// ---------- end of marked text ----------

// Screen pixels per point: 1 on a 1x monitor, 2 on Retina, so that sizes in
// pixels (given for 1x) look the same on both. Ghostty does not say; the
// cursor does, keeping the font's height (1.32 em; an underline's from its
// width, 0.6 em), against a reference between the sizes Ghostty's windows get
// on each display: 29 pixels on a monitor at 22 pt, 45 on Retina at 17 pt (see
// Font size per display in fx/README.md). Rounded, so a few steps larger or
// smaller change nothing; 2 while the cursor gives no size.
const vec2 FONT_EM = vec2(0.6364, 1.273); // a letter's width and line height, in em
const float CURSOR_HEIGHT_1X = 17.5 * FONT_EM.y;
float pixelScale() {
    // by the rectangle's shape: wider than tall is an underline (the style
    // switches before the rectangle does, as on nvim's r)
    float h = iCurrentCursor.z > iCurrentCursor.w ? iCurrentCursor.z * FONT_EM.y / FONT_EM.x : iCurrentCursor.w;
    if (h < 8.0 || h > 300.0) return 2.0;
    return max(1.0, floor(h / CURSOR_HEIGHT_1X + 0.5));
}

// ---------- The demo's frame (the same in every Demo preset) ----------
const float DEMO_PIXEL = 2.0; // a chunky pixel, in pixels of a 1x screen
const float SCANLINE = 0.12; // a faint dark line under each chunky pixel
const float CELL_HEIGHT = 1.05; // adjust-cell-height in demo.glsl's header

float lum(vec3 c) {
    return dot(c, vec3(0.229, 0.692, 0.079));
}

bool darkTheme() {
    return lum(iBackgroundColor) < 0.5;
}

// Ink on either theme, in screen color units. Darker app panels on dark
// themes can still carry a quiet version of the scene.
float inkOf(vec3 c) {
    vec3 bg = iBackgroundColor;
    vec3 diff = darkTheme() ? c - bg : bg - c;
    return max(0.0, max(diff.r, max(diff.g, diff.b)));
}

// Where a pixel is in a row's letters: 0 at the top of capitals, 1 at the
// baseline, roughly. Used only for the colors of marked letters.
float letterHeight(vec2 fragCoord) {
    bool under = iCurrentCursor.z > iCurrentCursor.w; // by shape, not style
    float h = under ? iCurrentCursor.z * FONT_EM.y / FONT_EM.x : iCurrentCursor.w;
    if (h < 8.0 || h > 300.0) h = 40.0;
    float row = floor(h * CELL_HEIGHT + 0.5);
    float bottom = under ? iCurrentCursor.y : iCurrentCursor.y - 0.5 * (h - row);
    return clamp((fract((fragCoord.y - bottom) / row) - 0.24) / 0.52, 0.0, 1.0);
}

// Marked coverage at q: 1 on a marker's own color; on text beside one, how
// far the pixel is from the background against the marker; else 0.
const vec2 BESIDE[4] = vec2[](vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0));
float markCover(vec2 q, vec4 P, float ink) {
    if (ink < 0.054) return 0.0;
    float own = markerCoverage(P, q);
    if (own > 0.0) return own;
    // Full strokes that aren't markers stay their native color, even when
    // they touch a marked glyph. The neighbour pass is for the blends only.
    if (ink > 0.59) return 0.0;
    for (int i = 0; i < 4; i++) {
        vec4 n = markTexel(q + BESIDE[i]);
        float k = markerCoverage(n, q + BESIDE[i]);
        if (k > 0.0) return min(k * ink / max(inkOf(n.rgb), 0.1), 1.0);
    }
    return 0.0;
}

// Finish the cursor pass's blur vertically. The horizontal spread fills the
// spacing between letters; the soft falloff leaves the scene to show between lines.
float linePlate(vec2 p, float ps) {
    vec2 uv = p / iResolution.xy;
    vec2 dy = vec2(0.0, 1.7 * ps / iResolution.y);
    float sum = 0.0;
    for (int i = -4; i <= 4; i++) {
        sum += texture(iChannel0, uv + float(i) * dy).a * (1.0 - abs(float(i)) / 5.0);
    }
    return sum / 5.0;
}

// Light a scene adds past the cap below, for a highlight that must outshine
// the rest of it (the glenz's glare); calmed under text as the scene is.
// No other part adds any.
vec3 demoGlare = vec3(0.0);
void demoAddGlare(vec3 light) {
    demoGlare += light;
}

// Cap the scene's luma and peaks. All background pixels in a line share the
// same smooth envelope; the ink itself never enters the local shading math.
vec3 demoFrame(vec2 p, float ps, vec3 fx, vec3 col, float ink) {
    vec3 base = vec3(0.023, 0.025, 0.038);
    float peak = max(fx.r, max(fx.g, fx.b));
    fx *= min(1.0, min(0.48 / max(peak, 0.001), 0.30 / max(lum(fx), 0.001)));
    float preserve = smoothstep(0.024, 0.22, ink);
    if (preserve >= 1.0) return col;
    float density = peak > 0.022 ? linePlate(p, ps) : 0.0;
    float calm = 1.0 / (1.0 + 22.0 * density + 70.0 * density * density);
    vec3 panel = clamp((col - iBackgroundColor) * 0.24, -0.017, 0.022);
    vec3 back = darkTheme() ? mix(vec3(0.044, 0.047, 0.065), base + fx, calm) + panel + demoGlare * calm
                            : col * (0.98 - 0.13 * calm) + fx * (0.16 * calm);
    return mix(back, col, preserve);
}

// The cursor pass already drew the copper and the letter under a block.
// That dark letter must not be mistaken for a hole in the background.
bool inDemoCursor(vec2 p) {
    vec4 c = iCurrentCursor;
    return iCursorVisible != 0 && all(greaterThanEqual(p, c.xy - vec2(0.0, c.w)))
        && all(lessThan(p, c.xy + vec2(c.z, 0.0)));
}

// ---------- This part's marked text ----------
// Marked text as a chrome logo font: above its horizon line sky blue to
// white, below it cornflower to cyan, with a glint sweeping over.
vec3 markColor(vec2 fragCoord, float T) {
    float s = letterHeight(fragCoord);
    vec3 col = mix(vec3(0.65, 0.75, 1.0), vec3(0.60, 0.95, 1.0), s);
    col = mix(col, vec3(1.0), 0.60 * (1.0 - smoothstep(0.03, 0.20, abs(s - 0.43))));
    // the glint: a slanted band crossing the screen every 6 seconds
    float x = fragCoord.x / iResolution.x + 0.25 * fragCoord.y / iResolution.y;
    float at = fract(T / 6.0) * 1.6 - 0.3;
    return mix(col, vec3(1.0), 0.78 * (1.0 - smoothstep(0.006, 0.03, abs(x - at))));
}

// ---------- Standalone entry point ----------
void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    vec2 res = iResolution.xy;
    float ps = pixelScale();
    float T = mod(iTime, LOOP);
    vec4 src = markTexel(fragCoord);
    vec3 col = src.rgb;
    if (inDemoCursor(fragCoord)) {
        fragColor = vec4(col, 1.0);
        return;
    }
    float ink = inkOf(col);
    float chunk = DEMO_PIXEL * ps;
    vec2 cell = floor(fragCoord / chunk);
    vec3 fx = sceneTunnel((cell + 0.5) * chunk, res, T, chunk);
    fx *= 1.0 - SCANLINE * smoothstep(chunk - 1.5 * ps, chunk - 0.5 * ps, fragCoord.y - cell.y * chunk);
    vec3 outc = demoFrame(fragCoord, ps, fx, col, ink);
    if (ACCENTS) {
        float k = markCover(fragCoord, src, ink);
        if (k > 0.0) {
            vec3 mark = markColor(fragCoord, T);
            outc = mix(outc, darkTheme() ? mark : mark * 0.30, k);
        }
    }
    fragColor = vec4(clamp(outc, 0.0, 1.0), 1.0);
}
