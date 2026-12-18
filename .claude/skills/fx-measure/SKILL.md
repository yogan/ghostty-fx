---
name: fx-measure
description: Measure Ghostty FX presets' live GPU power and report the result. Use when a preset needs measuring (a release candidate's trial, a new or edited preset, an optimization), or when a measurement run has just finished.
---

# Measure presets

A run takes the user's own terminal (root) for up to an hour or more, often while they are away. The deal: they start it, an ntfy message tells them when it ends, and when they come back the FX page shows the result graphically and you give a summary with recommendations here. Background: [Battery cost](../../../shaders/fx/README.md#battery-cost).

## 1. Reuse

Run `python3 tools/compare-power.py trials` and `python3 tools/compare-power.py gaps`. A current trial (not stale) or a *measured* gap already answers for that preset and display; measure only the rest. `tools/paired-runs/` holds every run, kept or not.

Done when you know, per preset and display, whether a run is needed.

## 2. Pre-flight

While the GPU is still free:

- `python3 tools/shader.py check` and `uv run -q --with moderngl python3 -m unittest discover -s tests -q`.
- The page's WebGL previews of the presets to measure: `python3 tools/shader.py page -o <scratch>/page.html`, then `uv run -q --with playwright python .claude/skills/fx-measure/page-check.py <scratch>/page.html --presets <ids>`.

Done when both checks pass and every chain of those presets prints `ok`.

## 3. The command

Give the user, for their terminal (run from the repo root):

```
sudo -v && caffeinate -di python3 tools/watch-power.py --setup both --fill --presets <ids>
```

`--setup both` measures with the monitors, then on the built-in display. `--fill` skips what step 1 found measured. Leave out `--presets` to fill every gap.

## 4. Observe

From the start until the run ends, the GPU stays idle: no previews, benches, page builds, commits or rebases (moving refs rebuilds the page).

- Start a background wait, `while pgrep -f "compare-power.py run" >/dev/null; do sleep 15; done`, so its exit wakes you when the run ends.
- `watch-power.py` sends the ntfy messages itself: one when the run ends, with the results (`compare-power.py summary`: watts per preset and display, against the figures before and the budget), one when it stays paused for a minute. When the user asks, read the progress from `~/.config/ghostty/fx-measure.js`. Its `paused` field gives the reason, e.g. tmux showing another window than `fx-measure`; tell them what brings it back.

Done when no `compare-power.py run` process is left.

## 5. Put it on the page

Every run ends on the FX page: that is what the user measures for.

- A release candidate's run shows there on its own, as a trial beside its base.
- Every other measured preset's run is kept right away, no asking: `python3 tools/compare-power.py keep --presets <ids> --name <name>`, then `python3 tools/shader.py headers`, and a `data: …` commit (the commit's hook rebuilds the page). Name the preset's change in `--name` (`keep` refuses a name and date whose profile holds another run).

Done when the page, rebuilt after the commit, shows each measured preset's new figures on every display measured.

## 6. Report

The Measurements tab shows the same graphically. In chat, give:

- **A table** per preset: trial against base (`compare-power.py trials`), or the new run against its previous figures (the profile it replaced) or pushed for an edited preset, plain and with accents, on both displays, with the change in W and %.
- **The verdict** against the budget: about ≤ 3 W built-in for an everyday preset. When something moved a lot, name the cause the readings show: GPU busy share and clock from the run's comparison (a GPU near its limit clocks up, and power climbs faster than the work).
- **Recommendations:** keep, trim, or hold. A trim that changes the look needs the user's yes; name the parts and what each would save, in W and % (never in ms per frame, see [Talking cost](../../../AGENTS.md)).

Done when every measured preset and display is in the table and has a recommendation.

## 7. Keep a release candidate's trial

Only with the user's yes, as it replaces the base the trial compares against:

1. `keep` and `headers` as in step 5, and a `data: …` commit.
2. A release candidate's data belongs on `fx-rc`: `python3 tools/rc.py sink`.

Done when the kept profiles and headers are committed on the right branch.
