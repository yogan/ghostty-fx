// ghostty-fx cursor: phosphor pulse (Color CRT)
// The cursor glows softly, like a beam lingering on the phosphor; where it
// was, a faint ghost fades out. The glow follows the cursor cell's actual
// brightness, so it pulses in sync with any blinking, whether Ghostty or the
// app (like OpenCode, which draws its own cursor) makes it blink.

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

    // how lit the cursor cell is right now: the brightest of a few points in
    // it (a block cursor's letter is dark, so one sample could hit it)
    vec3 bg = iBackgroundColor;
    float range = max(distance(iCursorColor, bg), 0.2);
    float lit = 0.0;
    for (int i = 0; i < 4; i++) {
        vec2 o = vec2(i % 2 == 0 ? -0.3 : 0.3, i < 2 ? -0.3 : 0.3) * c.zw;
        vec4 s = texture(iChannel0, (cc + o) / iResolution.xy);
        lit = max(lit, distance(s.rgb + bg * (1.0 - s.a), bg) / range);
    }
    lit = smoothstep(0.3, 0.8, lit);

    // soft glow, outside the cell only, as bright as the cell is lit
    float d = sdBox(fragCoord, cc, c.zw * 0.5);
    float a = GLOW * lit * exp(-max(d, 0.0) / (c.w * GLOW_RADIUS)) * step(0.0, d);

    // ghost at the old position
    float t = iTime - iTimeCursorChange;
    if (distance(cc, pc) > 0.5) {
        float old = 1.0 - smoothstep(0.0, 2.0, sdBox(fragCoord, pc, p.zw * 0.5));
        a = max(a, old * GHOST * exp(-t / GHOST_DECAY) * step(0.0, d));
    }

    a = clamp(a, 0.0, 1.0);
    fragColor = vec4(fragColor.rgb + col * a, max(fragColor.a, a));
}
