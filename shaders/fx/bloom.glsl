// ghostty-fx: Bloom
// ghostty-fx-font: Nova FX; 2x 17.5 pt; 1x 23.5 pt; file fonts/NovaFX.ttf
// ghostty-fx-theme: themes/bloom
// ghostty-fx-accent: purple
// ghostty-fx-config: adjust-cell-height = 7%
// ghostty-fx-cursor: cursor/teleport.glsl
// Power (GPU over effects off; M5 Pro, December 2026; code 66769b5d; see fx/README.md, Battery cost):
// external 0.54 W; built-in 2.79 W.
// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):
// external 0.20 W; built-in 3.26 W.
// source: https://gist.github.com/qwerasd205/c3da6c610c8ffe17d6d2d3cc7068f17f
// credits: https://github.com/qwerasd205
// Golden spiral samples, [x, y, weight] weight is inverse of distance.
const vec3[24] samples = {
  vec3(0.1693761725038636, 0.9855514761735895, 1),
  vec3(-1.333070830962943, 0.4721463328627773, 0.7071067811865475),
  vec3(-0.8464394909806497, -1.51113870578065, 0.5773502691896258),
  vec3(1.554155680728463, -1.2588090085709776, 0.5),
  vec3(1.681364377589461, 1.4741145918052656, 0.4472135954999579),
  vec3(-1.2795157692199817, 2.088741103228784, 0.4082482904638631),
  vec3(-2.4575847530631187, -0.9799373355024756, 0.3779644730092272),
  vec3(0.5874641440200847, -2.7667464429345077, 0.35355339059327373),
  vec3(2.997715703369726, 0.11704939884745152, 0.3333333333333333),
  vec3(0.41360842451688395, 3.1351121305574803, 0.31622776601683794),
  vec3(-3.167149933769243, 0.9844599011770256, 0.30151134457776363),
  vec3(-1.5736713846521535, -3.0860263079123245, 0.2886751345948129),
  vec3(2.888202648340422, -2.1583061557896213, 0.2773500981126146),
  vec3(2.7150778983300325, 2.5745586041105715, 0.2672612419124244),
  vec3(-2.1504069972377464, 3.2211410627650165, 0.2581988897471611),
  vec3(-3.6548858794907493, -1.6253643308191343, 0.25),
  vec3(1.0130775986052671, -3.9967078676335834, 0.24253562503633297),
  vec3(4.229723673607257, 0.33081361055181563, 0.23570226039551587),
  vec3(0.40107790291173834, 4.340407413572593, 0.22941573387056174),
  vec3(-4.319124570236028, 1.159811599693438, 0.22360679774997896),
  vec3(-1.9209044802827355, -4.160543952132907, 0.2182178902359924),
  vec3(3.8639122286635708, -2.6589814382925123, 0.21320071635561041),
  vec3(3.3486228404946234, 3.4331800232609, 0.20851441405707477),
  vec3(-2.8769733643574344, 3.9652268864187157, 0.20412414523193154)
  };

// Ghostty 1.4 updates the style from terminal state but the rect from the
// last rendered cursor glyph. During a mode switch they need not agree.
// At font-size 20 a block is about 12 x 26.4 points. The FX page replaces
// this calibration with its layout's cursor height at 1x.
// A letter's width and line height, in em.
const vec2 FONT_EM = vec2(0.5615, 1.394);
const float CURSOR_HEIGHT_1X = 20.0 * FONT_EM.y;
bool fitsCursor(vec2 pixels, float scale) {
  if (min(pixels.x, pixels.y) < 1.0) return false;
  float height = CURSOR_HEIGHT_1X * scale;
  float width = height * FONT_EM.x / FONT_EM.y;
  // Allow whole-pixel rounding even in a small preview. Its bar is 2px.
  bool cellWidth = abs(pixels.x - width) <= max(0.5, width * 0.25) ||
                   abs(pixels.x - 2.0 * width) <= max(0.5, width * 0.5);
  bool fullHeight = abs(pixels.y - height) <= height * 0.265;
  float thin = height * 0.15;
  return (fullHeight && (cellWidth || pixels.x <= max(2.0, thin))) ||
         (pixels.y <= max(1.0, thin) && cellWidth);
}

float bloomScale() {
  bool one = fitsCursor(iCurrentCursor.zw, 1.0);
  bool two = fitsCursor(iCurrentCursor.zw, 2.0);
  if (one != two) return one ? 1.0 : 2.0;
  // A 24px underline could cover two 1x cells or one 2x cell. Use the
  // previous glyph on this surface to resolve it, or replace a missing rect.
  one = fitsCursor(iPreviousCursor.zw, 1.0);
  two = fitsCursor(iPreviousCursor.zw, 2.0);
  if (one != two) return one ? 1.0 : 2.0;
  // With neither glyph decisive Ghostty supplies no backing scale. Retain
  // the normal single-cell Retina underline and the old startup default.
  return 2.0;
}

// Filled cells (a block cursor, a search hit, a tag in tmux) are lit all over, so
// their own glow burned them white, letter and all. Where more of the
// surroundings is bright than letters ever fill, the glow falls to FILL_GLOW. A
// dim panel hardly counts. But round bold letters surround their insides as much as
// that, and where the glow fell away in there they were black holes on a dim panel (a
// selection): a pixel as bright as such a panel (PANEL) keeps more of it, PANEL_GLOW.
const vec2 FILLED = vec2(0.52, 0.72); // the bright share, from where it falls to where it has
const float FILL_GLOW = 0.12;
const vec4 PANEL = vec4(0.11, 0.15, 0.28, 0.36); // brightness: from, whole, to there, gone
const float PANEL_GLOW = 0.35;

float lum(vec4 c) {
  return 0.299 * c.r + 0.587 * c.g + 0.114 * c.b;
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = fragCoord.xy / iResolution.xy;

  vec4 color = texture(iChannel0, uv);

  // the spiral sized in points, so the glow is as wide on Retina as at 1x;
  // there its 24 taps, twice as far apart on text twice as sharp, showed as
  // grain, copies of single strokes. So the spiral turns a quarter further for
  // each pixel of a 2x2 block, and the block shares its sums (through the
  // screen-space derivatives): 96 taps for the cost of 24, at any scale.
  float ps = bloomScale();
  vec2 step = vec2(1.414 * ps) / iResolution.xy;
  vec2 cell = mod(floor(fragCoord), 2.0);
  float turn = (cell.x + 2.0 * cell.y) * 1.5708;
  mat2 rot = mat2(cos(turn), sin(turn), -sin(turn), cos(turn));

  vec4 glow = vec4(0.0);
  float lit = 0.0, all = 0.0;
  for (int i = 0; i < 24; i++) {
    vec3 s = samples[i];
    vec4 c = texture(iChannel0, uv + rot * s.xy * step);
    float l = lum(c);
    all += s.z;
    if (l > 0.2) {
      glow += l * s.z * c * 0.2;
      lit += s.z * min((l - 0.2) * 3.0, 1.0);
    }
  }
  // the block's sum, over four pixels: the same glow, from four turns
  vec2 side = vec2(cell.x == (dFdx(cell.x) > 0.0 ? 0.0 : 1.0) ? 1.0 : -1.0,
                   cell.y == (dFdy(cell.y) > 0.0 ? 0.0 : 1.0) ? 1.0 : -1.0);
  vec4 pair = 2.0 * glow + side.x * dFdx(glow);
  float litPair = 2.0 * lit + side.x * dFdx(lit);
  float share = (2.0 * litPair + side.y * dFdy(litPair)) / (4.0 * all);
  float here = lum(color);
  float panel = smoothstep(PANEL.x, PANEL.y, here) * (1.0 - smoothstep(PANEL.z, PANEL.w, here));
  float keep = mix(1.0, mix(FILL_GLOW, PANEL_GLOW, panel), smoothstep(FILLED.x, FILLED.y, share));
  color += (2.0 * pair + side.y * dFdy(pair)) / 4.0 * keep;

  fragColor = color;
}
