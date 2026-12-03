// ghostty-fx: Acid
// ghostty-fx-cursor: cursor/echoes.glsl
// Power: 336 mW of GPU more than effects off: about 4% less time on
// battery for a Mac that otherwise draws 7.2 W (M4 Pro, December 2026; see
// fx/README.md, Battery cost).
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

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    vec2 res = iResolution.xy;
    vec2 uv = fragCoord / res;
    float t = iTime;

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

    // neon glow: light from nearby text, in two rings, tinted by the rainbow
    float glow = 0.0;
    for (int i = 0; i < 12; i++) {
        float a = float(i) * 0.5236;
        vec2 dir = vec2(cos(a), sin(a)) / res;
        glow += distance(screen(wuv + dir * GLOW_RADIUS), bg) / range * 0.6;
        glow += distance(screen(wuv + dir * GLOW_RADIUS * 2.2), bg) / range * 0.3;
    }
    glow = clamp(glow / 10.8, 0.0, 1.0);
    vec3 glowColor = hsv2rgb(vec3(fract(textHue + 0.08), 0.9, 1.0));
    color += glowColor * glow * GLOW * (1.0 - 0.6 * ink.g);

    // color bleed: red smears one way, blue the other, like an overdriven signal
    float inkL = clamp(distance(screen(wuv - vec2(BLEED, 0.0) / res), bg) / range, 0.0, 1.0);
    float inkR = clamp(distance(screen(wuv + vec2(BLEED, 0.0) / res), bg) / range, 0.0, 1.0);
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
