// ghostty-fx: Unknown Pleasures
// ghostty-fx-font: Monaspace Xenon; 2x 16.5 pt; 1x 21 pt; cask font-monaspace
// ghostty-fx-theme: themes/unknown-pleasures
// ghostty-fx-accent: graphite
// ghostty-fx-config: cursor-color = #b4afa2
// ghostty-fx-config: cursor-text = #000000
// ghostty-fx-config: adjust-cell-height = 18%
// ghostty-fx-cursor: cursor/trace.glsl
// Power (GPU over effects off; M5 Pro, December 2026; code 5e80ccb7; see fx/README.md, Battery cost):
// external 0.33 W; built-in 1.63 W.
// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):
// external not measured; built-in not measured.
// No marked text: what the apps mark looks as any other.
// The plot on the cover of Joy Division's Unknown Pleasures (1979), alive:
// eighty successive radio pulses of the pulsar CP 1919, stacked, each line
// hiding the ones behind it, opaque behind the terminal (own shader).
//
// Faithful to the source:
// - CP 1919 (PSR B1919+21) is the first pulsar found, by Jocelyn Bell in the
//   Cambridge chart records of 1967. Harold D. Craft Jr. recorded its pulses
//   at Arecibo, at 318 MHz, and plotted them for his Cornell PhD thesis
//   (1970, "Radio Observations of the Pulse Profiles and Dispersion Measures
//   of Twelve Pulsars", figure 5.37): "Many consecutive pulses from CP 1919.
//   Time increases toward the right and toward the top of the figure."
//   Reprinted white on red (IAU Highlights of Astronomy, 1970), white on cyan
//   (Scientific American, January 1971), white on black (Graphis Diagrams,
//   1974) and in The Cambridge Encyclopaedia of Astronomy (1977, p. 111),
//   where Bernard Sumner found it; Peter Saville inverted it to white on
//   black in a black frame.
// - 80 lines, one per rotation, PERIOD apart (ATNF: 1.3373021602 s), each
//   centered on the pulse, the earliest at the bottom: so the newest pulse
//   comes in at the top, at the back, and the stack moves toward us.
// - Lines in front hide those behind: Craft found the plain plot "too
//   confusing" and wrote a masking routine.
// - Each pulse is a few subpulses, P2_MS apart at this frequency (Weltevrede
//   et al. 2006/07: about 32 ms at 92 cm), under a double-humped envelope
//   (a barely resolved conal double, Rankin 1983) about 40 ms wide (Sci Am
//   1971: "less than 50 thousandths of a second"); they drift earlier from
//   pulse to pulse, a band coming round every P3 rotations (4.2 to 4.4
//   measured), and vary in strength from pulse to pulse.
// - Between the pulses the lines carry the receiver's noise.
// Invented for the animation:
// - the window of WINDOW_MS (no source gives it; the pulse takes about a
//   third of the cover's plot);
// - the view: the stack seen tilted back (DEPTH), the newest line far off
//   at the top, the nearest as wide as the screen, fading out at its
//   bottom edge, with far more of the noise between pulses than the cover's
//   plot shows (Craft tried an angled "hillside" view and kept the flat one);
// - the subpulses' exact widths, heights and jitter;
// - the lines in grey rather than the cover's white, so text reads over them;
// - the plotter pen: Craft's plots came off a Calcomp pen plotter, here it
//   draws each newest line as it comes in, slower than real time, the
//   stretch just drawn glowing warm behind it (AFTERGLOW);
// - scintillation: the interstellar medium makes the pulses swell and fade
//   together; real, but its pace here (tens of seconds) is chosen;
// - P3 = 449/104 and a clock of 449 rotations, so everything comes round
//   seamlessly (see LOOP).
// All of it behind text, never over it, with a dark seam around every letter,
// and a warm grey cursor, lighter than the lines, tracing pulses
// (cursor/trace.glsl).
// Text never moves and keeps its colors.

// Trims (what was tried to make it cheaper; see /fx-trim).
// December 2026, M5 Pro, bench with a built-in-sized screen full of comments in
// Monaspace Xenon, 17.9% of the GPU:
// - turned down live: looking for text at 10 points instead of 18, so half a
//   cell to either side instead of a whole one, 16.9%: more black around text
//   looks better, and is worth that little.
// - less gain: 14 points, 17.5%.
// - shows: 6 points, or 10 spread wider: bright bits of line between letters.
// - no dimming over words at all, 15.4%: comments get hard to read.

// The parts, each on its own (for measuring, as in "unknown-pleasures:PEN=false").
const bool PEN = true; // the plotter pen drawing the newest line
const bool SCINTILLATION = true; // the pulses swelling and fading together
const bool TEXT_FADE = true; // the lines dimming over words, not only at the letters

// The pulsar, from the sources above.
const float PERIOD = 1.3373021602; // seconds a rotation, a line
const float LOOP = 449.0 * PERIOD; // 600.47 s: the clock wraps on a whole rotation
const float P2_MS = 30.0; // between subpulses, at 318 MHz
const float P3 = 449.0 / 104.0; // 4.317 rotations until a drift band comes round; divides LOOP
const float SUB_SIGMA = 4.6; // a subpulse's width, ms (a sigma; invented)
const float WINDOW_MS = 110.0; // the time across a plot of the cover's shape (invented)
const float SAMPLES = 200.0; // the plotter's samples across WINDOW_MS (invented)
const float NOISE = 0.2; // the noise, in units of a line's height scale
const float NOISE_PULSE = 1.4; // and this much more on the pulse

// The plot, seen tilted back: the newest line far off at the top, the
// stack coming toward us, its nearest line as wide as the screen and
// fading out at its bottom edge, those behind narrower.
const int LINES = 80; // as in the plot, down to the bottom edge
const float PAST_LINES = 5.0; // lines kept on past the bottom edge, sinking flat, so a hill leaving uncovers nothing
const vec2 FADE_Y = vec2(0.70, 0.99); // the whole plot fades out between these, of the screen's height
const float DEPTH = 2.0; // how much farther the newest line is than the nearest (1: flat)
const float BACK_Y = 0.10; // the newest line's baseline, of the screen's height from the top
const float FRONT_Y = 1.0; // the nearest line's, at the bottom edge
const float FRONT_WIDTH = 1.0; // the nearest line's width, of the screen's width; those behind narrower
const float PULSE_SIZE = 0.66; // the pulse's scale halfway back, against the cover's plot at the screen's height
const float FOG = 0.7; // how bright the newest line is against the nearest
const float RISE = 7.0; // a strong pulse's height, in line spacings (halfway back)
const vec2 PEAK = vec2(8.0, 11.0); // the rare taller ones round off from the first toward the second
const float LINE_W = 1.0; // in pixels of a 1x screen, halfway back
const float PEN_DRAW = 0.85; // of a rotation, for the pen to cross the plot
const float PEN_GLOW = 5.0; // the pen tip's glow, in pixels of a 1x screen
const float AFTERGLOW = 0.3; // of a line's length behind the pen that still glows, fading off
const float FRESH = 0.55; // how much brighter and warmer a line is as it is drawn
const float FRESH_W = 0.7; // and how much thicker

// Colors in Display P3, as Ghostty takes shader output; the page black, as on the cover.
const vec3 INK = vec3(0.50, 0.495, 0.475); // a warm grey, dimmer than the cover's white so text reads over it
const vec3 PEN_HOT = vec3(0.62, 0.58, 0.50); // the pen tip, a little warmer and brighter than the lines
const vec3 PAGE = vec3(0.0);
const float SEAM = 2.0; // the dark seam around letters, in pixels of a 1x screen
const float TEXT_DIM = 0.2; // how bright the lines stay over words
const vec2 TEXT_REACH = vec2(1.0, 0.42); // how far to look for text: cells across, font heights up and down

// Screen pixels per point: 1 on a 1x monitor, 2 on Retina, so that sizes in
// pixels (given for 1x) look the same on both. Ghostty does not say; the
// cursor does, keeping the font's height (1.32 em; an underline's from its
// width, 0.6 em), against a reference between the sizes Ghostty's windows get
// on each display: 29 pixels on a monitor at 22 pt, 45 on Retina at 17 pt (see
// Font size per display in fx/README.md). Rounded, so a few steps larger or
// smaller change nothing; 2 while the cursor gives no size.
const vec2 FONT_EM = vec2(0.62, 1.245); // a letter's width and line height, in em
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

// The receiver's noise as the plotter drew it: a random sample at every
// whole x, joined by straight lines; -1 to 1, and its slope: vec2(value, d/dx).
vec2 samples(float x, float seed) {
    float i = floor(x), f = x - i;
    float a = hash(vec2(i, seed)), b = hash(vec2(i + 1.0, seed));
    return vec2(mix(a, b, f) * 2.0 - 1.0, (b - a) * 2.0);
}

vec3 hash3(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yxz + 33.33);
    return fract((p3.xxy + p3.yzz) * p3.zyx);
}

// The pulse's envelope at t (ms from the window's middle): two humps.
float envelope(float t) {
    float a = (t + 9.0) / 9.0, b = (t - 8.0) / 8.5;
    return 0.85 * exp(-0.5 * a * a) + exp(-0.5 * b * b);
}
// The same and its slope: vec2(value, d/dt).
vec2 envelope2(float t) {
    if (abs(t) > 48.0) return vec2(0.0); // below 1e-8 out there
    float a = (t + 9.0) / 9.0, b = (t - 8.0) / 8.5;
    float ea = 0.85 * exp(-0.5 * a * a), eb = exp(-0.5 * b * b);
    return vec2(ea + eb, -ea * a / 9.0 - eb * b / 8.5);
}

// How strong pulse n comes in: its own luck, and scintillation, slow waves
// that come round in a loop's 449 rotations.
float energy(float n) {
    float e = 0.55 + 0.6 * hash(vec2(n, 1.3));
    if (SCINTILLATION) {
        float k = 6.2831853 * n / 449.0;
        e *= 0.78 + 0.32 * sin(13.0 * k + 1.1) + 0.14 * sin(29.0 * k + 4.0);
    }
    return e;
}

// Pulse n's height at t, in line spacings, and its slope per ms (one
// evaluation gives both, for lines as thick on flanks as on the flat);
// strength from energy(n).
vec2 profile(float t, float n, float strength, vec2 env) {
    vec2 h = vec2(0.0);
    if (env.x > 0.004) {
        // subpulses march earlier each rotation, P2 apart: a band every P3
        float drift = n / P3;
        float k = floor(t / P2_MS + drift + 0.5);
        vec2 sub = vec2(0.0);
        for (int j = -1; j <= 1; j++) {
            float kk = k + float(j);
            vec3 r = hash3(vec2(n, kk));
            float c = (kk - drift) * P2_MS + (r.x - 0.5) * 4.0;
            float a = 0.35 + r.y;
            float d = (t - c) / SUB_SIGMA;
            float g = a * exp(-0.5 * d * d);
            sub += vec2(g, -g * d / SUB_SIGMA);
        }
        sub.x += 0.3; // a broad rise under the subpulses
        h = vec2(sub.x * env.x, sub.y * env.x + sub.x * env.y) * (RISE * strength);
        if (h.x > PEAK.x) {
            // the strongest round off toward PEAK.y: no line rises higher,
            // which bounds how far each pixel has to look
            float room = PEAK.y - PEAK.x;
            float q = exp(-2.0 * (h.x - PEAK.x) / room);
            float th = (1.0 - q) / (1.0 + q); // tanh
            h = vec2(PEAK.x + room * th, h.y * (1.0 - th * th));
        }
    }
    // receiver noise, stronger on the pulse
    vec2 noise = samples(t * (SAMPLES / WINDOW_MS), n) * vec2(NOISE, NOISE * SAMPLES / WINDOW_MS);
    float gain = 1.0 + NOISE_PULSE * env.x;
    return h + vec2(noise.x * gain, noise.y * gain + noise.x * NOISE_PULSE * env.y);
}

vec4 texel(vec2 p) {
    ivec2 size = ivec2(iResolution.xy) - 1;
    return texelFetch(iChannel0, clamp(ivec2(floor(p)), ivec2(0), size), 0);
}
// How much of a color is text rather than background or a panel close to it.
float inkOf(vec3 c) {
    return smoothstep(0.06, 0.22, distance(c, iBackgroundColor));
}
vec3 overBackground(vec4 c) {
    return c.rgb + iBackgroundColor * (1.0 - c.a);
}

// A line's coverage of the pixel at q (y down), from its heights half a pixel
// left (cl) and right (cr) of the pixel's middle: the distance to that piece
// of it, so steep flanks stay as thick as flat ones.
float lineCover(float dy, float cl, float cr, float lw) {
    float slope = cr - cl;
    float dist = abs(dy - 0.5 * (cl + cr)) / sqrt(1.0 + slope * slope);
    return 1.0 - smoothstep(0.5 * lw - 0.5, 0.5 * lw + 0.5, dist);
}

// The plot at p (pixels, y down): ink coverage in x, the pen's glow in y,
// the freshly drawn lines' afterglow in z.
// A line at depth z (1 the nearest, DEPTH the newest) shows at scale
// k = 1/z: its baseline at yH + C k, its widths and heights k times as large,
// so the spacing between lines grows as k^2 toward us.
vec3 plot(vec2 p, vec2 res, float time, float ps) {
    float R = max(DEPTH, 1.05);
    float yTop = res.y * BACK_Y, yBot = res.y * FRONT_Y;
    float C = (yBot - yTop) / (1.0 - 1.0 / R);
    float yH = yBot - C;
    float dz = (R - 1.0) / float(LINES);
    float kRef = 2.0 / (R + 1.0); // halfway back
    float sRef = C * kRef * kRef * dz; // the spacing there
    // the cover's proportions halfway back: WINDOW_MS across 0.85 of a plot
    // PULSE_SIZE of the screen high
    float msPerUnit = WINDOW_MS / (0.85 * res.y * PULSE_SIZE) * kRef;
    float xHalf = 0.5 * FRONT_WIDTH * res.x; // a line's half width, at k = 1 (the nearest)
    float cx = 0.5 * res.x;
    float lw0 = LINE_W * ps;
    float glowR = PEN_GLOW * ps * 3.0;
    float reachUp = PEAK.y + 2.0; // more than a line can rise, in units of its height scale
    if (p.y < yTop - reachUp * sRef / kRef / R - glowR) return vec3(0.0);
    if (p.y > FADE_Y.y * res.y) return vec3(0.0); // faded out

    float beat = time / PERIOD;
    float scroll = fract(beat);
    float newest = floor(beat);
    // the pen crosses the newest line, then lifts
    float penX = PEN ? clamp(scroll / PEN_DRAW, 0.0, 1.0) - 0.5 : 0.5;
    float glow = 0.0;
    if (PEN && penX < 0.5) {
        float k0 = 1.0 / (R - scroll * dz);
        vec2 pen = vec2(cx + penX * 2.0 * xHalf * k0, yH + C * k0);
        float amp0 = sRef * k0 / kRef;
        float r = 2.0 * glowR; // past this the glow is below a step of 8-bit color
        // the pen's height only near it: the whole pulse for one pixel's glow
        if (abs(p.x - pen.x) < r && p.y < pen.y + NOISE * (1.0 + NOISE_PULSE) * amp0 + r
            && p.y > pen.y - (PEAK.y + NOISE * (1.0 + NOISE_PULSE)) * amp0 - r) {
            float n0 = mod(newest, 449.0);
            float pt = penX * 2.0 * xHalf * msPerUnit;
            pen.y -= profile(pt, n0, energy(n0), envelope2(pt)).x * amp0;
            float pd = length(p - pen);
            float tip = smoothstep(0.0, 0.05, scroll) * (1.0 - smoothstep(PEN_DRAW - 0.05, PEN_DRAW, scroll));
            glow = tip * FOG * (0.9 * exp(-pd / (0.35 * PEN_GLOW * ps)) + 0.35 * exp(-pd / (PEN_GLOW * ps)));
        }
    }

    // the line whose baseline is at p, and the nearest that can rise to it
    float dx = p.x - cx;
    float kMax = 1.0 / (R - (float(LINES) + PAST_LINES) * dz); // the last line kept
    float kAt = clamp((p.y - yH) / C, 1.0 / R, kMax);
    float mAt = (R - 1.0 / kAt) / dz - scroll;
    float a = reachUp * sRef / kRef;
    float kFar = C > a ? clamp((p.y - yH) / (C - a), 1.0 / R, kMax) : kMax;
    float mFar = (R - 1.0 / kFar) / dz - scroll;
    // off the pulse a line hardly rises: bound by the envelope over the
    // times these lines show at p
    float t1 = dx / kAt * msPerUnit, t2 = dx / kFar * msPerUnit;
    float tq = clamp(0.0, min(t1, t2), max(t1, t2));
    float env = abs(tq) < 20.0 ? 1.2 : envelope(tq);
    // the most a line rises, in units of its height scale (sRef k/kRef):
    // the pulse at its strongest (subpulses and rise 1.65, times energy up
    // to 1.43), its noise (NOISE, more on the pulse) and its width and edge
    float pxMargin = 0.5 * lw0 * 1.4 * (1.0 + FRESH_W) + 1.0;
    float noise = NOISE * (1.0 + NOISE_PULSE * env);
    float reach = min(env * RISE * 2.4, PEAK.y) + noise + pxMargin / (sRef * kAt / kRef);
    // the most a line above dips down to p, in spacings there (C kAt^2 dz)
    float down = noise * kRef / kAt + pxMargin / (C * kAt * kAt * dz);
    float kReach = C > reach * sRef / kRef ? clamp((p.y - yH) / (C - reach * sRef / kRef), 1.0 / R, kMax) : kMax;
    mFar = min(mFar, (R - 1.0 / kReach) / dz - scroll);
    float m0 = floor(mAt - down); // lines above, dipping down to p
    int count = min(int(floor(mFar) - m0) + 1, 48);
    float occluded = 0.0;
    float hidden = 0.0; // the pen's glow, behind the hills of the lines in front of the newest
    float fresh = 0.0;
    float lit = 0.0;
    // front to back: nearer lines hide the rest
    for (int i = 0; i < 48; i++) {
        if (i >= count) break;
        float m = m0 + float(count - 1 - i);
        if (m < 0.0 || m > float(LINES) + PAST_LINES) continue;
        float pos = m + scroll;
        float k = 1.0 / (R - pos * dz);
        if (abs(dx) > xHalf * k) continue; // past the line's end
        float n = mod(newest - m, 449.0);
        float base = yH + C * k;
        // screen pixels a unit of height; past the bottom edge the line sinks flat
        float amp = sRef * k / kRef * (1.0 - smoothstep(float(LINES), float(LINES) + PAST_LINES, pos));
        // a line that cannot rise to p even as the strongest pulse could
        // (envelope at most env here, energy at most 1.43) is skipped first
        if (base - (min(env * RISE * 2.36, PEAK.y) + noise) * amp - pxMargin > p.y) continue;
        float tpp = msPerUnit / k; // ms a screen pixel
        float tl = dx * tpp;
        vec2 envl = envelope2(tl);
        float e = envl.x > 0.004 ? energy(n) : 0.0; // off the pulse only noise
        // then one that cannot here, at its own energy
        if (base - (min(envl.x * RISE * 1.65 * e, PEAK.y) + NOISE * (1.0 + NOISE_PULSE * envl.x)) * amp - pxMargin > p.y) continue;
        vec2 hp = profile(tl, n, e, envl) * amp;
        float cl = base - hp.x + hp.y * 0.5 * tpp;
        float cr = base - hp.x - hp.y * 0.5 * tpp;
        // the newest line is drawn by the pen (nothing behind it to uncover)
        float shown = 1.0;
        if (m < 0.5) shown = PEN ? smoothstep(0.0, 1.0, penX * 2.0 * xHalf * k - dx) : smoothstep(0.0, 1.0, scroll);
        float depth = mix(FOG, 1.0, (k - 1.0 / R) / (1.0 - 1.0 / R));
        float lw = lw0 * clamp(k / kRef, 0.75, 1.4);
        // behind the pen the newest line glows, brightest at the tip and
        // fading off AFTERGLOW of its length back; once the pen has lifted,
        // that stretch runs on off the line's end, so a finished line is grey
        float warm = 0.0;
        if (PEN && m < 1.5) {
            float behind = (scroll + m) / PEN_DRAW - (dx / (2.0 * xHalf * k) + 0.5); // of the line's length
            warm = behind >= 0.0 ? max(0.0, 1.0 - behind / AFTERGLOW) : 0.0;
            warm *= warm;
            lw *= 1.0 + FRESH_W * warm;
        }
        float cov = lineCover(p.y, cl, cr, lw) * shown * depth * (1.0 - occluded);
        lit = max(lit, cov);
        fresh = max(fresh, cov * warm);
        occluded = max(occluded, smoothstep(-0.5, 0.5, p.y - 0.5 * (cl + cr)) * shown);
        if (m > 0.5) hidden = occluded;
        if (occluded > 0.999) break;
    }
    // toward the bottom the whole picture fades out, hidden lines staying hidden
    float fade = 1.0 - smoothstep(FADE_Y.x * res.y, FADE_Y.y * res.y, p.y);
    return vec3(lit * fade, glow * (1.0 - hidden), fresh * fade);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    vec4 src = texel(fragCoord);
    vec3 col0 = overBackground(src);
    float ink = inkOf(col0);
    float dark = 1.0 - smoothstep(0.35, 0.6, dot(iBackgroundColor, vec3(0.299, 0.587, 0.114)));
    // what shows of the plot here: all of it behind empty cells, behind
    // letters' soft edges what they leave; opaque panels close to the
    // background's color count as background
    float share = (src.a > 0.999 ? 1.0 - ink : 1.0 - src.a) * dark;
    if (share <= 0.0) {
        fragColor = vec4(col0, 1.0);
        return;
    }
    float ps = pixelScale();
    float time = mod(iTime, LOOP);
    vec3 ground = PAGE;
    vec3 l = plot(fragCoord, iResolution.xy, time, ps);
    vec3 col = mix(ground, INK, l.x) + PEN_HOT * (l.y + FRESH * l.z);
    // beside letters the plot steps back to the page: four pixels a seam's width away
    if (l.x + l.y > 0.02) {
        float sd = max(1.0, floor(SEAM * ps + 0.5));
        float near = max(max(inkOf(overBackground(texel(fragCoord + vec2(sd, 0.0)))),
                             inkOf(overBackground(texel(fragCoord - vec2(sd, 0.0))))),
                         max(inkOf(overBackground(texel(fragCoord + vec2(0.0, sd)))),
                             inkOf(overBackground(texel(fragCoord - vec2(0.0, sd))))));
        col = mix(col, ground, max(near, ink));
        // over words, between their letters too, the lines dim: text a cell
        // to either side or nearly half a row up or down, looked for a quarter
        // cell apart (between points farther apart thin stems slip through)
        if (TEXT_FADE && near < 0.999) {
            vec4 c = iCurrentCursor;
            float fh = c.z > c.w ? c.z * FONT_EM.y / FONT_EM.x : c.w;
            if (fh < 8.0 || fh > 300.0) fh = CURSOR_HEIGHT_1X * ps;
            vec2 step = vec2(fh / FONT_EM.y * FONT_EM.x * TEXT_REACH.x * 0.25, fh * TEXT_REACH.y);
            float word = 0.0;
            for (int i = 0; i < 18 && word < 0.999; i++) {
                int n = i / 2; // outward from here: 0, 1, -1, 2, -2 ...
                float x = float((n + 1) / 2) * (n % 2 == 0 ? -1.0 : 1.0);
                // one point above and one below, near and far in turns
                float y = (((n + 1) / 2 + i) % 2 == 0 ? 1.0 : 0.35) * (i % 2 == 0 ? 1.0 : -1.0);
                word = max(word, inkOf(overBackground(texel(fragCoord + vec2(x, y) * step))));
            }
            col = mix(col, mix(ground, col, TEXT_DIM), word);
        }
    }
    // letters as they were drawn; what is left of the pixel the plot
    vec3 text = src.a > 0.999 ? col0 * (1.0 - share) : src.rgb + iBackgroundColor * (1.0 - src.a) * (1.0 - dark);
    fragColor = vec4(clamp(text + col * share, 0.0, 1.0), 1.0);
}
