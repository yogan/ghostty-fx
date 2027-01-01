"""Release candidates: the branch stack main <- fx-rc <- fx-candidates.

fx-rc holds the presets about to be released (pushable, to work on them from
another Mac); fx-candidates, on top, the other candidates, and is what the
live checkout runs. A preset is a release candidate while its code on fx-rc
differs from what is pushed (compare-power.py's candidates()).

  status            the stack, the release candidates and their trials
  sink [COMMIT...]  move commits (default HEAD) from fx-candidates down onto
                    fx-rc; --into REV folds them into that fx-rc commit instead
                    (--reword: with the moved commit's message)
  promote PRESET    make a candidate a release candidate: one commit on fx-rc
                    with the preset as fx-candidates has it, and fx-candidates
                    rewritten on top without it, its tip tree unchanged
  demote PRESET     the reverse: fx-rc without it, one commit adding it back
                    at the bottom of fx-candidates (to release the others)
  place PRESET      its place in order (--after ID), in every commit of both
  land              from the worktree on looks: all tests, then fx-candidates in
                    the live checkout fast-forwarded to it

Every command but land needs fx-candidates checked out and a clean tree; it leaves
the old tip as refs/backup/fx-candidates-<time>. Nothing is pushed.
"""

import argparse
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
RC, CANDIDATES, MAIN = "fx-rc", "fx-candidates", "main"
LOOKS = "looks"
# a measuring run itself, not a shell or another pgrep that only names it (as in .githooks/pre-commit)
MEASURING = r"^[^ ]*([Pp]ython[0-9.]*|sudo|uv) .*compare-power[.]py run"
DOCS = ("shaders/fx/README.md", "README.md")  # each has a table with a row per preset


def git(*args, input=None, env=None, check=True):
    done = subprocess.run(["git", *args], cwd=ROOT, input=input, capture_output=True, text=True,
                          env={**os.environ, **(env or {})})
    if check and done.returncode:
        raise SystemExit(f"git {' '.join(args)}: {done.stderr.strip()}")
    return done.stdout.strip()


def show(rev, path):
    done = subprocess.run(["git", "show", f"{rev}:{path}"], cwd=ROOT, capture_output=True, text=True)
    return done.stdout if done.returncode == 0 else None


def campaign():
    import importlib.util

    spec = importlib.util.spec_from_file_location("compare_power", ROOT / "tools/compare-power.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def ready():
    """fx-candidates checked out, clean, stacked on fx-rc, which is on main."""
    if git("symbolic-ref", "--short", "HEAD", check=False) != CANDIDATES:
        raise SystemExit(f"check out {CANDIDATES} first")
    if git("status", "--porcelain", "--untracked-files=no"):
        raise SystemExit("the tree has changes: commit them first")
    for low, high in ((MAIN, RC), (RC, CANDIDATES)):
        if subprocess.run(["git", "merge-base", "--is-ancestor", low, high], cwd=ROOT).returncode:
            raise SystemExit(f"{high} is not on top of {low}: restack first")
    if subprocess.run(["pgrep", "-f", MEASURING], capture_output=True).returncode == 0:
        raise SystemExit("a measurement is running: wait for it (moving refs rebuilds the page)")


def land(_):
    """What is committed on looks, once all tests pass, into the live checkout.
    By fast-forward only, so what Ghostty runs then is what was tested."""
    if git("symbolic-ref", "--short", "HEAD", check=False) != LOOKS:
        raise SystemExit(f"run this in the worktree on {LOOKS}")
    if git("status", "--porcelain", "--untracked-files=no"):
        raise SystemExit("the tree has changes, so the tests would not test what is committed: commit them first")
    head = git("rev-parse", "HEAD")
    if head == git("rev-parse", CANDIDATES):
        raise SystemExit(f"{CANDIDATES} is there already")
    if subprocess.run(["git", "merge-base", "--is-ancestor", CANDIDATES, head], cwd=ROOT).returncode:
        raise SystemExit(f"{LOOKS} is not on top of {CANDIDATES}: rebase it first")
    if subprocess.run(["pgrep", "-f", MEASURING], capture_output=True).returncode == 0:
        raise SystemExit("a measurement is running: wait for it (moving refs rebuilds the page)")
    # "worktree <path>", "HEAD <sha>", "branch <ref>" for each
    places = [block.splitlines() for block in git("worktree", "list", "--porcelain").split("\n\n")]
    live = next((lines[0].removeprefix("worktree ") for lines in places if f"branch refs/heads/{CANDIDATES}" in lines), None)
    if not live:
        raise SystemExit(f"no checkout is on {CANDIDATES}")
    if subprocess.run([sys.executable, ROOT / "tools/tests.py"], cwd=ROOT).returncode:
        raise SystemExit("nothing moved")
    if git("rev-parse", "HEAD") != head or git("status", "--porcelain", "--untracked-files=no"):
        raise SystemExit("the checkout changed during the tests (another session?): nothing moved, run it again")
    print(git("-C", live, "merge", "--ff-only", head))


def backup():
    ref = f"refs/backup/{CANDIDATES}-{time.strftime('%Y%m%dT%H%M%S')}"
    git("update-ref", ref, CANDIDATES)
    return ref


INDEX = {"GIT_INDEX_FILE": tempfile.mktemp()}


def tree(base, changes):
    """base's tree with changes {path: text, or None to remove} applied."""
    git("read-tree", base, env=INDEX)
    for path, text in changes.items():
        if text is None:
            git("update-index", "--force-remove", path, env=INDEX)
        else:
            blob = git("hash-object", "-w", "--stdin", input=text)
            git("update-index", "--add", "--cacheinfo", f"100644,{blob},{path}", env=INDEX)
    return git("write-tree", env=INDEX)


def commit(tree_id, parent, message, like=None):
    """A commit of tree_id on parent; with like, that commit's author and dates."""
    stamp = {}
    if like:
        f = git("log", "-1", "--format=%an%x00%ae%x00%aI%x00%cn%x00%ce%x00%cI", like).split("\0")
        stamp = dict(GIT_AUTHOR_NAME=f[0], GIT_AUTHOR_EMAIL=f[1], GIT_AUTHOR_DATE=f[2],
                     GIT_COMMITTER_NAME=f[3], GIT_COMMITTER_EMAIL=f[4], GIT_COMMITTER_DATE=f[5])
    return git("commit-tree", tree_id, "-p", parent, input=message, env=stamp)


def treeid(rev):
    return git("rev-parse", f"{rev}^{{tree}}")


def preset_parts(rev, preset):
    """A preset's shader and the cursor shaders it names, its name, as rev has them."""
    shader = show(rev, f"shaders/fx/{preset}.glsl")
    if shader is None:
        return None, None
    name = re.search(r"^// ghostty-fx: (.+)$", shader, re.M).group(1).strip()
    cursors = re.findall(r"^// ghostty-fx-cursor:\s*(\S+)", shader, re.M)
    return [f"shaders/fx/{preset}.glsl"] + [f"shaders/fx/{c}" for c in cursors], name


def status(_):
    c = campaign()
    pushed = git("rev-parse", "--short", c.released())
    print(f"{MAIN} {git('rev-parse', '--short', MAIN)} (pushed: {pushed}), "
          f"{RC} +{git('rev-list', '--count', f'{MAIN}..{RC}')}, "
          f"{CANDIDATES} +{git('rev-list', '--count', f'{RC}..{CANDIDATES}')}")
    log = git("log", "--format=%h %s", f"{c.released()}..{RC}")
    print("\n".join("  " + line for line in log.splitlines()) or f"  ({RC} has nothing to release)")
    print("release candidates:", ", ".join(sorted(c.candidates())) or "none")
    if c.candidates():
        c.print_trials(c.shader().chip())


def sink(args):
    """Move commits from fx-candidates onto fx-rc (or fold them into one of its
    commits): an interactive rebase, scripted, with --update-refs."""
    ready()
    picks = [git("rev-parse", c) for c in (args.commits or ["HEAD"])]
    above = git("rev-list", f"{RC}..{CANDIDATES}").split()
    for c in picks:
        if c not in above:
            raise SystemExit(f"{c[:7]} is not on {CANDIDATES} above {RC}")
    into = git("rev-parse", args.into) if args.into else None
    if into and into not in git("rev-list", f"{MAIN}..{RC}").split():
        raise SystemExit(f"{args.into} is not a commit of {RC}")
    ref = backup()
    editor = Path(tempfile.mkdtemp()) / "todo.py"
    editor.write_text(f'''import sys
path = sys.argv[1]
lines = open(path).read().splitlines()
picks = {[c[:7] for c in picks]!r}
into = {into[:7] if into else None!r}
def sha(line):
    parts = line.split()
    return parts[1][:7] if len(parts) > 1 and parts[0] in ("pick", "p") else None
moved = [l for l in lines if sha(l) in picks]
rest = [l for l in lines if sha(l) not in picks]
if into:
    at = next(i for i, l in enumerate(rest) if sha(l) == into) + 1
    moved = [("fixup -C " if {args.reword!r} else "fixup ") + l.split(None, 1)[1] for l in moved]
else:
    at = next((i for i, l in enumerate(rest) if l.strip() == "update-ref refs/heads/{RC}"), 0)
    if at == 0:  # nothing on it yet (after a release): git leaves its line out
        moved.append("update-ref refs/heads/{RC}")
rest[at:at] = moved
open(path, "w").write("\\n".join(rest) + "\\n")
''')
    done = subprocess.run(["git", "rebase", "-i", "--update-refs", MAIN], cwd=ROOT,
                          env={**os.environ, "GIT_SEQUENCE_EDITOR": f"{sys.executable} {editor}"})
    if done.returncode:
        raise SystemExit(f"the rebase stopped: resolve and git rebase --continue, or git rebase --abort (old tip: {ref})")
    print(f"moved onto {RC}: {', '.join(c[:7] for c in picks)}; old tip kept as {ref}")
    status(None)


def promote(args):
    """One commit on fx-rc with the preset (its shader, the cursor shaders it
    names, its rows in both READMEs' tables, its id in order),
    as fx-candidates has it; each fx-candidates commit above rewritten with
    those as on fx-rc (dropped where nothing else is left), so the tip's tree
    stays as it was."""
    ready()
    preset, tip = args.preset, git("rev-parse", CANDIDATES)
    shader = show(tip, f"shaders/fx/{preset}.glsl")
    if shader is None:
        raise SystemExit(f"no preset {preset} on {CANDIDATES}")
    if preset in campaign().candidates():
        raise SystemExit(f"{preset} is a release candidate already")
    name = re.search(r"^// ghostty-fx: (.+)$", shader, re.M).group(1).strip()
    cursors = re.findall(r"^// ghostty-fx-cursor:\s*(\S+)", shader, re.M)
    others = [p for p in git("ls-tree", "--name-only", f"{tip}:shaders/fx").split()
              if p.endswith(".glsl") and p != f"{preset}.glsl"]
    shared = {c for c in cursors for o in others
              if c in re.findall(r"^// ghostty-fx-cursor:\s*(\S+)", show(tip, f"shaders/fx/{o}") or "", re.M)}
    # a cursor shader other candidates use too goes down with it: they sit on top
    files = [f"shaders/fx/{preset}.glsl"] + [f"shaders/fx/{c}" for c in cursors]
    if shared:
        print(f"cursor shaders other presets use too, now on {RC} for them as well: {', '.join(sorted(shared))}")
    rc = git("rev-parse", RC)
    rows = {}  # by file: the preset's row, and the last one before it that fx-rc has too
    for doc in DOCS:
        lines = show(tip, doc).splitlines(keepends=True)
        there = show(rc, doc).splitlines(keepends=True)
        at = next((i for i, l in enumerate(lines) if l.startswith(f"| {name} |")), None)
        if at is None:
            print(f"no row of its own (| {name} |) in {doc}: add it on {RC} by hand")
            continue
        rows[doc] = lines[at], next((l for l in reversed(lines[:at]) if l.startswith("| ") and l in there), None)

    def with_row(rev, doc):
        """The file at rev with the preset's row as on the tip: replaced, or put
        after the row that comes before it there."""
        text = show(rev, doc)
        if doc not in rows or text is None:
            return text
        row, before = rows[doc]
        lines = text.splitlines(keepends=True)
        hit = [i for i, l in enumerate(lines) if l.startswith(f"| {name} |")]
        if hit:
            lines[hit[0]] = row
        else:
            at = [i for i, l in enumerate(lines) if before and l == before]
            if not at:
                return text
            lines.insert(at[0] + 1, row)
        return "".join(lines)

    # on fx-rc: the preset's files, its rows, its id at the end of order
    order = show(rc, "shaders/fx/order").rstrip("\n").split("\n")
    changes = {path: show(tip, path) for path in files}
    changes["shaders/fx/order"] = "\n".join(order + ([preset] if preset not in order else [])) + "\n"
    changes |= {doc: with_row(rc, doc) for doc in DOCS}
    message = args.message or f"feat({preset}): {name}\n"
    new_rc = commit(tree(rc, changes), rc, message)

    # fx-candidates on top, the preset's files and rows as on fx-rc
    head = new_rc
    for c in git("rev-list", "--reverse", f"{rc}..{tip}").split():
        own = {path: show(new_rc, path) for path in files}
        own |= {doc: with_row(c, doc) for doc in DOCS}
        t = tree(c, own)
        if t == treeid(head):
            print(f"  dropped (only {preset}): {git('log', '-1', '--format=%h %s', c)}")
            continue
        head = commit(t, head, git("log", "-1", "--format=%B", c), like=c)
    differs = git("diff", "--name-only", tip, head)
    if differs:
        raise SystemExit(f"the rewritten tip differs from {CANDIDATES} in {differs.split()}: nothing moved")
    ref = backup()
    git("update-ref", f"refs/heads/{RC}", new_rc, rc)
    git("update-ref", f"refs/heads/{CANDIDATES}", head, tip)
    print(f"{preset} is a release candidate: {git('log', '-1', '--format=%h %s', new_rc)}; old tip kept as {ref}")
    print("Its commits on fx-candidates are squashed into that one; the old ones stay under the backup ref.")


def demote(args):
    """The reverse of promote: each fx-rc commit rewritten without the preset
    (its shader and cursor shaders as main has them, its rows in the READMEs
    and its id in order too; dropped where nothing else is left), then one commit
    adding it back at the bottom of fx-candidates. That commit's tree is the
    old fx-rc tip's, so every fx-candidates commit keeps its tree and diff.
    Cursor shaders other release candidates use stay on fx-rc."""
    ready()
    preset, rc = args.preset, git("rev-parse", RC)
    if preset not in campaign().candidates():
        raise SystemExit(f"{preset} is no release candidate")
    files, name = preset_parts(rc, preset)
    others = [p[:-5] for p in git("ls-tree", "--name-only", f"{rc}:shaders/fx").split()
              if p.endswith(".glsl") and p[:-5] != preset]
    used = {f for o in others for f in (preset_parts(rc, o)[0] or [])[1:]}
    files = [f for f in files if f not in used]
    main_order = show(MAIN, "shaders/fx/order").split()
    released_rows = {doc: next((l for l in show(MAIN, doc).splitlines(keepends=True) if l.startswith(f"| {name} |")), None)
                     for doc in DOCS}

    def without(c):
        changes = {f: show(MAIN, f) for f in files}
        for doc, released in released_rows.items():
            lines = [released if l.startswith(f"| {name} |") else l for l in show(c, doc).splitlines(keepends=True)]
            changes[doc] = "".join(l for l in lines if l is not None)
        if preset not in main_order:
            order = show(c, "shaders/fx/order").rstrip("\n").split("\n")
            changes["shaders/fx/order"] = "\n".join(o for o in order if o != preset) + "\n"
        return tree(c, changes)

    head, dropped = git("rev-parse", MAIN), []
    for c in git("rev-list", "--reverse", f"{MAIN}..{rc}").split():
        t = without(c)
        if t == treeid(head):
            dropped.append(c)
            print(f"  dropped (only {preset}): {git('log', '-1', '--format=%h %s', c)}")
            continue
        message = git("log", "-1", "--format=%B", c)
        if message.startswith(f"feat({preset})") or message.startswith(f"fix({preset})"):
            print(f"  kept, as it changes more than {preset}: {message.splitlines()[0]}: reword it, or move the rest by hand")
        head = commit(t, head, message, like=c)
    new_rc = head
    # back on fx-candidates: the old fx-rc tip's tree, its message from the
    # commit that was only the preset, if one was
    message = git("log", "-1", "--format=%B", dropped[-1]) if len(dropped) == 1 else f"feat({preset}): {name}\n"
    head = commit(treeid(rc), new_rc, message, like=dropped[-1] if len(dropped) == 1 else None)
    for c in git("rev-list", "--reverse", f"{rc}..{CANDIDATES}").split():
        head = commit(treeid(c), head, git("log", "-1", "--format=%B", c), like=c)
    tip = git("rev-parse", CANDIDATES)
    if treeid(head) != treeid(tip):
        raise SystemExit("the rewritten tip differs from fx-candidates: nothing moved")
    ref = backup()
    git("update-ref", f"refs/heads/{RC}", new_rc, rc)
    git("update-ref", f"refs/heads/{CANDIDATES}", head, tip)
    print(f"{preset} is back on {CANDIDATES}; old tip kept as {ref}")
    status(None)


def place(args):
    """Move a preset's line in shaders/fx/order right after another's (or
    first), in every commit of fx-rc and fx-candidates that has both: the
    place it gets once released, with no rebase to resolve. One already
    released moves in a commit of its own, at the end of fx-rc."""
    ready()
    preset, after = args.preset, args.after
    tip, rc = git("rev-parse", CANDIDATES), git("rev-parse", RC)

    def moved(text):
        ids = text.split()
        if preset not in ids or (after and after not in ids):
            return None
        ids.remove(preset)
        ids.insert(ids.index(after) + 1 if after else 0, preset)
        return "\n".join(ids) + "\n"

    main = git("rev-parse", MAIN)
    released = moved(show(main, "shaders/fx/order") or "") is not None
    head, new_rc = main, None
    on_rc = git("rev-list", f"{MAIN}..{RC}").split()

    def move_released(head):
        where = f"after {after}" if after else "first"
        return commit(tree(head, {"shaders/fx/order": moved(show(head, "shaders/fx/order"))}), head,
                      f"feat: {preset} {where} in the rotation")

    if released and rc == main:
        head = new_rc = move_released(head)
    for c in git("rev-list", "--reverse", f"{MAIN}..{tip}").split():
        order = None if released and c in on_rc else moved(show(c, "shaders/fx/order") or "")
        t = tree(c, {"shaders/fx/order": order}) if order else treeid(c)
        head = commit(t, head, git("log", "-1", "--format=%B", c), like=c)
        if c == rc:
            head = new_rc = move_released(head) if released else head
    ref = backup()
    git("update-ref", f"refs/heads/{RC}", new_rc, rc)
    git("update-ref", f"refs/heads/{CANDIDATES}", head, tip)
    git("checkout", "HEAD", "--", "shaders/fx/order")  # index and file as the new tip has them
    print(f"{RC}: {' '.join(show(new_rc, 'shaders/fx/order').split())}")
    print(f"old tip kept as {ref}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("status").set_defaults(run=status)
    s = sub.add_parser("sink")
    s.add_argument("commits", nargs="*")
    s.add_argument("--into", help="an fx-rc commit to fold them into (a fixup)")
    s.add_argument("--reword", action="store_true", help="with --into: take the moved commit's message (fixup -C)")
    s.set_defaults(run=sink)
    p = sub.add_parser("promote")
    p.add_argument("preset")
    p.add_argument("-m", "--message", help="the fx-rc commit's message (default: feat(<id>): <name>)")
    p.set_defaults(run=promote)
    d = sub.add_parser("demote")
    d.add_argument("preset")
    d.set_defaults(run=demote)
    o = sub.add_parser("place")
    o.add_argument("preset")
    o.add_argument("--after", help="the id it follows (default: first)")
    o.set_defaults(run=place)
    sub.add_parser("land").set_defaults(run=land)
    args = parser.parse_args()
    args.run(args)


if __name__ == "__main__":
    main()
