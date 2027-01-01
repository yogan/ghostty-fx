// ghostty-fx: Color CRT
// ghostty-fx-font: Fixedsys FX; 2x 20 pt; 1x 26 pt; styles Regular, Bold; file fonts/FixedsysFX.ttf
// ghostty-fx-theme: themes/crt-color
// ghostty-fx-accent: yellow
// ghostty-fx-config: cursor-style = block
// ghostty-fx-cursor: cursor/pulse.glsl
// Power (GPU over effects off; M5 Pro, December 2026; code 37c7af56; see fx/README.md, Battery cost):
// external 0.14 W; built-in 0.66 W.
// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):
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
// A letter's width and line height, in em.
const vec2 FONT_EM = vec2(0.5, 1.0);
const float CURSOR_HEIGHT_1X = 20.0 * FONT_EM.y;
float pixelScale() {
    // by the rectangle's shape: wider than tall is an underline (the style
    // switches before the rectangle does, as on nvim's r)
    float h = iCurrentCursor.z > iCurrentCursor.w ? iCurrentCursor.z * FONT_EM.y / FONT_EM.x : iCurrentCursor.w;
    if (h < 8.0 || h > 300.0) return 2.0;
    return max(1.0, floor(h / CURSOR_HEIGHT_1X + 0.5));
}

// Color at uv through a sharper filter than the GPU's own, which smears a thin
// stroke over two pixels wherever the curvature puts it between them:
// Catmull-Rom, its 16 points in five filtered reads, as sharpLum() in
// crt-amber.glsl. Where uv is a pixel's middle, that pixel.
vec3 sharpColor(vec2 uv) {
    vec2 p = uv * iResolution.xy;
    vec2 c = floor(p - 0.5) + 0.5;
    vec2 f = p - c;
    vec2 before = f * (-0.5 + f * (1.0 - 0.5 * f));
    vec2 right = f * (0.5 + f * (2.0 - 1.5 * f));
    vec2 after = f * f * (0.5 * f - 0.5);
    vec2 mid = 1.0 - before - after;
    vec2 px = 1.0 / iResolution.xy;
    vec2 at = (c + right / mid) * px;
    vec2 a = (c - 1.0) * px;
    vec2 b = (c + 2.0) * px;
    vec4 side = vec4(before.x * mid.y, after.x * mid.y, before.y * mid.x, after.y * mid.x);
    vec3 m = texture(iChannel0, at).rgb;
    vec3 l = texture(iChannel0, vec2(a.x, at.y)).rgb;
    vec3 r = texture(iChannel0, vec2(b.x, at.y)).rgb;
    vec3 u = texture(iChannel0, vec2(at.x, a.y)).rgb;
    vec3 d = texture(iChannel0, vec2(at.x, b.y)).rgb;
    vec3 sharp = (m * mid.x * mid.y + l * side.x + r * side.y + u * side.z + d * side.w) / (mid.x * mid.y + dot(side, vec4(1.0)));
    // no darker than what is around, so no dark ring shows beside a letter
    return max(sharp, min(m, min(min(l, r), min(u, d))));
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
    vec3 color = sharpColor(uv);

    // mix the sampled color with the scanline intensity, keeping the window's
    // alpha (background-opacity)
    fragColor = vec4(mix(color, vec3(0.0), apply) * vignette(uv, VIGNETTE), src.a);
}
