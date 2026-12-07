// ghostty-fx cursor: power on/off (Amber CRT)
// Like an old tube switching on and off: where the cursor leaves, it collapses
// into a bright horizontal line and then a dot; where it lands, it opens up
// from a line into the full cell.

const float OFF_DURATION = 0.14; // seconds for the old cell to collapse
const float ON_DURATION = 0.1; // seconds for the new cell to open up
const float STRENGTH = 0.9;

float sdBox(vec2 p, vec2 c, vec2 h) {
    vec2 d = abs(p - c) - h;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

void drawCursor(out vec4 fragColor, in vec2 fragCoord)
{
    fragColor = texture(iChannel0, fragCoord / iResolution.xy);

    float t = iTime - iTimeCursorChange;
    vec4 c = iCurrentCursor;
    vec4 p = iPreviousCursor;
    if (t < 0.0 || t >= max(OFF_DURATION, ON_DURATION)) return;
    if (iCursorVisible == 0 || min(c.z, c.w) <= 0.0 || min(p.z, p.w) <= 0.0) return;
    vec2 cc = c.xy + vec2(c.z, -c.w) * 0.5;
    vec2 pc = p.xy + vec2(p.z, -p.w) * 0.5;
    if (distance(cc, pc) < 0.5) return;
    vec3 col = iCurrentCursorColor.rgb;

    // new cell: only a band in the middle is visible, opening to the full height
    if (t < ON_DURATION) {
        float k = t / ON_DURATION;
        vec2 h = c.zw * 0.5;
        if (sdBox(fragCoord, cc, h) < 0.0) {
            float open = h.y * (k * k);
            float inBand = step(abs(fragCoord.y - cc.y), open + 1.0);
            vec3 bg = iBackgroundColor;
            fragColor.rgb = mix(bg, fragColor.rgb, inBand);
            fragColor.a = mix(1.0, fragColor.a, inBand);
            // bright edge on the opening band
            float edge = (1.0 - smoothstep(0.0, 1.5, abs(abs(fragCoord.y - cc.y) - open))) * (1.0 - k);
            fragColor.rgb += col * edge * STRENGTH;
        }
    }

    // old cell: collapse to a line, then the line shrinks to a dot
    if (t < OFF_DURATION) {
        float k = t / OFF_DURATION;
        vec2 h = p.zw * 0.5;
        float lineK = clamp(k * 2.0, 0.0, 1.0); // first half: height collapses
        float dotK = clamp(k * 2.0 - 1.0, 0.0, 1.0); // second half: width shrinks
        vec2 size = vec2(h.x * (1.0 - dotK * 0.9), max(h.y * (1.0 - lineK), 1.0));
        float shape = 1.0 - smoothstep(0.0, 1.5, sdBox(fragCoord, pc, size));
        float a = shape * STRENGTH * (1.0 - dotK * 0.5);
        fragColor.rgb += col * a;
        fragColor.a = max(fragColor.a, a);
    }
    fragColor.rgb = min(fragColor.rgb, 1.0);
    fragColor.a = max(fragColor.a, max(fragColor.r, max(fragColor.g, fragColor.b)));
}

// Tag marked stems after drawing the cursor so every glow tap needs only one comparison.
const int MARKER_COUNT = 5;
const vec3 MARKERS[MARKER_COUNT] = vec3[](
    vec3(178.86, 225.31, 172.27), // #a6e3a7 = green #a6e3a1: tmux session, Claude's cost and context
    vec3(206.64, 213.71, 246.93), // #cdd6fa = text #cdd6f4: tmux's active tab, fish commands
    vec3(145.85, 178.78, 238.74), // #89b4f4 = blue #89b4fa: nvim functions
    vec3(245.12, 226.81, 186.16), // #f9e2b5 = yellow #f9e2af: nvim types
    vec3(182.47, 189.70, 242.92)  // #b4bef8 = lavender #b4befe: Claude's project directory
);

// Off the line from the background to a marker, at most (in 0..1): rounding
// leaves under one step of 255; a theme color's few steps of blue, at half
// coverage, still over two.
const float MARK_OFF_LINE = 1.8 / 255.0;

// Whether a pixel is a marker's color blended with the background: on the line
// between them, at least half covered (so rounding can't hide the few steps of
// blue that tell a marker from its theme color). A letter's stems and its soft
// edges, also on thin strokes, which have no pixel of the marker's own color.
bool isMarker(vec4 P) {
    vec3 bg = iBackgroundColor;
    vec3 d = P.rgb + bg * (1.0 - P.a) - bg; // as shown, from the background
    if (dot(d, d) < 0.0025) return false; // the background: most pixels
    for (int i = 0; i < MARKER_COUNT; i++) {
        vec3 e = MARKERS[i] / 255.0 - bg;
        float a = dot(d, e) / dot(e, e);
        if (a >= 0.5 && a <= 1.02 && length(d - a * e) < MARK_OFF_LINE) return true;
    }
    return false;
}

const bool ACCENTS = true;
void mainImage(out vec4 color, in vec2 fragCoord) {
    drawCursor(color, fragCoord);
    // This preset's final image is opaque. Composite before filtering and
    // use the spare alpha channel as a tag, not as output coverage.
    color = floor(clamp(color, 0.0, 1.0) * 255.0 + 0.5) / 255.0;
    float tag = ACCENTS && isMarker(color) ? 1.0 : 254.0 / 255.0;
    color = vec4(color.rgb + iBackgroundColor * (1.0 - color.a), tag);
}
