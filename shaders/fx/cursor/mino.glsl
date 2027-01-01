// ghostty-fx cursor: mino (Tetromino)
// The cursor is a piece of the game, in the light of the stage running
// (aqua, amber, magenta, violet, blossom pink, arc cyan; it fades from one
// to the next as the stage changes):
// - a block with focus is a block of the stage's skin, see-through a little,
//   its letter dark; Tetromino paints it, as it needs the scene behind (this
//   stage tags the cell with the letter's shape). An app's own block cursor,
//   a cell drawn in inverse colors (Claude Code's, while Ghostty's cursor
//   sits on it), gets the same block;
// - without focus the block is the ghost piece: its outline in the stage's
//   light with a soft glow inside, the box empty;
// - a bar is a beam of the light, white at its core; an underline the floor
//   a piece lands on, a bright line with a faint ghost of the cell above it.
// Moves:
// - typing locks the letter: a flash of the cell's outline closing in on it
//   and sparks off it, the stage's own: one to three bubbles rising from
//   anywhere on the cell (tide), embers (ember), squares in red, green and
//   blue (prism), twinkling stars (cosmos), petals falling (petal),
//   white-hot squares (storm);
// - Enter clears a line: a band of light runs out both ways along the row
//   left behind, with square sparks along it;
// - a jump leaves a trail of the stage's own things, no line: bubbles rising
//   off the path and a ripple where it lands (tide); a ball of fire rolling
//   after it, its tail of flame thinning, burning down as it
//   arrives, embers falling (ember); afterimages
//   of the neon frame split in red, green and blue (prism); twinkling star
//   dust behind a shooting star's head (cosmos); petals drifting down
//   (petal); a stretch of crackling arc running from the old cell to the
//   new, fading out at its ends, sparks off both cells (storm). Elsewhere a puff of light along the ground where it lands.
// Everything is bounded to the area it can reach, so pixels elsewhere stop
// after the one read.

const float LOOP = 600.0;
const float STAGE_LEN = 100.0; // as tetromino.glsl
const int STAGE = 0; // as tetromino.glsl: 1 to 6 holds that stage (ghostty-fx variant sets both)
const float WIPE = 2.4; // seconds a stage takes to open out (as tetromino.glsl)
const vec3 LIGHT[6] = vec3[](
    vec3(0.30, 0.90, 1.00), // tide
    vec3(1.00, 0.62, 0.20), // ember
    vec3(1.00, 0.30, 0.90), // prism
    vec3(0.62, 0.55, 1.00), // cosmos
    vec3(1.00, 0.62, 0.80), // petal
    vec3(0.45, 0.90, 1.00)  // storm
);
const float GLOW = 0.22; // the glow around the cursor at its edge
const float GLOW_RADIUS = 0.22; // its falloff, in font heights

// typing
const float LOCK_TIME = 0.45; // seconds the lock flash and sparks last
// Enter
const float SWEEP_TIME = 0.5; // seconds the line-clear band runs
const float SWEEP_CELLS = 28.0; // how far it runs each way, in cells
// jumps
const float FLY = 0.12; // seconds from the old position to the new
const float TRAIL = 0.4; // seconds the afterimages take to fade
const float LAND_TIME = 0.45;
const float DRIFT = 1.2; // seconds the bubbles, embers, dust and petals last
const float ARC_TIME = 0.16; // seconds the storm's arc crackles after the jump

// The lit block is handed to Tetromino tagged by this alpha, only in the
// block's rectangle: red is how much of the pixel is fill rather than
// letter, green how lit the cursor is now. Tetromino paints it over its scene.
const float BLOCK_TAG = 254.0 / 255.0;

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

float sq(float x) { return x * x; }
float hash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

// The stage's light now, fading to the next one's as it opens.
vec3 lightNow(float time) {
    float s = min(floor(time / STAGE_LEN), 5.0);
    float st = time - s * STAGE_LEN;
    int i = int(s);
    return mix(LIGHT[(i + 5) % 6], LIGHT[i], smoothstep(0.0, WIPE, st));
}

// Value noise, smooth.
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + 1.0), f.x), f.y);
}
// 1D value noise, interpolated linearly: kinks, as an arc has.
float kinked(float x) {
    float i = floor(x);
    return mix(hash(vec2(i, 1.3)), hash(vec2(i + 1.0, 1.3)), x - i);
}

float sdBox(vec2 p, vec2 c, vec2 h) {
    vec2 d = abs(p - c) - h;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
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

// The cursor's own pixels. A focused block is tagged for Tetromino: its fill
// read at the corner (the cursor's color, or an app's inverse cell), the
// letter's coverage from its blend with that fill, so even its antialiased
// edges stay solid. A block owns the whole cell in either phase, so the
// caller stops here even when the dark phase has no fill to recolor. Without
// focus a block is Ghostty's outline, a pixel or two wide: read at its very
// corner and recolored as a bar is, the box left empty.
bool paintCursor(inout vec4 color, vec2 fragCoord, vec4 c, bool block, bool hollow, vec3 light) {
    if (fragCoord.x < c.x || fragCoord.x >= c.x + c.z || fragCoord.y < c.y - c.w || fragCoord.y >= c.y) return false;
    if (block && abs(color.a - BLOCK_TAG) < 0.5 / 255.0) color = vec4(color.rgb / color.a, 1.0);
    vec3 bg = iBackgroundColor;
    vec2 probe = hollow ? vec2(c.x + 0.5, c.y - c.w + 0.5) : vec2(c.x + 0.5 * min(c.z, 2.0), c.y - c.w + 1.0);
    vec4 corner = texture(iChannel0, probe / iResolution.xy);
    vec3 to = corner.rgb + bg * (1.0 - corner.a);
    if (distance(to, bg) < 0.25) return block;
    bool ours = min(distance(to, iCursorColor), distance(to, iCurrentCursorColor.rgb)) <= 0.26;
    if (block && corner.a < 0.99) return true;
    // the letter: the cursor's text color on Ghostty's block, the background
    // on an app's inverse cell
    vec3 from = block ? (ours ? iCursorText : bg) : bg;
    vec3 shown = color.rgb + bg * (1.0 - color.a);
    vec3 line = to - from;
    float k = clamp(dot(shown - from, line) / max(dot(line, line), 1e-4), 0.0, 1.0);
    if (block) {
        color = vec4(vec3(k, cursorLit(c.xy + vec2(c.z, -c.w) * 0.5, c), 0.0) * BLOCK_TAG, BLOCK_TAG);
        return true;
    }
    if (!ours || distance(shown, from + line * k) > 0.08 || k < 0.05) return false;
    vec4 rest = max(color - k * vec4(to, 1.0), 0.0);
    color = rest + k * vec4(mix(light, vec3(1.0), hollow ? 0.15 : 0.45), 1.0);
    return true;
}

// A small square spark, `s` pixels across, centered at `at`.
float square(vec2 p, vec2 at, float s) {
    vec2 d = abs(p - at) - 0.5 * s;
    return 1.0 - smoothstep(-0.5, 0.5, max(d.x, d.y));
}
// A round one, r pixels in radius.
float disc(vec2 p, vec2 at, float r) {
    return 1.0 - smoothstep(r - 0.6, r + 0.6, length(p - at));
}
// A bubble: a thin ring with a glint, r pixels in radius.
float bubble(vec2 p, vec2 at, float r, float ps) {
    float ring = exp(-abs(length(p - at) - r) / (0.6 * ps));
    return 0.8 * ring + disc(p, at - vec2(0.35 * r), 0.25 * r + 0.3 * ps);
}
// A star twinkling: a cross of light, `s` pixels long, `w` its arms' width.
float twinkle(vec2 p, vec2 at, float s, float w) {
    vec2 d = abs(p - at);
    return exp(-d.x / w - d.y / s) + exp(-d.y / w - d.x / s) + exp(-dot(d, d) / (w * w * 4.0));
}
// A petal: a pointed oval `r` pixels long, turned by `a`.
float petal(vec2 p, vec2 at, float r, float a) {
    vec2 q = mat2(cos(a), sin(a), -sin(a), cos(a)) * (p - at);
    q.y *= 1.0 + 0.6 * smoothstep(-r, r, q.x); // narrower toward its tip
    return 1.0 - smoothstep(0.8, 1.15, length(q / vec2(r, 0.5 * r)));
}

// The cursor's cell in whole pixels, as Ghostty draws the block (and as tetromino.glsl reads it): its
// rectangle can sit half a pixel off (a balanced window padding), and then
// a column whose center lies on its edge, a hair either way, fell outside
// here but inside the block (the cursor's raw color showing there) and the
// other side the other way.
vec4 cursorCell(vec4 c) {
    vec2 lo = ceil(vec2(c.x, c.y - c.w) - 0.55);
    vec2 hi = ceil(vec2(c.x + c.z, c.y) - 0.55);
    return vec4(lo.x, hi.y, hi - lo);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    fragColor = texture(iChannel0, fragCoord / iResolution.xy);
    vec4 c = cursorCell(iCurrentCursor);
    vec4 p = iPreviousCursor;
    if (iCursorVisible == 0 || min(c.z, c.w) <= 0.0) return;

    bool under = c.z > c.w; // by shape, not style: the style switches first (nvim's r)
    bool block = !under && c.z > 0.3 * c.w;
    bool hollow = block && iFocus == 0;
    float time = STAGE == 0 ? mod(iTime, LOOP) : float(STAGE - 1) * STAGE_LEN + mod(iTime, STAGE_LEN);
    vec3 light = lightNow(time);
    int stage = int(min(floor(time / STAGE_LEN), 5.0));
    if (paintCursor(fragColor, fragCoord, c, block && !hollow, hollow, light)) return;

    float ps = pixelScale();
    float fh = under ? c.z * FONT_EM.y / FONT_EM.x : c.w; // the font's height for every shape
    float cw = c.z > fh * 0.3 ? c.z : fh * FONT_EM.x / FONT_EM.y; // a bar gives no width: a cell's, from the font
    vec2 cc = c.xy + vec2(c.z, -c.w) * 0.5;
    vec2 pc = p.xy + vec2(p.z, -p.w) * 0.5;
    float t = iTime - iTimeCursorChange;
    vec3 bg = iBackgroundColor;
    float ink = smoothstep(0.06, 0.22, distance(fragColor.rgb + bg * (1.0 - fragColor.a), bg));
    vec2 half_ = vec2(0.5 * cw, 0.5 * fh);
    // the cell the cursor stands in, whatever its shape
    vec2 cell = vec2(c.x + 0.5 * cw, c.y - 0.5 * fh);
    if (under) cell.y = c.y - 0.5 * fh;

    vec3 add = vec3(0.0);

    float d = sdBox(fragCoord, cc, c.zw * 0.5);
    if (d < fh * GLOW_RADIUS * 4.6) {
        float lit = hollow ? 1.0 : cursorLit(cc, c);
        if (d > 0.0) add += light * GLOW * lit * exp(-d / (fh * GLOW_RADIUS)) * (1.0 - ink);
        if (hollow && d <= 0.0) add += light * 0.14 * exp(d / (0.1 * fh)) * (1.0 - ink); // the ghost's inner glow
        if (under) {
            // an underline's ghost cell, faint (a bar has none)
            float g = abs(sdBox(fragCoord, cell, half_ - ps));
            add += light * 0.10 * lit * exp(-g / ps) * (1.0 - ink);
        }
    }

    vec2 move = cc - pc;
    bool moved = min(p.z, p.w) > 0.0 && t >= 0.0 && length(move) >= 0.5
        && t < max(max(LOCK_TIME, SWEEP_TIME), FLY + max(max(TRAIL, LAND_TIME), DRIFT));
    if (moved) {
        bool typing = abs(move.y) < 0.5 && abs(move.x) < fh * 1.5;
        bool newline = move.x < 0.0 && abs(move.y) >= 0.5 && abs(move.y) < 2.5 * fh; // a jump back along the same line is a jump
        if (typing) {
            if (t < LOCK_TIME && length(fragCoord - pc) < 2.5 * fh) {
                float k = t / LOCK_TIME;
                vec2 at = vec2(min(c.x, p.x) + 0.5 * cw, cell.y);
                // the cell's outline closing in on the letter
                float shrink = 0.35 * fh * (1.0 - k);
                float o = abs(sdBox(fragCoord, at, half_ + shrink));
                add += light * exp(-o / (0.9 * ps)) * (1.0 - k) * (1.0 - k) * 0.55 * (1.0 - ink);
                // three sparks off its top, the stage's own
                for (int i = 0; i < 3; i++) {
                    float fi = float(i);
                    float h = hash(vec2(fi, floor(iTimeCursorChange * 7.0)));
                    vec2 v = vec2((fi - 1.0) * 1.6 + (h - 0.5), -3.2 - h * 1.5) * fh; // per second; y down
                    vec2 top = at + vec2(0.0, -0.5 * fh);
                    vec2 sp = top + v * t + vec2(0.0, 9.0 * fh) * t * t;
                    vec3 tint = mix(light, vec3(1.0), 0.3);
                    float s = square(fragCoord, sp, 2.5 * ps);
                    if (stage == 0) {
                        // one to three bubbles, from anywhere on the cell,
                        // each a little later, rising faster and faster
                        float h2 = hash(vec2(floor(iTimeCursorChange * 7.0), fi + 5.0));
                        float n = 1.0 + floor(hash(vec2(floor(iTimeCursorChange * 7.0), 9.0)) * 2.6);
                        float bt = t - 0.12 * h2;
                        sp = at + vec2((h - 0.5) * 1.2 * cw + sin(bt * 16.0 + h * 6.0) * 0.07 * fh, (h2 - 0.6) * 0.6 * fh - 1.0 * fh * bt - 3.5 * fh * bt * bt);
                        s = fi < n && bt > 0.0 ? bubble(fragCoord, sp, (1.2 + 1.6 * h2) * ps, ps) : 0.0;
                    } else if (stage == 1) {
                        // embers, rising and flickering, cooling to red
                        sp = top + vec2((fi - 1.0) * 1.0 + (h - 0.5), -2.0 - h) * fh * t;
                        s = disc(fragCoord, sp, 1.4 * ps) * (0.7 + 0.3 * sin(t * 60.0 + fi * 2.0));
                        tint = mix(vec3(1.0, 0.85, 0.5), vec3(1.0, 0.25, 0.05), k);
                    } else if (stage == 2) {
                        tint = mix(vec3(i == 0 ? 1.0 : 0.15, i == 1 ? 1.0 : 0.15, i == 2 ? 1.0 : 0.15), vec3(1.0), 0.2);
                    } else if (stage == 3) {
                        s = twinkle(fragCoord, sp, (2.5 + 2.0 * abs(sin(t * 25.0 + fi))) * ps, 0.5 * ps);
                        tint = mix(light, vec3(1.0), 0.6);
                    } else if (stage == 4) {
                        // petals, thrown up softly and drifting down
                        sp = top + vec2((fi - 1.0) * 1.2 * fh * t + sin(t * 9.0 + h * 6.0) * 0.12 * fh, -1.6 * fh * t + 2.6 * fh * t * t);
                        s = petal(fragCoord, sp, 2.8 * ps, t * 7.0 + h * 6.0);
                        tint = mix(light, vec3(1.0), 0.45);
                    } else if (stage == 5) {
                        sp = top + v * 1.6 * t + vec2(0.0, 9.0 * fh) * t * t;
                        s = square(fragCoord, sp, 2.0 * ps);
                        tint = mix(light, vec3(1.0), 0.7);
                    }
                    add += tint * s * (1.0 - k) * (1.0 - ink);
                }
            }
        } else if (newline) {
            // a line clear running out along the row left behind
            float dy = fragCoord.y - (p.y - 0.5 * fh);
            if (t < SWEEP_TIME && abs(dy) < fh) {
                float k = t / SWEEP_TIME;
                float reach = SWEEP_CELLS * cw * (1.0 - (1.0 - k) * (1.0 - k));
                float dx = abs(fragCoord.x - pc.x);
                if (dx < reach + 2.0 * cw) {
                    float band = exp(-dy * dy / (0.08 * fh * fh));
                    float front = exp(-abs(dx - reach) / (0.6 * cw));
                    float body = smoothstep(reach + 0.5 * cw, reach - 2.0 * cw, dx);
                    vec2 g = vec2(floor(fragCoord.x / cw), floor(dy / (0.3 * fh)));
                    float h = hash(g + floor(iTimeCursorChange * 3.0));
                    float spark = step(0.8, h) * square(fragCoord, vec2((g.x + 0.5) * cw, p.y - 0.5 * fh + (g.y + 0.5) * 0.3 * fh - 0.6 * fh * k * (h - 0.9) * 10.0), 2.0 * ps);
                    float fade = (1.0 - k) * (1.0 - k);
                    add += mix(light, vec3(1.0), 0.35) * (band * (0.25 * body + 0.8 * front) + spark * body) * fade * (1.0 - 0.85 * ink);
                }
            }
        } else {
            // a jump: the stage's own trail along the way
            float len = length(move);
            vec2 dir = move / len;
            vec2 nrm = vec2(-dir.y, dir.x);
            vec2 toPath = fragCoord - pc;
            float along = dot(toPath, dir);
            float perp = dot(toPath, nrm);
            float head = len * smoothstep(0.0, FLY, t);
            float seed = floor(iTimeCursorChange * 7.0);
            // all a trail reaches: the cell along the path, and what drifts
            // off it (bubbles up, embers and petals down)
            float reach = max(half_.x, half_.y) + 3.0 * ps + (stage == 2 || stage == 5 ? 0.0 : 2.2 * fh);
            if (along > -reach && along < head + reach && abs(perp) < reach) {
                float u = clamp(along / len, 0.0, 1.0);
                float passedHere = FLY * u; // when the cursor flew past this point
                float fade = 1.0 - smoothstep(0.0, TRAIL, t - passedHere);
                float onPath = smoothstep(0.0, 4.0 * ps, along) * step(along, head);
                float glass = 1.0 - 0.8 * ink;
                if (stage == 0 || stage == 1 || stage == 3 || stage == 4) {
                    // things left along the path, one per stretch of it
                    int count = stage == 1 ? 6 : 16;
                    for (int i = 0; i < count; i++) {
                        float fi = float(i);
                        vec4 h = vec4(hash(vec2(fi, seed)), hash(vec2(fi, seed + 0.5)), hash(vec2(seed, fi + 0.3)), hash(vec2(fi + 0.7, seed)));
                        float f = (fi + h.x) / float(count);
                        float age = t - FLY * f;
                        if (age < 0.0 || age > DRIFT) continue;
                        float a = age / DRIFT;
                        vec2 base = pc + move * f + nrm * (h.y - 0.5) * 0.5 * fh;
                        if (stage == 0) {
                            // a bubble rising, wobbling, growing a little
                            vec2 at = base + vec2(sin(age * 8.0 + h.z * 6.0) * 0.15 * fh, -(0.9 + 0.6 * h.w) * fh * age - 0.6 * fh * age * age);
                            add += mix(light, vec3(1.0), 0.35) * bubble(fragCoord, at, (1.8 + 2.4 * h.z) * ps * (1.0 + 0.3 * a), ps) * (1.0 - a) * glass;
                        } else if (stage == 1) {
                            // an ember thrown off, falling, cooling
                            vec2 at = base + vec2((h.z - 0.5) * 1.2 * fh * age, (-0.8 * h.w * age + 2.4 * age * age) * fh);
                            float flick = 0.65 + 0.35 * sin(age * 50.0 + fi * 3.0);
                            vec3 hot = mix(vec3(1.0, 0.9, 0.6), vec3(0.9, 0.18, 0.03), smoothstep(0.0, 0.7, a));
                            add += hot * (disc(fragCoord, at, (1.0 + 0.8 * h.z) * ps) + 0.35 * exp(-length(fragCoord - at) / (2.0 * ps))) * flick * (1.0 - a) * glass;
                        } else if (stage == 3) {
                            // stardust twinkling in place, drifting a little
                            vec2 at = base + nrm * (h.w - 0.5) * 0.6 * fh + dir * 0.3 * fh * age;
                            float tw = 0.5 + 0.5 * sin(age * (18.0 + 14.0 * h.z) + fi * 2.0);
                            add += mix(light, vec3(1.0), 0.6) * twinkle(fragCoord, at, (2.5 + 5.0 * tw * h.z) * ps, 0.6 * ps) * (0.3 + 0.7 * tw) * (1.0 - a) * glass;
                        } else {
                            // a petal drifting down, swaying, turning
                            vec2 at = base + vec2(sin(age * 3.0 + h.z * 6.0) * 0.4 * fh, (0.5 + 0.5 * h.w) * fh * age + 0.3 * fh * age * age);
                            vec3 tint = mix(light, vec3(1.0, 0.9, 0.95), 0.15 + 0.3 * h.z);
                            add += tint * petal(fragCoord, at, (3.2 + 2.0 * h.z) * ps * (1.0 - a * a), age * (2.0 + 3.0 * h.w) + h.x * 6.0) * 0.9 * glass; // shrinking, not dimming
                        }
                    }
                }
                if (stage == 1) {
                    // a ball of fire rolling after the cursor along the way,
                    // a tail of flame behind it: it flares up, swells as it
                    // goes and burns down to nothing as it reaches the cell,
                    // the tail thinning out and rising off the path, tongues
                    // licking up all over it (whichever way the jump went)
                    float go = smoothstep(0.0, 0.45, t);
                    float at = len * go; // where its heart is along the way
                    float env = smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.28, 0.8, t));
                    float tailLen = max(min(clamp(0.7 * len, 1.2 * fh, 5.0 * fh) * (0.4 + 0.6 * go), at), 1e-3);
                    float b = clamp(at - along, 0.0, tailLen); // how far behind the heart
                    float w = fh * (0.32 + 0.36 * go) * env * pow(1.0 - b / tailLen, 0.6);
                    vec2 heart = pc + dir * (at - b) - vec2(0.0, (b / tailLen) * 0.12 * fh); // y down: the tail rises a little (a sideways jump stays level)
                    vec2 v = fragCoord - heart;
                    float up = -v.y;
                    float d = length(vec2(v.x, up > 0.0 ? up * 0.45 : up)); // reaching up, not down
                    float flame = 0.0;
                    if (w > 0.0 && d < 2.6 * w + 0.3 * fh) {
                        float nz = noise(vec2(fragCoord.x / (0.16 * fh) + seed * 3.1, fragCoord.y / (0.18 * fh) + t * 10.0)) * 0.65
                                 + noise(vec2(fragCoord.x / (0.07 * fh) - seed, fragCoord.y / (0.08 * fh) + t * 17.0)) * 0.35;
                        flame = clamp(1.0 - d / w - (nz - 0.45) * 0.9 * (0.6 + 0.4 * clamp(up / w, 0.0, 1.0)), 0.0, 1.0);
                    }
                    vec3 fire = mix(vec3(0.8, 0.1, 0.02), vec3(1.0, 0.55, 0.12), smoothstep(0.1, 0.5, flame));
                    fire = mix(fire, vec3(1.0, 0.93, 0.65), smoothstep(0.65, 0.95, flame));
                    // faint fire would read as text, its seam darkening the
                    // scene: it dies down by shrinking, not dimming
                    add += fire * smoothstep(0.15, 0.4, flame) * glass;
                } else if (stage == 2) {
                    // afterimages of the neon frame, their red, green and
                    // blue a little apart
                    for (int i = 1; i <= 6; i++) {
                        float f = float(i) / 7.0;
                        float passed = FLY * f;
                        if (t < passed) break;
                        float fd = 1.0 - smoothstep(0.0, TRAIL, t - passed);
                        vec2 at = pc + move * f;
                        vec3 rgb = vec3(0.0);
                        for (int k = 0; k < 3; k++) {
                            float o = sdBox(fragCoord, at - dir * (float(k) - 1.0) * 2.5 * ps * (1.0 + 4.0 * (t - passed)), half_);
                            rgb[k] = exp(-abs(o) / (0.9 * ps)) * 0.9 + (o < 0.0 ? 0.08 : 0.0);
                        }
                        add += rgb * fd * (0.3 + 0.7 * f) * glass;
                    }
                } else if (stage == 3) {
                    // the shooting star's head, a flash where it lands
                    add += mix(light, vec3(1.0), 0.6) * exp(-length(fragCoord - (pc + dir * head)) / (2.5 * ps)) * (1.0 - smoothstep(0.0, TRAIL, t - FLY)) * 0.8 * glass;
                } else if (stage == 5) {
                    // an arc running from the old cell to the new: a stretch of
                    // kinked line travelling along the way, thinning and fading
                    // out at both its ends and the path's, jumping to a new
                    // path 30 times a second
                    float tick = floor(t * 30.0);
                    float age = t - FLY;
                    float env = step(age, ARC_TIME) * (0.55 + 0.45 * hash(vec2(tick, seed))); // full, then gone: a dim arc would darken the scene
                    float fq = 2.0 + len / (0.8 * fh); // a kink every font height or so
                    vec2 bend = vec2(0.0);
                    float amp = 0.5;
                    for (int o = 0; o < 4; o++) {
                        bend += amp * (vec2(kinked(u * fq + tick * 7.31 + float(o) * 19.7), kinked(u * fq * 1.3 + tick * 3.17 + float(o) * 11.1 + 50.0)) - 0.5);
                        amp *= 0.55;
                        fq *= 2.1;
                    }
                    bend *= min(0.3 * len, 1.6 * fh) * sin(3.1416 * u);
                    float d = abs(perp - bend.x);
                    float d2 = abs(perp - bend.y * 1.4); // a second channel, thinner
                    float run = (t / (FLY + ARC_TIME)) * 1.5 - 0.25; // where the stretch is
                    float thick = exp(-sq((u - run) / 0.24)) * sqrt(max(sin(3.1416 * u), 0.0));
                    float w = ps * (0.55 + 0.55 * thick);
                    float core = max(exp(-d * d / (w * w + 1e-4)), 0.7 * exp(-d2 * d2 / (0.4 * w * w + 1e-4)));
                    add += (mix(light, vec3(1.0), 0.6) * core * 0.75 + light * exp(-d / (2.0 * ps)) * 0.3) * smoothstep(0.08, 0.45, thick) * env * onPath * glass;
                }
            }
            if (stage == 5) {
                // sparks off both ends while it crackles
                float tick = floor(t * 30.0), k = fract(t * 30.0);
                float age = t - FLY;
                if (age > 0.0 && age < ARC_TIME) {
                    for (int i = 0; i < 4; i++) {
                        float fi = float(i);
                        vec2 from = i < 2 ? pc : cc;
                        if (length(fragCoord - from) > fh) continue;
                        vec2 v = vec2(hash(vec2(fi, tick)) - 0.5, hash(vec2(tick, fi + 3.0)) - 0.7) * 0.8 * fh;
                        add += vec3(0.9, 0.95, 1.0) * square(fragCoord, from + v * k, 1.6 * ps) * (1.0 - k) * (1.0 - age / ARC_TIME) * (1.0 - 0.8 * ink);
                    }
                }
            }
            // landing: a puff of light along the ground
            float age = t - FLY;
            if (age > 0.0 && age < LAND_TIME) {
                float a = age / LAND_TIME;
                vec2 ground = vec2(cell.x, cell.y + 0.5 * fh);
                vec2 g = fragCoord - ground;
                if (stage == 0 && abs(g.y) < 0.8 * fh && abs(g.x) < 3.5 * cw) {
                    // a ripple spreading on the water's face
                    float r = cw * (0.5 + 3.0 * a);
                    float ring = exp(-abs(length(g / vec2(1.0, 0.25)) - r) / (1.2 * ps));
                    add += mix(light, vec3(1.0), 0.3) * ring * (1.0 - a) * 0.7 * (1.0 - 0.85 * ink);
                } else if (stage != 0 && stage != 5 && abs(g.y) < 0.6 * fh && abs(g.x) < 3.0 * cw) {
                    float spread = cw * (0.6 + 2.2 * (1.0 - (1.0 - a) * (1.0 - a)));
                    float dust = exp(-g.y * g.y / (2.5 * ps * ps)) * smoothstep(spread, spread * 0.4, abs(g.x));
                    add += mix(light, vec3(1.0), 0.4) * dust * (1.0 - a) * (1.0 - a) * 0.8 * (1.0 - 0.85 * ink);
                }
            }
        }
    }

    if (max(add.r, max(add.g, add.b)) <= 0.0) return;
    fragColor.rgb = min(fragColor.rgb + add, 1.0);
    fragColor.a = max(fragColor.a, max(fragColor.r, max(fragColor.g, fragColor.b)));
}
