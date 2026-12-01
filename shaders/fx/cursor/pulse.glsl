// ghostty-fx cursor: phosphor pulse (Color CRT)
// The cursor glows softly and pulses a little, like a beam lingering on the
// phosphor; where it was, a faint ghost fades out.

const float PULSE_SPEED = 2.2; // pulses per second
const float GLOW = 0.12; // brightness of the glow around the cursor
const float GLOW_RADIUS = 0.7; // in cell heights
const float GHOST = 0.3; // brightness of the ghost at the old position
const float GHOST_DECAY = 0.12; // seconds

float sdBox(vec2 p, vec2 c, vec2 h) {
    vec2 d = abs(p - c) - h;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    fragColor = texture(iChannel0, fragCoord / iResolution.xy);

    vec4 c = iCurrentCursor;
    vec4 p = iPreviousCursor;
    vec2 cc = c.xy + vec2(c.z, -c.w) * 0.5;
    vec2 pc = p.xy + vec2(p.z, -p.w) * 0.5;
    vec3 col = iCurrentCursorColor.rgb;

    // soft pulsing glow, outside the cell only
    float d = sdBox(fragCoord, cc, c.zw * 0.5);
    float pulse = 0.7 + 0.3 * sin(iTime * PULSE_SPEED * 6.2832);
    float a = GLOW * pulse * exp(-max(d, 0.0) / (c.w * GLOW_RADIUS)) * step(0.0, d);

    // ghost at the old position
    float t = iTime - iTimeCursorChange;
    if (distance(cc, pc) > 0.5) {
        float old = 1.0 - smoothstep(0.0, 2.0, sdBox(fragCoord, pc, p.zw * 0.5));
        a = max(a, old * GHOST * exp(-t / GHOST_DECAY) * step(0.0, d));
    }

    a = clamp(a, 0.0, 1.0);
    fragColor = vec4(fragColor.rgb + col * a, max(fragColor.a, a));
}
