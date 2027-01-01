// ghostty-fx: Watcher
// ghostty-fx-font: OCR A; 2x 15 pt; 1x 20.5 pt; cask font-ocr
// ghostty-fx-theme: themes/watcher
// ghostty-fx-accent: blue
// ghostty-fx-cursor: cursor/gaze.glsl
// Power (GPU over effects off; M5 Pro, December 2026; code d560df43; see fx/README.md, Battery cost):
// external 0.41 W; built-in 1.94 W.
// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):
// external not measured; built-in not measured.
// No marked text: what the apps mark looks as any other (its split colors
// striped text on a panel), and nothing of the scene is worth more than the
// glitches it already has.
// A surveillance terminal gone bad (own shader, opaque), all of it drawn in
// characters of a 5x7 dot-matrix font on the terminal's own cell grid, as on
// an old character display, each cell's unlit dots faintly there:
// - a huge eye in ASCII art in the middle, two thirds of the screen high,
//   all in dim reds, a hue the theme's text hardly uses, so it doesn't pass
//   for text: lids traced in lines that step from dot row to dot row as the curves
//   pass through the cells, / \ | where they steepen, < > at the corners,
//   lashes, a crease; a white of dim dots and colons, shaded, with a few
//   veins; a sick red iris of radial strokes, a burning ring of # around a
//   black pupil, a glint on it, its red light glowing behind the cells (and
//   the text); a dashed tracker ring around the iris, and under the eye a
//   readout of the cursor's cell ("TRK 034:012 SCAN", LOCK after a jump),
// - it watches the cursor: the iris darts to it in a saccade with a little
//   overshoot, foreshortened as it turns, twitches while it rests, the upper
//   lid following; the pupil narrows while typing and widens on a far jump
//   (not on moves by word, which come fast and would make it flicker); it
//   blinks every few seconds (the lid's skin folds crowding as the rows
//   collapse into one line of _ and -, the lashes hanging), sometimes twice,
//   sometimes a slow squint, often right after a far jump; and every half minute
//   or so something is wrong with it: it looks away and snaps back, its
//   pupil splits in two or narrows to a slit, the iris re-renders in other
//   scripts, a scan line reads down across it in inverse, its rows tear;
//   rarely it breaks down for a second, it alone: bands of it jumping
//   sideways and slipping, its colors split, its characters scrambling;
//   left alone for a minute (the cursor still) it grows drowsy, its gaze
//   sinking, its lids drooping and catching themselves, and falls asleep,
//   the readout IDLE: a restless sleep, the lids twitching open a crack and
//   now and then dozing half open for a few seconds, until the cursor moves
//   and it snaps open,
// - behind it, dim: wavy flow lines with dashes of hex, binary and arrows
//   drifting along them, dust and drifting patches of characters, rows of hex
//   streaming sideways now and then, and a hexdump scrolling in a window of
//   its own,
// - glitches, in the background only (the eye has its own): bands of rows torn sideways off the grid with split colors,
//   characters morphing dot by dot into blocks, box drawing, runes, Greek
//   and katakana, inverse cells flickering, dead columns, stuck rows
//   ghosting, bursts of corrupted color, and about every second a
//   ragged patch of corruption somewhere, scrambling in magenta and cyan,
//   colors split; characters coming loose, wobbling in their cell, and
//   falling off the grid, turning and shrinking away,
// - the cursor stirs it all: characters near it brighten, scramble and
//   shrink back from it; typing sends a ring of scrambling outward and
//   corrupts a few cells around the key, a jump bursts into a patch of
//   corruption where it lands, healing inward, Enter corrupts the row it
//   left, healing left to right (all of it around the eye, not on it).
// Text never moves and keeps its colors; a cell with text, and the two cells
// to each side, show no characters of the scene, and it is dim in the cells
// above and below and a few cells along the row (sixteen reads a cell, four a
// pixel, shared over 2x2 pixels), so the scene's dots never pass for text and
// code stays readable; only corruption, in colors no text has, comes up to
// the cells beside text. Only what is lighter than the background is text:
// an app's panel darker than it (btop's black) lets the scene through, a
// lighter one keeps its lift. The cursor (cursor/gaze.glsl) is a pale
// phosphor block with its letter dark, a bar or underline a phosphor stroke,
// in the corner brackets of a reticle that closes in on a jump's end and
// locks on.
// Everything is analytic: a pixel asks its cell a few shapes and draws one
// character's dots; the screen is read four times.

// The parts, each on its own (tools/shader.py bench times them as in
// "watcher:GLITCH=false").
const bool EYE = true; // the great eye in ASCII art, watching the cursor
const bool BLINK = true; // its blinks and squints, and the moments something is wrong with it
const bool HUD = true; // the tracker ring around the iris and the readout under the eye
const bool FIELD = true; // the dim field of characters drifting behind it
const bool STREAMS = true; // rows of hex streaming sideways, hexdumps scrolling
const bool GLITCH = true; // torn rows, morphing and inverse cells, dead columns, stuck rows, color bursts
const bool FALLING = true; // characters coming loose and falling off the grid
const bool REACT = true; // the grid stirred by the cursor: near it, typing, jumps, Enter
const bool LCD = true; // every cell's unlit dots, faintly

const float LOOP = 600.0; // the wrapped clock: every rate below runs a whole number of times in it
const float TAU = 6.2831853;
const float CELL_HEIGHT = 1.08; // adjust-cell-height in config, as in aoc.glsl

// Colors (brightness comes separately)
const vec3 VOID = vec3(0.010, 0.016, 0.014); // the screen behind everything
const vec3 PHOSPHOR = vec3(0.50, 0.86, 0.62); // the field
const vec3 STREAM = vec3(0.46, 0.80, 0.92); // streams of hex
const vec3 AMBER = vec3(1.0, 0.66, 0.30); // hexdumps
const vec3 BONE = vec3(0.92, 0.46, 0.40); // the eye's lids and white: a sick red, a hue the theme's text hardly uses
const vec3 IRIS = vec3(1.0, 0.16, 0.10); // its iris, the one saturated color
const vec3 IRIS_HOT = vec3(1.0, 0.52, 0.22); // the iris near the pupil
const vec3 HUD_COLOR = vec3(0.35, 0.85, 1.0); // tracker ring, readout, scan line
const vec3 MAGENTA = vec3(1.0, 0.22, 0.75); // corrupted color
const vec3 CYAN = vec3(0.25, 0.9, 1.0);

// Brightness of the scene's characters (display values, before color)
const float FIELD_DIM = 0.08; // the field's faintest
const float FIELD_BRIGHT = 0.24; // and densest
const float FLOW_GAP = 5.0; // rows between the flow lines
const float STREAM_BRIGHT = 0.24;
const float DUMP_BRIGHT = 0.22;
const float EYE_LINE = 0.8; // the lids' rims, lashes, brow, at their brightest
const float HUD_BRIGHT = 0.6; // the tracker ring and its numbers
const float EYE_WHITE = 0.5; // the white
const float IRIS_BRIGHT = 1.0;
const float GLINT = 1.0;
const float BACKLIGHT = 0.12; // the iris's red light behind the cells (dimmed under text)
const float LCD_DOTS = 0.02; // a cell's unlit dots
const float NEAR_TEXT = 0.3; // the scene above and below text and a few cells along its row
const float CORRUPT_BESIDE = 0.5; // corruption in the cells beside text
const float PATCH_BRIGHT = 0.15; // the patches of corruption now and then
const float KEY_BRIGHT = 0.13; // and the cells a key typed corrupts
const float LAND_BRIGHT = 0.13; // and where a jump lands
const float GLOW = 0.3; // the soft light around a lit dot, of its own

// Timing
const float TICK = 10.0; // the field's steps a second (characters change on them)
const float MORPH = 0.35; // share of a step its dots take to flip to the next character
const float SLEEP_AFTER = 60.0; // seconds of a still cursor before the eye grows drowsy
const float DROWSE = 10.0; // seconds it takes to fall asleep
const float SLEEP_CYCLE = 16.0; // asleep, seconds in which it may doze half open once

// Screen pixels per point: 1 on a 1x monitor, 2 on Retina, so that sizes in
// pixels (given for 1x) look the same on both. Ghostty does not say; the
// cursor does, keeping the font's height (1.32 em; an underline's from its
// width, 0.6 em), against a reference between the sizes Ghostty's windows get
// on each display: 29 pixels on a monitor at 22 pt, 45 on Retina at 17 pt (see
// Font size per display in fx/README.md). Rounded, so a few steps larger or
// smaller change nothing; 2 while the cursor gives no size.
// A letter's width and line height, in em.
const vec2 FONT_EM = vec2(0.723, 1.408);
const float CURSOR_HEIGHT_1X = 17.0 * FONT_EM.y;
float pixelScale() {
    // by the rectangle's shape: wider than tall is an underline (the style
    // switches before the rectangle does, as on nvim's r)
    float h = iCurrentCursor.z > iCurrentCursor.w ? iCurrentCursor.z * FONT_EM.y / FONT_EM.x : iCurrentCursor.w;
    if (h < 8.0 || h > 300.0) return 2.0;
    return max(1.0, floor(h / CURSOR_HEIGHT_1X + 0.5));
}

// "Hash without sine" (Dave Hoskins): stays random for large inputs, where
// fract(sin(x) * 43758.5) breaks down on the GPU.
float hash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

vec4 hash4(vec2 p) {
    vec4 p4 = fract(vec4(p.xyxy) * vec4(0.1031, 0.1030, 0.0973, 0.1099));
    p4 += dot(p4, p4.wzxy + 33.33);
    return fract((p4.xxyz + p4.yzzw) * p4.zywx);
}

// The four corners' values of a lattice cell at once (from umbra.glsl).
vec4 corners(vec4 n) {
    vec4 p = fract(n * 0.1031);
    p *= p + 33.33;
    p *= p + p;
    return fract(p);
}

// Value noise, 0..1, repeating every `period` cells across, so a drift of a
// whole number of periods in 600 s wraps unseen.
float vnoise(vec2 p, float period) {
    vec2 i = floor(p), u = fract(p);
    u = u * u * (3.0 - 2.0 * u);
    float x0 = mod(i.x, period), x1 = mod(i.x + 1.0, period);
    float y = 157.0 * i.y;
    vec4 c = corners(vec4(x0 + y, x1 + y, x0 + y + 157.0, x1 + y + 157.0));
    return mix(mix(c.x, c.y, u.x), mix(c.z, c.w, u.x), u.y);
}

// The 600 s loop cut into n slots, each with dice of its own (other dice in
// every loop), so an event placed inside its slot never straddles the wrap.
vec4 slot(float t, float n, float seed, out float into, out float len) {
    len = LOOP / n;
    float s = min(floor(t / len), n - 1.0);
    into = t - s * len;
    float loop = mod(floor(iTime / LOOP), 251.0);
    return hash4(vec2(s * 1.37 + seed, seed * 0.71 + loop * 3.17));
}

// A breakdown's band of rows at a cell's row: bands 1 to 4 rows high,
// re-cut and re-dealt many times a second. Its dice: x whether it tears,
// y how far, z its color (the last few inverse), w how far it slips up or down.
const float BREAK_RATE = 28.0; // steps a second
vec4 breakBand(float row, float t) {
    float k = floor(t * BREAK_RATE);
    float h = 1.0 + floor(hash(vec2(k, 517.0)) * 4.0);
    float off = floor(hash(vec2(k, 519.0)) * h);
    return hash4(vec2(floor((row + off) / h), k + 509.0));
}

// ---------- The font ----------
// 5x7 dots a character, rows top to bottom: rows 0-3 in the first word
// (5 bits each, left dot lowest), rows 4-6 in the second.
const int GLYPH_COUNT = 110;
const int G_SPACE = 0;
const int G_DOT = 1;
const int G_COLON = 2;
const int G_DASH = 3;
const int G_EQUAL = 4;
const int G_PLUS = 5;
const int G_STAR = 6;
const int G_HASH = 7;
const int G_PERCENT = 8;
const int G_AT = 9;
const int G_APOS = 10;
const int G_TICK = 11;
const int G_COMMA = 12;
const int G_UNDER = 13;
const int G_SLASH = 14;
const int G_BSLASH = 15;
const int G_BAR = 16;
const int G_LPAREN = 17;
const int G_RPAREN = 18;
const int G_LT = 19;
const int G_GT = 20;
const int G_TILDE = 21;
const int G_LO = 23;
const int G_BIGO = 24;
const int G_D0 = 25;
const int G_A = 35;
const int G_C = 37;
const int G_D = 38;
const int G_E = 39;
const int G_LX = 58;
const int G_T = 41;
const int G_R = 42;
const int G_K = 43;
const int G_L = 44;
const int G_N = 45;
const int G_S = 46;
const int G_I = 47;
const int G_G = 48;
const int G_M = 51;
const int G_W = 56;
const int G_Z = 57;
const int G_AMP = 65;
const int G_BANG = 66;
const int G_SHADE1 = 70;
const int G_FULL = 73;
const int G_ROW0 = 105;
const int G_FOREIGN_END = 105; // after the last one not in ASCII
const int G_ASCII_END = 70; // the first glyph not in ASCII
const int G_LETTERS = 41; // letters and signs, up to the first not in ASCII
const uint FONT[220] = uint[](
    0u, 0u,    0u, 4096u,    4096u, 128u,    1015808u, 0u, // SPACE DOT COLON DASH
    31744u, 31u,    1020032u, 132u,    480384u, 149u,    359754u, 10591u, // EQUAL PLUS STAR HASH
    139875u, 25378u,    718382u, 30781u,    132u, 0u,    130u, 0u, // PERCENT AT APOS TICK
    0u, 2176u,    0u, 31744u,    139536u, 1090u,    133185u, 16648u, // COMMA UNDER SLASH BSLASH
    135300u, 4228u,    67720u, 8322u,    270466u, 2184u,    34952u, 8322u, // BAR LPAREN RPAREN LT
    532610u, 2184u,    690176u, 8u,    17732u, 0u,    571392u, 14897u, // GT TILDE CARET LO
    575022u, 14897u,    714286u, 14899u,    135364u, 14468u,    279086u, 31812u, // BIGO D0 D1 D2
    266527u, 14896u,    305544u, 8479u,    539711u, 14896u,    492620u, 14897u, // D3 D4 D5 D6
    139807u, 2114u,    476718u, 14897u,    1001006u, 6416u,    1033774u, 17969u, // D7 D8 D9 A
    509487u, 15921u,    34350u, 14881u,    574759u, 7473u,    492607u, 31777u, // B C D E
    492607u, 1057u,    135327u, 4228u,    509487u, 17701u,    103729u, 17701u, // F T R K
    33825u, 31777u,    708145u, 17977u,    459838u, 15888u,    135310u, 14468u, // L N S I
    951854u, 31281u,    141873u, 17962u,    141873u, 4228u,    710513u, 17969u, // G X Y M
    1033777u, 17969u,    575025u, 14897u,    575025u, 4433u,    509487u, 1057u, // H U V P
    706097u, 18293u,    139807u, 31778u,    345088u, 17732u,    635904u, 1057u, // W Z LX LR
    67662u, 14402u,    270606u, 14600u,    69784u, 24708u,    266371u, 3204u, // LBRACK RBRACK LBRACE RBRACE
    464836u, 4596u,    70950u, 22837u,    135300u, 4100u,    279086u, 4100u, // DOLLAR AMP BANG QUEST
    4096u, 2176u,    330u, 0u,    10261u, 10261u,    349525u, 21845u, // SEMI QUOTE SHADE1 SHADE2
    1038314u, 22506u,    1048575u, 32767u,    1048575u, 0u,    1015808u, 32767u, // SHADE3 FULL UPPER LOWER
    236775u, 7399u,    947100u, 29596u,    1020036u, 4228u,    917504u, 4228u, // LEFT RIGHT CROSS BOXTL
    229376u, 4228u,    921732u, 0u,    233604u, 0u,    331906u, 17962u, // BOXTR BOXBL BOXBR LAMBDA
    133183u, 31778u,    575022u, 27978u,    146101u, 22190u,    567616u, 561u, // SIGMA OMEGA ZHE HA
    269575u, 16864u,    556575u, 2184u,    607809u, 7440u,    103717u, 17701u, // MI WO SHI RAIDO
    146101u, 4228u,    342560u, 558u,    571438u, 14862u,    834048u, 14965u, // ALGIZ CURRENCY SECTION OSLASH
    338052u, 32305u,    1016800u, 992u,    1015936u, 128u,    745214u, 21140u, // DELTA IDENT DIVIDE PILCROW
    567424u, 138u,    136164u, 4228u,    480949u, 4228u,    338912u, 18762u, // LOZENGE DAGGER PSI PI
    163153u, 4255u,    31u, 0u,    992u, 0u,    31744u, 0u, // YEN ROW0 ROW1 ROW2
    0u, 31u,    0u, 992u // ROW4 ROW5
);
// density, lightest to heaviest: SPACE(0) DOT(1) COLON(2) PLUS(9) LX(9) EQUAL(10) STAR(11) LO(12) PERCENT(13) AMP(15) D8(17) M(18) W(18) HASH(20) AT(21)
const int INK_N = 15;
const int INK[15] = int[](0, 1, 2, 5, 58, 4, 6, 23, 8, 65, 33, 51, 56, 7, 9);

bool dotOn(int g, ivec2 d) {
    uint w = FONT[2 * g + (d.y >> 2)];
    return ((w >> uint((d.y & 3) * 5 + d.x)) & 1u) != 0u;
}

// The characters a group stands for: hex digits, letters and signs, not ASCII.
int hexGlyph(float h) { return G_D0 + int(h * 15.999); }
int letterGlyph(float h) { return G_LETTERS + int(h * (float(G_ASCII_END - G_LETTERS) - 0.001)); }
int foreignGlyph(float h) { return G_ASCII_END + int(h * (float(G_FOREIGN_END - G_ASCII_END) - 0.001)); }
int anyGlyph(float h) { return 1 + int(h * (float(G_FOREIGN_END - 1) - 0.001)); }

// ---------- The grid ----------
// Ghostty passes no cell size: the cursor gives it. A block's and an
// underline's width is the cell's; a bar's is not, so its cell comes from the
// font: the font size snapped to whole points (FONT_EM: the cursor's height and
// a cell's width, both rounded by Ghostty), as rainRow() in
// cursor/glyphs.glsl. Rows are the cursor's height with adjust-cell-height.
// The grid starts where the cursor's cell does, so it lies on the text's.
vec2 CS = vec2(13.0, 31.0); // a cell, in pixels
vec2 ORG = vec2(0.0); // where cells start, within one cell
float FH = 29.0; // the font's height (the cursor's)
vec2 PIT = vec2(2.0); // the dots' pitch
vec2 BOX = vec2(0.0); // the glyph box's top left in its cell

void findGrid() {
    vec4 c = iCurrentCursor;
    bool under = c.z > c.w;
    float h = under ? c.z * FONT_EM.y / FONT_EM.x : c.w;
    bool known = min(c.z, c.w) > 0.0 && h >= 8.0 && h <= 300.0;
    if (!known) h = 2.0 * CURSOR_HEIGHT_1X;
    float scale = max(1.0, floor(h / (FONT_EM.y * 17.0) + 0.5));
    float em = scale * max(1.0, floor(h / (FONT_EM.y * scale) + 0.5));
    FH = known && !under ? c.w : floor(FONT_EM.y * em + 0.5);
    float row = floor(FH * CELL_HEIGHT + 0.5);
    float cw = known && c.z > 0.3 * FH ? c.z : floor(FONT_EM.x * em + 0.5);
    CS = vec2(cw, row);
    float top = under ? c.y - row : c.y - FH - floor(0.5 * (row - FH));
    ORG = known ? mod(vec2(c.x, top), CS) : vec2(0.0);
    // the dots: the box 5 dots wide across most of the cell, 7 high from the
    // font's baseline up to its cap height
    PIT = vec2(0.156 * cw, 0.079 * FH);
    BOX = vec2(0.5 * (cw - 5.0 * PIT.x), floor(0.5 * (row - FH)) + 0.773 * FH - 7.0 * PIT.y);
}

// A character's dots at pixel lp (from its box's top left): x the lit dots'
// coverage, y the unlit ones' (the display's faint grid), z the last
// character's dots fading (ghosting). The dots flip from g0 to g1 one by one
// as m goes from 0 to 1; inv draws it inverse; mask keeps rows mask.x to
// mask.y and lights row mask.z whole.
const vec3 ALL_ROWS = vec3(0.0, 6.0, -1.0);
vec3 dotMatrix(vec2 lp, int g0, int g1, float m, vec2 seed, bool inv, vec3 mask) {
    vec2 q = lp / PIT;
    vec2 fd = floor(q);
    if (fd.x < 0.0 || fd.y < 0.0 || fd.x > 4.0 || fd.y > 6.0) return vec3(0.0);
    ivec2 d = ivec2(fd);
    vec2 f = (q - fd - 0.5) * PIT;
    vec2 a = clamp(0.4 * PIT - abs(f) + 0.5, 0.0, 1.0);
    vec2 fp = f / PIT;
    float cov = a.x * a.y;
    cov += GLOW * exp(-6.0 * dot(fp, fp)) * (1.0 - cov); // a lit dot glows a little around it
    bool was = dotOn(g0, d);
    bool on = g1 == g0 ? was : (hash(fd + seed) < m ? dotOn(g1, d) : was);
    // only the rows mask.xy, and row mask.z whole (a lid's edge cut through the cell)
    if (fd.y < mask.x || fd.y > mask.y) { on = false; was = false; }
    if (fd.y == mask.z) on = true;
    if (inv) { on = !on; was = !was; }
    return on ? vec3(cov, 0.0, 0.0) : vec3(0.0, cov, was ? cov * (1.0 - m) : 0.0);
}

// ---------- Contours in ASCII ----------
// The character drawing a curve where it passes a cell: n its unit normal,
// dn how far the cell's middle is from it along n (pixels). Nearly flat, a
// line across at the dot row where it passes (- and _ among them), so it
// steps smoothly from row to row of dots; steeper / or \; nearly upright |
// or, on a round thing's sides, ( ). -1 where it misses the cell.
int contour(vec2 n, float dn, int side) {
    vec2 off = -n * dn;
    if (abs(off.x) > 0.5 * CS.x || abs(off.y) > 0.5 * CS.y) return -1;
    vec2 tg = vec2(n.y, -n.x);
    float rise = abs(tg.y / CS.y) / max(abs(tg.x / CS.x), 1e-4); // rows a column
    if (rise < 0.7) {
        // a line across at the dot row the curve passes
        int k = int(clamp(floor((0.5 * CS.y + off.y - BOX.y) / PIT.y), 0.0, 6.0));
        return k == 3 ? G_DASH : (k == 6 ? G_UNDER : G_ROW0 + (k < 3 ? k : k - 1));
    }
    if (rise < 2.6) return tg.x * tg.y > 0.0 ? G_BSLASH : G_SLASH;
    return side == 0 ? G_BAR : (side < 0 ? G_LPAREN : G_RPAREN);
}

// A stroke along a direction (y down): - / | \.
int strokeAlong(vec2 dir) {
    float rise = abs(dir.y / CS.y) / max(abs(dir.x / CS.x), 1e-4);
    if (rise < 0.45) return G_DASH;
    if (rise > 2.2) return G_BAR;
    return dir.x * dir.y > 0.0 ? G_BSLASH : G_SLASH;
}

// ---------- The eye ----------
// In eye units: half the screen's height, from the eye's middle, y down.
vec2 EYE_AT = vec2(0.0); // its middle, pixels
float EYE_UNIT = 1.0; // pixels a unit
float EYE_W = 1.25; // half its width
float EYE_H = 0.5; // half the open lids' height, upper lid
float IRIS_R = 0.42;
const float LID_RIM = 2.4; // the upper lid's rim, in rows
const float LASH = 1.5; // its lashes, in rows (some longer)
// its state now (set in mainImage)
vec2 GAZE = vec2(0.0); // where the iris is
float PUPIL = 0.38; // the pupil's radius, of the iris's
float CLOSED = 0.0; // the lids, 0 open, 1 shut
float LIFT = 0.0; // the upper lid raised (looking up) or lowered
float EVENT = -1.0; // something wrong with it now: its kind, -1 none
float EVENT_T = 0.0; // and how far into it, 0..1
float EYE_GLITCH = 0.0; // a breakdown of the eye alone, rarely: how strong now, 0..1

// The lids' heights at x: upper, lower (negative is up); their slopes, and
// the upper lid's height and slope were it open (its skin folds between).
vec2 lidsAt(float x, out vec2 slope, out vec2 open) {
    float q = clamp(x / EYE_W, -1.0, 1.0);
    float w = max(1.0 - q * q, 1e-3);
    float dw = -2.0 * q / EYE_W; // dw/dx
    float wu = pow(w, 0.72), wl = pow(w, 1.15);
    float k = -EYE_H * (1.0 + LIFT);
    float up = k * wu * (1.0 - 0.1 * q);
    float dup = k * (0.72 * wu / w * dw * (1.0 - 0.1 * q) - wu * 0.1 / EYE_W);
    float kl = EYE_H * 0.6 * (1.0 - 0.25 * CLOSED);
    float low = kl * wl * (1.0 + 0.08 * q);
    float dlow = kl * (1.15 * wl / w * dw * (1.0 + 0.08 * q) + wl * 0.08 / EYE_W);
    slope = vec2(mix(dup, dlow, CLOSED), dlow);
    open = vec2(up, dup);
    return vec2(mix(up, low, CLOSED), low);
}

// A round thing's outline at a cell: w the cell's middle from its middle,
// its x scaled by sx (eye units), R its radius. The character, -1 where the
// outline misses the cell.
int rim(vec2 w, float sx, float R) {
    float l = length(w);
    vec2 nh = l > 1e-5 ? w / l : vec2(0.0, 1.0);
    vec2 gr = vec2(sx * nh.x, nh.y);
    float gl = length(gr);
    return contour(gr / gl, (l - R) / gl * EYE_UNIT, nh.x < 0.0 ? -1 : 1);
}

// The dot row (0..6 from the top; beyond that outside the glyph box) where
// height y passes the cell whose middle is at height uy (eye units).
float dotRow(float y, float uy) {
    return floor(((y - uy) * EYE_UNIT + 0.5 * CS.y - BOX.y) / PIT.y);
}

// A character by how much ink it carries, 0..1, dithered per cell: the
// eye's tones, from . and : on the white to # and @ on the lash line.
int inkGlyph(float ink, float dither) {
    float k = clamp(ink + (dither - 0.5) * 0.16, 0.0, 0.999);
    return INK[int(k * float(INK_N))];
}

// The eye at a cell (its middle pc, pixels): its character, color and
// brightness, and which of its dot rows show (mask: from, to, and a row
// lit whole: the edge of a lid cut through the cell). Returns how much of
// the scene behind it the eye hides.
float eyeCell(vec2 pc, vec2 cell, float t, out int g, out vec3 color, out float bright, out vec3 mask) {
    g = G_SPACE;
    color = BONE;
    bright = 0.0;
    mask = vec3(0.0, 6.0, -1.0);
    vec2 u = (pc - EYE_AT) / EYE_UNIT;
    float ex = CS.x / EYE_UNIT; // a column, in eye units
    float ey = CS.y / EYE_UNIT; // a row
    // while something is wrong with it, its rows tear; in a breakdown,
    // bands of them jump sideways
    if (EYE_GLITCH > 0.0) {
        vec4 hb = breakBand(cell.y, t);
        if (hb.x < 0.6) u.x += (hb.y - 0.5) * (hb.x < 0.15 ? 1.6 : 0.7) * EYE_GLITCH;
        if (hb.w > 0.8) u.y += (hb.w > 0.9 ? 1.0 : -1.0) * ey * EYE_GLITCH;
    }
    if (EVENT == 5.0) {
        float k = hash(vec2(cell.y, floor(t * 14.0)));
        if (k < 0.35) u.x += (k / 0.35 - 0.5) * 0.5 * sin(EVENT_T * 3.14159);
    }
    if (abs(u.x) > EYE_W + 0.4 || u.y < -EYE_H * 1.3 - 0.8 || u.y > EYE_H + 0.45) return 0.0;
    vec2 slope, open;
    vec2 lid = lidsAt(u.x, slope, open);
    float q = u.x / EYE_W, aq = abs(q);
    float w2 = max(1.0 - q * q, 0.0);
    float dith = hash(cell + 19.0);
    int side = q < 0.0 ? -1 : 1;

    // the brow: a ridge of hair strokes high over the eye, slanting outward
    float crease = -EYE_H * 1.32 * pow(w2, 0.55) * (1.0 + 0.6 * LIFT) - 0.07;
    float qb = u.x / (EYE_W * 1.1);
    float wb = max(1.0 - qb * qb, 0.0);
    float brow = -EYE_H * (1.32 + 0.1 * LIFT) * pow(wb, 0.5) - 0.07 - 0.2 - 0.04 * wb + 0.08 * qb;
    float browHalf = ey * (0.4 + 0.75 * sqrt(wb));
    if (abs(u.y - brow) < browHalf && wb > 0.0) {
        float h = hash(cell + 31.0);
        g = h < 0.5 ? (qb < 0.0 ? G_BSLASH : G_SLASH) : (h < 0.72 ? G_TILDE : (h < 0.86 ? inkGlyph(0.55, dith) : G_APOS));
        bright = EYE_LINE * (0.45 + 0.3 * sqrt(wb));
        return 1.0;
    }
    if (u.y < brow + browHalf) return 0.0;

    // the corners: the tear duct inside (left), crow's feet outside (right)
    if (q < -0.86) {
        vec2 d = (u - vec2(-0.955 * EYE_W, 0.015)) / vec2(1.7 * ex, 0.9 * ey);
        float dd = dot(d, d);
        if (dd < 1.0) {
            g = dd < 0.3 ? G_AT : (dd < 0.65 ? G_LO : G_COLON);
            color = mix(IRIS, BONE, 0.5);
            bright = EYE_LINE * 0.85;
            return 1.0;
        }
    }
    if (q > 1.0) {
        vec2 d = u - vec2(EYE_W, -0.01);
        float dist = length(d);
        if (dist < 0.32) {
            for (int i = 0; i < 3; i++) {
                float ang = -0.55 + 0.5 * float(i);
                vec2 dir = vec2(cos(ang), sin(ang));
                float along = dot(d, dir);
                vec2 n = vec2(-dir.y, dir.x);
                float perp = abs(dot(d, n)) * EYE_UNIT;
                if (along > 0.035 && along < 0.16 + 0.06 * float(i == 1) && perp < 0.5 * (abs(n.x) * CS.x + abs(n.y) * CS.y)) {
                    g = strokeAlong(dir);
                    bright = EYE_LINE * 0.5;
                    return 1.0;
                }
            }
        }
        return 0.0;
    }
    if (aq >= 1.0) return 0.0;

    float above = (lid.x - u.y) / ey; // rows above the upper lid's edge
    float below = (u.y - lid.y) / ey; // rows below the lower lid's edge
    float lidRim = LID_RIM * (0.4 + 0.6 * sqrt(w2));
    bool lashCol = aq > 0.07 && aq < 0.95 && hash(vec2(cell.x, 5.0)) < 0.8;
    float lashLen = LASH * (0.6 + 0.9 * hash(vec2(cell.x, 3.0))) * (0.35 + 0.65 * sqrt(w2));
    // shut, the lashes hang below the line of the lids
    if (CLOSED >= 0.6 && lashCol && u.y > lid.x && (u.y - lid.x) / ey < 0.6 + lashLen) {
        g = q < -0.4 ? G_SLASH : (q > 0.4 ? G_BSLASH : G_BAR);
        bright = EYE_LINE * 0.9;
        return 1.0;
    }
    // the upper lid's rim: heavy, darkest on the lash line, its edge cut
    // through the cell at the dot row it passes
    bool eyeball = false;
    if (above > -0.5 && above < lidRim) {
        float k = dotRow(lid.x, u.y);
        if (above < 0.5 && k < 0.0) eyeball = true; // the edge passes above this cell's dots
        else {
            float f = clamp(above / lidRim, 0.0, 1.0);
            g = inkGlyph(mix(1.0, 0.6, f), dith);
            bright = EYE_LINE * mix(1.0, 0.72, f);
            if (above < 0.5 && k <= 6.0) mask = vec3(0.0, k, k);
            return 1.0;
        }
    }
    if (!eyeball && above >= lidRim) {
        // lashes over the rim
        if (lashCol && CLOSED < 0.6 && above < lidRim + lashLen) {
            float h = hash(vec2(cell.x, 9.0));
            g = q < -0.45 ? G_BSLASH : (q > 0.45 ? G_SLASH : (q < -0.12 ? (h < 0.5 ? G_BSLASH : G_BAR) : (q > 0.12 ? (h < 0.5 ? G_SLASH : G_BAR) : G_BAR)));
            bright = EYE_LINE * 0.92;
            return 1.0;
        }
        // toward the corners the skin over the lid narrows as it rises to
        // the brow, its edge ragged: no straight-edged column beside the eye
        float rise = clamp((lid.x - u.y) / max(lid.x - brow - browHalf, 1e-3), 0.0, 1.0);
        float side = aq + 0.32 * rise * rise;
        if (side > 1.0 || (side > 0.88 && hash(cell + 41.0) < (side - 0.88) * 8.0)) return 0.0;
        // the crease: a thick fold line, shadow under it
        float toCrease = (u.y - crease) / ey;
        if (aq < 0.86 && abs(toCrease) < 0.5) {
            float k = dotRow(crease, u.y);
            g = inkGlyph(0.8, dith);
            mask = vec3(k - 1.0, k + 1.0, k);
            bright = EYE_LINE * 0.7;
            return 1.0;
        }
        if (toCrease > -0.5 || aq >= 0.86) {
            // the lid's skin: light, darker under the crease; shutting,
            // its folds crowd together
            if (CLOSED > 0.08 && u.y > open.x - 0.5 * ey) {
                for (int i = 1; i <= 2; i++) {
                    float y = mix(lid.x - lidRim * ey, open.x, float(i) / 3.0);
                    if (abs(u.y - y) < 0.5 * ey) {
                        float k = dotRow(y, u.y);
                        g = inkGlyph(0.75, dith);
                        mask = vec3(k - 1.0, k + 1.0, k);
                        bright = EYE_LINE * 0.6;
                        return 1.0;
                    }
                }
            }
            float ink = 0.12 + 0.35 * exp(-max(toCrease - 0.5, 0.0) * 1.1) + 0.25 * CLOSED;
            g = inkGlyph(ink, dith);
            bright = EYE_LINE * 0.45;
            return 1.0;
        }
        // between crease and brow: faint skin
        g = inkGlyph(0.08, dith);
        bright = EYE_LINE * 0.35;
        return 0.9;
    }
    if (below > -0.5) {
        // the lower lid: a pale waterline, the rim under it, short lashes,
        // the fold under the eye
        float k = dotRow(lid.y, u.y);
        if (below < 0.5 && k > 6.0) eyeball = true; // the edge passes under this cell's dots
        else {
            float lowRim = 1.3 * (0.4 + 0.6 * sqrt(w2));
            if (below < 0.5) {
                g = inkGlyph(0.6, dith);
                mask = vec3(max(k, 0.0), 6.0, k);
                color = mix(BONE, IRIS, 0.22);
                bright = EYE_LINE * 0.85;
                return 1.0;
            }
            if (below < lowRim + 0.5) {
                g = inkGlyph(mix(0.62, 0.32, (below - 0.5) / lowRim), dith);
                bright = EYE_LINE * 0.7;
                return 1.0;
            }
            if (aq > 0.1 && aq < 0.85 && below < lowRim + 1.4 && hash(vec2(cell.x, 7.0)) < 0.4) {
                g = q < -0.4 ? G_COMMA : (q > 0.4 ? G_TICK : G_APOS);
                bright = EYE_LINE * 0.7;
                return 1.0;
            }
            float fold = EYE_H * 0.6 * 1.32 * w2 + 0.11;
            if (aq < 0.78 && abs(u.y - fold) < 0.5 * ey) {
                float kf = dotRow(fold, u.y);
                g = inkGlyph(0.6, dith);
                mask = vec3(kf - 1.0, kf + 1.0, kf);
                bright = EYE_LINE * 0.5;
                return 1.0;
            }
            if (u.y < fold) {
                g = inkGlyph(0.1, dith);
                bright = EYE_LINE * 0.4;
                return 0.9;
            }
            return 0.0;
        }
    }

    // the eyeball, between the lids: the upper lid's shadow over it
    float shadow = exp(-max(u.y - lid.x, 0.0) / (0.28 * EYE_H));
    float fore = 1.0 - 0.28 * min(abs(GAZE.x) / EYE_W, 1.0);
    vec2 v = u - GAZE;
    vec2 w = vec2(v.x / fore, v.y);
    float r = length(w);
    float a = atan(w.y, w.x);
    float rp = IRIS_R * PUPIL;
    // the glints: blocks of light on the pupil, high on the side of the light
    vec2 gl = (v - vec2(-0.5, -0.5) * rp) / vec2(ex, ey);
    vec2 gl2 = (v - vec2(0.42, 0.45) * rp) / vec2(ex, ey);
    if (max(abs(gl.x), abs(gl.y)) < 0.5 || max(abs(gl2.x), abs(gl2.y)) < 0.5) {
        g = G_FULL;
        bright = max(abs(gl.x), abs(gl.y)) < 0.5 ? GLINT : GLINT * 0.55;
        color = vec3(0.92, 1.0, 1.0);
        return 1.0;
    }
    // the pupil: round, split in two, or a slit; black, its edge hard
    vec2 pw = w;
    if (EVENT == 1.0) {
        float k = smoothstep(0.0, 0.15, EVENT_T) * (1.0 - smoothstep(0.88, 1.0, EVENT_T));
        pw.x = abs(pw.x) - IRIS_R * 0.55 * k;
        rp *= 1.0 - 0.25 * k;
    }
    if (EVENT == 4.0) {
        float k = 1.0 + 3.0 * smoothstep(0.0, 0.15, EVENT_T) * (1.0 - smoothstep(0.85, 1.0, EVENT_T));
        pw.x *= k;
        rp *= 1.0 + 0.4 * (k - 1.0) / 3.0;
    }
    float pr = length(pw);
    if (pr < rp) return 1.0;
    float shade = 1.0 - 0.55 * shadow;
    if (r < IRIS_R) {
        float s = clamp((pr - rp) / max(IRIS_R - rp, 1e-3), 0.0, 1.0); // 0 at the pupil, 1 at the rim
        float cellS = 0.5 * ey / max(IRIS_R - rp, 1e-3); // half a row, in s
        float fib = hash(vec2(floor(a / TAU * 72.0 + 72.0), 23.0));
        fib = 0.6 * fib + 0.4 * hash(vec2(floor(a / TAU * 26.0 + 26.0), floor(s * 4.0) + 29.0));
        if (EVENT == 2.0 && EVENT_T > 0.08 && EVENT_T < 0.92) {
            g = foreignGlyph(hash(cell + floor(t * 6.0) * 0.37));
            color = mix(IRIS, IRIS_HOT, fib);
            bright = IRIS_BRIGHT * shade;
            return 1.0;
        }
        if (s < 1.6 * cellS) {
            // the pupil's edge, burning
            g = inkGlyph(0.9 + 0.1 * fib, dith);
            color = IRIS_HOT;
            bright = IRIS_BRIGHT * shade;
        } else if (r > IRIS_R - 0.9 * ey) {
            // the limbal ring: heavy, dark red
            g = inkGlyph(0.82 + 0.18 * fib, dith);
            color = IRIS * vec3(0.9, 0.7, 0.7);
            bright = IRIS_BRIGHT * 0.8 * shade;
        } else if (abs(s - 0.36) < cellS) {
            // the collarette
            g = fib > 0.5 ? G_LO : G_STAR;
            color = IRIS_HOT;
            bright = IRIS_BRIGHT * 0.95 * shade;
        } else if (s < 0.36) {
            // the hot core: bright radial strokes
            g = fib > 0.3 ? strokeAlong(vec2(w.x * fore, w.y)) : G_STAR;
            color = mix(IRIS_HOT, IRIS, s * 1.4);
            bright = IRIS_BRIGHT * (0.8 + 0.2 * fib) * shade;
        } else {
            // the fibres: radial strokes, some denser
            g = fib > 0.55 ? strokeAlong(vec2(w.x * fore, w.y)) : (fib > 0.35 ? (fib > 0.45 ? G_LX : G_PLUS) : G_COLON);
            color = mix(IRIS, IRIS_HOT, 0.3 * fib);
            bright = IRIS_BRIGHT * (0.5 + 0.45 * fib) * shade;
        }
        return 1.0;
    }
    if (HUD) {
        float turn = TAU * 3.0 * t / LOOP;
        float at = a + turn;
        // the tracker: a segmented ring turning around the iris, ticks on it
        int k = rim(w, 1.0 / fore, IRIS_R * 1.18);
        if (k >= 0) {
            float tick = abs(fract(at / TAU * 12.0 + 0.5) - 0.5) * 12.0;
            bool gap = abs(fract(at / TAU * 4.0 + 0.125) - 0.5) < 0.07;
            if (tick < 0.22) { g = G_PLUS; color = HUD_COLOR; bright = HUD_BRIGHT; return 1.0; }
            if (!gap && fract(at / TAU * 60.0) < 0.6) { g = k; color = HUD_COLOR; bright = HUD_BRIGHT * 0.8; return 1.0; }
        }
        // a lens scale of tiny numbers outside it, turning with it
        float rs = IRIS_R * 1.36;
        if (abs(r - rs) < 0.5 * ey) {
            float m = floor(at / (TAU / 12.0) + 0.5);
            float j = (at - m * TAU / 12.0) * rs * fore / ex; // columns from the number's middle
            if (abs(j) < 1.5) {
                float n = mod(m, 12.0) * 30.0;
                float digit = j < -0.5 ? floor(n / 100.0) : (j < 0.5 ? mod(floor(n / 10.0), 10.0) : mod(n, 10.0));
                g = G_D0 + int(digit);
                color = HUD_COLOR;
                bright = HUD_BRIGHT * 0.8;
                return 1.0;
            }
        }
    }
    // the white: dots and colons, more ink in the lid's shadow, toward the
    // corners and down toward the lower lid, so it reads round
    float depth = clamp((u.y - lid.x) / max(lid.y - lid.x, 1e-3), 0.0, 1.0);
    float ink = 0.42 * shadow + 0.3 * smoothstep(0.6, 1.0, aq) + 0.12 * smoothstep(0.65, 1.0, depth);
    g = inkGlyph(ink, dith);
    bright = EYE_WHITE;
    // veins, from the corners toward the iris
    float vein = vnoise(u * vec2(6.0, 11.0) + 3.0, 4096.0);
    if (aq > 0.42 && abs(vein - 0.5) < 0.035) {
        g = G_TILDE;
        color = mix(IRIS, BONE, 0.35);
        bright = EYE_WHITE * 1.1;
    }
    return 1.0;
}

// ---------- The field ----------
// The background's character at a cell at step k of the clock: x the glyph,
// y its brightness. Wavy flow lines across the screen, every few rows, with
// dashes of characters drifting along them (hex, binary, arrows), the lines
// undulating slowly; between them dust, dim dots and a few characters in
// drifting patches.
vec2 fieldAt(vec2 c, float k) {
    float tt = k / TICK;
    float h = hash(c * 1.31 + floor(k / 7.0 + fract(dot(c, vec2(0.618, 0.382)))) * 0.173);
    float w = 2.4 * sin(c.x * 0.04 + TAU * 3.0 * tt / LOOP) + 0.8 * sin(c.x * 0.083 - TAU * 7.0 * tt / LOOP);
    float y = c.y + w;
    float L = floor(y / FLOW_GAP + 0.5);
    if (abs(y - L * FLOW_GAP) < 0.5) {
        vec4 hl = hash4(vec2(L, 401.0));
        float dir = hl.x < 0.5 ? -1.0 : 1.0;
        float pos = c.x - dir * floor(tt * floor(3.0 + 9.0 * hl.y));
        float seg = floor(pos / 19.0);
        float j = pos - seg * 19.0;
        float hs = hash(vec2(seg, L + 0.5));
        float len = 5.0 + floor(13.0 * hs);
        if (hs < 0.7 && j < len) {
            int g = hl.z < 0.45 ? hexGlyph(hash(vec2(pos, L)))
                  : (hl.z < 0.7 ? G_D0 + int(hash(vec2(pos, L)) * 1.999)
                  : (dir > 0.0 ? G_GT : G_LT));
            if (GLITCH && h < 0.03) g = foreignGlyph(h / 0.03);
            float head = dir > 0.0 ? j / len : 1.0 - j / len; // brightest at the front
            return vec2(float(g), FIELD_DIM + (FIELD_BRIGHT - FIELD_DIM) * (0.35 + 0.65 * head));
        }
    }
    // patches drifting left (whole periods in the 600 s loop)
    float d = sin(c.x * 0.11 + TAU * 9.0 * tt / LOOP + 1.7 * sin(c.y * 0.17)) * sin(c.y * 0.23 - c.x * 0.031 + TAU * 4.0 * tt / LOOP);
    d = smoothstep(0.15, 0.85, d);
    int g = G_SPACE;
    if (h < 0.42 * d) {
        float hh = h / (0.42 * d);
        g = hh < 0.35 ? hexGlyph(hh / 0.35) : (hh < 0.5 ? G_PLUS : (hh < 0.6 ? G_STAR : (hh < 0.65 ? letterGlyph(hh * 9.0 - 5.0) : G_COLON)));
        // now and then one morphs into a character of another script, and back
        if (GLITCH && hh > 0.93) g = foreignGlyph(hh * 14.0 - 13.0);
    } else if (h < 0.08 + 0.5 * d) g = G_DOT;
    return vec2(float(g), FIELD_DIM + (FIELD_BRIGHT - FIELD_DIM) * 0.6 * d);
}

// ---------- Streams ----------
// Rows of hex streaming sideways (now and then for a while), and a hexdump
// scrolling up in a window of its own. x the glyph (-1 none), y brightness.
vec3 streamAt(vec2 c, float t, float rows, float cols) {
    // rows of hex: each row in its own 30 s epochs
    float ph = hash(vec2(c.y, 61.0)) * 30.0;
    float e = floor((t + ph) / 30.0);
    float into = fract((t + ph) / 30.0);
    vec4 h = hash4(vec2(c.y, e + 63.0));
    if (h.x < 0.16 && into > 0.06 && into < 0.9) {
        float dir = h.y < 0.5 ? -1.0 : 1.0;
        float speed = floor(4.0 + 14.0 * h.z);
        float k = c.x - dir * floor(t * speed);
        float chunk = floor(k / 22.0);
        float j = k - chunk * 22.0;
        if (hash(vec2(chunk, c.y + e)) < 0.6 && mod(j, 5.0) != 4.0 && j < 19.0) {
            float b = STREAM_BRIGHT * (0.7 + 0.3 * hash(vec2(k, c.y)));
            return vec3(float(hexGlyph(hash(vec2(k, c.y * 1.7 + e)))), b, 1.0);
        }
    }
    // a hexdump: in some 25 s epochs, a window scrolling up
    float de = floor(t / 25.0);
    vec4 hd = hash4(vec2(de, 67.0));
    float dInto = t / 25.0 - de;
    if (hd.x < 0.7 && dInto > 0.12 && dInto < 0.8) {
        vec2 at = floor(vec2(hd.y * max(cols - 40.0, 1.0), hd.z * max(rows - 12.0, 1.0)));
        float hh = 5.0 + floor(hd.w * 6.0);
        vec2 l = c - at;
        if (l.x >= 0.0 && l.x < 37.0 && l.y >= 0.0 && l.y < hh) {
            float line = l.y + floor(t * 4.0);
            float addr = mod(line * 8.0 + floor(hd.y * 4096.0) * 16.0, 65536.0);
            float j = l.x;
            int g = -1;
            if (j == 0.0) g = G_D0;
            else if (j == 1.0) g = G_LX;
            else if (j < 6.0) g = G_D0 + int(mod(floor(addr / pow(16.0, 5.0 - j)), 16.0));
            else if (j >= 8.0 && j < 32.0 && mod(j - 8.0, 3.0) != 2.0) g = hexGlyph(hash(vec2(line * 31.0 + j, de)));
            else if (j >= 33.0) {
                float hc = hash(vec2(line * 7.0 + j, de + 3.0));
                g = hc < 0.55 ? G_DOT : letterGlyph(hc);
            }
            if (g >= 0) return vec3(float(g), DUMP_BRIGHT * (j < 6.0 ? 0.7 : 1.0), 2.0);
            return vec3(0.0, 0.0, 2.0);
        }
    }
    return vec3(-1.0, 0.0, 0.0);
}

// ---------- Falling characters ----------
// In each column now and then a character comes loose: it wobbles in its
// cell, then falls, turning and shrinking away into the dark. Its row and how
// long since it came loose (-1 none); a jump knocks some loose along its way.
const float LOOSE = 0.45; // seconds it wobbles before it falls
const float GRAVITY = 16.0; // rows a second, a second
const float FALL_SHARE = 0.3; // share of columns where one comes loose, every 9 s
const float FALL_BRIGHT = 0.2; // how bright, as it comes loose
vec2 fallerIn(float col, float t, float rows, out float seed) {
    float ph = fract(col * 0.618034) * 9.0;
    float s = floor((t + ph) / 9.0);
    seed = 0.0;
    if (fract(col * 0.7548776 + s * 0.5698403) > FALL_SHARE) return vec2(0.0, -1.0); // cheap dice first
    vec3 h = hash4(vec2(col, s + 89.0)).xyz;
    seed = h.z * 97.0 + s;
    return vec2(floor(h.y * rows), t + ph - s * 9.0 - 1.0 - 5.0 * h.x);
}

// Whether a character falling from row f.x, f.y seconds ago (-1: none) is
// near the pixel row y.
bool fallsNear(float y, vec2 f) {
    if (f.y < 0.0 || f.y > LOOSE + 2.4) return false;
    float fall = max(f.y - LOOSE, 0.0);
    float mid = ORG.y + (f.x + 0.5 * GRAVITY * fall * fall) * CS.y + BOX.y + 3.5 * PIT.y;
    return abs(y - mid) < 0.6 * CS.y;
}

// Where pixel p falls in the box of a character falling in column col (its
// row r0, `age` since it came loose): xy from the box's top left, turned
// and scaled with it, z its glyph, w its brightness; x below -1000 where
// the character is not near.
vec4 fallingAt(vec2 p, float col, float r0, float age, float seed) {
    if (age < 0.0 || age > LOOSE + 2.4) return vec4(-1e4);
    float fall = max(age - LOOSE, 0.0);
    vec2 boxMid = vec2(2.5, 3.5) * PIT;
    vec2 mid = ORG + vec2(col, r0 + 0.5 * GRAVITY * fall * fall) * CS + BOX + boxMid;
    vec2 d = p - mid;
    if (abs(d.x) > 0.75 * CS.x || abs(d.y) > 0.6 * CS.y) return vec4(-1e4);
    float spin = (hash(vec2(seed, 7.0)) - 0.5) * 6.0;
    // loosening: a wobble in its cell; falling: turning faster and faster
    float ang = age < LOOSE ? 0.2 * sin(age * 40.0) * age / LOOSE : spin * fall * fall + 0.2 * sin(LOOSE * 40.0);
    // shrinking away as it falls, at once small enough to turn within its column
    float scale = mix(1.0, 0.66, smoothstep(0.0, 0.12, fall)) * max(1.0 - 0.3 * fall, 0.25);
    float cs = cos(ang), sn = sin(ang);
    d = vec2(cs * d.x + sn * d.y, -sn * d.x + cs * d.y) / scale + boxMid;
    if (any(lessThan(d, vec2(-0.5) * PIT)) || any(greaterThan(d, vec2(5.5, 7.5) * PIT))) return vec4(-1e4);
    float bright = FALL_BRIGHT * (1.0 - smoothstep(LOOSE + 1.4, LOOSE + 2.4, age)) * (1.0 + 0.8 * (1.0 - smoothstep(0.0, LOOSE, age)));
    return vec4(d, float(anyGlyph(hash(vec2(seed, 9.0)))), bright);
}


// The cursor stage's reticle: light written with this alpha, so it is not
// taken for text (see cursor/gaze.glsl).
const float RETICLE_ALPHA = 252.0 / 255.0;

// One pixel of the screen, unfiltered, as Ghostty drew it (premultiplied).
vec4 texel(vec2 p) {
    ivec2 size = ivec2(iResolution.xy) - 1;
    return texelFetch(iChannel0, clamp(ivec2(floor(p)), ivec2(0), size), 0);
}

// Text: what's lighter than the background (only a dark theme shows the
// scene), so an app's darker panel counts as empty.
float inkOf(vec3 shown) {
    return smoothstep(0.06, 0.22, length(max(shown - iBackgroundColor, 0.0)));
}

// The four pixels of a 2x2 block share their work through the screen-space
// derivatives (from matrix.glsl).
vec2 blockSide(vec2 fragCoord) {
    vec2 p = mod(floor(fragCoord), 2.0);
    float sx = (p.x == (dFdx(p.x) > 0.0 ? 0.0 : 1.0)) ? 1.0 : -1.0;
    float sy = (p.y == (dFdy(p.y) > 0.0 ? 0.0 : 1.0)) ? 1.0 : -1.0;
    return vec2(sx, sy);
}

vec4 quadSum(vec4 v, vec2 fragCoord) {
    vec2 s = blockSide(fragCoord);
    vec4 pair = 2.0 * v + s.x * dFdx(v);
    return 2.0 * pair + s.y * dFdy(pair);
}

// Where the text around a cell is read: sixteen points, in cells from its
// top left: four in it, two in each cell beside it, one in each cell two
// aside (so a gap of up to four spaces between words stays empty), one
// above and one below, and one in the cells four and seven aside (text
// there dims the scene), high and low in the letters' middle, where round
// ones have ink. Each pixel of a 2x2 block reads four, the block
// shares them. A narrow sign alone in its cell may slip through, but then
// its neighbours' reads find it.
const vec2 PROBES[16] = vec2[](
    vec2(0.32, 0.42), vec2(0.68, 0.42), vec2(0.5, 0.62), vec2(0.5, 0.8),
    vec2(-0.68, 0.5), vec2(-0.32, 0.7), vec2(1.32, 0.5), vec2(1.68, 0.7),
    vec2(-1.5, 0.58), vec2(2.5, 0.58), vec2(0.5, -0.4), vec2(0.5, 1.55),
    vec2(-3.5, 0.47), vec2(4.5, 0.47), vec2(-6.5, 0.76), vec2(7.5, 0.76)
);

// x text in the cell, y beside it, z above, below or a few cells along the
// row (counts of reads).
vec3 textAround(vec2 fragCoord, vec2 cellAt) {
    vec2 qp = mod(floor(fragCoord), 2.0);
    int first = int(qp.x + 2.0 * qp.y) * 4;
    vec3 found = vec3(0.0);
    for (int i = 0; i < 4; i++) {
        int k = first + i;
        vec4 P = texel(cellAt + PROBES[k] * CS);
        bool deco = abs(P.a - RETICLE_ALPHA) < 0.4 / 255.0;
        float text = !deco && inkOf(P.rgb + iBackgroundColor * (1.0 - P.a)) > 0.3 ? 1.0 : 0.0;
        if (k < 4) found.x += text;
        else if (k < 10) found.y += text;
        else found.z += text;
    }
    return quadSum(vec4(found, 0.0), fragCoord).xyz;
}

// The 'TRK 034:012' readout under the eye: the character at column j.
int readout(float j, vec2 at, float locked, bool asleep) {
    if (j < 0.0 || j > 15.0) return -1;
    if (j == 0.0) return G_T;
    if (j == 1.0) return G_R;
    if (j == 2.0) return G_K;
    if (j >= 4.0 && j <= 6.0) return G_D0 + int(mod(floor(at.x / pow(10.0, 6.0 - j)), 10.0));
    if (j == 7.0) return G_COLON;
    if (j >= 8.0 && j <= 10.0) return G_D0 + int(mod(floor(at.y / pow(10.0, 10.0 - j)), 10.0));
    if (j >= 12.0) {
        int k = int(j) - 12;
        if (asleep) return k == 0 ? G_I : (k == 1 ? G_D : (k == 2 ? G_L : G_E));
        if (locked > 0.0) return k == 0 ? G_L : (k == 1 ? G_BIGO : (k == 2 ? G_C : G_K));
        return k == 0 ? G_S : (k == 1 ? G_C : (k == 2 ? G_A : G_N));
    }
    return -1;
}

// Where the iris looks for a cursor rectangle: toward its middle, as far as
// the eye can turn.
vec2 lookAt(vec4 c) {
    vec2 cc = c.xy + vec2(c.z, -c.w) * 0.5;
    vec2 d = (cc - EYE_AT) / EYE_UNIT;
    float reach = EYE_W - IRIS_R * 1.1;
    return vec2(reach * tanh(d.x / (0.75 * EYE_W)), 0.42 * EYE_H * tanh(d.y / 0.75));
}

// The lids asleep, st seconds into its sleep: shut, but restless, the lids
// twitching open a crack now and then, and in most cycles it dozes half open
// for a few seconds, sagging shut again.
float sleepLids(float st) {
    float ci = floor(st / SLEEP_CYCLE), cf = st - ci * SLEEP_CYCLE;
    vec4 hs = hash4(vec2(ci, 541.0));
    float c = 1.0;
    float ds = 3.0 + 4.0 * hs.x, dl = 2.5 + 3.5 * hs.y;
    if (hs.z < 0.65) c -= 0.45 * smoothstep(ds, ds + 1.0, cf) * (1.0 - smoothstep(ds + dl, ds + dl + 1.5, cf));
    float k = floor(st * 3.0);
    vec2 tw = hash4(vec2(k, 547.0)).xy;
    if (tw.x < 0.12) c -= (0.12 + 0.18 * tw.y) * sin(fract(st * 3.0) * 3.14159);
    return c;
}

// A blink's closure over time: down fast, a moment shut, up slower.
float blinkShape(float dt) {
    if (dt < 0.0 || dt > 0.32) return 0.0;
    if (dt < 0.07) return smoothstep(0.0, 0.07, dt);
    if (dt < 0.11) return 1.0;
    return 1.0 - smoothstep(0.11, 0.32, dt);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    vec2 res = iResolution.xy;
    float t = mod(iTime, LOOP);
    vec3 bg = iBackgroundColor;
    float dark = 1.0 - smoothstep(0.35, 0.6, dot(bg, vec3(0.299, 0.587, 0.114)));
    findGrid();

    vec4 src = texel(fragCoord);
    bool reticle = abs(src.a - RETICLE_ALPHA) < 0.4 / 255.0;
    vec3 col0 = src.rgb + bg * (1.0 - src.a);
    float ink = reticle ? 0.0 : inkOf(col0);

    vec2 cell = floor((fragCoord - ORG) / CS);
    vec2 cellAt = ORG + cell * CS;
    vec3 near = textAround(fragCoord, cellAt); // in uniform flow: the block shares it
    float rows = ceil(res.y / CS.y), cols = ceil(res.x / CS.x);

    vec4 c = iCurrentCursor, p = iPreviousCursor;
    bool visible = iCursorVisible != 0 && min(c.z, c.w) > 0.0;
    float age = max(iTime - iTimeCursorChange, 0.0);
    vec2 cc = c.xy + vec2(c.z, -c.w) * 0.5;
    vec2 pc = p.xy + vec2(p.z, -p.w) * 0.5;
    vec2 move = cc - pc;
    bool moved = visible && min(p.z, p.w) > 0.0 && length(move) >= 0.5;
    bool typing = moved && abs(move.y) < 0.5 && abs(move.x) < 1.5 * CS.x;
    bool newline = moved && move.x < 0.0 && abs(move.y) < 1.5 * CS.y && (abs(move.y) >= 0.5 || -move.x > 16.0 * CS.x);
    bool jump = moved && !typing && !newline;
    // a jump far enough to startle the eye (not a move by word, which may
    // come many times a second): it blinks, its pupil widens
    bool farJump = jump && (abs(move.x) > 12.0 * CS.x || abs(move.y) > 3.0 * CS.y);
    float seed = mod(iTimeCursorChange, LOOP);

    // ---- the eye's state ----
    EYE_UNIT = 0.5 * res.y;
    float aspect = res.x / res.y;
    EYE_W = min(1.3, 0.8 * aspect);
    EYE_H = min(0.5, 0.42 * EYE_W);
    IRIS_R = 0.86 * EYE_H;
    EYE_AT = vec2(0.5 * res.x, 0.52 * res.y);
    float into, len;
    vec4 ev = slot(t, 19.0, 301.0, into, len);
    float evStart = 3.0 + ev.z * (len - 12.0);
    float evLen = ev.y < 0.2 ? 1.8 : (ev.y < 0.72 ? 3.5 : 1.3);
    // left alone, it grows drowsy and falls asleep: 0 awake, 1 asleep
    float idle = age - SLEEP_AFTER;
    float drowsy = BLINK ? clamp(idle / DROWSE, 0.0, 1.0) : 0.0;
    if (BLINK && drowsy == 0.0 && ev.x < 0.6 && into > evStart && into < evStart + evLen) {
        EVENT = ev.y < 0.2 ? 0.0 : (ev.y < 0.38 ? 1.0 : (ev.y < 0.55 ? 2.0 : (ev.y < 0.72 ? 3.0 : (ev.y < 0.86 ? 4.0 : 5.0))));
        EVENT_T = (into - evStart) / evLen;
    }
    // a breakdown now and then (three or four times in ten minutes): the
    // eye alone tears into bands of rows jumping sideways and slipping up and
    // down, re-cut many times a second, its colors split, some inverse, its
    // characters scrambling, flickering, for half a second to a second
    vec4 eg = slot(t, 10.0, 509.0, into, len);
    float egLen = 0.5 + 0.6 * eg.z, egStart = 5.0 + eg.y * (len - 10.0);
    if (EYE && GLITCH && eg.x < 0.35 && into > egStart && into < egStart + egLen) {
        float k = (into - egStart) / egLen;
        EYE_GLITCH = smoothstep(0.0, 0.08, k) * (1.0 - smoothstep(0.85, 1.0, k))
                   * (0.4 + 0.6 * hash(vec2(floor(t * 30.0), 3.0)));
    }
    // where it looks: the cursor, reached in a saccade with a little
    // overshoot, a moment after it moved; drifting a little at rest
    vec2 target = visible ? lookAt(c) : vec2(0.0);
    vec2 before = visible && min(p.z, p.w) > 0.0 ? lookAt(p) : target;
    float sa = max(age - 0.04, 0.0);
    float k = 1.0 - exp(-sa * 24.0) * (cos(sa * 32.0) + 0.75 * sin(sa * 32.0));
    GAZE = mix(before, target, k);
    float ms = t / 1.7;
    vec2 j0 = hash4(vec2(floor(ms) - 1.0, 311.0)).xy, j1 = hash4(vec2(floor(ms), 311.0)).xy;
    GAZE += (mix(j0, j1, smoothstep(0.0, 0.035, fract(ms))) - 0.5) * vec2(0.06, 0.03);
    if (EVENT == 0.0) {
        // it looks away, holds, and snaps back
        vec2 away = (ev.zw - 0.5) * vec2(2.0 * EYE_W, EYE_H);
        float w = smoothstep(0.0, 0.05, EVENT_T) * (1.0 - smoothstep(0.9, 0.93, EVENT_T));
        GAZE = mix(GAZE, clamp(away, -vec2(EYE_W - IRIS_R, 0.4 * EYE_H), vec2(EYE_W - IRIS_R, 0.4 * EYE_H)), w);
    }
    // drowsy, its gaze sinks and wanders to the middle
    GAZE = mix(GAZE, vec2(0.3 * GAZE.x, 0.35 * EYE_H), smoothstep(0.0, 1.0, drowsy));
    LIFT = -0.45 * GAZE.y / EYE_H;
    // the pupil: breathing slowly, narrowing as one types, wide after a jump
    PUPIL = 0.36 + 0.03 * sin(TAU * 41.0 * t / LOOP) + 0.02 * sin(TAU * 97.0 * t / LOOP);
    if (typing || newline) PUPIL -= 0.07 * exp(-age * 1.5) * (1.0 - exp(-age * 14.0));
    if (farJump) PUPIL += 0.16 * exp(-age * 1.2) * (1.0 - exp(-age * 9.0));
    // blinks: one in most slots of 6 s, sometimes two, sometimes a squint,
    // and often one right after a jump
    if (BLINK) {
        vec4 bh = slot(t, 101.0, 331.0, into, len);
        float dt = into - 0.4 - bh.y * (len - 2.6);
        if (bh.x < 0.8) {
            if (bh.z < 0.15) CLOSED = 0.55 * smoothstep(0.0, 0.5, dt) * (1.0 - smoothstep(1.6, 2.1, dt));
            else CLOSED = max(blinkShape(dt), bh.z > 0.8 ? blinkShape(dt - 0.38) : 0.0);
        }
        if (farJump && hash(vec2(seed, 337.0)) < 0.4) CLOSED = max(CLOSED, blinkShape(age - 0.02));
        // drowsy: the lids droop, sag lower and catch themselves twice,
        // then close for good; a move opens them at once
        if (drowsy > 0.0) {
            float nod = sin(idle * 3.14159 / (DROWSE / 2.5)); // sagging deepest twice
            float sag = 0.75 * smoothstep(0.0, 1.0, drowsy) + 0.28 * nod * nod * (1.0 - drowsy);
            CLOSED = max(CLOSED, drowsy >= 1.0 ? sleepLids(idle - DROWSE) : min(sag + smoothstep(0.85, 1.0, drowsy), 1.0));
        }
    }

    vec3 scene = VOID;
    float empty = 1.0 - ink;
    if (empty > 0.001 && dark > 0.0) {
        // no characters of the scene in a cell with text or beside one, dim
        // near it; corruption comes up beside it, fainter
        float hide = near.x > 0.5 || near.y > 0.5 ? 0.0 : (near.z > 0.5 ? NEAR_TEXT : 1.0);
        float hideCorrupt = near.x > 0.5 ? 0.0 : (near.y > 0.5 ? CORRUPT_BESIDE : 1.0);
        bool corrupt = false; // this cell shows corruption, not the scene
        float cb = 0.0; // corruption's own brightness (it keeps the scene's where that's brighter)
        vec2 pcell = cell; // the cell whose character shows here (torn rows move it)
        vec2 px = fragCoord;
        float chroma = 0.0;
        // a torn band of rows, shifted sideways off the grid, colors split
        if (GLITCH) {
            vec4 ht = slot(t, 400.0, 401.0, into, len);
            float dur = 0.1 + 0.35 * ht.w;
            float r0 = floor(ht.y * rows);
            if (ht.x < 0.45 && into < dur && cell.y >= r0 && cell.y <= r0 + floor(ht.z * 3.5)) {
                float s = (ht.z - 0.5) * 26.0 + 2.0 * (hash(vec2(floor(t * 16.0), cell.y)) - 0.5);
                px.x -= s * CS.x;
                pcell = floor((px - ORG) / CS);
                chroma = 1.0;
            }
        }
        vec2 pcAt = ORG + pcell * CS;
        // a character falling over this pixel: this column's, the one
        // beside where a turning character reaches into this one, or one a
        // jump knocked loose
        vec4 fall = vec4(-1e4);
        float ownSeed;
        vec2 own = FALLING ? fallerIn(cell.x, t, rows, ownSeed) : vec2(0.0, -1.0);
        if (FALLING && hide > 0.0 && fallsNear(fragCoord.y, own))
            fall = fallingAt(fragCoord, cell.x, own.x, own.y, ownSeed);
        int g0 = G_SPACE, g1 = G_SPACE;
        float m = 1.0, b = 0.0;
        vec3 color = PHOSPHOR;
        bool inv = false;
        vec3 mask = ALL_ROWS;
        bool box = false; // in reach of this cell's character's dots
        vec2 lp = px - pcAt - BOX;
        vec2 reach = vec2(0.14, 0.08) * CS + 2.0 * pixelScale();
        if (fall.x > -1e3) {
            g0 = g1 = int(fall.z);
            b = fall.w * hide;
            lp = fall.xy;
        } else if (hideCorrupt > 0.0 && all(greaterThan(lp, -reach)) && all(lessThan(lp, vec2(5.0, 7.0) * PIT + reach))) {
            // only pixels in reach of a character's dots ask what the cell holds
            box = true;
            vec2 shift = vec2(0.0); // the character pushed off its cell, pixels
            float shrink = 1.0;
            float eyeHides = 0.0;
            if (EYE && hide > 0.0) {
                int ge;
                float be;
                vec3 ce, me;
                eyeHides = eyeCell(cellAt + 0.5 * CS, cell, t, ge, ce, be, me);
                if (be > 0.0) {
                    g0 = ge; g1 = ge; b = be; color = ce; mask = me;
                    chroma = 0.0; // a torn band of the scene passes behind the eye
                    if (EYE_GLITCH > 0.0) {
                        vec4 hb = breakBand(cell.y, t);
                        float k = floor(t * BREAK_RATE);
                        if (hb.x < 0.6) { chroma = 1.0; color = mix(color, hb.z < 0.45 ? MAGENTA : CYAN, 0.55); }
                        if (hb.z > 0.9) { inv = true; b = max(b * 0.5, 0.2); }
                        if (hash(cell + k * 0.61) < 0.5 * EYE_GLITCH) { g1 = anyGlyph(hash(cell * 1.1 + k)); m = 1.0; }
                    }
                }
                // a scan line reading down across it: its row inverse, cyan behind
                if (EVENT == 3.0 && abs(cellAt.x + 0.5 * CS.x - EYE_AT.x) < 1.05 * EYE_W * EYE_UNIT) {
                    float sy = EYE_AT.y + mix(-1.25, 1.1, EVENT_T) * EYE_H * EYE_UNIT;
                    float dy = (cellAt.y + 0.5 * CS.y - sy) / CS.y;
                    if (abs(dy) < 0.5) {
                        inv = true;
                        color = HUD_COLOR;
                        b = 0.2;
                        eyeHides = 1.0;
                    } else if (dy < 0.0 && dy > -4.0 && b > 0.0) {
                        color = mix(color, HUD_COLOR, 0.7 * (1.0 + dy / 4.0));
                        b *= 1.0 + 0.5 * (1.0 + dy / 4.0);
                    }
                }
            }
            if (b <= 0.0 && eyeHides < 0.99 && hide > 0.0) {
                // the background: a stream, a hexdump, or the field
                vec3 s = STREAMS ? streamAt(pcell, t, rows, cols) : vec3(-1.0, 0.0, 0.0);
                if (s.x >= 0.0) {
                    g0 = g1 = int(s.x);
                    b = s.y;
                    color = s.z > 1.5 ? AMBER : STREAM;
                } else if (FIELD) {
                    float tick = t * TICK;
                    float k1 = floor(tick), mph = fract(tick);
                    // a stuck row: frozen where it stuck, ghosting
                    bool stuck = GLITCH && hash(vec2(pcell.y, floor(t / 20.0) + 71.0)) < 0.025;
                    if (stuck) k1 = floor(floor(t / 20.0) * 20.0 * TICK);
                    vec2 f1 = fieldAt(pcell, k1);
                    g0 = g1 = int(f1.x);
                    b = f1.y;
                    // the dots flip to the step's new character early in the
                    // step (the same for all pixels: the step before is asked only then)
                    if (mph < MORPH && !stuck) {
                        g0 = int(fieldAt(pcell, k1 - 1.0).x);
                        m = smoothstep(0.0, MORPH, mph);
                    }
                    if (stuck) { color = mix(PHOSPHOR, CYAN, 0.5); b *= 0.8; shift.x += PIT.x * 0.5; }
                }
                b *= 1.0 - 0.75 * eyeHides;
                if (GLITCH) {
                    // a dead column now and then: dark, or one character stuck down it
                    float dc = hash(vec2(pcell.x, floor(t / 37.5) + 73.0));
                    if (dc < 0.012) {
                        if (dc < 0.006) b = 0.0;
                        else { g0 = g1 = dc < 0.009 ? G_BAR : G_SHADE1; b = FIELD_DIM * 1.4; color = PHOSPHOR; }
                    }
                    // inverse cells flickering
                    if (hash(pcell + floor(t * 7.0) * 0.731) < 0.0012) { inv = hash(vec2(floor(t * 23.0), pcell.x)) < 0.7; b = max(b, 0.1); }
                }
                // a character come loose leaves its cell empty
                if (FALLING && own.y >= 0.0 && own.x == pcell.y && pcell.x == cell.x && own.y < LOOSE + 4.0)
                    b *= smoothstep(LOOSE + 3.0, LOOSE + 4.0, own.y);
            }
            // the scene's glitches stay off the eye (it has its own)
            bool onEye = eyeHides > 0.5;
            // colors bursting, corrupted, in a small block now and then
            if (GLITCH && !onEye) {
                vec4 hb = slot(t, 750.0, 421.0, into, len);
                vec2 at = floor(hb.yz * vec2(cols, rows));
                vec2 l = pcell - at;
                if (hb.x < 0.3 && l.x >= 0.0 && l.y >= 0.0 && l.x < 3.0 + 9.0 * hb.w && l.y < 1.0 + floor(hb.w * 2.5) && into < 0.35) {
                    g1 = anyGlyph(hash(pcell + floor(t * 20.0)));
                    m = 1.0;
                    color = hb.w < 0.5 ? MAGENTA : CYAN;
                    b = max(b, 0.16);
                    chroma = 1.0;
                }
                // a ragged patch of corruption somewhere, about one a second
                // (three of them, each in slots of its own)
                for (int i = 0; i < 3; i++) {
                    vec4 hp = slot(t, 240.0, 431.0 + 17.0 * float(i), into, len);
                    float dur = 0.25 + 0.45 * hp.w;
                    if (hp.x < 0.85 && into > 0.3 && into < 0.3 + dur) {
                        vec2 at = floor(hp.yz * vec2(cols, rows));
                        vec2 rad = vec2(2.0 + 7.0 * hp.w, 0.6 + 2.0 * fract(hp.w * 7.0));
                        vec2 d = (pcell - at) / rad;
                        float ragged = 0.7 + 0.6 * hash(vec2(pcell.y, hp.y * 97.0));
                        if (dot(d, d) < ragged && hash(pcell + floor(t * 24.0) * 0.53) < 0.75) {
                            g1 = anyGlyph(hash(pcell * 1.3 + floor(t * 24.0)));
                            m = 1.0;
                            color = hash(pcell + hp.zy * 31.0) < 0.5 ? MAGENTA : CYAN;
                            cb = PATCH_BRIGHT;
                            b *= 0.5; // fainter than a jump's over the eye
                            chroma = 1.0;
                            corrupt = true;
                        }
                    }
                }
            }

            // ---- the cursor stirs it ----
            if (REACT && visible) {
                vec2 mid = pcAt + 0.5 * CS;
                vec2 dv = (mid - cc) / CS.y;
                // near it: brighter, scrambling, shrinking back from it
                float kn = exp(-dot(dv, dv) / 5.0);
                if (kn > 0.02 && eyeHides < 0.99 && !corrupt) {
                    b *= 1.0 + 1.0 * kn;
                    if (hash(pcell + floor(t * 9.0) * 0.37) < 0.3 * kn) { g1 = anyGlyph(hash(pcell + floor(t * 9.0))); m = 1.0; }
                    shrink = 1.0 - 0.35 * kn;
                    shift += normalize(dv + 1e-4) * kn * vec2(0.12, 0.07) * CS;
                }
                if (moved && age < 1.6 && !onEye) {
                    float scramble = 0.0;
                    if (typing || newline) {
                        // a ring of scrambling spreading from the letter typed
                        vec2 from = newline ? pc : cc;
                        float dr = length((mid - from) / CS.y);
                        float ring = 1.0 - smoothstep(0.0, 1.2, abs(dr - age * 26.0));
                        scramble = ring * (1.0 - smoothstep(0.3, 1.2, age));
                        shift += normalize(mid - from + 1e-4) * ring * 0.1 * CS.x;
                        // Enter: the row it left corrupts, healing left to right
                        if (newline && abs(mid.y - pc.y) < 0.5 * CS.y && age < 0.12 + 0.7 * mid.x / res.x) {
                            scramble = 1.0;
                            color = mix(color, MAGENTA, 0.6);
                        }
                        // a few cells around the key corrupt for a moment
                        vec2 dk = (mid - cc) / CS;
                        if (typing && age < 0.22 && abs(dk.x) < 4.5 && abs(dk.y) < 1.5
                            && hash(pcell + seed * 0.37) < 0.35 && hash(pcell + floor(t * 24.0) * 0.53) < 0.8) {
                            g1 = anyGlyph(hash(pcell * 1.9 + floor(t * 24.0)));
                            m = 1.0;
                            color = hash(pcell + seed) < 0.5 ? MAGENTA : CYAN;
                            cb = KEY_BRIGHT;
                            chroma = 1.0;
                            corrupt = true;
                        }
                    } else {
                        // a jump bursts into corruption where it lands, a
                        // ragged patch healing inward (nothing on its way)
                        vec2 d = (mid - cc) / CS.y * vec2(0.6, 1.0);
                        float R = 2.2 * (0.6 + 0.6 * hash(vec2(pcell.y, seed))) * (1.0 - smoothstep(0.2, 0.75, age));
                        if (length(d) < R && hash(pcell + floor(t * 24.0) * 0.53) < 0.9) {
                            g1 = anyGlyph(hash(pcell * 1.7 + floor(t * 24.0)));
                            m = 1.0;
                            color = hash(pcell + seed) < 0.5 ? MAGENTA : CYAN;
                            cb = LAND_BRIGHT;
                            chroma = 1.0;
                            corrupt = true;
                        }
                    }
                    if (scramble > 0.01 && !corrupt && hash(pcell + floor(t * 24.0) * 0.53) < scramble) {
                        g1 = anyGlyph(hash(pcell * 1.7 + floor(t * 24.0)));
                        m = 1.0;
                        b = max(b, 0.13 * scramble);
                    }
                }
            }

            b = corrupt ? max(b * hide, cb * hideCorrupt) : b * hide;
            vec2 boxMid = vec2(2.5, 3.5) * PIT;
            lp = (lp - shift - boxMid) / shrink + boxMid;
        }
        // ---- draw it: one character's dots ----
        if (b > 0.0 || (LCD && box)) {
            vec3 dm = dotMatrix(lp, g0, g1, m, pcell, inv, mask);
            vec3 light = color * (b * (dm.x + 0.3 * dm.z));
            if (chroma > 0.0 && b > 0.0) {
                // colors split: red and blue drawn a little aside
                float o = 2.0 * pixelScale();
                float rr = dotMatrix(lp + vec2(o, 0.0), g0, g1, m, pcell, inv, mask).x;
                float bb = dotMatrix(lp - vec2(o, 0.0), g0, g1, m, pcell, inv, mask).x;
                light = b * vec3(rr * color.r, dm.x * color.g, bb * color.b) * 1.3;
            }
            if (LCD && box) light += PHOSPHOR * LCD_DOTS * dm.y * hide;
            scene += light;
        }

        if (EYE) {
            // the iris's light, soft, behind every cell between the lids (text too)
            vec2 u = (fragCoord - EYE_AT) / EYE_UNIT;
            vec2 v = u - GAZE;
            v.x /= 1.0 - 0.28 * min(abs(GAZE.x) / EYE_W, 1.0);
            float r = length(v) / IRIS_R;
            // beyond, under half a level of 255
            if (r < PUPIL + 2.0 && abs(u.x) < EYE_W) {
                vec2 slope, open;
                vec2 lid = lidsAt(u.x, slope, open);
                float edge = min(smoothstep(0.0, 0.04, u.y - lid.x), smoothstep(0.0, 0.04, lid.y - u.y));
                scene += (1.0 - 0.75 * step(0.5, near.x + near.y)) * IRIS * BACKLIGHT * smoothstep(PUPIL - 0.05, PUPIL + 0.1, r) * exp(-max(r - PUPIL, 0.0) * 2.2) * edge;
            }
        }

        // the readout under the eye
        if (EYE && HUD) {
            float rr = floor((EYE_AT.y + (EYE_H + 0.34) * EYE_UNIT - ORG.y) / CS.y);
            if (cell.y == rr) {
                float j = cell.x - floor((EYE_AT.x - ORG.x) / CS.x) + 8.0;
                vec2 at = visible ? floor((cc - ORG) / CS) : vec2(0.0);
                float locked = jump && age < 1.5 ? step(0.5, fract(age * 3.0)) + 0.5 : 0.0;
                int gr = readout(j, at, locked, drowsy >= 1.0);
                if (gr >= 0) {
                    vec3 rd = dotMatrix(fragCoord - cellAt - BOX, gr, gr, 0.0, cell, false, ALL_ROWS);
                    scene += HUD_COLOR * 0.2 * rd.x * hide;
                }
            }
        }
        // a slow vignette, the display's edges darker
        vec2 uv = fragCoord / res - 0.5;
        scene *= 1.0 - 0.55 * smoothstep(0.25, 0.75, length(uv * vec2(1.0, 0.8)));
    }
    // the scene in place of the background; a panel an app paints lighter
    // keeps its lift over it, a darker one (btop's black) lets it through
    vec3 col = mix(col0, scene + max(col0 - bg, 0.0), empty * dark);
    // the cursor stage's reticle: light over the scene
    if (reticle) col = mix(bg, scene, dark) + src.rgb;
    fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
