Ghostty FX: full-screen effect shaders for Ghostty, switched by `bin/ghostty-fx`, with Hammerspoon glue in `hammerspoon/ghostty_fx.lua`. Setup and layout: [README.md](README.md).

**Live wiring:** Ghostty runs this checkout: `~/.config/ghostty/shaders` links to `shaders/`, so whatever branch is checked out is what Ghostty shows. The state files `ghostty-fx` writes (`fx.conf`, `fx-state.js`, `fx-measure.js`, `fx.power`, `fx.display`, `fx-run/`, `fx-theme/`) stay in `~/.config/ghostty/`, outside the repo.

**Shared checkout:** other sessions work in this checkout at the same time: stage files by name (`git add <file>`, never `commit -a`), and stop only processes you started, by their PID (`caffeinate` too).

**Checks**, from the repo root: `python3 tools/tests.py`, all tests, `shader.py check`, `bold.py --hold` and `readable.py --hold` in about 30 seconds. `bold.py` fails where bold closes the gaps in a font's letters: give the font a bold face; and where a font new here has no italics: look at the slanted ones, then list it (`SLANTED`) or make them upright. `readable.py` fails where a preset loses more dim letters than its limit (`tools/readable-limits.json`): dim the scene behind text; raise a limit (`--keep`) only when the user accepts it. `.githooks/pre-commit` runs its `--quick` on what is staged and refuses a commit that fails; fix the cause, never `--no-verify`.

**Changing a shader:** see [Changing a shader](shaders/fx/README.md#changing-a-shader) for the offline preview and the macOS coordinate, long-uptime and transparency pitfalls, and "What costs" there before any seam, halo or other treatment that keeps text readable over a bright effect.

**Making a preset cheaper**, or a new preset before its first measurement: `/fx-trim` (`bench` on a quiet GPU, `look` before the user compares anything live).

**A preset's colors or font**, new or changed: `/fx-look` (candidates to pick from, `readable.py`, screenshots of every app in every variant).

**Focus shows in the cursor:** in every preset a block with focus is filled and one without is hollow, so a lure, pane or inverted cell keeps a visible fill and the letter readable. Check with `tools/cursors.py <id>` (every shape, in the shell and in nvim); details under "Focus is the block's fill" in [Changing a shader](shaders/fx/README.md#changing-a-shader).

**Hidden cursor:** Ghostty passes the cursor (and with it every shader's scale) only while one is drawn; screenshots from an app that hides it can show the old display's scale. Claude Code shows it with `CLAUDE_CODE_ACCESSIBILITY=1` (see `pixelScale()` in [shaders/fx/README.md](shaders/fx/README.md)).

**Marked text** comes from other apps' configs: tmux, fish, nvim and Claude's statusline draw "markers", theme colors moved a few steps in blue, which the presets' `MARKERS` tables detect; `shaders/fx/themes/catppuccin` lists them too, for presets with a theme. A marker change touches those configs too: your dotfiles, or wherever these apps are configured. For this user: `~/env` (`.tmux.conf`, `.config/fish/conf.d/glow.fish`, `.claude/hooks/statusline.js`) and `~/dotfiles/nvim`.

A preset's power or battery cost, a new preset, or the FX page (live previews, measured cost, applying a preset): see [Battery cost](shaders/fx/README.md#battery-cost).

**Themes:** a preset's colors reach the user's running tmux, nvim and fish; develop against programs of your own, see [A preset's own colors](shaders/fx/README.md#a-presets-own-colors).

**Measuring** live GPU power is one tool chain: `tools/watch-power.py` → `compare-power.py` → `shader.py measure`, for an optimization, a check of a new effect and an FX page update alike. When a measurement needs something new, extend these tools: one sampler keeps every result comparable and importable into the FX page. The user runs them in their own terminal (root); give them the command. Offline `shader.py bench` timings rank shaders, never stand in for watts.

**Talking cost with the user:** never in milliseconds per frame; they mean nothing to them. Give watts where measured, otherwise the GPU's busy share (`bench` prints it as "% of a second at 120 fps"), and always in relation: "+0.2 W, 7% more than without it", "about 3% more GPU than Synthwave without the moon". Milliseconds stay in code, commits and tool output.

- While a run is going (`pgrep -fl "compare-power.py run"`), keep the GPU idle: no previews, benches or page builds, and no commits or rebases either, as the hook below rebuilds the page whenever refs move (`pre-commit` refuses commits then).
- Measuring scenes open files only in `tools/measure-scene/`.

**After a long run** (the user gets an ntfy message from `watch-power.py`, which also rebuilds the FX page): put every measured preset on the FX page without asking (a release candidate's trial shows there on its own; any other run is kept, see `/fx-measure`), then give them a summary in chat, each measured preset against its base (`compare-power.py trials`) or its pushed version, on both displays, and recommendations: what to keep, what is over budget (about ≤ 3 W built-in for everyday presets) and which trims would keep the look. The FX page shows the same graphically. Skill: `/fx-measure`.

**Reuse** before asking for a run: `tools/paired-runs/` (local, untracked) and `tools/power*.json` may already hold the answer.

**The FX page** takes kept figures only through `compare-power.py profile` (or `keep`), `shader.py headers` and `shader.py page`: right after the run for any measured preset, and for a release candidate, whose newer runs show there on their own as trials beside its base, once the user keeps the trial. A kept change to a preset's look or cost is finished when the FX page and headers are updated from runs on both displays, or when its commit names the display still showing older figures. The page is a local file, `~/Documents/claude-artifacts/ghostty-fx/ghostty-fx.html`, rebuilt by `.githooks/reference-transaction` whenever refs move (enable per clone: `git config core.hooksPath .githooks`).

**Commits:** `type(scope): subject`, imperative, under about 60 characters. The scope names the area (`page`, `measure`, `alert`, a preset id) or is left out, and new runs and profiles are `data`. The repo is the project, so subjects start with the change itself. The `type(ghostty): FX …` subjects up to `47e8980` date from the `~/env` repo.

**Releasing:** a preset is released once pushed (`@{u}`); until then `ghostty-fx` and the page show it as new or edited. Branches stack `main` ← `fx-rc` ← `fx-candidates`: release candidates on `fx-rc` (pushable to `origin/fx-rc`), the other candidates on the local `fx-candidates` (upstream `origin/main`, `pushRemote = no-push`), which the live checkout runs. Development in the worktree `~/src/ghostty-fx-looks` happens on `looks`, which sits on top of `fx-candidates` and reaches it by fast-forward only: rebase `looks` onto it, then `python3 tools/rc.py land` runs all tests and fast-forwards the live checkout; no cherry-picks between the two. After `rc.py` rewrote `fx-candidates`, reset a `looks` without commits of its own to it. Move commits between them with `tools/rc.py` (`promote`, `demote`, `sink`), never by checking out another branch here. A request to release ("release this", "push it to main") is the yes for that push: carry it out with `/fx-release`, which pushes `fx-rc` to `main`. See [Release candidates](shaders/fx/README.md#battery-cost).
