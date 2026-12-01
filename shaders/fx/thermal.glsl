// ghostty-fx: Thermal Camera
// The terminal through an infrared camera, for ghostty-fx (own shader):
// - "ironbow" false colors: cold black/blue, through purple and orange, hot white,
// - text is hot and radiates into its surroundings,
// - slow warm blobs drift over the cool background, heat shimmer wobbles the air,
// - the cursor is the hottest spot,
// - low sensor resolution, sensor noise,
// - viewfinder overlay: corner brackets, crosshair and a color scale.

const float SENSOR_PIXEL = 4.0; // sensor resolution of the background heat, in screen pixels
const float GLOW = 0.9; // how much heat spreads around text
const float GLOW_RADIUS = 9.0; // in screen pixels
const float AMBIENT = 0.1; // background temperature, 0 = black
const float BLOBS = 0.14; // drifting warm blobs on the background
const float SHIMMER = 0.0004; // heat shimmer, in screen sizes
const float NOISE = 0.025; // sensor noise
const float CURSOR_HEAT = 0.35; // extra heat around the cursor
const float HUD = 0.35; // opacity of the viewfinder overlay
const float SCALE_ALPHA = 0.45; // opacity of the color scale

// Ironbow-like palette: 0 = cold, 1 = hot.
vec3 ironbow(float t) {
    t = clamp(t, 0.0, 1.0);
    vec3 c0 = vec3(0.0, 0.0, 0.02);
    vec3 c1 = vec3(0.12, 0.0, 0.35);
    vec3 c2 = vec3(0.55, 0.0, 0.55);
    vec3 c3 = vec3(0.9, 0.25, 0.1);
    vec3 c4 = vec3(1.0, 0.65, 0.0);
    vec3 c5 = vec3(1.0, 0.95, 0.6);
    vec3 c6 = vec3(1.0, 1.0, 1.0);
    if (t < 1.0 / 6.0) return mix(c0, c1, t * 6.0);
    if (t < 2.0 / 6.0) return mix(c1, c2, t * 6.0 - 1.0);
    if (t < 3.0 / 6.0) return mix(c2, c3, t * 6.0 - 2.0);
    if (t < 4.0 / 6.0) return mix(c3, c4, t * 6.0 - 3.0);
    if (t < 5.0 / 6.0) return mix(c4, c5, t * 6.0 - 4.0);
    return mix(c5, c6, t * 6.0 - 5.0);
}

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
               mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// Heat of the terminal content at a point: how far from the background it is.
float heatAt(vec2 uv) {
    vec4 c = texture(iChannel0, uv);
    vec3 rgb = c.rgb + iBackgroundColor * (1.0 - c.a);
    float range = max(distance(iForegroundColor, iBackgroundColor), 0.2);
    return clamp(distance(rgb, iBackgroundColor) / range, 0.0, 1.0);
}

// 1 on a line of the given half width (in pixels), 0 elsewhere.
float line(float d, float w) {
    return 1.0 - smoothstep(w, w + 1.0, abs(d));
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    vec2 res = iResolution.xy;
    float t = iTime;

    // low sensor resolution
    vec2 p = (floor(fragCoord / SENSOR_PIXEL) + 0.5) * SENSOR_PIXEL;

    // heat shimmer: the air wobbles a little, more where it's warmer
    vec2 shimmer = vec2(noise(p / 40.0 + vec2(0.0, t * 1.5)), noise(p / 40.0 + vec2(t * 1.2, 7.0))) - 0.5;
    vec2 uv = p / res + shimmer * SHIMMER;

    // heat of the content at full resolution (so text stays sharp), plus heat
    // radiating from nearby text at sensor resolution
    float heat = heatAt(fragCoord / res + shimmer * SHIMMER);
    float glow = 0.0;
    for (int i = 0; i < 8; i++) {
        float a = float(i) * 0.785398;
        vec2 o = vec2(cos(a), sin(a)) * GLOW_RADIUS / res;
        glow += heatAt(uv + o) + 0.5 * heatAt(uv + o * 2.0);
    }
    glow /= 12.0;

    // background: ambient temperature with slow warm blobs
    float blobs = noise(p / 260.0 + vec2(t * 0.05, -t * 0.03)) * noise(p / 140.0 - vec2(t * 0.04, t * 0.02));

    // the cursor is the hottest spot
    vec2 cursor = iCurrentCursor.xy + vec2(iCurrentCursor.z, -iCurrentCursor.w) * 0.5;
    float cursorHeat = exp(-distance(fragCoord, cursor) / (iCurrentCursor.w * 1.5 + 1.0));
    // but not on the cursor cell itself, so the letter under it stays readable
    vec2 cd = abs(fragCoord - cursor) - vec2(iCurrentCursor.z, iCurrentCursor.w) * 0.5;
    cursorHeat *= smoothstep(0.0, iCurrentCursor.w * 0.3, max(cd.x, cd.y));

    float temp = AMBIENT + BLOBS * blobs
               + 0.75 * heat + GLOW * glow
               + CURSOR_HEAT * cursorHeat
               + NOISE * (hash(p + fract(mod(t, 600.0) * 13.0)) - 0.5);
    vec3 color = ironbow(temp);

    // viewfinder overlay, in screen pixels
    float s = res.y / 900.0; // scale for different window sizes
    vec2 m = vec2(40.0, 40.0) * s; // margin of the corner brackets
    vec2 len = vec2(70.0, 70.0) * s;
    float w = 1.2 * s;
    vec2 q = fragCoord;
    float hud = 0.0;
    // corner brackets
    vec2 corner = vec2(q.x < res.x * 0.5 ? m.x : res.x - m.x, q.y < res.y * 0.5 ? m.y : res.y - m.y);
    vec2 d = q - corner;
    vec2 inward = vec2(q.x < res.x * 0.5 ? 1.0 : -1.0, q.y < res.y * 0.5 ? 1.0 : -1.0);
    vec2 along = d * inward;
    hud += line(d.y, w) * step(0.0, along.x) * step(along.x, len.x);
    hud += line(d.x, w) * step(0.0, along.y) * step(along.y, len.y);
    // crosshair in the middle, with a gap
    vec2 c = q - res * 0.5;
    float gap = 12.0 * s;
    float arm = 40.0 * s;
    hud += line(c.y, w) * step(gap, abs(c.x)) * step(abs(c.x), arm);
    hud += line(c.x, w) * step(gap, abs(c.y)) * step(abs(c.y), arm);
    // color scale on the right edge
    vec2 barLo = vec2(res.x - m.x - 14.0 * s, res.y * 0.3);
    vec2 barHi = vec2(res.x - m.x - 4.0 * s, res.y * 0.7);
    if (all(greaterThan(q, barLo)) && all(lessThan(q, barHi))) {
        color = mix(color, ironbow((q.y - barLo.y) / (barHi.y - barLo.y)), SCALE_ALPHA);
    }
    // ticks next to it
    if (q.x > barLo.x - 10.0 * s && q.x < barLo.x - 3.0 * s && q.y > barLo.y && q.y < barHi.y) {
        hud += line(mod(q.y - barLo.y, (barHi.y - barLo.y) / 8.0), w);
    }
    color = mix(color, vec3(1.0), clamp(hud, 0.0, 1.0) * HUD);

    fragColor = vec4(color, 1.0);
}
