// ghostty-fx: Acid
// ghostty-fx-cursor: cursor/echoes.glsl
// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):
// external 0.28 W, with highlights 2.02 W; built-in 3.61 W, with highlights 29.3 W.
// Highlights: text the apps mark glows or stands out (see "Marked text"
// below); HIGHLIGHTS false leaves it out, as when running light. Marked text trips harder: fully saturated rainbow bands
// racing through its letters, and a pulsing neon glow in the opposite hues.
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
const float MARK_GLOW = 1.4; // its neon glow
const float MARK_GLOW_RADIUS = 8.0; // in screen pixels
const int MARK_GLOW_TAPS = 32; // per pixel; a 2x2 block shares its four sets

vec3 hsv2rgb(vec3 c) {
    vec3 p = abs(fract(c.xxx + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
    return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

float plasma(vec2 p, float t) {
    float v = sin(p.x * 3.1 + t)
            + sin(p.y * 4.3 - t * 1.3)
            + sin((p.x + p.y) * 2.3 + t * 0.7)
            + sin(length(p - vec2(0.5 * sin(t * 0.3), 0.4 * cos(t * 0.4))) * 6.0 - t * 1.1);
    return v * 0.25; // -1 .. 1
}

// Terminal content over the terminal's background color.
vec3 screen(vec2 uv) {
    vec4 c = texture(iChannel0, uv);
    return c.rgb + iBackgroundColor * (1.0 - c.a);
}

// ---------- Marked text ----------
// Text the apps mark (tmux, fish, nvim, Claude's statusline) comes in a theme
// color moved a few steps in blue, which looks the same: see "Glowing text" in
// aoc.glsl, where this comes from. tools/shader.py check keeps MARKERS in step
// with the hex in their comments. HIGHLIGHTS false leaves all of it out.
const bool HIGHLIGHTS = true;
const int MARKER_COUNT = 5;
const vec3 MARKERS[MARKER_COUNT] = vec3[](
    vec3(178.86, 225.31, 172.27), // #a6e3a7 = green #a6e3a1: tmux session, Claude's cost and context
    vec3(206.64, 213.71, 246.93), // #cdd6fa = text #cdd6f4: tmux's active tab, fish commands
    vec3(145.85, 178.78, 238.74), // #89b4f4 = blue #89b4fa: nvim functions
    vec3(245.12, 226.81, 186.16), // #f9e2b5 = yellow #f9e2af: nvim types
    vec3(182.47, 189.70, 242.92)  // #b4bef8 = lavender #b4befe: Claude's project directory
);
// the theme's colors (Catppuccin Mocha), as they arrive: a blend that one of
// them explains as well as a marker is plain text, not marked. Overlay 2, the
// tmux tab numbers, is nearly text #cdd6f4 dimmed, so its edges over the bar
// sit on the line to the text marker; the theme colors alone missed that.
const int THEME_COUNT = 26;
const vec3 THEMES[THEME_COUNT] = vec3[](
    vec3(241.45, 224.74, 220.75), // #f5e0dc rosewater
    vec3(235.98, 206.37, 205.71), // #f2cdcd flamingo
    vec3(236.99, 195.98, 228.83), // #f5c2e7 pink
    vec3(197.08, 167.40, 241.61), // #cba6f7 mauve
    vec3(228.93, 144.11, 167.80), // #f38ba8 red
    vec3(224.04, 163.24, 172.51), // #eba0ac maroon
    vec3(239.38, 181.96, 141.78), // #fab387 peach
    vec3(245.12, 226.81, 180.91), // #f9e2af yellow
    vec3(178.86, 225.31, 167.04), // #a6e3a1 green
    vec3(165.46, 223.96, 213.08), // #94e2d5 teal
    vec3(156.08, 217.88, 232.71), // #89dceb sky
    vec3(135.70, 196.94, 232.14), // #74c7ec sapphire
    vec3(145.85, 178.78, 244.37), // #89b4fa blue
    vec3(181.83, 189.68, 249.02), // #b4befe lavender
    vec3(206.64, 213.71, 241.39), // #cdd6f4 text
    vec3(187.45, 193.74, 219.57), // #bac2de subtext1
    vec3(167.27, 172.77, 197.68), // #a6adc8 subtext0
    vec3(148.09, 152.81, 175.86), // #9399b2 overlay2
    vec3(127.91, 131.84, 153.98), // #7f849c overlay1
    vec3(108.72, 111.87, 132.16), // #6c7086 overlay0
    vec3(88.54, 90.90, 110.28), // #585b70 surface2
    vec3(69.36, 70.93, 88.47), // #45475a surface1
    vec3(49.18, 49.97, 66.60), // #313244 surface0
    vec3(30.00, 30.00, 44.81), // #1e1e2e base
    vec3(24.00, 24.00, 36.02), // #181825 mantle
    vec3(17.00, 17.00, 26.24) // #11111b crust
);
const float MARK_FIT = 1.2; // how far off the line a pixel may be, in steps of 255
const float MARK_MIN = 0.3; // coverage below which a marker and its theme color look alike
// where markAt looks for a letter's background, in rows: along its own row,
// as the line the cursor is on (and other panels) can have another background
// than the rows above and below
const int MARK_TAPS = 12;
const vec2 MARK_RING[MARK_TAPS] = vec2[](
    vec2(0.3, 0.12), vec2(-0.3, -0.12), vec2(0.6, -0.12), vec2(-0.6, 0.12),
    vec2(0.9, 0.12), vec2(-0.9, -0.12), vec2(1.2, -0.12), vec2(-1.2, 0.12),
    vec2(1.5, 0.12), vec2(-1.5, -0.12), vec2(1.8, -0.12), vec2(-1.8, 0.12)
);

// One pixel of the screen, unfiltered, as Ghostty drew it (premultiplied).
vec4 markTexel(vec2 p) {
    ivec2 size = ivec2(iResolution.xy) - 1;
    return texelFetch(iChannel0, clamp(ivec2(floor(p)), ivec2(0), size), 0);
}

bool markSame(vec4 a, vec4 b) {
    vec4 d = abs(a - b) * 255.0;
    return max(max(d.x, d.y), max(d.z, d.w)) < 0.5;
}

// A color as one number, its channels rounded to steps of 255: equal for
// two colors markSame takes as the same, short of rounding at a half step.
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

// How well the best theme color explains q, a pixel minus its background B,
// as a blend: the squared distance to its line, in steps of 255.
float themeFit(vec4 q, vec4 B) {
    float fit = 1e9;
    for (int i = 0; i < THEME_COUNT; i++) {
        vec4 t = vec4(THEMES[i] / 255.0, 1.0) - B;
        float c = clamp(dot(q, t) / max(dot(t, t), 1e-6), 0.0, 1.0);
        vec4 off = (q - c * t) * 255.0;
        fit = min(fit, dot(off, off));
    }
    return fit;
}

// Marked coverage of the pixel P over its background B: rgb is the marker's
// color times its coverage, a the coverage; zero where P is no blend of B and
// a marker. Ghostty blends a letter's edges into its background along a
// straight line, so edges and thin strokes count as much as stems.
// The lines from the background to each marker, and their scale for the
// coverage, for the background markAt found last: markOver takes that same
// background (a glow's taps use the B of the pixel they glow for), so they
// are worked out once per markAt instead of once per tap.
vec4 markLine[MARKER_COUNT];
vec4 markScale[MARKER_COUNT];

void markLines(vec4 B) {
    for (int i = 0; i < MARKER_COUNT; i++) {
        markLine[i] = vec4(MARKERS[i] / 255.0, 1.0) - B;
        markScale[i] = markLine[i] / max(dot(markLine[i], markLine[i]), 1e-6);
    }
}

vec4 markOver(vec4 P, vec4 B) {
    vec4 best = vec4(0.0);
    // the background itself, as most taps of a glow are: nothing to fit
    if (markSame(P, B)) return best;
    vec4 q = P - B;
    // over glass, alpha alone gives the coverage (markers are opaque)
    if (B.a < 0.999 && q.a < MARK_MIN * (1.0 - B.a)) return best;
    for (int i = 0; i < MARKER_COUNT; i++) {
        vec4 d = markLine[i];
        float c = dot(q, markScale[i]);
        if (c < MARK_MIN || c > 1.02 || c <= best.a) continue;
        vec4 off = (q - c * d) * 255.0;
        if (dot(off, off) >= MARK_FIT * MARK_FIT || themeFit(q, B) <= dot(off, off)) continue;
        best = vec4(MARKERS[i] / 255.0 * min(c, 1.0), min(c, 1.0));
    }
    return best;
}

// Whether a pixel of a marker's own color lies within reach pixels of p:
// marked letters have solid stems, while a blend of two other colors (the
// bottom edge of a tmux tab over the pane below, say) can pass for a marker's
// edge but has none beside it. Nearest first, so stems return at once.
bool markAnchored(vec2 p, int reach) {
    for (int r = 0; r <= reach; r++) {
        for (int y = -r; y <= r; y++) {
            for (int x = -r; x <= r; x++) {
                if (max(abs(x), abs(y)) != r) continue;
                if (isMarker(markTexel(p + vec2(x, y)))) return true;
            }
        }
    }
    return false;
}

// markOver for a glow's or bloom's filtered tap at screen position p (in
// pixels), over the background B of the pixel it glows for. A tap that blurs
// into marked text is near its stems, so one pixel of reach keeps it cheap.
vec4 markTap(vec2 p, vec4 B) {
    vec4 m = markOver(texture(iChannel0, p / iResolution.xy), B);
    return m.a > 0.0 && markAnchored(p, 1) ? m : vec4(0.0);
}

// Marked text at screen position p (in pixels, any fraction), as markOver,
// and in B the background of the letters there: the color that most of the
// pixels left and right of p show, markers left out (the glass, or the panel
// an app paints). The most frequent one, not a majority: in dense text at 1x,
// fewer than half of them can be background.
// The coverage comes from the screen filtered at p, as a preset that warps
// the screen reads it, so marked letters line up with the rest and keep
// smooth edges: a filtered pixel of marked text is a blend of the marker and
// B too. An edge too faint to tell from the theme color (below MARK_MIN)
// counts when a pixel beside it is marked. A glow or bloom passes B to
// markTap for its own filtered taps, for the same reason.
vec4 markAt(vec2 p, out vec4 B) {
    float row = iCurrentCursor.w > 0.0 ? iCurrentCursor.w : 24.0;
    vec2 px = 1.0 / iResolution.xy;
    vec4 P = texture(iChannel0, p * px);
    // Most of the screen is background: where the pixel and the two nearest
    // taps of the vote show the same color, and it is no marker, that is the
    // background, and nothing is marked here. Three reads instead of twelve.
    B = P;
    if (markSame(P, markTexel(p + MARK_RING[0] * row)) && markSame(P, markTexel(p + MARK_RING[1] * row))
        && !isMarker(P)) {
        markLines(B);
        return vec4(0.0);
    }
    // The vote, in one pass and three slots (Misra-Gries): a tap of a slot's
    // color counts for it, another takes an empty slot, or else counts
    // against all three. A color on more than a quarter of the taps keeps
    // its slot, and the slot with the most wins. No arrays and no pairs: a
    // vote over all pairs spent most of markAt's time.
    uint k0 = 0u, k1 = 0u, k2 = 0u;
    int n0 = 0, n1 = 0, n2 = 0;
    vec4 c0 = vec4(0.0), c1 = vec4(0.0), c2 = vec4(0.0);
    for (int i = 0; i < MARK_TAPS; i++) {
        vec4 t = markTexel(p + MARK_RING[i] * row);
        if (isMarker(t)) continue;
        uint k = markKey(t);
        if (n0 > 0 && k == k0) n0++;
        else if (n1 > 0 && k == k1) n1++;
        else if (n2 > 0 && k == k2) n2++;
        else if (n0 == 0) { k0 = k; c0 = t; n0 = 1; }
        else if (n1 == 0) { k1 = k; c1 = t; n1 = 1; }
        else if (n2 == 0) { k2 = k; c2 = t; n2 = 1; }
        else { n0--; n1--; n2--; }
    }
    B = n0 >= n1 && n0 >= n2 ? c0 : (n1 >= n2 ? c1 : c2);
    markLines(B);
    if (markSame(P, B)) return vec4(0.0);
    vec4 m = markOver(P, B);
    if (m.a > 0.0) return markAnchored(p, 3) ? m : vec4(0.0);
    // a faint edge: how far P lies toward the marker of a marked neighbour.
    // Only a pixel near a marker's line at low coverage can be one, so
    // other text (most of it) skips reading the neighbours.
    vec4 q = P - B;
    bool faint = false;
    for (int i = 0; i < MARKER_COUNT; i++) {
        float c = clamp(dot(q, markScale[i]), 0.0, MARK_MIN);
        vec4 off = (q - c * markLine[i]) * 255.0;
        faint = faint || (c > 0.0 && dot(off, off) < 4.0 * MARK_FIT * MARK_FIT);
    }
    if (!faint) return vec4(0.0);
    for (int i = 0; i < 4; i++) {
        vec2 o = vec2(i == 0 ? 1.0 : (i == 1 ? -1.0 : 0.0), i == 2 ? 1.0 : (i == 3 ? -1.0 : 0.0));
        vec4 n = markOver(texture(iChannel0, (p + o) * px), B);
        if (n.a <= 0.0) continue;
        vec4 d = vec4(n.rgb / n.a, 1.0) - B;
        float c = clamp(dot(q, d) / max(dot(d, d), 1e-6), 0.0, MARK_MIN);
        vec4 off = (q - c * d) * 255.0;
        if (dot(off, off) < 4.0 * MARK_FIT * MARK_FIT && c > m.a && themeFit(q, B) > dot(off, off)) m = vec4(n.rgb / n.a * c, c);
    }
    return m.a > 0.0 && markAnchored(p, 3) ? m : vec4(0.0);
}
// ---------- end of marked text ----------

// The sum of a value over the 2x2 block of pixels the GPU shades together,
// from the differences to the neighbours it keeps for derivatives (as in
// aoc.glsl). Call it outside branches that differ between pixels.
vec2 blockSide(vec2 fragCoord) { // per axis: +1 if the neighbour is after this pixel
    vec2 p = mod(floor(fragCoord), 2.0);
    float sx = (p.x == (dFdx(p.x) > 0.0 ? 0.0 : 1.0)) ? 1.0 : -1.0;
    float sy = (p.y == (dFdy(p.y) > 0.0 ? 0.0 : 1.0)) ? 1.0 : -1.0;
    return vec2(sx, sy);
}
vec4 quadSum(vec4 v, vec2 fragCoord) {
    vec2 s = blockSide(fragCoord);
    vec4 pair = 2.0 * v + s.x * dFdx(v);
    return 2.0 * pair + s.y * dFdy(pair);
}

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

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    vec2 res = iResolution.xy;
    vec2 uv = fragCoord / res;
    float t = iTime;
    float ps = pixelScale(); // glow and bleed are in pixels of a 1x screen

    // breathing warp
    float breathe = 0.5 + 0.5 * sin(t * WARP_SPEED * 0.7);
    vec2 warp = vec2(sin(uv.y * 7.0 + t * WARP_SPEED), cos(uv.x * 5.0 - t * WARP_SPEED * 1.3));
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
    float field = plasma(p, t * FLOW_SPEED * 4.0);
    float hue = fract(field + t * HUE_SPEED);

    vec3 back = hsv2rgb(vec3(hue, 0.9, 1.0)) * BG_BRIGHTNESS;
    // text: a rainbow running along the lines, offset from the plasma behind it
    float textHue = fract(hue + 0.5 + uv.x * TEXT_RAINBOW - uv.y * 0.3 - t * HUE_SPEED * 3.0);
    vec3 textRainbow = hsv2rgb(vec3(textHue, TEXT_SATURATION, 1.0));
    vec3 text = mix(textRainbow, max(cg, textRainbow * 0.6), 0.25);

    vec3 color = vec3(
        mix(back.r, text.r, ink.r),
        mix(back.g, text.g, ink.g),
        mix(back.b, text.b, ink.b));

    // marked text: its own, faster rainbow
    vec4 markBack;
    float marked = HIGHLIGHTS ? markAt(wuv * res, markBack).a : 0.0;
    float markHue = fract(uv.x * MARK_BANDS - uv.y * 2.0 - t * MARK_HUE_SPEED + 0.15 * sin(t * 1.7 + uv.y * 30.0));
    vec3 trippy = hsv2rgb(vec3(markHue, 1.0, 1.0)) * (1.1 + 0.25 * sin(t * 5.0 + uv.x * 40.0));
    color = mix(color, trippy, marked);

    // neon glow: light from nearby text, in two rings, tinted by the rainbow
    float glow = 0.0;
    float markGlow = 0.0;
    for (int i = 0; i < 12; i++) {
        float a = float(i) * 0.5236;
        vec2 dir = vec2(cos(a), sin(a)) * ps / res;
        glow += distance(screen(wuv + dir * GLOW_RADIUS), bg) / range * 0.6;
        glow += distance(screen(wuv + dir * GLOW_RADIUS * 2.2), bg) / range * 0.3;
    }
    glow = clamp(glow / 10.8, 0.0, 1.0);
    vec3 glowColor = hsv2rgb(vec3(fract(textHue + 0.08), 0.9, 1.0));
    color += glowColor * glow * GLOW * (1.0 - 0.6 * ink.g);
    // marked text's own glow: a spiral of filtered taps, so it comes out as a
    // soft cloud rather than copies of the letters around them. The four
    // pixels of a 2x2 block each read a quarter of one spiral (tap 4i + slot)
    // and share the sum, so each gets four times the taps.
    vec2 glow2 = vec2(0.0); // x: marked, y: weights
    if (HIGHLIGHTS) {
        vec2 bp = mod(floor(fragCoord), 2.0);
        float slot = bp.x + 2.0 * bp.y;
        const float N = 4.0 * float(MARK_GLOW_TAPS);
        for (int i = 0; i < MARK_GLOW_TAPS; i++) {
            float j = 4.0 * float(i) + slot;
            float r = MARK_GLOW_RADIUS * sqrt((j + 0.5) / N);
            float a = j * 2.39996;
            float wi = 1.0 - 0.6 * r / MARK_GLOW_RADIUS;
            glow2 += vec2(markTap(wuv * res + vec2(cos(a), sin(a)) * r * ps, markBack).a * wi, wi);
        }
    }
    glow2 = quadSum(vec4(glow2, 0.0, 0.0), fragCoord).xy;
    markGlow = glow2.y > 0.0 ? glow2.x / glow2.y : 0.0;
    markGlow = clamp(markGlow * 2.5, 0.0, 1.0) * (0.65 + 0.35 * sin(t * 3.0));
    color += hsv2rgb(vec3(fract(markHue + 0.5), 1.0, 1.0)) * markGlow * MARK_GLOW * (1.0 - marked);

    // color bleed: red smears one way, blue the other, like an overdriven signal
    float inkL = clamp(distance(screen(wuv - vec2(BLEED * ps, 0.0) / res), bg) / range, 0.0, 1.0);
    float inkR = clamp(distance(screen(wuv + vec2(BLEED * ps, 0.0) / res), bg) / range, 0.0, 1.0);
    color += vec3(1.0, 0.2, 0.6) * inkL * 0.15 * (1.0 - ink.g)
           + vec3(0.2, 0.6, 1.0) * inkR * 0.15 * (1.0 - ink.g);

    // rings pulsing out from the cursor
    if (iCursorVisible != 0 && min(iCurrentCursor.z, iCurrentCursor.w) > 0.0) {
        vec2 cursor = iCurrentCursor.xy + vec2(iCurrentCursor.z, -iCurrentCursor.w) * 0.5;
        float d = distance(fragCoord, cursor) / res.y;
        float ring = pow(0.5 + 0.5 * sin(d * 60.0 - t * 4.0), 6.0) * exp(-d * 3.0);
        color += hsv2rgb(vec3(fract(hue + 0.25), 0.8, 1.0)) * ring * RINGS * (1.0 - ink.g);
    }

    fragColor = vec4(color, 1.0);
}
