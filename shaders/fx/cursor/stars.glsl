// ghostty-fx cursor: gold stars (Advent of Code)
// Every move earns a star or two: small gold stars pop out of the top of the
// cell the cursor lands on, tumble up and fall back with a little gravity, twinkling as
// they fade. Typing gives one or two small ones, other moves a handful, and
// long jumps also leave a trail of sparkles along the way, lit one after the
// other from the old position to the new one. The cell itself stays as drawn,
// so the letter under the cursor stays readable. Runs before Advent of Code,
// which adds its glow to the stars.

const float DURATION = 0.85; // seconds a star lives
const float TYPING_DURATION = 0.5; // for the small typing stars
const int BURST = 6; // stars on a move
const int TYPING_BURST = 2; // stars while typing
const float SPEED = 5.0; // initial speed, in cell heights per second
const float GRAVITY = 14.0; // in cell heights per second squared (y grows downward)
const float SIZE = 0.3; // star radius, in cell heights
const int TRAIL = 10; // sparkles along a long jump
const float TRAIL_SWEEP = 0.18; // seconds for the trail to light up end to end
const float TRAIL_FADE = 0.45; // seconds each sparkle lasts
const float LONG_JUMP = 6.0; // in cell heights; longer moves leave a trail
const vec3 GOLD = vec3(1.0, 1.0, 0.4);
const float STRENGTH = 0.9;

float hash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float sdBox(vec2 p, vec2 c, vec2 h) {
    vec2 d = abs(p - c) - h;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

// Five-pointed star (Inigo Quilez), radius r, inner radius factor rf.
float sdStar5(vec2 p, float r, float rf) {
    const vec2 k1 = vec2(0.809016994375, -0.587785252292);
    const vec2 k2 = vec2(-k1.x, k1.y);
    p.x = abs(p.x);
    p -= 2.0 * max(dot(k1, p), 0.0) * k1;
    p -= 2.0 * max(dot(k2, p), 0.0) * k2;
    p.x = abs(p.x);
    p.y -= r;
    vec2 ba = rf * vec2(-k1.y, k1.x) - vec2(0.0, 1.0);
    float h = clamp(dot(p, ba) / dot(ba, ba), 0.0, r);
    return length(p - ba * h) * sign(p.y * ba.x - p.x * ba.y);
}

float sparkle(vec2 d, float size) {
    vec2 a = abs(d) / size;
    return exp(-a.x * 6.0) * exp(-a.y * 0.9) + exp(-a.y * 6.0) * exp(-a.x * 0.9);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    fragColor = texture(iChannel0, fragCoord / iResolution.xy);

    float t = iTime - iTimeCursorChange;
    vec4 c = iCurrentCursor;
    vec4 p = iPreviousCursor;
    if (t < 0.0 || t > max(DURATION, TRAIL_SWEEP + TRAIL_FADE)) return;
    if (iCursorVisible == 0 || min(c.z, c.w) <= 0.0 || min(p.z, p.w) <= 0.0) return;
    vec2 cc = c.xy + vec2(c.z, -c.w) * 0.5;
    vec2 pc = p.xy + vec2(p.z, -p.w) * 0.5;
    vec2 move = cc - pc;
    if (length(move) < 0.5) return;
    // the cursor cell itself stays as the terminal drew it
    if (sdBox(fragCoord, cc, c.zw * 0.5) < 0.0) return;

    float cell = c.w;
    float seed = mod(iTimeCursorChange, 600.0);
    bool typing = abs(move.y) < 0.5 && abs(move.x) < cell * 1.5;
    int count = typing ? TYPING_BURST : BURST;
    float life = typing ? TYPING_DURATION : DURATION;
    float size = SIZE * cell * (typing ? 0.6 : 1.0);
    float speed = SPEED * cell * (typing ? 0.6 : 1.0);

    vec3 light = vec3(0.0);
    // how far any star can be from the top of the cell by now, plus its size
    // and halo: pixels beyond that skip the burst without computing a star
    float reach = 1.2 * speed * t + 0.5 * GRAVITY * cell * t * t + 1.1 * size + 16.0;
    if (t < life && distance(fragCoord, cc - vec2(0.0, cell * 0.5)) < reach) {
        float k = t / life;
        for (int i = 0; i < BURST; i++) {
            if (i >= count) break;
            vec2 h = vec2(float(i), seed);
            // fan out upward (negative y), a little sideways
            float a = mix(-1.1, 1.1, (float(i) + hash(h)) / float(count));
            vec2 v = vec2(sin(a), -cos(a)) * speed * mix(0.6, 1.2, hash(h + 3.1));
            vec2 pos = cc - vec2(0.0, cell * 0.5) + v * t + vec2(0.0, 0.5 * GRAVITY * cell * t * t);
            float r = size * mix(0.7, 1.1, hash(h + 7.3)) * (1.0 - 0.4 * k);
            // the star lies within r of pos, and its halo is below half a
            // level of 255 farther than 16 pixels out: skip it there
            if (distance(fragCoord, pos) > r + 16.0) continue;
            float spin = (hash(h + 5.7) - 0.5) * 8.0 * t;
            vec2 q = mat2(cos(spin), -sin(spin), sin(spin), cos(spin)) * (fragCoord - pos);
            q.y = -q.y; // point up on screen
            float d = sdStar5(q, r, 0.45);
            float shape = (1.0 - smoothstep(-0.5, 0.7, d)) + exp(-max(d, 0.0) / 3.0) * 0.35;
            float twinkle = 0.75 + 0.25 * sin(t * 40.0 + float(i) * 2.1);
            light += GOLD * shape * pow(1.0 - k, 1.5) * twinkle;
        }
    }

    // trail of sparkles along long jumps, lit from old to new
    // ... and the trail: sparkles lie within the jitter of the path
    vec2 toPath = fragCoord - pc;
    float along = clamp(dot(toPath, move) / dot(move, move), 0.0, 1.0);
    float fromPath = length(toPath - move * along);
    if (length(move) > LONG_JUMP * cell && fromPath < cell * (0.57 + 11.0 * 0.35)) {
        for (int j = 0; j < TRAIL; j++) {
            float f = (float(j) + 0.5) / float(TRAIL);
            float tj = t - f * TRAIL_SWEEP;
            if (tj < 0.0 || tj > TRAIL_FADE) continue;
            vec2 jitter = (vec2(hash(vec2(f, seed)), hash(vec2(seed, f))) - 0.5) * cell * 0.8;
            vec2 pos = mix(pc, cc, f) + jitter;
            float k = tj / TRAIL_FADE;
            float sz = cell * 0.35 * (1.0 - 0.5 * k);
            // the arms fade below half a level of 255 beyond 11 sizes
            if (distance(fragCoord, pos) > 11.0 * sz) continue;
            light += GOLD * sparkle(fragCoord - pos, sz) * (1.0 - k) * 0.8;
        }
    }

    light = clamp(light * STRENGTH, 0.0, 1.0);
    float a = max(light.r, max(light.g, light.b));
    fragColor.rgb = min(fragColor.rgb + light, 1.0);
    fragColor.a = max(max(fragColor.a, a), max(fragColor.r, max(fragColor.g, fragColor.b)));
}
