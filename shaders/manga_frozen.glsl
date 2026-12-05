// manga_frozen: manga_slash water streak on long jumps + cursor_frozen blaze on typing.
// Based on manga_slash.glsl by Komsit37 (https://github.com/komsit37) and cursor_frozen.glsl,
// both from https://github.com/KroneCorylus/ghostty-shader-playground (see manga_frozen.LICENSE).

float getSdfRectangle(in vec2 p, in vec2 xy, in vec2 b)
{
    vec2 d = abs(p - xy) - b;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

vec2 norm(vec2 value, float isPosition) {
    return (value * 2.0 - (iResolution.xy * isPosition)) / iResolution.y;
}

float antialising(float distance) {
    return 1. - smoothstep(0., norm(vec2(2., 2.), 0.).x, distance);
}

vec2 getRectangleCenter(vec4 rectangle) {
    return vec2(rectangle.x + (rectangle.z / 2.), rectangle.y - (rectangle.w / 2.));
}

float ease(float x) {
    return 1.0 - pow(1.0 - x, 3.0); // Smooth cubic ease-out
}

// Smooth noise function for fluid motion
float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);

    return mix(mix(hash(i + vec2(0.0, 0.0)), hash(i + vec2(1.0, 0.0)), u.x),
        mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// Water breathing technique - fluid flowing lines
float waterFlow(vec2 p, vec2 start, vec2 end, float time, float seed) {
    vec2 direction = normalize(end - start);
    vec2 perpendicular = vec2(-direction.y, direction.x);
    float totalLength = distance(start, end);

    if (totalLength < 0.001) return 0.0;

    vec2 localP = p - start;
    float alongPath = dot(localP, direction);
    float acrossPath = dot(localP, perpendicular);

    // Only draw between the previous and current cursor, not across the whole window
    if (alongPath < 0.0 || alongPath > totalLength) return 0.0;

    // Normalize position along path
    float t = clamp(alongPath / totalLength, 0.0, 1.0);

    // Main water flow line with smooth undulation
    float waveOffset = sin(t * 12.0 + time * 4.0 + seed) * 0.008;
    float mainFlow = 1.0 / (abs(acrossPath - waveOffset) * 200.0 + 0.005);

    // Secondary flowing lines - like water currents
    float flowLines = 0.0;
    for (int i = 0; i < 3; i++) {
        float offset = (float(i) - 1.0) * 0.012;
        float wavePhase = sin(t * 8.0 + time * 3.0 + float(i) + seed) * 0.006;
        float lineIntensity = 0.4 / (abs(acrossPath - offset - wavePhase) * 150.0 + 0.008);

        // Vary intensity smoothly along the path
        float flowStrength = sin(t * 6.0 + float(i) * 2.0) * 0.3 + 0.7;
        flowLines += lineIntensity * flowStrength;
    }

    // fade out at both ends, so the lines don't start and stop abruptly
    float ends = smoothstep(0.0, 0.15, t) * (1.0 - smoothstep(0.85, 1.0, t));
    return (mainFlow + flowLines) * ends;
}

// Gentle water ripple effect at cursor
float waterRipple(vec2 p, vec2 center, float time, float intensity) {
    float dist = distance(p, center);
    float ripple = sin(dist * 100.0 - time * 8.0) * exp(-dist * 50.0);
    return max(0.0, ripple * intensity);
}

// Short-move (typing) blaze, ported from cursor_frozen.glsl
float seg(in vec2 p, in vec2 a, in vec2 b, inout float s, float d) {
    vec2 e = b - a;
    vec2 w = p - a;
    vec2 proj = a + e * clamp(dot(w, e) / max(dot(e, e), 1e-12), 0.0, 1.0);
    float segd = dot(p - proj, p - proj);
    d = min(d, segd);

    float c0 = step(0.0, p.y - a.y);
    float c1 = 1.0 - step(0.0, p.y - b.y);
    float c2 = 1.0 - step(0.0, e.x * w.y - e.y * w.x);
    float allCond = c0 * c1 * c2;
    float noneCond = (1.0 - c0) * (1.0 - c1) * (1.0 - c2);
    float flip = mix(1.0, -1.0, step(0.5, allCond + noneCond));
    s *= flip;
    return d;
}

float getSdfParallelogram(in vec2 p, in vec2 v0, in vec2 v1, in vec2 v2, in vec2 v3) {
    float s = 1.0;
    float d = dot(p - v0, p - v0);

    d = seg(p, v0, v3, s, d);
    d = seg(p, v1, v0, s, d);
    d = seg(p, v2, v1, s, d);
    d = seg(p, v3, v2, s, d);

    return s * sqrt(d);
}

float determineStartVertexFactor(vec2 c, vec2 p) {
    float condition1 = step(p.x, c.x) * step(c.y, p.y);
    float condition2 = step(c.x, p.x) * step(p.y, c.y);
    return 1.0 - max(condition1, condition2);
}


const vec4 BLAZE_COLOR = vec4(.502, 0.98, 1., 1.0);
const vec4 BLAZE_COLOR_ACCENT = vec4(.0, 0., 1., 1.0);
const float BLAZE_DURATION = 0.3;

const vec3 NEON_CYAN = vec3(0.0, 1.0, 1.0);
const vec3 NEON_MAGENTA = vec3(1.0, 0.1, 0.9);
const vec3 NEON_FRINGE_A = vec3(1.0, 0.15, 0.35); // red/pink fringe on one side
const vec3 NEON_FRINGE_B = vec3(0.25, 0.35, 1.0); // blue/violet fringe on the other
const float NEON_SPLIT = 0.006; // chromatic aberration offset across the trail

const vec3 WATER_BLUE = vec3(0.3, 0.7, 1.0); // Clear water blue
const vec3 WATER_WHITE = vec3(0.8, 0.9, 1.0); // Water foam white
const vec3 DEEP_BLUE = vec3(0.1, 0.4, 0.8); // Deep water blue
const vec3 CURSOR_COLOR = vec3(0.6, 0.8, 1.0); // Soft blue cursor
const float DURATION = 0.4; // Gentle fade

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    fragColor = texture(iChannel0, fragCoord.xy / iResolution.xy);
    if (iCursorVisible == 0 || min(iCurrentCursor.z, iCurrentCursor.w) <= 0.0) return;

    // Normalization for fragCoord to a space of -1 to 1;
    vec2 vu = norm(fragCoord, 1.);
    vec2 offsetFactor = vec2(-.5, 0.5);

    // Normalization for cursor position and size;
    vec4 currentCursor = vec4(norm(iCurrentCursor.xy, 1.), norm(iCurrentCursor.zw, 0.));
    vec4 previousCursor = vec4(norm(iPreviousCursor.xy, 1.), norm(iPreviousCursor.zw, 0.));

    float sdfCurrentCursor = getSdfRectangle(vu, currentCursor.xy - (currentCursor.zw * offsetFactor), currentCursor.zw * 0.5);

    float age = max(iTime - iTimeCursorChange, 0.0);
    float progress = clamp(age / DURATION, 0.0, 1.0);
    float easedProgress = ease(progress);

    vec2 centerCC = getRectangleCenter(currentCursor);
    vec2 centerCP = getRectangleCenter(previousCursor);
    float moveDistance = min(previousCursor.z, previousCursor.w) > 0.0 ? distance(centerCC, centerCP) : 0.0;

    vec4 newColor = vec4(fragColor);

    // Only show water flow effects if there was significant cursor movement
    // Size the jump in font heights, never in underline strokes. The trail
    // and blink samples still follow the rectangles Ghostty actually drew.
    float height = iCurrentCursorStyle == CURSORSTYLE_UNDERLINE ? currentCursor.z * 2.2 : currentCursor.w;
    float minJump = height * 2.0;
    if (moveDistance > minJump && progress < 1.0) {
        float seed = mod(iTimeCursorChange, 600.0); // small: big times lose float precision

        vec2 dir = normalize(centerCC - centerCP);
        vec2 perp = vec2(-dir.y, dir.x);
        float fade = 1.0 - easedProgress;

        // Chromatic aberration: sample the flow lines three times, shifted across the path
        float split = NEON_SPLIT * fade;
        float flowR = waterFlow(vu + perp * split, centerCP, centerCC, iTime, seed) * fade;
        float flowG = waterFlow(vu, centerCP, centerCC, iTime, seed) * fade;
        float flowB = waterFlow(vu - perp * split, centerCP, centerCC, iTime, seed) * fade;

        // Gentle ripple at current cursor position
        float ripple = waterRipple(vu, centerCC, iTime, 1.0 - progress);

        // Neon hue shifting between cyan and magenta along the path over time
        float along = clamp(dot(vu - centerCP, dir) / moveDistance, 0.0, 1.0);
        vec3 neon = mix(NEON_CYAN, NEON_MAGENTA, 0.5 + 0.5 * sin(along * 6.0 - iTime * 8.0));

        float iR = clamp(flowR * 0.3, 0.0, 1.0);
        float iG = clamp(flowG * 0.3, 0.0, 1.0);
        float iB = clamp(flowB * 0.3, 0.0, 1.0);
        vec3 glow = neon * iG * 0.8 + NEON_FRINGE_A * iR * 0.5 + NEON_FRINGE_B * iB * 0.5;

        // Sparkles: random twinkling pixels close to the lines
        float sparkle = step(0.97, hash(floor(vu * 300.0) + floor(mod(iTime, 600.0) * 40.0)));
        glow += vec3(1.0) * sparkle * clamp((flowG - 0.3) * 0.5, 0.0, 1.0);

        // Additive blend, alpha only where light is drawn (keeps background-opacity)
        newColor.rgb = min(newColor.rgb + glow, 1.0);
        newColor.a = max(newColor.a, max(newColor.r, max(newColor.g, newColor.b)));

        // Subtle ripple effect
        float rippleIntensity = clamp(ripple * 0.2, 0.0, 1.0);
        newColor = mix(newColor, vec4(WATER_BLUE, 1.0), rippleIntensity);
    } else if (age < BLAZE_DURATION && moveDistance > 0.001 && moveDistance <= minJump && sdfCurrentCursor > 0.0) {
        // Short move (typing): icy blaze, same as cursor_frozen.glsl
        float vertexFactor = determineStartVertexFactor(currentCursor.xy, previousCursor.xy);
        float invertedVertexFactor = 1.0 - vertexFactor;
        vec2 v0 = vec2(currentCursor.x + currentCursor.z * vertexFactor, currentCursor.y - currentCursor.w);
        vec2 v1 = vec2(currentCursor.x + currentCursor.z * invertedVertexFactor, currentCursor.y);
        vec2 v2 = vec2(previousCursor.x + previousCursor.z * invertedVertexFactor, previousCursor.y);
        vec2 v3 = vec2(previousCursor.x + previousCursor.z * vertexFactor, previousCursor.y - previousCursor.w);
        float sdfTrail = getSdfParallelogram(vu, v0, v1, v2, v3);

        float blazeProgress = age / BLAZE_DURATION;
        float blazeEased = pow(1.0 - blazeProgress, 3.0);

        float mod = .007;
        float trailEdge = max(sdfTrail + mod, 1e-6);
        vec4 trail = mix(BLAZE_COLOR_ACCENT, newColor, 1. - smoothstep(0., trailEdge, 0.007));
        trail = mix(BLAZE_COLOR, trail, 1. - smoothstep(0., trailEdge, 0.006));
        trail = mix(trail, BLAZE_COLOR, step(sdfTrail + mod, 0.));
        trail = mix(BLAZE_COLOR_ACCENT, trail, 1. - smoothstep(0., sdfCurrentCursor + .002, 0.004));
        trail = mix(BLAZE_COLOR, trail, 1. - smoothstep(0., sdfCurrentCursor + .002, 0.004));
        newColor = mix(trail, newColor, 1. - smoothstep(0., sdfCurrentCursor, blazeEased * moveDistance));
    }

    // Gentle blue glow, only outside the cursor; Ghostty draws the cursor itself, so the glyph under it stays readable.
    // It follows how lit the cursor cell actually is, so it blinks along with
    // apps that blink their own cursor (OpenCode) instead of glowing around a dark cell.
    // Inside there is no glow; beyond this distance even fully lit glow adds
    // less than half an 8-bit step. Keep any trail already drawn there.
    if (sdfCurrentCursor < 0.0 || sdfCurrentCursor > log(102.0) / 40.0) {
        fragColor = newColor;
        return;
    }
    vec4 cp = iCurrentCursor;
    vec2 cellCenter = cp.xy + vec2(cp.z, -cp.w) * 0.5;
    float litRange = max(distance(iCursorColor, iBackgroundColor), 0.2);
    float lit = 0.0;
    for (int i = 0; i < 4; i++) {
        vec2 o = vec2(i % 2 == 0 ? -0.3 : 0.3, i < 2 ? -0.3 : 0.3) * cp.zw;
        vec4 smp = texture(iChannel0, (cellCenter + o) / iResolution.xy);
        lit = max(lit, distance(smp.rgb + iBackgroundColor * (1.0 - smp.a), iBackgroundColor) / litRange);
    }
    lit = smoothstep(0.3, 0.8, lit);
    float cursorGlow = exp(-max(sdfCurrentCursor, 0.0) * 40.0) * 0.2 * step(0.0, sdfCurrentCursor) * lit;
    newColor = mix(newColor, vec4(WATER_BLUE, 1.0), cursorGlow);

    fragColor = newColor;
}
