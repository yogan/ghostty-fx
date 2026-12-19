---
name: fx-release
description: Release Ghostty FX presets or tooling to main, checked, tidied and pushed from fx-rc. Use when the user asks to release something or to push it to main.
---

# Release

Branches stack `main` ← `fx-rc` ← `fx-candidates`; the live checkout stays on `fx-candidates`. A release pushes `fx-rc` to `main`. Background: [Release candidates](../../../shaders/fx/README.md#battery-cost).

The user's request to release is their yes to push what they named: carry the release through to the push yourself.

## 0. Gather

Put on `fx-rc` what the user named, and only that: `python3 tools/rc.py promote <preset>` for a preset still on `fx-candidates`, `python3 tools/rc.py sink <commit>...` for other commits (tooling, a trim, its data), in their order. `python3 tools/rc.py status` shows the stack.

Done when `git log --oneline origin/main..fx-rc` holds what the user named and nothing else.

## 1. Ready

Run `python3 tools/rc.py status`. Commits that change no preset (tooling, docs) need only the checks below. Every release candidate is ready when:

- **Kept on both displays:** its newest runs are profiles (`compare-power.py keep`), so `compare-power.py gaps` shows *measured* on `builtin` and `external`, and `trials` shows nothing newer. A display it could not be measured on is named in the data commit's message.
- **Within budget, or accepted:** about ≤ 3 W built-in for an everyday preset, or the user has accepted its cost.
- **Headers current:** `python3 tools/shader.py headers` changes nothing.
- **Checks pass:** `python3 tools/shader.py check` and `uv run -q --with moderngl python3 -m unittest discover -s tests -q`.
- **Previews compile:** `.claude/skills/fx-measure/page-check.py --presets <ids>` prints `ok` for each.

An unkept trial or a missing display sends you to `/fx-measure` first.

To release only some of them, `python3 tools/rc.py demote <preset>` moves the others back to `fx-candidates`; a commit it keeps on `fx-rc` because it changed more than that preset gets reworded or split by hand.

Done when every release candidate meets all five, or the user decides otherwise.

## 2. Name and place

For each release candidate, before anything else goes to main:

- **Name:** the id (file `shaders/fx/<id>.glsl`, its line in `order`), the display name (`// ghostty-fx: <Name>`), its row in the README's cursor table, its cursor shaders' first lines (`// ghostty-fx cursor: <name> (<Name>)`) and every other mention (`git grep -i` on the id and the name, profiles aside) agree. An id that no longer fits the name (`bio-abyss` for Abyss) is a question for the user: rename it now, as it is fixed once released (state files, Hammerspoon bindings and other Macs know presets by id). A rename moves the file, its `order` line, its `refs/fx-base/<id>` and the profiles' keys (`git mv`, then the `tools/power-*.json` of this release).
- **Place:** show the user `shaders/fx/order` and ask where the preset goes in the rotation; `promote` put it at the end. `python3 tools/rc.py place <id> --after <other id>` moves it on both branches.

Done when the user has confirmed each preset's name and place, and `fx-rc` has them.

## 3. Tidy

`fx-rc` is unpushed history: fold fixups into the commit they fix (`rc.py sink --into`), one logical change per commit, preset commits as `feat(<id>): …` and data as `data: …`. Check `git log` and `git status -sb` first: another session may be working in this checkout.

Done when `git log --oneline origin/main..fx-rc` reads as the release notes.

## 4. Push

Show `git log --oneline origin/main..fx-rc`; it includes everything on local `main` not pushed yet. When it holds only what the user asked to release, push: `git push origin fx-rc:main`. When it holds more (another session's commits, local `main` ahead), name the extra commits and ask before pushing.

After the push:

1. `git fetch . fx-rc:main` moves local `main` without checking it out.
2. `fx-candidates` already sits on top of it.
3. `python3 tools/rc.py status` now shows no release candidates. The ref hook rebuilds the FX page, where the released presets join the others.

Done when `origin/main` equals `fx-rc` and `rc.py status` lists no release candidates.
