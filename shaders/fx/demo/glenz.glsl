// Demo Glenz: a part of Demo, built into demo.glsl by tools/demo-combine.py.
// It still runs alone (PART in demo.glsl is the way to hold one part).
// Marked text: what the apps mark glows or stands out (see "Marked text"
// below); ACCENTS false leaves it out, as when running light.
// Glenz vectors (own shader), after the glass objects of early-90s demos.
// A cut-glass solid tumbles over a starfield, stretching as it turns and
// melting from shape to shape: cube, truncated octahedron, octahedron,
// tetrahedron, dodecahedron. A light up left catches its faces; the glow
// behind it and the stars answer the flashes. Its 60 s showing passes through
// four glass themes (rose, sapphire, emerald, fire); marked text, glass
// too, takes each theme's light.

const int PART = 3; // this part alone (demo.glsl holds all five, PART 0, or one)
const float SHOW = 60.0; // a show, here the glenz's alone (demo.glsl: all five parts')
const float TUNNEL_SCENE = 0.0; // demo.glsl: the tunnel's showing, before the plasma's
const float PLASMA_SCENE = 0.0; // demo.glsl: the plasma's showing, before this one
const float LOOP = 600.0; // the wrapped clock: every rate below runs a whole number of times in it
const float TAU = 6.2831853;

// ---------- The scene ----------
const bool GLENZ_FACETS = true; // cut-glass facets inside the wire edges
const bool GLENZ_STARS = true; // a layered starfield
const float GLENZ_SIZE = 0.21; // the cube's half edge, at the camera's distance (screen heights); the others about as large
const float GLENZ_THROUGH = 0.12; // how much of the stars shows through the glass
const float GLENZ_FLASH = 0.75; // a face catching the light: how bright it flashes, past the frame's cap
const float GLENZ_FLASH_SHARP = 70.0; // and how briefly (higher: shorter and rarer)
const float GLENZ_SWEEP = 0.7; // the band of light sweeping across, past the cap too
const float GLENZ_SWEEP_EVERY = 10.0; // seconds from one sweep to the next (600 a whole number of them)
const float GLENZ_SWEEP_TIME = 1.0; // seconds a sweep takes to cross
const float GLENZ_WARP = 0.6; // how far the stars jump ahead while a shape melts into the next (5 times it a whole number)
const float GLENZ_STREAK = 0.12; // and how long they streak meanwhile, against their distance from the middle
const float GLENZ_WARP_TIME = 1.2; // seconds the jump takes
const float GLENZ_WARP_AT = 0.3; // where in the melt it is fastest (0 its start, 1 its end)
const float GLENZ_ECHO = 1.0; // how much the glow behind the solid and the stars answer its light
const vec3 GLENZ_LIGHT = vec3(-0.45, 0.55, -0.70); // toward the light, from up left behind the viewer (unit)

const float GLENZ_SCENE = 60.0; // seconds of the glenz's showing in Demo, and its loop alone

// Seconds into the showing (from before its start during the wipe into it).
float glenzClock() {
    float seq = PART == 0 ? mod(iTime, SHOW) - TUNNEL_SCENE - PLASMA_SCENE : mod(iTime, GLENZ_SCENE);
    return clamp(seq, 0.0, GLENZ_SCENE - 0.001);
}

// n keys sharing the showing equally: the one on screen (a), the next (b)
// and how far the blend into it is (f), over its last `blend` seconds; in
// the show the last holds to the wipe, alone it blends back into the first.
void glenzStep(int n, float blend, out int a, out int b, out float f) {
    float share = GLENZ_SCENE / float(n);
    float at = glenzClock() / share;
    a = int(at);
    b = (a + 1) % n;
    f = smoothstep(1.0 - blend / share, 1.0, fract(at));
    if (PART == 0 && b == 0) f = 0.0;
}

// Themes, each 8 colors: the glass's two tones, its edges' light, the
// bevels', the glint's, the sky's halo and depth, the stars' two.
const int GLENZ_THEME_COUNT = 4;
const float GLENZ_THEME_BLEND = 3.0;
const vec3 GLENZ_THEMES[32] = vec3[](
    // 1 rose: rose and violet, pale gold light
    vec3(0.86, 0.22, 0.51), vec3(0.40, 0.34, 0.95), vec3(1.0, 0.86, 0.70), vec3(0.49, 0.31, 0.53),
    vec3(0.85, 0.63, 0.38), vec3(0.115, 0.049, 0.16), vec3(0.019, 0.011, 0.056),
    vec3(0.43, 0.39, 0.86),
    // 2 sapphire: deep blue and aqua, ice light
    vec3(0.14, 0.36, 0.95), vec3(0.22, 0.78, 0.80), vec3(0.84, 0.95, 1.0), vec3(0.24, 0.42, 0.62),
    vec3(0.66, 0.84, 1.0), vec3(0.030, 0.070, 0.165), vec3(0.006, 0.014, 0.052),
    vec3(0.42, 0.62, 0.98),
    // 3 emerald: green and lime, pale gold light
    vec3(0.08, 0.80, 0.34), vec3(0.50, 0.82, 0.10), vec3(0.96, 0.94, 0.64), vec3(0.22, 0.48, 0.34),
    vec3(0.86, 0.82, 0.42), vec3(0.030, 0.105, 0.075), vec3(0.005, 0.028, 0.024),
    vec3(0.42, 0.86, 0.66),
    // 4 fire: orange and crimson, gold light
    vec3(0.92, 0.36, 0.08), vec3(0.78, 0.08, 0.26), vec3(1.0, 0.88, 0.56), vec3(0.56, 0.24, 0.20),
    vec3(1.0, 0.70, 0.32), vec3(0.150, 0.048, 0.030), vec3(0.042, 0.010, 0.014),
    vec3(0.98, 0.56, 0.38)
);
const vec3 GLENZ_STAR_WARM = vec3(0.92, 0.80, 0.70); // every theme's other star color

vec3 glenzKey(int k, int a, int b, float f) {
    return mix(GLENZ_THEMES[a * 8 + k], GLENZ_THEMES[b * 8 + k], f);
}

// The solid is where all of 13 slabs hold: 3 for the cube's faces, 4 for
// the octahedron's (one side of each is the tetrahedron's), 6 for the
// dodecahedron's (unit normals).
const int GLENZ_PLANES = 13;
const vec3 GLENZ_NORMALS[GLENZ_PLANES] = vec3[](
    vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0),
    vec3(0.57735, 0.57735, 0.57735), vec3(0.57735, -0.57735, -0.57735),
    vec3(-0.57735, 0.57735, -0.57735), vec3(-0.57735, -0.57735, 0.57735),
    vec3(0.0, 0.52573, 0.85065), vec3(0.0, -0.52573, 0.85065), vec3(0.52573, 0.85065, 0.0),
    vec3(-0.52573, 0.85065, 0.0), vec3(0.85065, 0.0, 0.52573), vec3(0.85065, 0.0, -0.52573)
);
// The shapes, each how far each family cuts in, as 1 / its planes' distance
// (the cube's half edge 1; 0 cuts nothing): the cube's, the octahedron's
// two sides, the dodecahedron's. A morph slides planes in and out, through
// the truncated shapes between; neighbors share planes where they can, so
// no shape between has more than 18 faces.
const int GLENZ_SHAPE_COUNT = 5;
const float GLENZ_MORPH = 4.0; // seconds a shape takes to melt into the next
const vec4 GLENZ_SHAPES[GLENZ_SHAPE_COUNT] = vec4[](
    vec4(1.0, 0.0, 0.0, 0.0), // cube, 6 faces
    vec4(0.70, 0.81, 0.81, 0.0), // truncated octahedron, 14
    vec4(0.0, 0.88, 0.88, 0.0), // octahedron, 8
    vec4(0.0, 1.45, 0.0, 0.0), // tetrahedron, 4
    vec4(0.0, 0.0, 0.0, 0.79) // dodecahedron, 12
);

// Light past the frame's cap, for the glare (defined in the demo's frame).
void demoAddGlare(vec3 light);

// "Hash without sine" (Dave Hoskins), as in cursor/glyphs.glsl.
float glenzHash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

// Stars flying out from the middle: three layers, each zooming in and
// fading in from far, out near; a star grows only from a pixel to a few.
// While a shape melts into the next they jump ahead (travel, in layers'
// depth) and streak back toward the middle (warp 0..1), in the glint's light.
vec3 glenzStars(vec2 p, float T, float pixel, vec3 tint, float travel, float warp, vec3 glint) {
    vec3 col = vec3(0.0);
    vec2 out_ = p / max(length(p), 1e-4);
    float streak = GLENZ_STREAK * warp * length(p);
    for (int k = 0; k < 3; k++) {
        float z = fract(float(k) / 3.0 + T * 0.10 + travel);
        float zoom = mix(23.0, 5.0, z);
        vec2 q = p * zoom + float(k) * 17.0;
        vec2 c = floor(q);
        float h = glenzHash(c + float(k) * 31.0);
        if (h < 0.69) continue; // a cell without a star (a branch: groups of pixels skip the rest)
        vec2 at = c + 0.5 + 0.54 * (vec2(h, fract(h * 13.7)) - 0.5);
        vec2 d = (q - at) / zoom;
        d -= out_ * clamp(dot(d, out_), -streak * z, 0.0);
        float size = mix(0.0015, 0.006, z * z) * mix(0.7, 1.4, h);
        float r = length(d);
        if (r >= size + 0.65 * pixel) continue; // outside the star
        float dotLight = 1.0 - smoothstep(max(0.0, size - 0.65 * pixel), size + 0.65 * pixel, r);
        float fade = smoothstep(0.0, 0.3, z) * (1.0 - smoothstep(0.85, 1.0, z));
        col += mix(mix(tint, GLENZ_STAR_WARM, h), glint, 0.35 * warp) * dotLight * fade;
    }
    col *= 1.0 + 0.3 * warp;
    return col * 0.47;
}

// A face's glass, from how far the point is inside the nearest other face's
// plane (e1, the edge it is near: plane j) and the next nearest (e2): its
// edges brighter, and cut along the lines where two edges are equally near
// (the diagonals, on a square) into facets lighter and darker by turns, a
// bevel on each cut; a glint sweeps over it.
vec3 glenzGlass(vec3 c, vec3 light, vec3 bevelColor, vec3 glintColor,
                float e1, float e2, int j, vec3 p, float sheen, float cuts) {
    float edge = 1.0 - smoothstep(0.008, 0.05, e1);
    vec3 color = c * 0.10 + mix(c, light, 0.67) * edge * 0.9;
    if (GLENZ_FACETS && cuts > 0.0) {
        float facet = mix(0.5, float((j / 2) % 2), smoothstep(0.0, 0.06, e2 - e1));
        float bevel = (1.0 - smoothstep(0.004, 0.030, e2 - e1)) * 0.6;
        float glint = 1.0 - smoothstep(0.04, 0.29, abs(dot(p, vec3(0.66, 1.0, 0.35)) - sheen));
        color += (c * (0.03 + 0.24 * facet) + bevelColor * bevel) * cuts;
        color += glintColor * glint * 0.19;
    }
    return color;
}

mat3 glenzTurn(float a, float b, float c) {
    float ca = cos(a), sa = sin(a), cb = cos(b), sb = sin(b), cc = cos(c), sc = sin(c);
    mat3 x = mat3(1.0, 0.0, 0.0, 0.0, ca, sa, 0.0, -sa, ca);
    mat3 y = mat3(cb, 0.0, -sb, 0.0, 1.0, 0.0, sb, 0.0, cb);
    mat3 z = mat3(cc, sc, 0.0, -sc, cc, 0.0, 0.0, 0.0, 1.0);
    return x * y * z;
}

// A plane's distances out along its normal and back (the octahedron's
// differ while it is the tetrahedron), from the families' cuts.
vec2 glenzReach(int k, vec4 cut) {
    vec2 c = k < 3 ? cut.xx : (k < 7 ? cut.yz : cut.ww);
    return 1.0 / max(c, vec2(0.001));
}

// How far p is inside each face's plane but `face`'s own: the nearest (x),
// the next (y), and the nearest's face (z).
vec3 glenzEdges(vec3 p, int face, vec4 cut) {
    float e1 = 1e5, e2 = 1e5;
    int j = 0;
    for (int k = 0; k < GLENZ_PLANES; k++) {
        vec2 reach = glenzReach(k, cut);
        float n = dot(GLENZ_NORMALS[k], p);
        vec2 slack = vec2(reach.x - n, reach.y + n);
        for (int s = 0; s < 2; s++) {
            float e = slack[s];
            if (2 * k + s == face) continue;
            if (e < e1) {
                e2 = e1;
                e1 = e;
                j = 2 * k + s;
            } else {
                e2 = min(e2, e);
            }
        }
    }
    return vec3(e1, e2, float(j));
}

// How much of the light the solid's faces catch now, about (0..1): each
// face toward its mirror image, as seen from straight ahead, the solid's
// stretch left out. The glow behind it and the stars answer it.
float glenzCaught(mat3 R, vec4 cut) {
    vec3 h = R * normalize(GLENZ_LIGHT - vec3(0.0, 0.0, 1.0));
    vec4 on = smoothstep(0.0, 0.3, cut);
    float sum = 0.0;
    for (int k = 0; k < GLENZ_PLANES; k++) {
        float d = dot(GLENZ_NORMALS[k], h);
        float w = k < 3 ? on.x : (k < 7 ? (d > 0.0 ? on.y : on.z) : on.w);
        sum += w * pow(abs(d), 4.0 * GLENZ_FLASH_SHARP);
    }
    return min(sum, 1.0);
}

// The glenz solid over the sky and the stars behind it, at q (screen
// heights from its middle): its front and back faces where a ray through q
// crosses it. The glass lets the sky's glow through and little of the stars.
vec3 glenzSolid(vec2 q, vec3 sky, vec3 stars, float ph, float pixel, vec4 cut, mat3 R, vec3 shape,
                float band, int ta, int tb, float tf) {
    if (dot(q, q) > 0.6 * 0.6) return sky + stars;
    vec3 eye = normalize(vec3(q, 1.6));
    vec3 ro = (R * vec3(0.0, 0.0, -3.0)) / shape, rd = (R * eye) / shape;
    float tin = -1e9, tout = 1e9;
    int fin = 0, fout = 0;
    for (int k = 0; k < GLENZ_PLANES; k++) {
        vec2 reach = glenzReach(k, cut);
        vec3 n = GLENZ_NORMALS[k];
        float dn = dot(n, rd), on = dot(n, ro);
        bool up = dn > 0.0;
        dn = up ? max(dn, 1e-6) : min(dn, -1e-6);
        float tOut = (reach.x - on) / dn, tBack = (-reach.y - on) / dn;
        float te = up ? tBack : tOut, tx = up ? tOut : tBack;
        if (te > tin) {
            tin = te;
            fin = 2 * k + (up ? 1 : 0);
        }
        if (tx < tout) {
            tout = tx;
            fout = 2 * k + (up ? 0 : 1);
        }
    }
    if (tout <= max(tin, 0.0)) return sky + stars;
    vec3 a = ro + rd * tin, b = ro + rd * tout;
    vec3 ea = glenzEdges(a, fin, cut), eb = glenzEdges(b, fout, cut);
    // lit as they face the viewer: the face's normal against the ray
    vec3 view = normalize(rd);
    float la = abs(dot(GLENZ_NORMALS[fin / 2], view));
    float lb = abs(dot(GLENZ_NORMALS[fout / 2], view));
    vec3 warm = glenzKey(0, ta, tb, tf), cold = glenzKey(1, ta, tb, tf);
    vec3 light = glenzKey(2, ta, tb, tf), bevel = glenzKey(3, ta, tb, tf), glint = glenzKey(4, ta, tb, tf);
    float sheen = 1.6 * sin(ph * 79.0);
    vec3 ca = mix(warm, cold, fract(float(fin) * 0.618)), cb = mix(warm, cold, fract(float(fout) * 0.618));
    // the back faces only their edges (cuts on both layers make a mesh)
    vec3 back = glenzGlass(cb, light, bevel, glint, eb.x, eb.y, int(eb.z), b, -sheen, 0.0)
        * mix(vec3(0.55), cold, 0.3) * (0.3 + 0.7 * lb) * 0.6;
    vec3 front = glenzGlass(ca, light, bevel, glint, ea.x, ea.y, int(ea.z), a, sheen, 1.0) * (0.3 + 0.7 * la);
    // Glare: a face flashes as its turn brings the light's mirror image
    // into view (its normal back in screen space), and now and then a narrow
    // band of light sweeps across the whole solid.
    vec3 normal = normalize(transpose(R) * ((fin % 2 == 0 ? 1.0 : -1.0) * GLENZ_NORMALS[fin / 2] / shape));
    float flash = pow(max(dot(reflect(eye, normal), GLENZ_LIGHT), 0.0), GLENZ_FLASH_SHARP);
    // the cut stays in the light: edges stay dark lines, facets light by turns
    float rim = 1.0 - smoothstep(0.008, 0.05, ea.x);
    float facet = mix(0.5, float((int(ea.z) / 2) % 2), smoothstep(0.0, 0.06, ea.y - ea.x));
    flash *= (1.0 - 0.85 * rim) * (0.45 + 0.55 * facet);
    // its color within the cap, its white-hot light past it
    float glare = GLENZ_FLASH * flash + GLENZ_SWEEP * band * (1.0 - 0.5 * rim);
    front += mix(glint, light, 0.3) * 0.35 * glare;
    float coverage = smoothstep(0.0, 5.0 * pixel, tout - tin);
    vec3 through = sky * mix(vec3(0.6), 0.5 * (warm + cold), 0.5) + stars * GLENZ_THROUGH;
    demoAddGlare(mix(glint, vec3(1.0), 0.6) * glare * coverage);
    return mix(sky + stars, through + back * 0.46 + front * 0.66, coverage);
}

vec3 sceneGlenz(vec2 cp, vec2 res, float T, float chunk) {
    float aspect = res.x / res.y;
    vec2 p = (cp - 0.5 * res) / res.y;
    p.y = -p.y; // up is up
    float ph = TAU * T / LOOP;
    int ta, tb;
    float tf;
    glenzStep(GLENZ_THEME_COUNT, GLENZ_THEME_BLEND, ta, tb, tf);
    // the solid: where it is, its shape, turn and stretch (its own space:
    // the cube's half edge 1, GLENZ_SIZE on screen)
    vec2 at = vec2(aspect * (0.15 + 0.12 * sin(ph * 22.0)), 0.01 + 0.09 * sin(ph * 42.0));
    vec2 q = p - at;
    int sa, sb;
    float sf;
    glenzStep(GLENZ_SHAPE_COUNT, GLENZ_MORPH, sa, sb, sf);
    vec4 cut = mix(GLENZ_SHAPES[sa], GLENZ_SHAPES[sb], smoothstep(0.0, 1.0, sf));
    // the stars' warp jump early in each melt: ahead by GLENZ_WARP, fastest
    // (and streaking most) at GLENZ_WARP_AT
    float jump = clamp((sf - GLENZ_WARP_AT) * GLENZ_MORPH / GLENZ_WARP_TIME + 0.5, 0.0, 1.0);
    float travel = GLENZ_WARP * (float(sa) + smoothstep(0.0, 1.0, jump));
    float warp = sin(3.14159 * jump);
    warp *= warp;
    mat3 R = glenzTurn(ph * 53.0, ph * 37.0, ph * 29.0);
    vec3 shape = mix(vec3(1.0), vec3(1.18, 0.67, 1.0), 0.5 + 0.5 * sin(ph * 32.0)) * (GLENZ_SIZE * 3.0 / 1.6);
    // The light: the sweep's band across the solid (narrow, with a thin
    // second line), its wide wake through the space around it, and how much
    // the faces catch now.
    float u = fract(T / GLENZ_SWEEP_EVERY) * GLENZ_SWEEP_EVERY / GLENZ_SWEEP_TIME;
    float sweep = dot(q, vec2(0.83, 0.55)) - mix(-0.75, 0.75, u);
    float band = exp(-sweep * sweep / (0.035 * 0.035)) + 0.35 * exp(-(sweep + 0.07) * (sweep + 0.07) / (0.015 * 0.015));
    float wake = exp(-sweep * sweep / (0.16 * 0.16)) * smoothstep(0.0, 0.25, u) * (1.0 - smoothstep(0.75, 1.0, u))
        * exp(-dot(q, q) * 2.5);
    float caught = glenzCaught(R, cut);
    // the glow behind it follows it and brightens, toward the glint, as it
    // catches the light; the stars light up in the sweep's wake
    vec3 glint = glenzKey(4, ta, tb, tf);
    vec2 h = p - mix(vec2(0.19 * aspect, 0.01), at, 0.7);
    float halo = exp(-dot(h, h) * 9.0);
    float lit = GLENZ_ECHO * (0.9 * caught + 0.6 * wake);
    vec3 sky = glenzKey(6, ta, tb, tf) + mix(glenzKey(5, ta, tb, tf), glint * 0.30, 0.5 * lit) * halo * (1.0 + lit)
        + glint * 0.05 * GLENZ_ECHO * wake;
    vec3 stars = GLENZ_STARS ? glenzStars(p - vec2(0.04, -0.02), T, chunk / res.y, glenzKey(7, ta, tb, tf), travel, warp, glint) : vec3(0.0);
    stars *= 1.0 + GLENZ_ECHO * (0.5 * caught + 2.5 * wake);
    return glenzSolid(q, sky, stars, ph, chunk / res.y, cut, R, shape, band, ta, tb, tf);
}

// ---------- The demo's frame ----------
// Text the apps mark (tmux, fish, nvim, Claude's statusline) comes in a
// color of its own (themes/demo), nvim's functions in their scheme's, moved a few
// steps in blue, which looks the same: see "Marked text" in fx/README.md. tools/shader.py check keeps MARKERS in step
// with the hex in their comments. ACCENTS false leaves all of it out.
// Match the color line from the background to a marker, then use adjacent
// stems to recover the coverage at softer edges.
const bool ACCENTS = true;
const int MARKER_COUNT = 2;
const vec3 MARKERS[MARKER_COUNT] = vec3[](
    vec3(240.63, 191.45, 84.24), // #fabd38 = yellow #fabd2f: marked in the theme
    vec3(184.54, 186.90, 74.83)  // #b8bb2f = green #b8bb26: functions in nvim
);
// One pixel of the opaque screen from bobs. Alpha holds the line mask.
vec4 markTexel(vec2 p) {
    ivec2 size = ivec2(iResolution.xy) - 1;
    return texelFetch(iChannel0, clamp(ivec2(floor(p)), ivec2(0), size), 0);
}

// Off the line from the background to a marker, at most (in 0..1): rounding
// leaves under one step of 255; a theme color's few steps of blue, at half
// coverage, still over two.
const float MARK_OFF_LINE = 1.8 / 255.0;

// The theme colors the markers imitate, in the same order (as in cursor/power.glsl).
const vec3 MIMICS[MARKER_COUNT] = vec3[](
    vec3(240.63, 191.45, 79.43), // #fabd2f yellow
    vec3(184.54, 186.90, 70.32)  // #b8bb26 green
);

// How far q lies off the line to t.
float offLine(vec3 q, vec3 t) {
    return length(q - clamp(dot(q, t) / max(dot(t, t), 1e-6), 0.0, 1.02) * t);
}

// Whether a pixel shown as p, on marker i's line from the background, is
// really the theme color it imitates over a panel: blue dimmed or thinned by a
// soft edge over surface 0 (Claude's statusline) lands on the line of the
// marked blue over the glass. The panel tells: the darkest of four pixels
// along the row, spread so that one of them misses every stroke. Only
// pixels already on a marker's line get here, so the reads cost next to nothing.
bool isMimic(vec3 p, int i, vec2 at) {
    vec3 panel = p;
    for (int k = 0; k < 4; k++) {
        float side = k % 2 == 0 ? 1.0 : -1.0;
        vec3 c = markTexel(at + side * vec2(k < 2 ? 5.0 : 10.0, 1.0)).rgb;
        if (dot(c, vec3(1.0)) < dot(panel, vec3(1.0))) panel = c;
    }
    vec3 q = p - panel;
    return offLine(q, MIMICS[i] / 255.0 - panel) < offLine(q, MARKERS[i] / 255.0 - panel);
}

// Whether a pixel is a marker's color blended with the background: on the line
// between them, at least half covered (so rounding can't hide the few steps of
// blue that tell a marker from its theme color). A letter's stems and its soft
// edges, also on thin strokes, which have no pixel of the marker's own color.
float markerCoverage(vec4 P, vec2 at) {
    vec3 bg = iBackgroundColor;
    vec3 d = P.rgb - bg;
    if (dot(d, d) < 0.0025) return 0.0;
    for (int i = 0; i < MARKER_COUNT; i++) {
        vec3 e = MARKERS[i] / 255.0 - bg;
        float a = dot(d, e) / max(dot(e, e), 1e-5);
        if (a >= 0.5 && a <= 1.02 && length(d - a * e) < MARK_OFF_LINE) return isMimic(P.rgb, i, at) ? 0.0 : min(a, 1.0);
    }
    return 0.0;
}

// ---------- end of marked text ----------

// Screen pixels per point: 1 on a 1x monitor, 2 on Retina, so that sizes in
// pixels (given for 1x) look the same on both. Ghostty does not say; the
// cursor does, keeping the font's height (1.32 em; an underline's from its
// width, 0.6 em), against a reference between the sizes Ghostty's windows get
// on each display: 29 pixels on a monitor at 22 pt, 45 on Retina at 17 pt (see
// Font size per display in fx/README.md). Rounded, so a few steps larger or
// smaller change nothing; 2 while the cursor gives no size.
const vec2 FONT_EM = vec2(0.6364, 1.273); // a letter's width and line height, in em
const float CURSOR_HEIGHT_1X = 17.5 * FONT_EM.y;
float pixelScale() {
    // by the rectangle's shape: wider than tall is an underline (the style
    // switches before the rectangle does, as on nvim's r)
    float h = iCurrentCursor.z > iCurrentCursor.w ? iCurrentCursor.z * FONT_EM.y / FONT_EM.x : iCurrentCursor.w;
    if (h < 8.0 || h > 300.0) return 2.0;
    return max(1.0, floor(h / CURSOR_HEIGHT_1X + 0.5));
}

// ---------- The demo's frame (the same in every Demo preset) ----------
const float DEMO_PIXEL = 2.0; // a chunky pixel, in pixels of a 1x screen
const float SCANLINE = 0.12; // a faint dark line under each chunky pixel
const float CELL_HEIGHT = 1.05; // adjust-cell-height in demo.glsl's header

float lum(vec3 c) {
    return dot(c, vec3(0.229, 0.692, 0.079));
}

bool darkTheme() {
    return lum(iBackgroundColor) < 0.5;
}

// Ink on either theme, in screen color units. Darker app panels on dark
// themes can still carry a quiet version of the scene.
float inkOf(vec3 c) {
    vec3 bg = iBackgroundColor;
    vec3 diff = darkTheme() ? c - bg : bg - c;
    return max(0.0, max(diff.r, max(diff.g, diff.b)));
}

// Where a pixel is in a row's letters: 0 at the top of capitals, 1 at the
// baseline, roughly. Used only for the colors of marked letters.
float letterHeight(vec2 fragCoord) {
    bool under = iCurrentCursor.z > iCurrentCursor.w; // by shape, not style
    float h = under ? iCurrentCursor.z * FONT_EM.y / FONT_EM.x : iCurrentCursor.w;
    if (h < 8.0 || h > 300.0) h = 40.0;
    float row = floor(h * CELL_HEIGHT + 0.5);
    float bottom = under ? iCurrentCursor.y : iCurrentCursor.y - 0.5 * (h - row);
    return clamp((fract((fragCoord.y - bottom) / row) - 0.24) / 0.52, 0.0, 1.0);
}

// Marked coverage at q: 1 on a marker's own color; on text beside one, how
// far the pixel is from the background against the marker; else 0.
const vec2 BESIDE[4] = vec2[](vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0));
float markCover(vec2 q, vec4 P, float ink) {
    if (ink < 0.054) return 0.0;
    float own = markerCoverage(P, q);
    if (own > 0.0) return own;
    // Full strokes that aren't markers stay their native color, even when
    // they touch a marked glyph. The neighbour pass is for the blends only.
    if (ink > 0.59) return 0.0;
    for (int i = 0; i < 4; i++) {
        vec4 n = markTexel(q + BESIDE[i]);
        float k = markerCoverage(n, q + BESIDE[i]);
        if (k > 0.0) return min(k * ink / max(inkOf(n.rgb), 0.1), 1.0);
    }
    return 0.0;
}

// Finish the cursor pass's blur vertically. The horizontal spread fills the
// spacing between letters; the soft falloff leaves the scene to show between lines.
float linePlate(vec2 p, float ps) {
    vec2 uv = p / iResolution.xy;
    vec2 dy = vec2(0.0, 1.7 * ps / iResolution.y);
    float sum = 0.0;
    for (int i = -4; i <= 4; i++) {
        sum += texture(iChannel0, uv + float(i) * dy).a * (1.0 - abs(float(i)) / 5.0);
    }
    return sum / 5.0;
}

// Light a scene adds past the cap below, for a highlight that must outshine
// the rest of it (the glenz's glare); calmed under text as the scene is.
// No other part adds any.
vec3 demoGlare = vec3(0.0);
void demoAddGlare(vec3 light) {
    demoGlare += light;
}

// Cap the scene's luma and peaks. All background pixels in a line share the
// same smooth envelope; the ink itself never enters the local shading math.
vec3 demoFrame(vec2 p, float ps, vec3 fx, vec3 col, float ink) {
    vec3 base = vec3(0.023, 0.025, 0.038);
    float peak = max(fx.r, max(fx.g, fx.b));
    fx *= min(1.0, min(0.48 / max(peak, 0.001), 0.30 / max(lum(fx), 0.001)));
    float preserve = smoothstep(0.024, 0.22, ink);
    if (preserve >= 1.0) return col;
    float density = peak > 0.022 ? linePlate(p, ps) : 0.0;
    float calm = 1.0 / (1.0 + 22.0 * density + 70.0 * density * density);
    vec3 panel = clamp((col - iBackgroundColor) * 0.24, -0.017, 0.022);
    vec3 back = darkTheme() ? mix(vec3(0.044, 0.047, 0.065), base + fx, calm) + panel + demoGlare * calm
                            : col * (0.98 - 0.13 * calm) + fx * (0.16 * calm);
    return mix(back, col, preserve);
}

// The cursor pass already drew the copper and the letter under a block.
// That dark letter must not be mistaken for a hole in the background.
bool inDemoCursor(vec2 p) {
    vec4 c = iCurrentCursor;
    return iCursorVisible != 0 && all(greaterThanEqual(p, c.xy - vec2(0.0, c.w)))
        && all(lessThan(p, c.xy + vec2(c.z, 0.0)));
}

// ---------- This part's marked text ----------
// Marked text is glass in the theme's light: its top color at the top of
// its letters to its bottom one at the baseline, a white glint sweeping
// along the line.
const vec3 GLENZ_MARKS[8] = vec3[](
    vec3(1.0, 0.69, 0.83), vec3(0.76, 0.75, 1.0), // rose: rose, lilac
    vec3(0.70, 0.98, 0.96), vec3(0.64, 0.76, 1.0), // sapphire: aqua, ice blue
    vec3(0.72, 1.0, 0.80), vec3(0.94, 0.98, 0.66), // emerald: mint, pale gold
    vec3(1.0, 0.82, 0.52), vec3(1.0, 0.62, 0.66) // fire: gold, coral
);

vec3 markColor(vec2 fragCoord, float T) {
    int a, b;
    float f;
    glenzStep(GLENZ_THEME_COUNT, GLENZ_THEME_BLEND, a, b, f);
    float s = letterHeight(fragCoord);
    vec3 c = mix(mix(GLENZ_MARKS[a * 2], GLENZ_MARKS[b * 2], f), mix(GLENZ_MARKS[a * 2 + 1], GLENZ_MARKS[b * 2 + 1], f), s);
    float glint = smoothstep(0.94, 1.0, 0.5 + 0.5 * sin(fragCoord.x / iResolution.x * 17.0 - s * 1.5 - TAU * 172.0 * T / LOOP));
    return mix(c, vec3(1.0), glint * 0.85);
}

// ---------- Standalone entry point ----------
void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    vec2 res = iResolution.xy;
    float ps = pixelScale();
    float T = mod(iTime, LOOP);
    vec4 src = markTexel(fragCoord);
    vec3 col = src.rgb;
    if (inDemoCursor(fragCoord)) {
        fragColor = vec4(col, 1.0);
        return;
    }
    float ink = inkOf(col);
    float chunk = DEMO_PIXEL * ps;
    vec2 cell = floor(fragCoord / chunk);
    vec3 fx = sceneGlenz((cell + 0.5) * chunk, res, T, chunk);
    fx *= 1.0 - SCANLINE * smoothstep(chunk - 1.5 * ps, chunk - 0.5 * ps, fragCoord.y - cell.y * chunk);
    vec3 outc = demoFrame(fragCoord, ps, fx, col, ink);
    if (ACCENTS) {
        float k = markCover(fragCoord, src, ink);
        if (k > 0.0) {
            vec3 mark = markColor(fragCoord, T);
            outc = mix(outc, darkTheme() ? mark : mark * 0.30, k);
        }
    }
    fragColor = vec4(clamp(outc, 0.0, 1.0), 1.0);
}
