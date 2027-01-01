// ghostty-fx: Synthwave
// ghostty-fx-font: Tech Mono FX; 2x 19 pt; 1x 24 pt; file fonts/TechMonoFX.ttf
// ghostty-fx-theme: themes/synthwave
// ghostty-fx-accent: pink
// ghostty-fx-config: adjust-cell-height = 13%
// ghostty-fx-cursor: cursor/neon.glsl
// Power (GPU over effects off; M5 Pro, December 2026; code 2ed2958f; see fx/README.md, Battery cost):
// external 0.60 W; built-in 3.42 W.
// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):
// external not measured; built-in not measured.
// No marked text: what the apps mark looks as any other; a glow around it was
// never more than a thin rim, and not worth its power.
// A night drive to a neon city. The road winds toward the skyline: flat
// out on calm straights, then easing into spells of bends that come at us
// from the distance, over rolling swells. We change lanes to pass slower
// cars, and streetlights rush past in misty cones of light, each pooling on
// the wet road in the opposite neon of its shoulder; what comes close streaks
// with our speed. A grid on the shoulders resolves into larger cells in the
// distance; out to the sides it fades and blurs into the dark. The horizon
// holds still: in a bend the far things only slide aside, the farther the
// less: the sun, then two rows of towers, paler with distance, that wrap
// around us a little and blur away at the edges of the view. The sky goes
// from indigo to the haze at the horizon, warming with a golden wash over
// the road while the sun rides high, with stars kept clear of the sun and
// soft veils of cloud lit pink from below near it; broad searchlights sweep
// over the city. The sun sinks from copper to hot pink in a soft glow. Dusk,
// midnight and dawn trade places every ten minutes. Alternating cyan and pink
// neon pyramids stand behind the city on both sides, an individual peak
// glitching now and then. At night, and now and then at dusk and dawn, light
// cycles race past in runs, one after another, trailing walls of light. The
// scene is opaque, with a dark seam around text, and over the sun darkness along
// words too; the neon cursor fades between cyan and pink, a see-through pane over
// the scene (cursor/neon.glsl).

// Colors in Display P3, as Ghostty takes shader output.
const vec3 SKY_TOP = vec3(0.020, 0.025, 0.075);
const vec3 SUN_TOP = vec3(0.77, 0.43, 0.24);
const vec3 SUN_LOW = vec3(0.71, 0.055, 0.29);
const vec3 GRID_PINK = vec3(0.96, 0.18, 0.48);
const vec3 GRID_BLUE = vec3(0.11, 0.78, 0.94);
const vec3 NEON_PINK = vec3(1.0, 0.3, 0.7);
const float LOOP = 600.0;
const float SUN_RADIUS = 0.235; // in screen heights
const float SEAM = 1.6; // the dark seam around letters, in pixels of a 1x screen
const float SHADE = 0.45; // the soft shadow along words over the sun: how much of its light it takes amid a word
const float FULL = 0.4; // this much text around gives the whole shadow
const float SUN_SEAM = 0.6; // the seam's strength over the sun, where a black one looked like a thick outline
const float SUN_RIM = 1.0; // and its width there, in pixels of a 1x screen: SEAM's fills the holes of n and o
const float THIN = 0.03; // less text around than this darkens nothing: a thin line, an indent guide
const float TAU = 6.2831853;

// The road, in world units: the camera rides CAM_HEIGHT above it.
const float CAM_HEIGHT = 0.50;
const float ROAD_HALF = 1.32;
const float LANE = 0.88; // between lane centers; three lanes
const float CRUISE = 16.0; // units a second on average; over a loop, a whole number of every period below
const float PACE = 17.5; // our speed is PACE give or take sqrt(PACE^2 - CRUISE^2): 10.4 to 24.6
const float OUR_Z = 3.0; // where a car level with us would be, ahead of the camera
const float LAMP_EVERY = 32.0; // streetlights on each side; divides a loop's distance
const float GRID_CROSS = 1.2; // the shoulder lattice: a bar across the road this far
const float GRID_STRUT = 0.5; // apart, in units, and a line along it this far apart
const float CAR_EVERY = 54.0; // between the cars we pass, in the gain on them; 100 a loop
const float THEIR_PACE = 7.0; // the cars we pass, units a second: slower than us even in a bend
// The road's curvature: three waves along it, in radians of heading. The
// two short ones beat, so tight bends come in spells; each period divides
// a loop's distance (9600 units), so the road comes round seamlessly.
const vec3 CURVE_W = TAU * vec3(22.0, 96.0, 87.0) / 9600.0;
const vec3 CURVE_A = vec3(0.08, 0.10, 0.10);
const vec3 CURVE_PHASE = vec3(0.0, 1.3, 4.1);
// The road's swells: a long one and a short one, in world units of height
// (the camera rides CAM_HEIGHT above the road), fading out with distance.
// They come in spells along the road, so we cross hills now and then and
// run flat between, and they are as big as the view allows: a taller crest
// would hide the road behind it (see roadRiseSlope).
const vec2 HILL_W = TAU * vec2(48.0, 137.0) / 9600.0;
const vec2 HILL_A = vec2(0.6, 0.08);
const float HILL_FADE = 30.0;
const float HILL_SPELLS = 5.0; // stretches of hills a loop, flat between
const float HILL_TILT = 0.4; // how much the camera pitches with the grade

// The cursor stage tags the lit block in alpha (red: how much of the pixel
// is fill rather than letter; green: how lit it is now). Here it becomes a
// pane over the scene in one neon color fading slowly between the road's
// cyan and its pink (as cursor/neon.glsl's glow), even to its edges, its
// letter glowing near white.
const float BLOCK_TAG = 254.0 / 255.0;
const float CURSOR_FADE = 8.0; // seconds from cyan to pink and back (it divides LOOP)
const float CURSOR_ALPHA = 0.62; // how much neon fills the block: the scene shows a little through

// Screen pixels per point: 1 on a 1x monitor, 2 on Retina, so that sizes in
// pixels (given for 1x) look the same on both. Ghostty does not say; the
// cursor does, keeping the font's height (1.32 em; an underline's from its
// width, 0.6 em), against a reference between the sizes Ghostty's windows get
// on each display: 29 pixels on a monitor at 22 pt, 45 on Retina at 17 pt (see
// Font size per display in fx/README.md). Rounded, so a few steps larger or
// smaller change nothing; 2 while the cursor gives no size.
const vec2 FONT_EM = vec2(0.54, 1.127); // a letter's width and line height, in em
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
vec3 hash3(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yxz + 33.33);
    return fract((p3.xxy + p3.yzz) * p3.zyx);
}
float hash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float lum(vec3 c) {
    return dot(c, vec3(0.299, 0.587, 0.114));
}

float boxIntegral(float x, float width) {
    float cell = floor(x);
    return cell * width + min(x - cell, width);
}

// Average a periodic strip over its pixel footprint, including across the
// repeat seam. Travel during a frame can widen that footprint on the road.
float strips(float x, float halfWidth, float footprint) {
    float width = clamp(footprint, 0.0001, 1.0);
    float center = fract(x + halfWidth);
    float hi = boxIntegral(center + width * 0.5, 2.0 * halfWidth);
    float lo = boxIntegral(center - width * 0.5, 2.0 * halfWidth);
    return (hi - lo) / width;
}

float line(float d, float width, float aa) {
    return 1.0 - smoothstep(max(0.0, width - aa * 0.5), width + aa * 0.5, abs(d));
}

// A box's signed distance, corners rounded by r.
float box(vec2 p, vec2 halfSize, float r) {
    vec2 d = abs(p) - halfSize + r;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
}

vec3 sunlight(vec3 sky, vec2 d, float time, float night, float dawn, float sunY, float aa, float ps) {
    float r = length(d);
    if (r > SUN_RADIUS + 0.75) return sky;
    vec3 disc = mix(SUN_TOP + vec3(0.02, 0.20, 0.12) * dawn, SUN_LOW, smoothstep(-1.0, 0.68, d.y / SUN_RADIUS));
    disc = mix(disc, vec3(0.38, 0.16, 0.54), night * 0.78);
    // a broad corona, and a bright glow hugging the rim in the disc's own color
    vec3 corona = mix(vec3(0.51, 0.17, 0.28) + vec3(0.08, 0.08, 0.02) * dawn, vec3(0.19, 0.13, 0.42), night);
    float out_ = max(r - SUN_RADIUS, 0.0);
    // the glow dies as the disc sets below the horizon; the disc itself just
    // sinks out of sight
    float glow = 1.0 - smoothstep(0.10, 0.32, sunY);
    sky += (corona * 0.50 * exp(-out_ * 8.5) + disc * (0.30 * exp(-out_ * 38.0) + 0.16 * exp(-out_ * 13.0))) * glow;
    float soft = max(aa, 0.0045);
    if (r > SUN_RADIUS + soft) return sky;
    float v = d.y / SUN_RADIUS;
    // The upper disc stays whole. Below it each band is a little wider and
    // farther from the last. The narrowest band must still resolve at 1x.
    float y = v + 0.29;
    float drift = 0.14 * sin(TAU * time / 30.0);
    float phase = y * (7.3 - 1.35 * y) - drift;
    float band = floor(phase + 0.5);
    float cut = 0.0;
    if (band >= 0.0) {
        float halfWidth = min(0.085 + 0.036 * band, 0.29);
        float slope = sqrt(max(1.0, 7.3 * 7.3 - 5.4 * (band + drift)));
        float footprint = slope * aa / SUN_RADIUS;
        float width1x = 2.0 * halfWidth / (footprint * ps);
        cut = strips(phase, halfWidth, footprint) * smoothstep(1.5, 1.85, width1x);
    }
    // a soft limb, brighter toward the middle
    float edge = 1.0 - smoothstep(-soft, soft, r - SUN_RADIUS);
    disc *= 1.0 + 0.18 * (1.0 - r / SUN_RADIUS);
    return mix(sky, disc, edge * (1.0 - cut * 0.88));
}

// Smooth 1D noise, for where the city spreads round to the sides.
float noise1(float x) {
    float i = floor(x), f = fract(x);
    return mix(hash(vec2(i, 1.7)), hash(vec2(i + 1.0, 1.7)), f * f * (3.0 - 2.0 * f));
}


// Soft streaks of cloud in four layers, closer together toward the
// horizon: thin violet veils, thickest where the noise swells, their
// undersides lit pink and orange near the sun, drifting slowly across it.
vec3 cloudStreaks(vec3 col, float height, float x, vec2 sun, float time, float night) {
    if (height < 0.03 || height > 0.40) return col;
    float u = log(height / 0.03) / log(0.40 / 0.03) * 4.0; // the layers, 0 to 4
    float i = floor(u);
    float drift = x * (1.2 - 0.15 * i) + time * (0.004 + 0.002 * i) + i * 3.7;
    // clear sky between the clouds first, so the other octaves skip empty sky
    float gap = smoothstep(0.45, 0.70, noise1(drift * 1.4 + i * 29.0));
    if (gap <= 0.0) return col;
    // each streak's swell along it, from two octaves of noise
    float swell = noise1(drift * 2.5 + i * 11.0) * 0.65 + noise1(drift * 7.0 - i * 5.0) * 0.35;
    swell = smoothstep(0.30, 0.80, swell) * gap;
    float v = (fract(u) - 0.5) / (0.10 + 0.22 * swell); // across, in its own widths
    float body = exp(-v * v * 2.0) * swell;
    if (body < 0.004) return col;
    float under = smoothstep(-0.6, 0.9, v); // lit from below
    float near = exp(-abs(x - sun.x) * 2.0);
    vec3 dark = mix(vec3(0.10, 0.03, 0.15), vec3(0.05, 0.035, 0.12), night);
    vec3 lit = mix(vec3(1.0, 0.40, 0.42), vec3(0.55, 0.30, 0.85), night) * (0.20 + 0.80 * near);
    vec3 cloud = dark + lit * under * 0.6;
    return mix(col, cloud, body * 0.85);
}

// Stars in the upper sky, a few brighter with a soft halo, tinted pale cyan
// or pink, twinkling slowly, none near the sun; sized in points, so the same on every display.
vec3 starField(vec2 f, float height, float x, vec2 sun, float time, float night, float ps) {
    if (height < 0.10 || sun.y <= -0.14) return vec3(0.0);
    // none in the sun's glow
    vec2 fromSun = vec2(x - sun.x, height + sun.y);
    float clear = smoothstep(0.30, 0.55, length(fromSun));
    if (clear <= 0.0) return vec3(0.0);
    const float CELL = 14.0;
    vec2 pt = f / ps;
    vec2 cell = floor(pt / CELL);
    vec3 h = hash3(cell + 0.5);
    if (h.x > 0.16) return vec3(0.0);
    vec2 d = pt - (cell + 0.2 + 0.6 * h.yz) * CELL;
    float big = h.x < 0.02 ? 1.0 : 0.0;
    float r = mix(0.75, 1.5, big);
    float tw = 0.55 + 0.45 * sin(time * (0.7 + 2.0 * h.y) + h.z * TAU);
    vec3 tint = mix(vec3(0.75, 0.95, 1.0), vec3(1.0, 0.70, 0.92), step(0.5, h.z));
    float glow = exp(-dot(d, d) / (r * r)) * mix(0.7, 1.3, big) + big * 0.10 * exp(-length(d) * 0.3);
    return tint * glow * tw * clear * smoothstep(0.10, 0.28, height) * (0.6 + 0.4 * night)
         * smoothstep(-0.14, 0.02, sun.y); // stars only once the sun has set
}


// Broad searchlights wander behind the towers, brightest at night.
vec3 searchlights(vec2 q, float turn) {
    float up = -q.y;
    float sweep = sin(turn * 19.0);
    float left = (q.x + 0.32) - up * (0.23 + 0.84 * sweep);
    // the second stands beside it downtown and leans only away from the sun
    float right = (q.x + 0.14) + up * (0.30 + 0.25 * sin(turn * 23.0 + 1.6));
    float width = mix(0.012, 0.10, smoothstep(0.01, 0.6, up));
    vec2 beam = vec2(left, right) / width;
    beam = exp(-beam * beam);
    float fade = smoothstep(0.016, 0.083, up) * (1.0 - smoothstep(0.25, 0.75, up));
    return (GRID_BLUE * beam.x + vec3(0.62, 0.78, 1.0) * beam.y) * fade * 0.16;
}

// One row of the skyline, row 0 the farther: paler in the haze and lower,
// the near one darker, larger and clearer. Towers stand close, wide and
// tall downtown, so two rows read as a dense city. Downtown rises in the
// middle of the view. A tower may step in once or twice toward the top, and
// ends flat, slanted, in a pyramid or under a rooftop box; a few tall ones
// carry a mast and a beacon. Windows keep a margin to the tower's edges, and
// a floor or a column of them is lit or dark together.
const float CITY_STRIDE[2] = float[](0.024, 0.040);
const float CITY_TALL[2] = float[](0.19, 0.27);
const float CITY_HAZE[2] = float[](0.18, 0.0);
const float CITY_CENTER[2] = float[](-0.08, 0.05);
const vec3 CITY_FRONT[2] = vec3[](vec3(0.05, 0.034, 0.095), vec3(0.024, 0.022, 0.058));
// how much of this pixel the city's towers cover, as skyline() draws them
float gCityCover;

vec3 skyline(vec3 col, vec2 q, float time, float night, float aa, int layer, vec3 haze, float k) {
    float stride = CITY_STRIDE[layer];
    float tall = CITY_TALL[layer];
    float up = -q.y; // above the horizon, in screen heights
    if (up < -aa || up > tall * 1.4 + 0.06) return col;
    float fl = float(layer) + 2.0; // seeds the row's towers and shapes them
    float shift = fl * 0.371;
    float x = q.x + shift;
    float id = floor(x / stride);
    vec3 h = hash3(vec2(id, fl * 17.0 + 3.0));
    float h4 = hash(vec2(id, fl + 0.7));
    float at = (id + 0.5) * stride - shift; // the tower's place in the view
    float downtown = exp(-pow((at - CITY_CENTER[layer]) / (0.46 - 0.05 * fl), 2.0));
    float suburb = 1.0 - smoothstep(0.6, 1.6, abs(at));
    // the city goes on round to either side, in districts lower than downtown
    float flankW = smoothstep(0.28, 0.62, abs(at)) * suburb;
    float flank = flankW > 0.0 ? flankW * smoothstep(0.25, 0.6, noise1(at * 7.0 + fl * 5.0)) : 0.0;
    float height = suburb * (0.009 + 0.02 * h.z) * (0.6 + 0.15 * fl) + downtown * tall * (0.38 + 0.62 * h.x * h.x)
                 + flank * tall * 0.5 * (0.3 + 0.7 * h.x);
    bool landmark = h.x > 0.9 && downtown > 0.45;
    if (landmark) height *= 1.25;
    if (height < 0.004) return col;
    // above the tower's reach: its roof, a pyramid's peak, a mast and its
    // beacon's glow
    float w = stride * (0.42 + 0.08 * h.y);
    if (up > height + 1.2 * w + 0.03 + 6.0 * aa) return col;
    float local = x - (id + 0.5 + (h4 - 0.5) * 0.2) * stride;
    // setbacks
    float ledge1 = h.z > 0.45 ? height * mix(0.55, 0.72, h4) : height;
    float ledge2 = h.z > 0.78 ? mix(ledge1, height, 0.6) : height;
    float roofKind = floor(h4 * 4.0); // 0 flat, 1 slanted, 2 pyramid, 3 rooftop box
    float w1 = w * 0.74, w2 = w * 0.52;
    float topW = h.z > 0.78 ? w2 : (h.z > 0.45 ? w1 : w);
    float roof = height;
    if (roofKind == 1.0) roof += (local / topW) * topW * 0.45 * (h.y < 0.5 ? 1.0 : -1.0);
    if (roofKind == 2.0) roof += max(0.0, topW - abs(local)) * 1.1;
    float d0 = max(abs(local) - w, up - ledge1);
    float d1 = max(abs(local) - w1, up - (h.z > 0.78 ? ledge2 : roof));
    float d2 = max(abs(local) - w2, up - roof);
    float dTop = h.z > 0.78 ? min(d1, d2) : (h.z > 0.45 ? d1 : d0);
    float shape = h.z > 0.45 ? min(d0, max(dTop, up - roof)) : max(abs(local) - w, up - roof);
    float boxTop = height + 0.006 * (1.0 + fl);
    if (roofKind == 3.0) shape = min(shape, max(abs(local - topW * 0.2) - topW * 0.4, up - boxTop));
    float tower = 1.0 - smoothstep(-aa, aa, shape);
    // the mast on a few of the tallest towers, rooted cleanly in the roof at local == 0
    float mastBase = roofKind == 2.0 ? height + topW * 1.1 : (roofKind == 3.0 ? boxTop : height);
    float mastTop = mastBase + (landmark ? 0.024 : 0.014);
    bool masted = (landmark && h.y > 0.45) || (layer == 1 && roofKind == 2.0 && height > 0.78 * tall && h.y > 0.5);
    float mast = masted ? line(local, 0.0005, aa) * step(up, mastTop) * step(mastBase - 0.003, up) : 0.0;
    if (tower <= 0.0 && mast <= 0.0) return col;

    // which tier this row is in, for its width
    float tierW = h.z <= 0.45 || up < ledge1 ? w : (up < ledge2 ? w1 : w2);
    float tierTop = up < ledge1 && h.z > 0.45 ? ledge1 : (up < ledge2 && h.z > 0.78 ? ledge2 : height);
    // the side away from the sun is darker
    float side = smoothstep(tierW * 0.30 - aa, tierW * 0.30 + aa, -local);
    vec3 face = CITY_FRONT[layer] * (1.0 - 0.42 * side);
    vec3 glass = h.y < 0.5 ? vec3(1.0, 0.62, 0.30) : (h.y < 0.85 ? GRID_BLUE : vec3(1.0, 0.36, 0.66));
    float litShare = mix(0.16, 0.30, night);
    // windows keep their size on screen where the row wraps nearer (see
    // wrap()): the tower's scale there, from its middle, divides them
    float c0 = cos(sqrt(k) * (id + 0.5) * stride - sqrt(k) * shift);
    float near = 1.0 / (c0 * c0);
    {
        float pitchX = (layer == 0 ? 0.0040 : 0.0050) / near;
        float pitchY = pitchX * 1.35;
        float margin = pitchX * 0.7;
        float cols = floor((2.0 * tierW - 2.0 * margin) / pitchX);
        if (cols >= 1.0) {
            float u = (local + cols * pitchX * 0.5) / pitchX;
            float v = (tierTop - margin - up) / pitchY;
            float c = floor(u), r = floor(v);
            if (c >= 0.0 && c < cols && v >= 0.0 && up > 0.005) {
                float pane = strips(u - 0.5, 0.22, aa / pitchX) * strips(v - 0.5, 0.25, aa / pitchY);
                if (pane > 0.001) {
                    float floorLit = hash(vec2(r, id * 3.1 + fl));
                    float colLit = hash(vec2(c, id * 5.7 + fl));
                    float lit = hash(vec2(c + id * 13.0, r + fl * 7.0 + floor(time / 23.0 + colLit) * 0.37));
                    lit = step(1.0 - litShare * (0.4 + 0.9 * floorLit) * (0.7 + 0.5 * colLit), lit);
                    vec3 pan = vec3(0.055, 0.055, 0.075);
                    if (lit > 0.5) {
                        float tint = step(0.62, hash(vec2(r * 3.0 + c, id + fl * 11.0)));
                        pan = mix(vec3(0.85, 0.78, 0.72), glass, tint) * (0.30 + 0.15 * night);
                    }
                    face = mix(face, pan, pane * (1.0 - side * 0.45));
                }
            }
        }
    }
    // haze at street level, and over the farther rows
    face = mix(face, haze * 0.62, exp(-up * 45.0) * 0.55);
    face = mix(face, haze * 0.78, CITY_HAZE[layer]);
    col = mix(col, face, tower);
    gCityCover = max(gCityCover, tower);
    // beacons on the tallest
    if (masted) {
        col = mix(col, CITY_FRONT[layer] * 1.6, mast);
        if (abs(up - mastTop) < 6.0 * aa && abs(local) < 6.0 * aa) {
            vec2 tip = vec2(local, up - mastTop) / aa;
            float blink = smoothstep(-0.3, 0.55, sin(TAU * (time / 3.0 + h.z)));
            col += GRID_PINK * exp(-dot(tip, tip) * 0.3) * blink * 0.8;
        }
    }
    return col;
}

// The road's state for this frame: where its curvature and its swells are
// under us, and how the camera follows our lane.
vec3 gSinP, gCosP;
vec2 gHillS, gHillC;
float gYaw, gCamX, gHills;

// How hilly the road is, at s units along it: the swells come in spells.
float hillGain(float s) {
    return smoothstep(-0.15, 0.55, sin(TAU * HILL_SPELLS * s / 9600.0));
}

void setRoad(float travel, float camX) {
    vec3 phase = CURVE_W * travel + CURVE_PHASE;
    gSinP = sin(phase);
    gCosP = cos(phase);
    // the far road's heading: where the horizon's things stand in the view
    gYaw = dot(CURVE_A, gCosP);
    gCamX = camX;
    // the gate at our own place: it turns over a spell's length, so over the
    // stretch of road in view it barely moves
    gHills = hillGain(travel);
    vec2 swell = HILL_W * travel + vec2(0.0, 1.0);
    gHillS = sin(swell);
    gHillC = cos(swell);
}

// The road's center at depth z, camera-relative, from the curvature integrated
// twice along it. Far off the bends settle toward the far heading, so the
// road meets the horizon steadily.
float roadX(float z) {
    vec3 wz = CURVE_W * z;
    vec3 s = sin(wz), c = cos(wz);
    vec3 ahead = s * gCosP + c * gSinP;
    float wiggle = dot(CURVE_A, (ahead - gSinP) / CURVE_W);
    return gYaw * z - wiggle / (1.0 + z * z / 4900.0) - gCamX;
}

vec2 roadXSlope(float z) {
    vec3 wz = CURVE_W * z;
    vec3 s = sin(wz), c = cos(wz);
    vec3 aheadX = s * gCosP + c * gSinP;
    vec3 aheadS = c * gCosP - s * gSinP;
    float wiggle = dot(CURVE_A, (aheadX - gSinP) / CURVE_W);
    return vec2(gYaw * z - wiggle / (1.0 + z * z / 4900.0) - gCamX, dot(CURVE_A, gCosP - aheadS));
}

// The road's height at depth z over where we are: two swells along it,
// settling flat far off. The camera rides the road at its height and pitches
// with its grade, so a crest sends the horizon down the view while the road
// ahead lifts. HILL_A is small enough that the road is never hidden behind a
// crest: the row of the view falls steadily with depth.
float roadRise(float z) {
    if (gHills <= 0.001) return 0.0;
    vec2 wz = HILL_W * z;
    vec2 ahead = sin(wz) * gHillC + cos(wz) * gHillS;
    return dot(HILL_A, ahead - gHillS) * exp(-z / HILL_FADE) * gHills;
}
// how far the road can rise or dip at depth z: each swell moves it by twice
// its height at most, fading with distance (exp(-x) <= 1 / (1 + x))
float riseBound(float z) {
    return (2.0 * (HILL_A.x + HILL_A.y) * gHills) / (1.0 + z / HILL_FADE);
}
float roadRiseSlope(float z) {
    if (gHills <= 0.001) return 0.0;
    vec2 wz = HILL_W * z;
    vec2 s = sin(wz), c = cos(wz);
    vec2 ahead = s * gHillC + c * gHillS;
    vec2 slope = c * gHillC - s * gHillS;
    return (dot(HILL_A * HILL_W, slope) - dot(HILL_A, ahead - gHillS) / HILL_FADE)
         * exp(-z / HILL_FADE) * gHills;
}

// The road's depth under a row of the view below the horizon, and its grade
// there: solve q.y = (camera height - road rise) / z by Newton's method
// sharing sin/cos/exp across value and slope (and free on flat stretches).
vec2 groundZSlope(float qy) {
    float z = CAM_HEIGHT / qy;
    if (gHills <= 0.001) return vec2(z, 0.0);
    float rs = 0.0;
    for (int i = 0; i < 3; i++) {
        vec2 wz = HILL_W * z;
        vec2 s = sin(wz), c = cos(wz);
        vec2 ahead = s * gHillC + c * gHillS;
        vec2 slope = c * gHillC - s * gHillS;
        float e = exp(-z / HILL_FADE) * gHills;
        float r = dot(HILL_A, ahead - gHillS) * e;
        rs = (dot(HILL_A * HILL_W, slope) - dot(HILL_A, ahead - gHillS) / HILL_FADE) * e;
        z = max(z - (qy * z + r - CAM_HEIGHT) / max(qy + rs, 1e-4), 0.05);
    }
    return vec2(z, rs);
}
float groundZ(float qy) {
    return groundZSlope(qy).x;
}

// A shutter open longer than the 1/96 s every moving thing gets, for what
// is close: nothing at 12 units, 1/30 s in all at 2 and nearer, so the
// road's bars and dashes and the streetlights streak as they rush past.
float nearShutter(float z) {
    return (1.0 / 30.0 - 1.0 / 96.0) * (1.0 - smoothstep(2.0, 12.0, z));
}

// Keep one grid octave on either side of the ideal spacing. When even the
// coarsest cell is too small, remove the lines instead of adding their DC
// level: only the reflected city light should remain at the horizon.
float shoulderGrid(float x, float footprint, float blur) {
    if (footprint >= 23.0) return 0.0;
    float lod = clamp(log2(9.0 * footprint), 0.0, 6.0);
    float scale = exp2(floor(lod));
    float w = footprint / scale;
    float g = strips(x / scale, clamp(w * 0.65, 0.010, 0.16), w + blur / scale);
    float fl = fract(lod);
    if (fl > 0.0) {
        float coarse = strips(x / (2.0 * scale), clamp(w * 0.325, 0.010, 0.16), (w + blur / scale) * 0.5);
        g = mix(g, coarse, smoothstep(0.0, 1.0, fl));
    }
    return g * (1.0 - smoothstep(7.0, 23.0, footprint));
}

vec3 causeway(vec2 q, vec2 sun, vec3 haze, float night, float lights, float turn, float travel, float speed, float aa) {
    float depthY = max(q.y, aa);
    // The same depth the roadside and the traffic stand at, over the swells.
    vec2 zg = groundZSlope(depthY);
    float z = zg.x;
    float shoulder = exp(-abs(q.x - sun.x) * 4.0 - q.y * 7.0);
    vec3 col = mix(vec3(0.018, 0.021, 0.055), haze * 0.44, exp(-q.y * 18.0));
    // Broken reflection, wider than the disc close to the viewer.
    float ripples = 0.65 + 0.35 * sin(q.y * 210.0 - turn * 140.0 + 2.0 * sin(q.x * 13.0 + q.y * 38.0));
    col += mix(vec3(0.36, 0.081, 0.14), vec3(0.19, 0.05, 0.35), night) * shoulder * ripples * 0.53;

    vec2 rxs = roadXSlope(z);
    float x = q.x * z - rxs.x;
    // Analytic derivatives of the projection, plus a short shutter for
    // anything moving down the road. No derivatives across the horizon branch.
    float zSlope = z / max(depthY + zg.y, 1e-4);
    float dx = aa * (z + abs(q.x - rxs.y) * zSlope);
    float dz = aa * zSlope + speed / 96.0;
    float streak = z < 12.0 ? speed * nearShutter(z) : 0.0;
    float verge = abs(x) - ROAD_HALF;
    float aside = max(verge, 0.0);
    float sideFade = aside > 0.0 ? exp(-aside * 0.16) : 1.0;
    float road = 1.0 - smoothstep(-dx, dx, verge);
    vec3 lamps = mix(GRID_BLUE, GRID_PINK, smoothstep(-0.30, 0.30, x));
    float resolved = smoothstep(0.004, 0.034, q.y);
    if (road < 0.999 && resolved > 0.0) {
        float soft = 1.0 + aside * 0.18;
        float crossbar = shoulderGrid((z + travel) / GRID_CROSS, dz * soft / GRID_CROSS, streak / GRID_CROSS);
        float strut = shoulderGrid(verge / GRID_STRUT, dx * soft / GRID_STRUT, 0.0);
        float grid = max(strut, crossbar * 0.70) * resolved;
        float vergeLight = 0.68 + 0.32 * exp(-aside * 0.36);
        col += lamps * grid * (1.0 - road) * 0.25 * vergeLight * sideFade * mix(1.0, 2.4, night);
        col = mix(col, haze * 0.16, (1.0 - sideFade) * 0.6 * resolved);
    }
    if (road > 0.0) col = mix(col, vec3(0.023, 0.023, 0.050) + col * 0.53, road * resolved);
    float edge = line(verge, max(0.016, dx * 0.45), dx);
    float spill = abs(verge) < 1.5 ? exp(-abs(verge) * 4.7) : 0.0;
    float lane = line(abs(x) - LANE * 0.5, max(0.012, dx * 0.5), dx);
    if (lane > 0.0) lane *= strips((z + travel) / 6.0, 0.13, (dz + streak) / 6.0);
    col += resolved * (lamps * (0.27 * edge + spill * 0.105) * mix(1.0, 1.5, night)
                     + vec3(0.47, 0.36, 0.32) * lane * 0.42 * mix(1.0, 1.5, night));
    // each streetlight's pool on the wet road, drawn out toward us; both
    // sides summed so a wide pool spills smoothly across the centerline, and
    // off while the lamps themselves are off in the bright day
    if (lights > 0.001 && z < 60.0 && abs(x) < 3.4) {
        float lx = ROAD_HALF + 0.3 - 0.5;
        float distFade = (1.0 - smoothstep(30.0, 60.0, z)) * 0.22 * resolved * mix(0.45, 1.0, night) * lights;
        for (int s = 0; s < 2; s++) {
            float first = mod((s == 0 ? 0.0 : LAMP_EVERY * 0.5) - travel, LAMP_EVERY);
            float dzl = z - (first + LAMP_EVERY * floor((z - first) / LAMP_EVERY + 0.5));
            dzl /= dzl < 0.0 ? 4.6 : 2.1;
            float dxl = (x - (s == 0 ? -lx : lx)) / 1.15;
            col += (s == 0 ? GRID_PINK : GRID_BLUE) * exp(-dzl * dzl - dxl * dxl) * distFade;
        }
    }
    return col;
}

float segment(vec2 p, vec2 a, vec2 b) {
    vec2 ab = b - a;
    return length(p - a - ab * clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0));
}

// A streetlight at the road's edge, its arm over the road; p in world units
// from its foot, x away from the road, y down. The head hangs at the arm's
// end, lit on its underside (its light on the road is the causeway's).
vec3 streetlight(vec3 col, vec2 p, float px, vec3 neon, float fade, float lights, float night) {
    // its reach: a pixel's blur (px, the streak close by) beyond its steel and fog cone
    if (p.x < -1.10 - px || p.x > 0.25 + px || p.y < -1.5 - px || p.y > 1.0 + px) return col;
    vec2 knee = vec2(0.0, -1.08), end = vec2(-0.40, -1.24);
    float post = min(segment(p, vec2(0.0), knee), segment(p, knee, end));
    vec2 hc = p - vec2(-0.50, -1.232);
    float head = box(hc, vec2(0.14, 0.024), 0.014);
    float steel = max(line(post, 0.024, px), 1.0 - smoothstep(-px, px, head));
    float lens = 1.0 - smoothstep(-px, px, box(hc - vec2(0.0, 0.018), vec2(0.115, 0.009), 0.008));
    // foggy light falling downward from the hood like a soft cylinder/cone:
    // tight to the lens width at the top (no sideways spill) and widening
    // gently toward the road, zeroed before the lamp's bounds
    float dy = max(hc.y, 0.0);
    float under = smoothstep(-0.01 - px, 0.04 + px, hc.y);
    float edgeX = 1.0 - smoothstep(0.38, 0.56, abs(hc.x));
    float beamW = 0.115 + dy * 0.16;
    float sx = max(abs(hc.x) - beamW, 0.0) / (0.045 + dy * 0.14);
    float fog = exp(-sx * sx - dy * 1.45) * under * edgeX * (1.0 - smoothstep(0.95, 1.22, dy));
    float halo = exp(-max(box(hc - vec2(0.0, 0.02), vec2(0.115, 0.0), 0.0), 0.0) * 14.0) * under * edgeX;
    // the pole: steel in the daylight, dark with its own neon tint when its
    // light is the only thing on it
    vec3 pole = mix(vec3(0.043, 0.043, 0.082) + neon * 0.06, vec3(0.130, 0.120, 0.190), 1.0 - lights);
    col = mix(col, pole, fade * steel);
    // the bulb stays in the head when it is off, just dark and unlit; the
    // halo and fog cone are the light itself, and only come on in the dark
    float mist = mix(0.45, 1.0, night) * lights;
    return col + neon * lens * (0.20 + 0.75 * lights) * fade + neon * (halo * 0.30 + fog * 0.22) * fade * mist;
}

// Streetlights along both sides, staggered, LAMP_EVERY apart on each.
vec3 roadside(vec3 col, vec2 q, float travel, float speed, float aa, float lights, float night) {
    for (int s = 0; s < 2; s++) {
        float side = s == 0 ? -1.0 : 1.0;
        float first = mod((s == 0 ? 0.0 : LAMP_EVERY * 0.5) - travel, LAMP_EVERY);
        vec3 neon = side < 0.0 ? GRID_PINK : GRID_BLUE;
        for (int i = 1; i >= 0; i--) {
            float z = first + LAMP_EVERY * float(i);
            if (z < 0.9) continue;
            // the rows it can reach: the lamp spans 1.27 up from its foot and
            // a pixel more, and nothing below it; first by the flat road and
            // the most the swells can shift it, then by the road itself
            float level = q.y * z - CAM_HEIGHT;
            // close by it streaks outward from the middle of the view, as far
            // as it lies from there; the rows and columns it reaches grow by
            // the streak, so its blur is never cut off square (zero past z = 12)
            float streak = z < 12.0 ? speed * nearShutter(z) * length(q) * 0.5 : 0.0;
            float reach = 2.0 * aa * z + 2.0 * streak;
            float rb = riseBound(z);
            if (level > 0.03 + reach + rb || level < -1.3 - reach - rb) continue;
            float py = level + roadRise(z);
            if (py > 0.03 + reach || py < -1.3 - reach) continue;
            float px = (q.x * z - roadX(z)) * side;
            if (px < ROAD_HALF - 0.8 - reach) continue;
            float fade = smoothstep(0.9, 2.2, z) * (1.0 - smoothstep(44.0, 62.0, z));
            col = streetlight(col, vec2(px - (ROAD_HALF + 0.3), py), aa * z + streak, neon, fade, lights, night);
        }
    }
    return col;
}

// A car we pass, from behind, at depth z, its center laneX off the road's:
// a coupe, sedan or van with a pair of red lights. The scene lights it, the
// sky along its roof and the grid's neon on its flanks; far off, the haze
// takes it. Its edges are soft by how fast it closes in, as a camera's
// shutter would leave them.
vec3 car(vec3 col, vec2 q, float z, float laneX, float aa, float fade, float kind, vec3 haze, float closing, float lights, inout vec2 carM) {
    float level = q.y * z - CAM_HEIGHT;
    if (level < -0.66 - riseBound(z) || level > 0.6 + riseBound(z)) return col;
    float py = level + roadRise(z);
    if (py < -0.66 || py > 0.6) return col;
    vec2 p = vec2(q.x * z - roadX(z) - laneX, py);
    if (abs(p.x) > 0.8) return col;
    // the blur: closing in, a point of it moves outward from the middle of
    // the view, as far as it lies from there
    float px = aa * z + closing * length(q) * 0.5;
    // the shape: body, cabin (none on a van), wheels
    float bodyTop = kind == 2.0 ? 0.60 : (kind == 1.0 ? 0.27 : 0.24);
    float halfW = kind == 0.0 ? 0.31 : 0.29;
    float body = box(p - vec2(0.0, -0.045 - (bodyTop - 0.045) * 0.5), vec2(halfW, (bodyTop - 0.045) * 0.5), 0.05);
    float cabinH = kind == 1.0 ? 0.15 : 0.125;
    float cy = (-p.y - bodyTop) / cabinH; // 0 at its foot, 1 at its roof
    float cabinW = mix(kind == 1.0 ? 0.24 : 0.25, kind == 1.0 ? 0.19 : 0.15, clamp(cy, 0.0, 1.0));
    float cabin = kind == 2.0 ? 1e3 : max(abs(p.x) - cabinW, abs(cy - 0.5) * cabinH - cabinH * 0.5);
    float wheels = box(vec2(abs(p.x) - 0.245, p.y + 0.03), vec2(0.05, 0.035), 0.01);
    float shape = min(min(body, cabin), wheels);
    float fill = 1.0 - smoothstep(-px, px, shape);

    // its shadow on the road
    float under = smoothstep(-0.02, 0.0, p.y) * exp(-max(abs(p.x) - halfW + 0.05, 0.0) * 14.0) * exp(-max(p.y, 0.0) * 22.0);
    col *= 1.0 - 0.55 * under * fade;

    float lampY = kind == 2.0 ? -0.22 : -0.185;
    vec3 red = vec3(1.0, 0.10, 0.12);
    float lampD = box(vec2(abs(p.x) - 0.2, p.y - lampY), vec2(kind == 2.0 ? 0.035 : 0.06, kind == 2.0 ? 0.03 : 0.018), 0.008);
    float lamp = 1.0 - smoothstep(-px, px, lampD);
    vec3 paint = mix(vec3(0.034, 0.028, 0.07), vec3(0.06, 0.03, 0.08) + haze * 0.18, smoothstep(-0.05, -bodyTop, p.y));
    if (kind != 2.0) {
        // the rear window, catching the sky
        float glass = max(abs(p.x) - cabinW + 0.035, abs(cy - 0.5) * cabinH - cabinH * 0.5 + 0.022);
        float pane = 1.0 - smoothstep(-px, px, glass);
        paint = mix(paint, mix(vec3(0.20, 0.05, 0.16), vec3(0.03, 0.10, 0.16), clamp(cy, 0.0, 1.0)), pane);
    } else {
        float glass = box(vec2(p.x, p.y + 0.47), vec2(0.22, 0.07), 0.02);
        paint = mix(paint, vec3(0.05, 0.05, 0.10), 1.0 - smoothstep(-px, px, glass));
    }
    // plate
    paint += vec3(0.20, 0.19, 0.24) * (1.0 - smoothstep(-px, px, box(vec2(p.x, p.y + 0.1), vec2(0.05, 0.017), 0.004)));
    float wheel = 1.0 - smoothstep(-px, px, wheels);
    paint = mix(paint, vec3(0.008, 0.008, 0.015), wheel);
    // soft sky light along the top, subtle ambient neon from the road sides on the flanks
    float rim = line(shape + px, min(px * 1.2, 0.045), px);
    vec3 flank = mix(GRID_BLUE, GRID_PINK, smoothstep(-halfW, halfW, p.x));
    float topMix = smoothstep(-bodyTop + 0.04, -bodyTop - 0.02, p.y);
    float sideMix = smoothstep(0.02, halfW, abs(p.x));
    paint += mix(flank * 0.10 * sideMix, haze * 0.55 + NEON_PINK * 0.06, topMix) * rim;
    paint += flank * 0.035 * smoothstep(halfW - 0.12, halfW, abs(p.x));
    // far off, the haze takes it
    float far = smoothstep(8.0, 55.0, z);
    paint = mix(paint, haze * 0.6, far * 0.7);
    float cov = fill * fade;
    if (cov > 0.005) carM = vec2(min(carM.x, z), max(carM.y, cov));
    col = mix(col, paint, cov);
    // the lights, their glow and their streaks on the wet road
    float glow = exp(-max(lampD, 0.0) * 30.0);
    // on the road toward us, which bends as the road does
    float streak = 0.0;
    if (p.y > -0.01) {
        float zg = groundZ(max(q.y, 0.001));
        float gx = q.x * zg - roadX(zg) - laneX;
        streak = smoothstep(-0.01, 0.02, p.y) * exp(-max(abs(abs(gx) - 0.2) - 0.06, 0.0) * 30.0) * exp(-(z - zg) * 0.8);
    }
    // the tail lights: the lenses stay red but dark while the lights are off,
    // and only the glow and the streak on the road come on with them
    col += red * fade * (1.0 - far * 0.4) * (lamp * mix(0.35, 1.1, lights) + (glow * 0.35 + streak * 0.28) * lights);
    return col;
}

// The cars we pass stand still in the gain, how far we have pulled ahead of
// their pace (travel - THEIR_PACE * time): car k at CAR_EVERY spacing, give
// or take 8, so its depth is a difference. Over a loop we gain 5400, a
// hundred cars, and they come round seamlessly.
float carAt(float k) {
    return (k + 0.5) * CAR_EVERY + (hash(vec2(mod(k, 100.0), 9.3)) - 0.5) * 16.0;
}
// Our lane while car k comes up to us, -1, 0 or 1; the car's own lane is
// one of the other two, so we pass it. Every lane change comes 18 after the
// last car passed (two seconds at an average pace), while the next is still
// far ahead.
float laneFor(float k) {
    return floor(hash(vec2(mod(k, 100.0), 41.7)) * 3.0) - 1.0;
}
float ourLane(float gain) {
    float j = floor((gain - 18.0) / CAR_EVERY + 0.5) - 1.0;
    float lane = laneFor(j - 1.0);
    for (int i = 0; i < 3; i++) {
        float k = j + float(i);
        float at = carAt(k - 1.0) + 18.0;
        lane += (laneFor(k) - laneFor(k - 1.0)) * smoothstep(at - 11.0, at + 11.0, gain);
    }
    return lane;
}

// The city wraps around us a little: toward the sides of the view it
// stands nearer, so it is drawn larger, more so for the nearer rows. At a
// view's x their scale is 1 + k x^2; its integral, atan, maps the view to
// their own x, and heights shrink by the same scale, so towers keep their
// shape and their feet stay on the horizon. z is that scale.
vec3 wrap(vec2 q, float k) {
    float r = sqrt(k);
    float scale = 1.0 + k * q.x * q.x;
    return vec3(atan(r * q.x) / r, q.y / scale, scale);
}

// The drive: flat out on the straights, easing off in the bends. Tight bends
// come in spells, where the curvature's two short waves meet, at
// cos(k s + d) = 1 with k and d the difference of their wavenumbers and
// phases. Our speed along the road, ds/dt = PACE - SWING cos(k s + d), has a
// closed form: with u = k s + d + pi, tan(u / 2) = r tan(w t / 2), where
// w = k sqrt(PACE^2 - SWING^2) and r = sqrt((PACE + SWING) / (PACE - SWING)).
// Over a loop that is 9 whole spells, so it comes round seamlessly.
const float PI = 3.14159265;
float travelAt(float t) {
    float k = CURVE_W.y - CURVE_W.z;
    float swing = sqrt(PACE * PACE - CRUISE * CRUISE);
    float r = sqrt((PACE + swing) / (PACE - swing));
    float half_ = k * CRUISE * t * 0.5;
    float u = 2.0 * (atan(r * tan(half_)) + floor(half_ / PI + 0.5) * PI);
    return (u - PI - (CURVE_PHASE.y - CURVE_PHASE.z)) / k;
}
float speedAt(float s) {
    float swing = sqrt(PACE * PACE - CRUISE * CRUISE);
    return PACE - swing * cos((CURVE_W.y - CURVE_W.z) * s + CURVE_PHASE.y - CURVE_PHASE.z);
}

// Neon pyramids flanking the skyline, behind it: a nearer range of
// faceted peaks and a farther, hazier one, each face lit or shadowed by the
// sun's side, a ridge spur down each peak and a neon crest, cyan on the left
// and pink on the right, warming where the sun stands behind them.
float mtnEnv(float x) {
    float ax = abs(x - 0.01);
    float e = clamp((ax - 0.24) * 2.5, 0.0, 1.0) * clamp((1.30 - ax) * 1.8, 0.0, 1.0);
    return e * (2.0 - e);
}

vec3 mountains(vec3 col, vec2 q, vec2 sun, vec3 haze, float night, float dawn, float time, float aa) {
    float up = -q.y;

    // 1) Near low-poly range (faster yaw parallax, zero-division skewed peaks;
    //    height evaluated at peak center so edges stay razor-straight as yaw moves)
    float uN = (q.x - gYaw * 0.45) * 3.65 + 0.36;
    float iN = floor(uN), fN = uN - iN;
    float hN = 0.215 * mtnEnv((iN + 0.03) * 0.273973) * (0.70 + 0.30 * fract(iN * 0.731 + 0.38));
    bool lN = fN < 0.39;
    float y = hN * (lN ? fN * 2.5641 : (1.0 - fN) * 1.6393);
    float s = hN * (lN ? 9.359 : -5.984);
    float dxPk = (fN - 0.39) * 0.273973;
    float pkId = iN;
    float far = 0.0;

    // 2) Far hazy alpine range (slower parallax), only where pixel is above near ridge
    if (up > y + aa * 0.5 && up < 0.196) {
        float uF = (q.x - gYaw * 0.34) * 2.55 + 0.40;
        float iF = floor(uF), fF = uF - iF;
        float axF = abs((iF + 0.04) * 0.392157 - 0.01);
        float hF = 0.192 * clamp((axF - 0.24) * 2.6, 0.0, 1.0) * (0.78 + 0.22 * fract(iF * 0.731 + 0.78));
        bool lF = fF < 0.44;
        float yF = hF * (lF ? fF * 2.2727 : (1.0 - fF) * 1.7857);
        if (yF > y && up - yF < 0.010) {
            y = yF; s = hF * (lF ? 5.795 : -4.554); dxPk = (fF - 0.44) * 0.392157; pkId = iF; far = 1.0;
        }
    }

    float dy = up - y;
    if (dy > 0.035) return col;
    // Per-peak wireframe glitch: each peak has its own phase offset across a
    // 12 s cycle (600 / 12 = 50, seamless), so no two peaks start glitching at
    // once, with variable duration (mostly brief, occasionally ~1.3 s).
    float pkSeed = pkId * 3.7 + far * 19.3;
    float tPk = time + hash(vec2(pkId, far * 11.3 + 4.1)) * 12.0;
    float pSlot = mod(floor(tPk * (1.0 / 12.0)), 50.0);
    float pLt = mod(tPk, 12.0);
    vec3 gh = hash3(vec2(pSlot, pkSeed));
    float dur = 0.28 + 1.12 * gh.y * gh.y;
    float pTk = floor(pLt * 16.0);
    bool pGlitch = pLt < dur && gh.x < 0.38 && hash(vec2(pSlot + pTk * 0.31, pkSeed + 2.1)) < 0.62;
    bool sliced = false;
    if (pGlitch) {
        float bh = hash(vec2(floor(up * 95.0), pTk + pSlot * 7.0 + pkSeed));
        if (bh < 0.20) {
            float tx = (bh * 5.0 - 0.5) * 0.026;
            dy -= s * tx;
            dxPk += tx;
            sliced = true;
        }
    }
    if (dy > 0.022) return col;
    float d = dy * inversesqrt(1.0 + s * s);
    if (d > (far > 0.5 ? 3.0 * aa : 0.011)) return col;

    // Fixed alternating neon crests: adjacent peaks and near/far layers trade
    // cyan and hot pink, with left and right offset so main peaks contrast.
    float edgeCalm = 1.0 - clamp((abs(q.x) - 0.68) * 3.0, 0.0, 1.0) * 0.42;
    vec3 pkPink = GRID_PINK * 1.22 + vec3(0.0, 0.06, 0.08);
    bool pkIsBlue = mod(pkId + far + step(0.0, pkId), 2.0) < 0.5;
    vec3 rimCol = pkIsBlue ? GRID_BLUE : pkPink;
    if (pGlitch) {
        float gk = fract(gh.z * 13.7 + pTk * 0.37);
        if (gk < 0.42) rimCol *= 0.10;
        else if (gk < 0.85 || sliced) rimCol = (pkIsBlue ? pkPink : GRID_BLUE) * 1.45;
    }
    float nearSun = clamp((0.22 - sun.y) * 4.2, 0.0, 1.0) / (1.0 + 9.0 * (q.x - sun.x) * (q.x - sun.x));
    rimCol = mix(rimCol, mix(SUN_LOW, SUN_TOP + vec3(0.05, 0.14, 0.08) * dawn, 0.55), nearSun * 0.72);

    float fill = 1.0 - smoothstep(-aa * 0.7, aa * 0.9, d);
    if (fill > 0.001) {
        float relH = max(-dy, 0.0);
        // Perspective 3D ridge spur leans slightly outward from the vanishing point
        float dSpur = dxPk - relH * 0.18 * (q.x < 0.0 ? -1.0 : 1.0);
        float lit = smoothstep(-aa * 1.3, aa * 1.3, dSpur * (q.x < sun.x ? 1.0 : -1.0));
        vec3 rock = mix(vec3(0.022, 0.014, 0.056), vec3(0.013, 0.014, 0.040), night);
        rock += lit * (mix(vec3(0.136, 0.042, 0.142), vec3(0.043, 0.034, 0.098), night) + rimCol * (0.14 - 0.08 * far));
        float spur = (1.0 - far) * line(dSpur, max(0.0006, aa * 0.65), aa * 1.1) * clamp(up * 36.0, 0.0, 1.0);
        rock += rimCol * spur * (0.25 + 0.75 / (1.0 + relH * 24.0)) * mix(0.28, 0.72, night) * edgeCalm;
        rock = mix(rock, haze * (0.62 + 0.14 * far), 0.36 * far + 0.56 / (1.0 + up * 22.0));
        col = mix(col, rock, fill);
    }
    float crest = line(d, max(0.0009, aa * 0.8), aa * 1.1) * clamp(y * 40.0, 0.0, 1.0);
    // Continuous apex distance avoids any slope-change seam in the halo above peak tips
    float da = max(d, dy);
    float aura = (1.0 - far) / (1.0 + da * da * 28000.0) * clamp(y * 32.0, 0.0, 1.0);
    col += rimCol * (crest * mix(0.46, 0.92, night) * (1.0 - 0.56 * far)
                   + aura * mix(0.09, 0.20, night)) * (1.0 + nearSun * 0.45) * edgeCalm;
    return col;
}

// Light cycles come in slots of TRON_EVERY seconds, two passes a slot, one
// after the other as in a race. Slots come in runs of TRON_RUN: a run happens
// or not, by how deep the night is at it (most runs in the deep night, now
// and then one at dusk or dawn, none by day), and within a run most slots
// show. As the loop has it, 42 cycles a loop, all from dusk to dawn; the
// cars we pass are about a hundred. A pass: a light cycle, seen from behind
// (the rider's shell wide at the shoulders over a narrow tyre, a helmet on
// top, neon edges and a tail light), overtakes us in a near lane and pulls
// away, leaning into the bends and weaving between the cars, a translucent
// wall of light standing on the road behind it, cyan, pink or orange.
const float TRON_EVERY = 10.0; // (it divides LOOP)
const float TRON_RUN = 4.0; // slots a run (TRON_EVERY * TRON_RUN divides LOOP)
const float TRON_SHOW = 0.7; // the share of a run's slots that show (its first always does)
const float TRON_PHASE = 0.8;
const float TRON_WINDOW = 7.8;

// Whether the slot at this time has its cycles.
bool tronShown(float time) {
    float slot = floor((time + TRON_PHASE) / TRON_EVERY);
    float run = floor(slot / TRON_RUN);
    // the night at the middle of the run, as scene() has it
    float at = ((run + 0.5) * TRON_RUN * TRON_EVERY - TRON_PHASE) / LOOP;
    float night = smoothstep(-0.08, 0.94, sin(TAU * at - 0.28));
    float chance = smoothstep(0.02, 0.15, night) * (0.3 + 0.45 * smoothstep(0.4, 0.85, night));
    if (hash(vec2(run, 9.2)) >= chance) return false;
    return mod(slot, TRON_RUN) < 0.5 || hash(vec2(slot, 8.1)) < TRON_SHOW;
}
const float TRON_WALL_H = 0.138;
const float TRON_WALL_LEN = 10.0;

vec3 tronColor(int idx) {
    if (idx == 0) return GRID_BLUE;
    if (idx == 1) return NEON_PINK;
    return vec3(1.0, 0.46, 0.12);
}

float tronRX(float z, vec4 rxA) {
    float t = z * (1.0 / 54.0);
    return z * z * (rxA.x + t * (rxA.y + t * (rxA.z + t * rxA.w))) - gCamX;
}

float tronRXSlope(float z, vec4 rxA) {
    float t = z * (1.0 / 54.0);
    return z * (2.0 * rxA.x + t * (3.0 * rxA.y + t * (4.0 * rxA.z + t * 5.0 * rxA.w)));
}

float tronRR(float z, vec3 hr) {
    float t = z * (1.0 / 54.0);
    return z * (hr.x + t * (hr.y + t * hr.z));
}

float tronLaneX(float s, float phase, float amp) {
    float m = abs(fract(s * 0.0074 + phase) * 2.0 - 1.0) * 2.0 - 1.0;
    return m * (1.5 - 0.5 * m * m) * amp;
}

vec2 tronLane(float s, float phase, float amp) {
    float u = fract(s * 0.0074 + phase);
    float m = abs(u * 2.0 - 1.0) * 2.0 - 1.0;
    float dm = (u < 0.5 ? -4.0 : 4.0) * 0.0074;
    return vec2(m * (1.5 - 0.5 * m * m) * amp, 1.5 * (1.0 - m * m) * dm * amp);
}

vec3 tronPass(vec3 col, vec2 q, float time, float travel, vec2 carM,
              float aa, vec3 haze, float night, float lights) {
    float tS = time + TRON_PHASE;
    float slot = floor(tS / TRON_EVERY);
    float lt = tS - slot * TRON_EVERY;
    int k = lt >= 3.9 ? 1 : 0;
    float tau = lt - float(k) * 3.9;
    float zBike = 1.15 + tau * (2.0 + tau * (1.0 + 0.72 * tau));
    float zTail = max(0.85, zBike - TRON_WALL_LEN);
    if (zTail > 54.0) return col;
    float zMax = min(54.0, zBike);
    float rbMax = gHills * min(0.28, 0.026 * zMax);
    float rbMin = gHills * min(0.28, 0.026 * zTail);
    if (q.y * zMax < CAM_HEIGHT - 0.36 - rbMax || q.y * zTail > CAM_HEIGHT + 0.09 + rbMin) return col;

    float slotSeed = fract((slot * 2.0 + float(k)) * 0.3713);
    float rxLead = dot(vec3(0.0005760, 0.0031416, 0.0028471), gSinP);
    float amp = k == 1 ? -0.54 : 0.62;
    float zMidB = 0.5 * (zTail + zMax);
    float slopeB = (tronLaneX(travel + zMidB, slotSeed, amp) - gCamX) * (1.0 / 0.431);
    float qyP = max(q.y, 0.0);
    float bikePad = q.y * zBike <= CAM_HEIGHT + 0.09 + rbMax ? (0.24 + abs(slopeB) * 0.30) / zMax : 0.0;
    float beamTol = (abs(slopeB) * 0.30 + 0.14 + 0.036 * (zMax - zTail)) * qyP
                  + abs(slopeB) * 0.030 * gHills + abs(rxLead) * 0.5 * (zMax - zTail) + min(0.00025 * zMax * zMax, 0.35) + bikePad + 0.04;
    if (abs(q.x - (slopeB * qyP + rxLead * zMidB)) > beamTol) return col;

    float qySafe = max(q.y, 0.006);
    float invQy = 1.0 / qySafe;
    float halfWallZ = 0.5 * TRON_WALL_H * invQy;
    float zFlat = clamp((CAM_HEIGHT - 0.5 * TRON_WALL_H) * invQy, 0.5, 58.0);
    float zSpan = halfWallZ + gHills * min(0.28, 0.026 * zFlat) * invQy;
    float uEst = q.x * zFlat + gCamX - rxLead * zFlat * zFlat;
    float rSlack = (abs(q.x) + min(0.014 * zFlat, 0.42) + 0.04) * zSpan
                 + 0.065 + 1.8 * aa * (zFlat + halfWallZ) + min(0.00025 * zFlat * zFlat * zFlat, 0.42 * zFlat);
    bool inR = zFlat + zSpan >= zTail * 0.92 && zFlat - zSpan <= zBike * 1.06
            && abs(uEst - tronLaneX(travel + zFlat, slotSeed, amp)) <= rSlack;
    bool nearC = zBike <= 54.0 && abs(q.y * zBike - (CAM_HEIGHT - 0.135)) < 0.225 + rbMax
              && abs(q.x * zBike + gCamX - rxLead * zBike * zBike - tronLaneX(travel + zBike, slotSeed, amp)) < 0.22 + min(0.00025 * zBike * zBike * zBike, 0.42 * zBike);
    if (!inR && !nearC) return col;

    vec3 hr = vec3(0.0);
    float zMid = zFlat;
    if (gHills > 0.001) {
        vec2 hc = gHillC * gHills, hs = gHillS * gHills;
        hr = vec3(dot(vec2(0.0185378, 0.0074874), hc) + dot(vec2(-0.0005831, -0.0010456), hs),
                  dot(vec2(-0.0305625, -0.0188840), hc) + dot(vec2(-0.0088326, -0.0058639), hs),
                  dot(vec2(0.0141065, 0.0113201), hc) + dot(vec2(0.0076977, 0.0073697), hs));
        zMid = clamp((CAM_HEIGHT - 0.5 * TRON_WALL_H - tronRR(zFlat, hr)) * invQy, 0.5, 58.0);
    }
    vec4 rxA = vec4(dot(vec3(-0.0000206, -0.0001754, -0.0001353), gCosP) + dot(vec3(0.0005778, 0.0031996, 0.0028852), gSinP),
                    dot(vec3(0.0012287, 0.0063610, 0.0053303), gCosP) + dot(vec3(-0.0000067, -0.0003391, -0.0002058), gSinP),
                    dot(vec3(-0.0006011, -0.0052571, -0.0040157), gCosP) + dot(vec3(-0.0004076, -0.0049525, -0.0041230), gSinP),
                    dot(vec3(0.0000355, 0.0010013, 0.0006416), gCosP) + dot(vec3(0.0001800, 0.0027726, 0.0022028), gSinP));

    float dayScale = mix(0.46, 1.0, night);
    float glowScale = mix(0.24, 1.0, night) * mix(0.60, 1.0, lights);

    if (inR) {
        float zB = min(zBike, 54.0);
        float zBot0 = clamp(zMid + halfWallZ, 0.5, 58.0);
        float zTop0 = max(zMid - halfWallZ, 0.5);
        if (zB >= 0.85 && zBot0 >= zTail * 0.94 && zTop0 <= zB * 1.06) {
            float za = clamp(zTop0, zTail, zB), zb = clamp(zBot0, zTail, zB);
            vec2 ln = tronLane(travel + zMid, slotSeed, amp);
            float dMid = q.x * zMid - tronRX(zMid, rxA) - ln.x;
            float dS = q.x - tronRXSlope(zMid, rxA) - ln.y;
            float zHit = clamp(zMid - dMid / (abs(dS) > 1e-5 ? dS : 1e-5), za, zb);
            float distW = abs(dMid + dS * (zHit - zMid));
            if (distW <= 0.032 + 1.6 * aa * zb) {
                float along = clamp(1.0 - (zB - zHit) * (1.0 / TRON_WALL_LEN), 0.0, 1.0);
                float vis = along > 0.07 ? along * along * clamp((zHit - 0.85) * 0.87, 0.0, 1.0) * clamp((54.0 - zHit) * 0.06, 0.0, 1.0) : 0.0;
                if (zHit > carM.x) vis *= 1.0 - carM.y;
                if (vis > 0.005) {
                    float pxW = max(aa * 1.05, 1e-5);
                    float ribT = (zHit - zTop0) * (qySafe * (1.0 / TRON_WALL_H));
                    float invZ = 1.0 / zHit;
                    float wallH = TRON_WALL_H * invZ;
                    float dyTop = ribT * wallH, dyBot = (1.0 - ribT) * wallH;
                    float adS = abs(dS);
                    float invHyp = 1.0 / (max(adS, qySafe) + 0.35 * min(adS, qySafe));
                    float dxW = max(distW * (qySafe * invHyp) - 0.010, 0.0);
                    bool inside = (za < zb && distW < 1e-4);
                    float dPerp = inside
                        ? -min(dyTop, dyBot) * max(adS * invHyp, 0.25)
                        : max(dxW * invZ, max(-dyTop, max(-dyBot, 0.0))) + 0.35 * min(dxW * invZ, max(-dyTop, max(-dyBot, 0.0)));
                    float haloW = max(0.032 * invZ, pxW * 2.0);
                    if (inside || dPerp < haloW || dyBot < 0.0) {
                        float thin = clamp(wallH / (pxW * 2.0), 0.22, 1.0);
                        float body = (1.0 - smoothstep(-pxW * 0.7, pxW * 0.8, dPerp)) * thin;
                        float invRail = 1.0 / max(wallH * 0.28, pxW * 1.6);
                        float rT = max(1.0 - abs(dyTop) * invRail, 0.0);
                        float rB = max(1.0 - abs(dyBot) * invRail * 0.90, 0.0);
                        float rails = max(rT * rT, 0.85 * rB * rB);
                        float far = clamp((zHit - 10.0) * 0.025, 0.0, 1.0);
                        vec3 neon = tronColor(int(mod(slot * 2.0 + float(k), 3.0)));
                        vec3 hot = neon * 0.36 + vec3(0.61, 0.615, 0.64);
                        vec3 wCol = mix(mix(neon * 0.65, hot, rails * 0.74), haze * 0.8 + neon * 0.35, far * 0.45);
                        col = mix(col, wCol * (0.85 + 0.35 * night), min(body * (0.48 + 0.30 * rails) * vis * mix(0.70, 0.92, night), 0.88));
                        float hd = max(1.0 - max(dPerp, 0.0) / haloW, 0.0);
                        float below = max(-dyBot, 0.0) * zHit;
                        float refl = clamp(below * 60.0, 0.0, 1.0) * max(1.0 - below * 15.0, 0.0) * max(1.0 - dxW * 26.0, 0.0);
                        col += (neon * (0.38 * body * dayScale + (0.28 * thin * hd * hd + 0.22 * refl * refl) * glowScale)
                              + hot * rails * 0.58 * body * dayScale) * vis * (1.0 - far * 0.4);
                    }
                }
            }
        }
    }

    if (nearC) {
        float pyB = q.y * zBike - CAM_HEIGHT + tronRR(zBike, hr);
        if (pyB > -0.36 && pyB < 0.09) {
            vec2 ln = tronLane(travel + zBike, slotSeed, amp);
            float pxB = q.x * zBike - tronRX(zBike, rxA) - ln.x;
            if (abs(pxB) < 0.21) {
                float fade = clamp((zBike - 1.15) * 2.2, 0.0, 1.0) * clamp((54.0 - zBike) * 0.0625, 0.0, 1.0);
                if (zBike > carM.x) fade *= 1.0 - carM.y;
                if (fade > 0.002) {
                    vec3 neon = tronColor(int(mod(slot * 2.0 + float(k), 3.0)));
                    vec3 hot = neon * 0.35 + vec3(0.62, 0.625, 0.65);
                    float px = aa * zBike * 1.15;
                    float far = clamp((zBike - 8.0) * 0.025, 0.0, 1.0);
                    float boxWin = clamp((0.21 - abs(pxB)) * 12.0, 0.0, 1.0) * clamp((0.09 - pyB) * 14.0, 0.0, 1.0) * clamp((pyB + 0.36) * 18.0, 0.0, 1.0);
                    float gy = max(pyB, 0.0) * 22.0;
                    float gx = max(abs(pxB) - 0.075, 0.0) * 16.0;
                    float gMask = clamp((pyB + 0.02) * 50.0, 0.0, 1.0) * fade * boxWin;
                    col *= 1.0 - 0.56 * gMask / (1.0 + gx * gx + gy * gy);
                    col += neon * (gMask / (1.0 + pxB * pxB * 130.0 + gy * gy)) * 0.25 * glowScale * (1.0 - far * 0.5);
                    float bank = clamp(ln.y * 3.4 - rxA.x * 22.0, -0.26, 0.26);
                    vec2 p = vec2(pxB + bank * pyB, -bank * pxB + pyB) * (1.0 - 0.48 * bank * bank);
                    // a Tron light cycle from behind (~1.5:1): the rider's shell widest at the
                    // shoulders (~75% up), tapering to a narrow rear tyre, a small helmet on top
                    float h = -p.y;
                    float arch = 0.014 * max(1.0 - p.x * p.x * 135.0, 0.0);
                    float shW = mix(0.020, 0.080, clamp((h - 0.052) * 6.4, 0.0, 1.0));
                    vec2 sd = vec2((abs(p.x) - shW) * 0.94, abs(h - 0.130 - arch * 0.5) - (0.078 + arch * 0.5));
                    float shellD = length(max(sd, 0.0)) + min(max(sd.x, sd.y), 0.0) - 0.015;
                    float wheelD = box(p - vec2(0.0, -0.056), vec2(0.030, 0.056), 0.009);
                    float helmetD = length(vec2(p.x, (p.y + 0.246) * 0.96)) - 0.040;
                    float shape = min(min(wheelD, shellD), helmetD);
                    float fill = (1.0 - smoothstep(-px, px, shape)) * fade;
                    vec3 bCol = mix(vec3(0.012, 0.013, 0.028), vec3(0.048, 0.045, 0.088) + haze * 0.22, clamp((-0.05 - p.y) * 3.8, 0.0, 1.0));
                    vec2 hp = vec2(p.x * 32.0, (p.y + 0.266) * 38.0);
                    bCol += (haze * 0.28 + neon * 0.14) * (clamp((-0.14 - p.y) * 8.0, 0.0, 1.0) / (1.0 + p.x * p.x * 340.0)
                                                          + (1.0 - smoothstep(-px, px, helmetD)) / (1.0 + dot(hp, hp)));
                    bCol = mix(bCol, vec3(0.006, 0.007, 0.014), (1.0 - smoothstep(-px, px, wheelD)) * 0.84);
                    bCol = mix(bCol, haze * 0.60, far * 0.68);
                    col = mix(col, bCol, fill);
                    // thin neon along the shell's edges (open across the neck and the tyre),
                    // a line down the tyre, a tail-light bar across the shell
                    float edgeMask = min(smoothstep(0.056, 0.074, abs(p.x)) + smoothstep(-0.214, -0.194, p.y), 1.0)
                                   * smoothstep(0.026, 0.036, abs(p.x)) * smoothstep(-0.026, -0.046, p.y);
                    float edgeD = abs(shellD + 0.0038) - 0.0024;
                    float edgeM = (1.0 - smoothstep(-px, px, edgeD)) * edgeMask;
                    float tireD = box(p - vec2(0.0, -0.054), vec2(0.0024, 0.054), 0.0010);
                    float tireM = 1.0 - smoothstep(-px, px, tireD);
                    float barD = box(p - vec2(0.0, -0.132), vec2(0.036, 0.0056), 0.0025);
                    float barM = 1.0 - smoothstep(-px, px, barD);
                    float nLit = mix(0.56, 1.16, night);
                    float glowD = min(min(barD, tireD), edgeMask > 0.25 ? max(edgeD, 0.0) : 1.0);
                    float au = 1.0 + max(glowD, 0.0) * 40.0;
                    float hM = max(barM * 0.74, tireM * 0.48) * nLit;
                    float nM = max(max(edgeM * 0.94, tireM * 0.96), barM) * nLit + 0.35 * hM + (0.20 / (au * au)) * glowScale * boxWin;
                    col += (neon * nM + hot * hM) * fade * (1.0 - far * 0.35);
                }
            }
        }
    }
    return col;
}
vec2 sunAt(vec2 res1, float turn) { // in screen heights from the middle of the horizon
    return vec2(min(0.36, 0.22 * res1.x / res1.y), 0.055 + 0.245 * cos(turn - 1.85));
}

vec3 scene(vec2 f, vec2 res1, float time, float ps) {
    float turn = TAU * time / LOOP;
    float night = smoothstep(-0.08, 0.94, sin(turn - 0.28));
    float dawn = smoothstep(0.02, 0.93, cos(turn - 4.33));
    float travel = travelAt(time);
    float speed = speedAt(travel);
    float gain = travel - THEIR_PACE * time;
    float lane = ourLane(gain);
    setRoad(travel, lane * LANE * 0.55);
    vec2 q = (f - res1 * vec2(0.50, 0.62)) / res1.y;
    // the camera pitches with the grade of the road under it, so the horizon
    // rides up the view as we drop into a dip, down as we climb a crest
    q.y -= HILL_TILT * roadRiseSlope(0.0);
    float aa = 1.0 / (res1.y * ps);
    // The far things stand toward where the far road heads, the farther
    // the less: the sun least, then each row of the city.
    vec2 far = vec2(q.x - gYaw * 0.25, q.y);
    // the disc glides the whole way round: high through dusk and dawn, and
    // right down behind the horizon for the night
    vec2 sun = sunAt(res1, turn);
    // the streetlights and the cars' tail lights: off while the sun rides
    // high in the sky, switching on as it drops toward dusk and off after dawn
    float lights = smoothstep(-0.115, -0.095, sun.y);
    float highSun = smoothstep(-0.05, -0.185, sun.y);
    vec3 haze = mix(vec3(0.265, 0.080, 0.205), vec3(0.042, 0.066, 0.155), night);
    haze += vec3(0.09, 0.068, 0.012) * dawn + vec3(0.13, 0.082, 0.018) * highSun;
    vec3 col;
    if (q.y < 0.0) {
        float height = -q.y;
        // indigo overhead, warming through violet to the haze
        // dusk's blue overhead, warming to the haze at the horizon; the night
        // takes it all down toward black
        vec3 zenith = mix(mix(vec3(0.045, 0.065, 0.175), vec3(0.095, 0.120, 0.255), highSun), SKY_TOP, night);
        vec3 midSky = mix(mix(vec3(0.160, 0.055, 0.230), vec3(0.275, 0.105, 0.220), highSun), vec3(0.075, 0.030, 0.140), night);
        col = mix(zenith, midSky, exp(-height * 3.2));
        col = mix(col, haze, exp(-height * 9.0));
        col *= mix(1.18, 0.72, night); // the deep night has less sky light
        // the city's light on the low sky
        float cityX = (q.x - gYaw * 0.5) / 0.55;
        col += vec3(0.20, 0.06, 0.17) * 0.4 * exp(-height * 11.0 - cityX * cityX) * mix(1.0, 0.5, night);
        col += starField(f - vec2(gYaw * 0.2 * res1.y, 0.0), height, far.x, sun, time, night, ps);
        col = sunlight(col, far - sun, time, night, dawn, sun.y, aa, ps);
        col = cloudStreaks(col, height, q.x - gYaw * 0.3, sun, time, night);

        if (lights > 0.001 && height > 0.016 && height < 0.75)
            col += searchlights(vec2(q.x - gYaw * 0.5, q.y), TAU * time / LOOP) * mix(0.4, 1.0, night) * lights;
    } else {
        col = causeway(q, vec2(sun.x + gYaw * 0.25, sun.y), haze, night, lights, turn, travel, speed, aa);
        col *= mix(1.0, 0.80, night); // the sky light fades, the neon stays
    }
    // Blend the two sides of the horizon through the distant city light.
    float horizonGlow = exp(-abs(q.y) * 115.0);
    col = mix(col, haze * 0.70, horizonGlow);
    // Toward the edges of the view the city blurs and fades
    // into the sky behind them.
    vec3 open_ = col;
    gCityCover = 0.0;
    float edge = smoothstep(0.28, 0.5, abs(f.x / res1.x - 0.5));
    float blurAA = aa * (1.0 + 5.0 * edge);
    // The city stands above the horizon: skyline()'s first test, its row
    // above -blurAA in its own wrapped view, is q.y > blurAA in every row.
    if (q.y <= blurAA) {
        for (int row = 0; row < 2; row++) {
            float k = 1.0 + 0.3 * float(row);
            float x = q.x - gYaw * (0.58 + 0.08 * float(row));
            // above the row's tallest tower (skyline()'s first test), before the wrap
            if (-q.y > (CITY_TALL[row] * 1.4 + 0.06) * (1.0 + k * x * x)) continue;
            vec3 w = wrap(vec2(x, q.y), k);
            col = skyline(col, w.xy, time, night, blurAA / w.z, row, haze, k);
        }
    }
    if (q.y < 0.0 && gCityCover < 0.999 && -q.y < min(0.218, (abs(q.x - gYaw * 0.44) - 0.14) * 0.78)) {
        vec3 mCol = mix(mountains(open_, q, sun, haze, night, dawn, time, aa), haze * 0.70, horizonGlow);
        vec3 mDelta = (mCol - open_) * (1.0 - gCityCover);
        col += mDelta;
        open_ += mDelta;
    }
    col = mix(col, mix(open_, haze * 0.5, 0.3), edge * 0.75);
    col = roadside(col, q, travel, speed, aa, lights, night);
    if (q.y > -0.1) {
        // the cars we pass, each in its own lane, far ones first. At most
        // two stand between 0.9 and 60 ahead.
        vec2 carM = vec2(1e3, 0.0);
        float k0 = floor((gain - 10.1) / CAR_EVERY - 0.5);
        for (int i = 2; i >= 0; i--) {
            float k = k0 + float(i);
            vec3 h = hash3(vec2(mod(k, 100.0), 2.7));
            if (h.x < 0.18) continue; // no car in this slot
            float z = OUR_Z + carAt(k) - gain;
            if (z < 0.9 || z > 60.0) continue;
            float level = q.y * z - CAM_HEIGHT;
            float rb = riseBound(z);
            if (level < -0.66 - rb || level > 0.6 + rb) continue;
            float mine = laneFor(k) + 1.0;
            float theirs = mod(mine + 1.0 + floor(h.y * 2.0), 3.0) - 1.0;
            float fade = smoothstep(0.9, 2.0, z) * (1.0 - smoothstep(44.0, 60.0, z));
            // a shutter of about 1/30 s: how far it closes in meanwhile
            float closing = (speed - THEIR_PACE) / 30.0;
            col = car(col, q, z, theirs * LANE, aa, fade, floor(h.z * 3.0), haze, closing, lights, carM);
        }
        {
            if (mod(time + TRON_PHASE, TRON_EVERY) <= TRON_WINDOW && q.y > -0.05 * gHills && abs(q.x) < 2.3 * max(q.y, 0.0) + 0.50
                && tronShown(time))
                col = tronPass(col, q, time, travel, carM, aa, haze, night, lights);
        }
    }
    // soft golden-amber daylight wash over the road, cars and poles while the sun rides high
    if (highSun > 0.001 && q.y > -0.14) {
        float qy = max(q.y, 0.0);
        float low = smoothstep(-0.14, 0.05, q.y) * (0.42 + 0.58 / (1.0 + qy * 5.0));
        float sx = q.x - sun.x;
        float sunAim = 0.55 + 0.45 / (1.0 + sx * sx * 2.0);
        col = col * mix(vec3(1.0), vec3(1.12, 1.02, 0.86), highSun * low * 0.55)
            + vec3(0.92, 0.56, 0.18) * (highSun * low * sunAim * 0.075);
    }
    vec2 frame = f / res1 - 0.5;
    return col * (1.0 - 0.50 * dot(frame, frame));
}

// One pixel of the screen, unfiltered, as Ghostty drew it (premultiplied).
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

// The cursor's neon now: one color, fading slowly from the road's cyan to
// its pink and back, once every CURSOR_FADE seconds.
vec3 neonNow(float time) {
    return mix(GRID_BLUE, NEON_PINK, 0.5 - 0.5 * cos(6.2831853 * time / CURSOR_FADE));
}

bool isLitBlock(vec2 fragCoord, vec4 p) {
    vec4 c = iCurrentCursor;
    return iCursorVisible != 0 && abs(p.a - BLOCK_TAG) < 0.5 / 255.0 && c.z <= c.w && c.z > 0.3 * c.w
        && fragCoord.x >= c.x && fragCoord.x < c.x + c.z && fragCoord.y >= c.y - c.w && fragCoord.y < c.y;
}

// How much text is around a pixel, 0 to about 0.4 amid a word. The four pixels of a 2x2
// block share the reads (blockMean()): each reads every fourth pixel, from its own
// start and between four of them, so that together they miss none. A gap would show a
// thin line again beside itself.
vec2 blockSide(vec2 fragCoord) { // per axis: +1 if the neighbour is after this pixel
    vec2 p = mod(floor(fragCoord), 2.0);
    return vec2(p.x == (dFdx(p.x) > 0.0 ? 0.0 : 1.0) ? 1.0 : -1.0, p.y == (dFdy(p.y) > 0.0 ? 0.0 : 1.0) ? 1.0 : -1.0);
}
float blockMean(float v, vec2 side) {
    v += 0.5 * side.x * dFdx(v);
    return v + 0.5 * side.y * dFdy(v);
}
float words(vec2 fragCoord, vec2 side) {
    float sum = 0.0;
    vec2 middle = fragCoord + 0.5 * side;
    for (int y = -2; y <= 1; y++) {
        for (int x = -2; x <= 1; x++) {
            vec2 d = 4.0 * vec2(x, y) + 2.0 - side;
            vec2 w = max(1.0 - abs(d) / 10.0, 0.0);
            sum += w.x * w.y * inkOf(overBackground(texture(iChannel0, (middle + d) / iResolution.xy)));
        }
    }
    return sum / 6.25;
}

// Where the sun and the glow around it are: 1 there, 0 away from it and below the horizon.
float nearSun(vec2 f, vec2 res1, float time) {
    vec2 q = (f - res1 * vec2(0.50, 0.62)) / res1.y;
    vec2 sun = sunAt(res1, TAU * time / LOOP);
    return smoothstep(SUN_RADIUS + 0.17, SUN_RADIUS + 0.05, length(q - sun)) * smoothstep(0.03, 0.0, q.y);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    vec4 src = texel(fragCoord);
    vec2 res = iResolution.xy;
    float ps = min(pixelScale(), 2.0);
    vec2 f = fragCoord / ps; // sizes are in pixels of a 1x screen
    vec2 res1 = res / ps;
    float time = mod(iTime, LOOP);
    vec3 bg = iBackgroundColor;
    float dark = 1.0 - smoothstep(0.35, 0.6, lum(bg));
    if (isLitBlock(fragCoord, src)) {
        vec4 c = iCurrentCursor;
        float fill = src.r / BLOCK_TAG, lit = src.g / BLOCK_TAG;
        vec3 neon = neonNow(time);
        vec3 behind = mix(bg, scene(f, res1, time, ps), dark);
        vec3 pane = mix(behind, neon, CURSOR_ALPHA * (0.85 + 0.15 * lit));
        vec3 letter = mix(neon, vec3(1.0), 0.8);
        fragColor = vec4(clamp(mix(letter, pane, fill), 0.0, 1.0), 1.0);
        return;
    }

    vec3 col0 = overBackground(src);
    float ink = inkOf(col0);
    vec3 col = col0, sky = vec3(0.0);
    if (ink < 1.0 && dark > 0.0) sky = scene(f, res1, time, ps);
    float near = nearSun(f, res1, time);
    vec2 side = blockSide(fragCoord);
    float shade = near * smoothstep(THIN, FULL, blockMean(near > 0.0 ? words(fragCoord, side) : 0.0, side));
    if (ink < 1.0 && dark > 0.0) {
        // the four pixels beside this one, a seam's width away: beside letters
        // the scene steps back to near black
        float sd = max(1.0, floor((near > 0.5 ? SUN_RIM : SEAM) * ps + 0.5));
        float seam = max(max(inkOf(overBackground(texel(fragCoord + vec2(sd, 0.0)))),
                             inkOf(overBackground(texel(fragCoord - vec2(sd, 0.0))))),
                         max(inkOf(overBackground(texel(fragCoord + vec2(0.0, sd)))),
                             inkOf(overBackground(texel(fragCoord - vec2(0.0, sd))))));
        // over the sun the stronger of seam and shadow, not both: together they filled
        // the holes of letters (o, d, e) with black
        vec3 behind = mix(sky, SKY_TOP * 0.5, max(seam * mix(1.0, SUN_SEAM, near), SHADE * shade) * (1.0 - ink));
        col = col0 + (behind - bg) * (1.0 - ink) * dark;
    }

    fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
