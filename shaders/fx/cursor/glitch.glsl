// ghostty-fx cursor: tape glitch (VHS)
// When the cursor moves, the picture breaks: lines tear sideways around the old
// and new rows, and blocks of the screen glitch at random spots scattered
// roughly along the path: torn, color-split, inverted, frozen into static or
// with rows repeated. Typing breaks only a few small spots; the bigger the
// jump, the more breaks, the bigger, the further from the path, and the longer
// they stay, jumping around the area they hit. The cursor itself is the
// off-white of a VCR's on-screen menu, not the theme's color. Runs before VHS.

const float DURATION = 0.6; // seconds the glitch lasts after typing
const float DURATION_JUMP = 0.9; // seconds it lasts after the biggest jumps
const float DANCE = 2.5; // how far breaks hop around their spot, in cell heights
const float DANCE_RATE = 7.0; // hops per second
const float TEAR = 45.0; // max sideways shift of torn lines, in screen pixels
const float SPLIT = 7.0; // color split, in screen pixels
const float BAND = 2.5; // torn band above and below the cursor rows, in cell heights
const int SITES = 24; // max number of break sites
const float SCATTER = 8.0; // how far breaks stray from the path at most, in cell heights
const vec3 CURSOR = vec3(0.92, 0.90, 0.82); // the cursor's own color: a VCR menu's off-white

// Screen pixels per point: 1 on a 1x monitor, 2 on Retina, so that sizes in
// pixels (given for 1x) look the same on both. Ghostty does not say; the
// cursor does, keeping the font's height (1.32 em; an underline's from its
// width, 0.6 em), against a reference between the sizes Ghostty's windows get
// on each display: 29 pixels on a monitor at 22 pt, 45 on Retina at 17 pt (see
// Font size per display in fx/README.md). Rounded, so a few steps larger or
// smaller change nothing; 2 while the cursor gives no size.
// A letter's width and line height, in em; ghostty-fx puts in the preset's font's.
const vec2 FONT_EM = vec2(0.6, 1.32);
const float CURSOR_HEIGHT_1X = 26.4;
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

// The cursor in the off-white of a VCR's on-screen menu (CURSOR) instead of
// the theme's color: its pixels in the cursor's color take it, edges blended
// toward the letter under a block (or toward the background, beside a bar or
// an underline) keep their share of it. The color is read from the screen, at
// the rectangle's corner, as Ghostty hands colors to shaders in Display P3 and
// iCurrentCursorColor need not match it, and compared as shown over the
// background, as a thin bar's pixels are only partly covered. Only while it
// stands out from the background, so a blink's dark phase recolors nothing.
void recolorCursor(inout vec4 color, vec2 at) {
    vec4 c = iCurrentCursor;
    if (iCursorVisible == 0 || min(c.z, c.w) <= 0.0) return;
    if (at.x < c.x || at.x >= c.x + c.z || at.y < c.y - c.w || at.y >= c.y) return;
    vec3 bg = iBackgroundColor;
    vec4 corner = texture(iChannel0, (vec2(c.x + 0.5 * min(c.z, 2.0), c.y - c.w + 1.0)) / iResolution.xy);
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
    color = max(color - k * vec4(to, 1.0), 0.0) + k * vec4(CURSOR, 1.0);
}

// The screen at q, its cursor recolored: torn and repeated blocks carry it.
vec4 tex(vec2 q) {
    vec4 s = texture(iChannel0, q / iResolution.xy);
    recolorCursor(s, q);
    return s;
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    vec2 q = fragCoord;
    fragColor = tex(q);

    float t = iTime - iTimeCursorChange;
    if (t > DURATION_JUMP) return;

    vec4 c = iCurrentCursor;
    vec4 p = iPreviousCursor;
    if (iCursorVisible == 0 || min(c.z, c.w) <= 0.0 || min(p.z, p.w) <= 0.0 || t < 0.0) return;
    vec2 cc = c.xy + vec2(c.z, -c.w) * 0.5;
    vec2 pc = p.xy + vec2(p.z, -p.w) * 0.5;
    float jump = distance(cc, pc);
    if (jump < 0.5) return;

    // Scale tape damage in font heights; an underline only gives that via its width.
    float cell = c.z > c.w ? c.z * FONT_EM.y / FONT_EM.x : c.w;
    // small for typing, up to 1 for big jumps
    bool typing = jump < cell * 2.0;
    float size = typing ? 0.06 : clamp(jump / (cell * 12.0), 0.2, 1.0);
    float duration = typing ? DURATION * 0.5 : mix(DURATION, DURATION_JUMP, smoothstep(0.2, 1.0, size));
    if (t > duration) return;
    float seed = mod(iTimeCursorChange, 600.0); // same breaks for the whole event; small, as big times lose float precision
    float frame = floor(mod(iTime, 600.0) * 30.0); // stutter: breaks flicker frame by frame

    vec2 sq = q; // where to sample from
    vec3 tint = vec3(0.0);
    float invert = 0.0;
    float stat = 0.0;
    float split = 0.0;

    // 1. torn band around the old and new rows
    if (t < DURATION * 0.7) { // the tearing stays short, the breaks below linger
        float k = pow(1.0 - t / (DURATION * 0.7), 2.0) * size;
        float band = cell * BAND;
        float inBand = max(1.0 - smoothstep(band * 0.6, band, abs(q.y - cc.y)),
                           1.0 - smoothstep(band * 0.6, band, abs(q.y - pc.y)));
        float slice = floor(q.y / (3.0 * pixelScale()));
        float tear = (hash(vec2(slice, frame)) - 0.5) * 2.0 * TEAR * pixelScale() * k * inBand;
        tear *= step(0.3, hash(vec2(slice * 1.7, floor(mod(iTime, 600.0) * 25.0))));
        sq.x += tear;
        split = max(split, k * inBand);
    }

    // 2. break sites scattered along the path
    vec2 ab = cc - pc;
    vec2 perp = normalize(vec2(-ab.y, ab.x) + 1e-4);
    int siteCount = typing ? 1 : int(float(SITES) * size * size + 2.0);
    // A site strays at most this far from the path (scatter, hops and its own
    // half size): pixels beyond skip the sites without computing any.
    float reach = cell * (size * (SCATTER * 1.12 + DANCE * 1.42) + (8.0 * size + 1.0) * 0.5 + 0.5) + 1.0;
    vec2 toPath = q - pc;
    float fromPath = length(toPath - ab * clamp(dot(toPath, ab) / max(dot(ab, ab), 1e-4), 0.0, 1.0));
    if (fromPath > reach) siteCount = 0;
    for (int i = 0; i < SITES; i++) {
        if (i >= siteCount) break;
        float fi = float(i);
        vec2 h = vec2(hash(vec2(fi, seed)), hash(vec2(fi + 7.1, seed)));
        // each site has its own start and length inside the event
        float start = hash(vec2(fi, seed + 3.3)) * duration * 0.45;
        float len = mix(0.15, 0.55, hash(vec2(fi, seed + 5.7))) * duration;
        if (t < start || t > start + len) continue;
        if (hash(vec2(fi, frame)) < 0.25) continue; // flicker

        // position: somewhere along the path, strayed off it
        vec2 pos = mix(pc, cc, h.x) + perp * (h.y - 0.5) * 2.0 * SCATTER * cell * size;
        pos.x += (hash(vec2(fi, seed + 9.0)) - 0.5) * SCATTER * cell * size;
        // dance: hop around the spot, more for bigger jumps
        float hop = floor(mod(iTime, 600.0) * DANCE_RATE + hash(vec2(fi, seed + 8.0)) * 5.0);
        pos += (vec2(hash(vec2(fi, hop)), hash(vec2(fi + 2.0, hop))) - 0.5) * 2.0 * DANCE * cell * size;
        // shape: mostly wide, flat strips like tape damage
        vec2 dim = vec2(mix(1.0, 8.0, hash(vec2(fi, seed + 1.9 + hop * 0.01))) * size + 1.0,
                        mix(0.25, 1.0, hash(vec2(fi, seed + 4.4 + hop * 0.01)))) * cell * 0.5;
        if (any(greaterThan(abs(q - pos), dim))) continue;

        float kind = hash(vec2(fi, seed + 2.2 + floor(hop / 3.0))); // changes kind now and then
        if (kind < 0.3) {
            // torn: the block shifts sideways, per few rows
            sq.x += (hash(vec2(floor(q.y / (4.0 * pixelScale())), frame + fi)) - 0.5) * TEAR * pixelScale() * 1.5;
            split = 1.0;
        } else if (kind < 0.5) {
            // rows repeated: the whole block shows one smeared row
            sq.y = pos.y + dim.y * (floor(hash(vec2(fi, frame)) * 3.0) / 3.0 - 0.3);
        } else if (kind < 0.65) {
            invert = 1.0;
        } else if (kind < 0.85) {
            stat = 1.0;
        } else {
            // color shift: the block goes magenta or cyan
            tint = hash(vec2(fi, seed + 6.6)) < 0.5 ? vec3(0.35, -0.1, 0.35) : vec3(-0.15, 0.3, 0.35);
            split = 1.0;
        }
    }

    if (all(equal(sq, q)) && split == 0.0 && invert == 0.0 && stat == 0.0 && all(equal(tint, vec3(0.0)))) return;
    vec4 g = tex(sq);
    if (split > 0.0) {
        g.r = tex(sq + vec2(SPLIT * pixelScale() * split, 0.0)).r;
        g.b = tex(sq - vec2(SPLIT * pixelScale() * split, 0.0)).b;
    }
    vec3 rgb = g.rgb;
    float a = g.a;
    if (invert > 0.0) {
        vec3 full = rgb + iBackgroundColor * (1.0 - a);
        rgb = 1.0 - full;
        a = 1.0;
    }
    if (stat > 0.0) {
        float n = hash(floor(q / 2.0) + frame * 1.37);
        rgb = mix(rgb, vec3(n), 0.75);
        a = 1.0;
    }
    rgb = clamp(rgb + tint * max(a, 0.6), 0.0, 1.0);
    a = max(a, length(tint) > 0.0 ? 0.6 : 0.0);
    fragColor = vec4(rgb, max(a, max(rgb.r, max(rgb.g, rgb.b))));
}
