---
name: fx-trim
description: Make a Ghostty FX preset cheaper while keeping its look. Use when a preset is over budget or a trim is asked for, and before a new preset's first measurement.
---

# Trim a preset

The user judges a trim by two things: the watts it saves, and whether they can see it. Offline tools answer both before the user looks at anything: `bench` ranks the cost, `look` tells whether it shows. The reference for what costs and why is [Performance](../../../shaders/fx/README.md#performance); read it before step 2.

## 1. Quiet GPU

`bench` refuses while Ghostty shows an effect, as the shared GPU swings its times by half. Note the preset Ghostty runs (`head -1 ~/.config/ghostty/fx.conf`), ask the user to switch effects off for the bench, then `bin/ghostty-fx off`. Check no measurement runs (`pgrep -fl "compare-power[.]py run"`).

Done when `bench` runs without `--shared`.

## 2. Where it costs

Read the shader's `// Trims` note first, where it has one: what is in, what gained nothing, what showed and what the user turned down. Try one of those again only with a reason the note does not cover, and say so.

Bench at the built-in display's size on a screen with text: `look`'s scenes (`look_scenes()` in `tools/shader.py`) at 3456 × 2160, `--scale 2 --image <png>`. Compare with `--rounds 3` or more; a single run varies by 10 to 15%.

- Each part's switch off (`<id>:PART=false`) gives its work and its share of the register pressure together; a copy with the part's call guarded by a test no pixel passes gives the share of its code alone.
- `blank` is the floor every effect pays; every part off is the preset's own floor.
- Trial copies live in your scratch folder and go to `bench` as files (`trial.glsl`, `trial.glsl:PART=false`), never into `shaders/fx/`, which Ghostty, `check` and other sessions read. In zsh, pass lists of files as arrays (`trials=($S/g_*.glsl)`, then `$trials`) and write `${A}:PART` with braces: `$A:A` is a zsh modifier.
- Bench a few presets with measured watts beside it (their `// Power` headers) to turn the busy share into an estimate.

Done when you have a table of each part's cost and the floor, from medians of rounds.

## 3. Exact trims

Skip work where it cannot show: bounds before costly math, layers front to back where one covers a pixel whole, no reads where the result changes by less than a level. Rolled loops and other reshaping: bench each, as what pays in one preset gains nothing in the next. Check each with `look <id> --base HEAD --file <trial>`.

Done when every kept change comes out "identical" (also with the cursor moving and in each shape) and benches faster in the median of rounds.

## 4. Visible trims

Each trim that changes pixels becomes a switch of its own, defaulting to the look as it is: `const bool FAR_BOKEH = true; // the dim blurred organisms far behind`. The name is the label the user reads in the alert ("Parts 2: without far bokeh"): two or three words naming what goes. Run `look <id>:NAME=false` on each; it writes a page for every trim short of "identical" and prints its `file://` link.

- "the same to the eye" or "unsure": a candidate for the user's live look.
- "shows": drop it; its page goes in your report, so the user can still judge a borderline one.

Done when each trim has a verdict and a cost, and only "same" and "unsure" ones remain in the shader.

## 5. Hand over

1. Checks and tests (AGENTS.md), then commit: `perf(<id>): …` for exact trims, `feat(<id>): switch for …` for a switch. On a preset not yet released, keep them as their own commits until measured, and offer to fold them into the preset's commit afterwards.
2. Set Ghostty up for the live look, one trim at a time: the user judges each trim on its own, as a preset with every trim off at once looks bare. Name the switches in the shader, `// ghostty-fx-parts: DIAGONAL CAUSTICS FAR_BOKEH`, so Ctrl+Shift+Cmd+C and X step through them one by one; then `bin/ghostty-fx <id>`, `bin/ghostty-fx parts <first>=false`, `bin/ghostty-fx parts toggle`, so the base shows and V brings the first trim. Several trims at once only when the user asks for one. A change in the shader compares with E (edited against pushed). With nothing to look at, select the preset the user had before.
3. The measurement: `/fx-measure`, its pre-flight and its command, with each switch as its own case beside the preset (`<id> <id>:A=false <id>:B=false`).
4. Update the shader's `// Trims` note (above its parts, as in `shaders/fx/acid.glsl`; start one where it is missing), each trim on a line: in, open, no gain, shows, turned down live, and what is left, with watts or the share of the GPU. Record the failures too: the commits only show what worked. The user's live verdict goes in when it comes.
5. Report as AGENTS.md's "Talking cost" asks: per trim, the busy share saved and the estimate in watts, the `look` verdict, and what is left over budget with what each further cut would cost the look. End it with the pages to look at, the user's starting point for checking a trim by eye or a verdict of `look`: every page `look` printed in this session, kept and dropped trims alike, each as its `file://` link on a line of its own, ending in `index.html` and with nothing after it, then `look/index.html`, the overview of what is still to check.

Done when Ghostty shows what the user should look at (or what they had), and the report and the shader's `// Trims` note name each trim with its cost and verdict.
