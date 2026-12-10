// ghostty-fx: Color CRT
// ghostty-fx-config: cursor-style = block
// ghostty-fx-cursor: cursor/pulse.glsl
// Power (GPU over effects off; M5 Pro, December 2026; code 6e71d2bd; see fx/README.md, Battery cost):
// external 0.08 W; built-in 0.17 W.
// Power (GPU over effects off; M4 Pro, December 2026; code 6e71d2bd; see fx/README.md, Battery cost):
// external 0.07 W; built-in <0.3 W.
// Original shader collected from: https://www.shadertoy.com/view/WsVSzV
// Licensed under Shadertoy's default since the original creator didn't provide any license. (CC BY NC SA 3.0)
// Slight modifications were made to give a green-ish effect.

// This shader was modified by April Hall (arithefirst)
// Sourced from https://github.com/m-ahdal/ghostty-shaders/blob/main/retro-terminal.glsl
// Changes made:
// - Removed tint
// - Made the boundaries match ghostty's background color

float warp = 0.25; // simulate curvature of CRT monitor
float scan = 0.50; // simulate darkness between scanlines (strength 0.4 below, was 0.25)

const float VIGNETTE = 0.2; // how much darker the very edge is, following the curvature
const float VIGNETTE_WIDTH = 0.15; // fading band, as a fraction of the screen

// Darker toward the edges of the curved screen (uv is the warped position):
// full brightness inside, fading over the outer VIGNETTE_WIDTH to 1 - strength.
float vignette(vec2 uv, float strength) {
    vec2 e = min(clamp(uv, 0.0, 1.0), 1.0 - clamp(uv, 0.0, 1.0)); // distance to nearest edges
    float inside = smoothstep(0.0, VIGNETTE_WIDTH, e.x) * smoothstep(0.0, VIGNETTE_WIDTH, e.y);
    return mix(1.0 - strength, 1.0, inside);
}

// Screen pixels per point: 1 on a 1x monitor, 2 on Retina, so that sizes in
// pixels (given for 1x) look the same on both. Ghostty does not say; the
// cursor does, keeping the font's height (1.32 em; an underline's from its
// width, 0.6 em), against a reference between the sizes Ghostty's windows get
// on each display: 29 pixels on a monitor at 22 pt, 45 on Retina at 17 pt (see
// Font size per display in fx/README.md). Rounded, so a few steps larger or
// smaller change nothing; 2 while the cursor gives no size.
const float CURSOR_HEIGHT_1X = 26.4;
float pixelScale() {
    // by the rectangle's shape: wider than tall is an underline (the style
    // switches before the rectangle does, as on nvim's r)
    float h = iCurrentCursor.z > iCurrentCursor.w ? iCurrentCursor.z * 2.2 : iCurrentCursor.w;
    if (h < 8.0 || h > 300.0) return 2.0;
    return max(1.0, floor(h / CURSOR_HEIGHT_1X + 0.5));
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    // squared distance from center
    vec2 uv = fragCoord / iResolution.xy;
    vec2 dc = abs(0.5 - uv);
    dc *= dc;
    
    // warp the fragment coordinates
    uv.x -= 0.5; uv.x *= 1.0 + (dc.y * (0.3 * warp)); uv.x += 0.5;
    uv.y -= 0.5; uv.y *= 1.0 + (dc.x * (0.4 * warp)); uv.y += 0.5;

    // determine if we are drawing in a scanline
    float apply = abs(sin(uv.y * iResolution.y / pixelScale()) * 0.4 * scan);
        
    // sample the texture
    vec4 src = texture(iChannel0, uv);
    vec3 color = src.rgb;

    // mix the sampled color with the scanline intensity, keeping the window's
    // alpha (background-opacity)
    fragColor = vec4(mix(color, vec3(0.0), apply) * vignette(uv, VIGNETTE), src.a);
}
