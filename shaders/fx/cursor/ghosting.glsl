// ghostty-fx cursor: LCD ghosting and light streak (TFT)
// A slow LCD panel: the cell the cursor left takes a moment to switch off, in
// a few visible steps, as the pixels' response time catches up. Longer moves
// leave a thin, faintly glowing streak that fades out slowly.

const float DURATION = 0.15; // seconds until the old cell is off
const float STEPS = 3.0; // visible brightness steps while it fades
const float STRENGTH = 0.45;
const float STREAK = 0.22; // brightness of the streak
const float STREAK_DECAY = 0.5; // seconds until the streak is down to about a third
const float STREAK_WIDTH = 1.0; // core width, in screen pixels
const float STREAK_GLOW = 5.0; // glow width, in screen pixels

float sdBox(vec2 p, vec2 c, vec2 h) {
    vec2 d = abs(p - c) - h;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    fragColor = texture(iChannel0, fragCoord / iResolution.xy);

    float t = iTime - iTimeCursorChange;
    vec4 c = iCurrentCursor;
    vec4 p = iPreviousCursor;
    if (distance(c.xy, p.xy) < 0.5) return;
    if (t > STREAK_DECAY * 5.0) return;

    vec2 cc = c.xy + vec2(c.z, -c.w) * 0.5;
    vec2 pc = p.xy + vec2(p.z, -p.w) * 0.5;
    float a = 0.0;

    // stepped fade of the old cell
    if (t < DURATION) {
        float inOld = step(sdBox(fragCoord, pc, p.zw * 0.5), 0.0);
        float left = floor((1.0 - t / DURATION) * STEPS) / STEPS;
        a = inOld * left * STRENGTH;
    }

    // thin glowing streak between the two positions, for moves beyond typing
    vec2 ab = cc - pc;
    if (length(ab) > c.w * 1.5) {
        float s = clamp(dot(fragCoord - pc, ab) / dot(ab, ab), 0.0, 1.0);
        float d = length(fragCoord - (pc + ab * s));
        float core = 1.0 - smoothstep(STREAK_WIDTH * 0.5, STREAK_WIDTH * 0.5 + 1.0, d);
        float glow = exp(-d / STREAK_GLOW) * 0.4;
        // fades from the old end first
        float fade = exp(-t / STREAK_DECAY) * smoothstep(0.0, 0.3, s + 0.3 - t / STREAK_DECAY * 0.5);
        a = max(a, (core + glow) * STREAK * fade);
    }

    a = clamp(a, 0.0, 1.0);
    fragColor = vec4(fragColor.rgb + iCurrentCursorColor.rgb * a, max(fragColor.a, a));
}
