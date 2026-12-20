#!/usr/bin/env python3
"""Plays Tetromino's games offline and writes them into the shader.

A shader keeps no memory, so shaders/fx/tetromino.glsl cannot play: it looks
the game up. This plays one game per stage (a 7-bag, drops straight down from
the spawn, line clears), by a heuristic player with a temperament per stage
(how much it builds for four-line clears, how sloppy it is), and writes
between the shader's GAME DATA markers:

- each stage's slot (seconds per piece) and its pieces,
- per piece: its type, rotation, where it lands, which of its rows it clears,
  and the board after it (rows from the bottom, 3 bits a cell, as one uint a
  row, only up to the stack's height).

    python3 tools/tetromino-game.py            # rewrite the shader's data
    python3 tools/tetromino-game.py --stats    # how each stage plays, nothing written

Deterministic (seeded), so a rerun writes the same data.
"""

import argparse
import random
import re
from pathlib import Path

SHADER = Path(__file__).resolve().parent.parent / "shaders/fx/tetromino.glsl"

W, H = 10, 24
SPAWN_X, SPAWN_TOP = 3, 21
MAX_ROW = 15  # no cell above this row: the spawn and its moves stay clear of the stack

# Spawn states, rows top down in the piece's box (as the shader's SHAPES).
SPAWN = {
    "I": (4, ["....", "####", "....", "...."]),
    "O": (4, [".##.", ".##.", "....", "...."]),
    "T": (3, [".#.", "###", "..."]),
    "S": (3, [".##", "##.", "..."]),
    "Z": (3, ["##.", ".##", "..."]),
    "J": (3, ["#..", "###", "..."]),
    "L": (3, ["..#", "###", "..."]),
}
TYPES = "IOTSZJL"


def states(kind):
    """The four rotation states, each a tuple of (col, row) in its box, row 0 on top."""
    n, rows = SPAWN[kind]
    cells = [(c, r) for r, line in enumerate(rows) for c, ch in enumerate(line) if ch == "#"]
    out = []
    for _ in range(4):
        out.append(tuple(sorted(cells, key=lambda cr: (cr[1], cr[0]))))
        if kind != "O":
            cells = [(n - 1 - r, c) for c, r in cells]
    return out


SHAPES = {k: states(k) for k in TYPES}

# Per stage: seconds per piece, and the player's temperament.
#   well: how much it keeps a column free for four-line clears
#   greed: how much it holds back short clears while the stack is low
#   noise: how sloppy it plays (random spread on its scores)
#   seed: its bag and its whims (picked from a sweep for a lively game:
#   four-line clears, a stack that rises and falls, never above MAX_ROW)
STAGES = [
    dict(name="tide", slot=1.45, build_to=9, well=2.5, greed=1.5, noise=0.3, seed=5),
    dict(name="ember", slot=1.15, build_to=11, well=3.5, greed=3.0, noise=1.0, seed=1),
    dict(name="prism", slot=0.95, build_to=0, well=1.5, greed=0.5, noise=0.6, seed=0),
    dict(name="cosmos", slot=1.30, build_to=12, well=4.0, greed=4.0, noise=0.3, seed=1),
    dict(name="petal", slot=1.55, build_to=7, well=2.0, greed=1.0, noise=0.6, seed=6),
    dict(name="storm", slot=0.90, build_to=12, well=4.5, greed=4.5, noise=0.6, seed=4),
]
STAGE_SECONDS = 100.0
LEAD = 1.0  # seconds into a stage before its first piece
TAIL = 3.5  # seconds at its end kept for the last clear and the board's dissolve
LOCK_AT = 0.84  # share of a slot at which its piece locks (as the shader's)
CLEAR_TIME = 0.42  # seconds a clear's rows take to go (as the shader's)
EVENTS_END = STAGE_SECONDS - 3.2  # the last event is over before the board dissolves
# Per stage: how long its events last and the quiet between them, in seconds.
EVENT_TIMES = [(4.0, 5.5, 4.0, 9.0), (4.0, 5.0, 4.0, 9.0), (3.0, 4.0, 4.0, 8.0),
               (3.5, 4.5, 4.0, 8.0), (4.5, 5.5, 4.0, 9.0), (2.5, 3.5, 3.5, 7.0)]
EVENT_ROWS = 6  # an event's area spans at most this many rows


def bag(rng):
    while True:
        pieces = list(TYPES)
        rng.shuffle(pieces)
        yield from pieces


def fits(board, kind, rot, x, top):
    for c, r in SHAPES[kind][rot]:
        cx, cy = x + c, top - r
        if cx < 0 or cx >= W or cy < 0 or board[cy][cx]:
            return False
    return True


def land(board, kind, rot, x):
    """Where a piece dropped straight down from the spawn rests (its box top), or None."""
    top = SPAWN_TOP
    if not fits(board, kind, rot, x, top):
        return None
    while fits(board, kind, rot, x, top - 1):
        top -= 1
    return top


def place(board, kind, rot, x, top):
    """The board after placing and clearing, the rows cleared (of the box, 0 on top), and how many."""
    new = [row[:] for row in board]
    color = TYPES.index(kind) + 1
    for c, r in SHAPES[kind][rot]:
        new[top - r][x + c] = color
    full = [y for y in range(H) if all(new[y])]
    box_rows = {top - y for y in full}
    mask = sum(1 << r for r in box_rows)
    kept = [row for y, row in enumerate(new) if y not in full]
    kept += [[0] * W for _ in full]
    return kept, mask, len(full)


def heights(board):
    hs = []
    for x in range(W):
        h = 0
        for y in range(H - 1, -1, -1):
            if board[y][x]:
                h = y + 1
                break
        hs.append(h)
    return hs


def features(board):
    hs = heights(board)
    holes = 0
    for x in range(W):
        for y in range(hs[x]):
            if not board[y][x]:
                holes += 1
    row_t = 0
    for y in range(max(hs) if hs else 0):
        prev = 1
        for x in range(W):
            cur = 1 if board[y][x] else 0
            row_t += cur != prev
            prev = cur
        row_t += prev != 1
    col_t = 0
    for x in range(W):
        prev = 1
        for y in range(max(hs) + 1):
            cur = 1 if board[y][x] else 0
            col_t += cur != prev
            prev = cur
    wells = 0
    for x in range(W):
        left = hs[x - 1] if x > 0 else 99
        right = hs[x + 1] if x < W - 1 else 99
        depth = min(left, right) - hs[x]
        if depth > 0:
            wells += depth * (depth + 1) // 2
    return hs, holes, row_t, col_t, wells


def score(board, kind, rot, x, top, new, lines, temper, well_col):
    cells = [(x + c, top - r) for c, r in SHAPES[kind][rot]]
    landing = sum(y for _, y in cells) / 4.0
    stack = max(heights(board))
    building = stack < temper["build_to"]
    view = new
    if building:
        # plays a game one column narrower: the well counts as filled
        view = [row[:] for row in new]
        top_others = max(h for i, h in enumerate(heights(new)) if i != well_col)
        for y in range(top_others):
            view[y][well_col] = view[y][well_col] or 8
    _, holes, row_t, col_t, wells = features(view)
    # El-Tetris (Dellacherie, tuned by Yiyuan Lee)
    s = (-4.5 * landing + 3.42 * lines - 3.22 * row_t - 9.35 * col_t - 7.9 * holes - 3.39 * wells)
    if lines == 4:
        s += 40.0
    elif lines and building:
        s -= temper["greed"] * 1.5 * (4 - lines)
    if building and any(cx == well_col for cx, _ in cells) and lines < 3:
        s -= temper["well"] * 8.0
    return s


def play(stage, count):
    rng = random.Random(stage["seed"])
    pieces = bag(rng)
    board = [[0] * W for _ in range(H)]
    well_col = 9 if rng.random() < 0.5 else 0
    log = []
    for i in range(count):
        kind = next(pieces)
        if i % 40 == 39:  # the player moves its well now and then
            well_col = rng.choice([0, 9, 9, 0, 8, 1])
        options = []
        for rot in range(4):
            if kind == "O" and rot:
                break
            for x in range(-2, W):
                top = land(board, kind, rot, x)
                if top is None:
                    continue
                new, mask, lines = place(board, kind, rot, x, top)
                high = max(top - r for _, r in SHAPES[kind][rot])
                s = score(board, kind, rot, x, top, new, lines, stage, well_col)
                s += rng.gauss(0.0, stage["noise"] * 3.0)
                if high > MAX_ROW:
                    s -= 1e6
                options.append((s, rot, x, top, new, mask, lines))
        s, rot, x, top, new, mask, lines = max(options, key=lambda o: o[0])
        if s < -1e5:
            raise SystemExit(f"{stage['name']}: the stack topped out at piece {i}")
        board = new
        log.append(dict(kind=kind, rot=rot, x=x, top=top, mask=mask, lines=lines,
                        rows=[row[:] for row in board[: max(heights(board))]]))
    return log


def areas(rows):
    """The board's areas: cells of one value joined side by side, as sets of (x, row)."""
    seen, out = set(), []
    for y, row in enumerate(rows):
        for x, v in enumerate(row):
            if not v or (x, y) in seen:
                continue
            area, todo = set(), [(x, y)]
            seen.add((x, y))
            while todo:
                cx, cy = todo.pop()
                area.add((cx, cy))
                for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if 0 <= ny < len(rows) and 0 <= nx < W and (nx, ny) not in seen and rows[ny][nx] == v:
                        seen.add((nx, ny))
                        todo.append((nx, ny))
            out.append(area)
    return out


SIDES = ((-0.5, 0.0), (0.5, 0.0), (0.0, -0.5), (0.0, 0.5))  # left, right, below, above


def arcs(area, count, rng):
    """Up to `count` arcs through an area, each from a point on its outer edge
    (a cell's side with no cell of the area beyond) to another, the straight
    line between them inside it: long ones and ones reaching cells the others
    don't first, none near parallel to another. Each end: (x, row, side)."""
    def inside(a, b):
        ln = max(1e-6, ((b[0] - a[0]) ** 2 + (b[1] - a[1]) ** 2) ** 0.5)
        nx, ny = -(b[1] - a[1]) / ln * 0.2, (b[0] - a[0]) / ln * 0.2
        for i in range(1, 20):
            t = i / 20
            x, y = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
            for k in (-1, 0, 1):
                if (int(x + nx * k + 1000) - 1000, int(y + ny * k + 1000) - 1000) not in area:
                    return False
        return True

    ends = []
    for x, y in sorted(area):
        for side, (dx, dy) in enumerate(SIDES):
            if (x + round(dx * 2), y + round(dy * 2)) not in area:
                ends.append(((x, y, side), (x + 0.5 + dx * 0.9, y + 0.5 + dy * 0.9)))
    pairs = []
    for i, (ea, pa) in enumerate(ends):
        for eb, pb in ends[i + 1:]:
            if ea[:2] != eb[:2] and inside(pa, pb):
                pairs.append((ea, eb, pa, pb))
    rng.shuffle(pairs)
    chosen, covered, dirs, used = [], set(), [], set()
    for _ in range(count):
        best, best_score = None, 0.0
        for ea, eb, pa, pb in pairs:
            if ea[:2] in used or eb[:2] in used:
                continue
            dx, dy = pb[0] - pa[0], pb[1] - pa[1]
            ln = (dx * dx + dy * dy) ** 0.5
            if ln < 1.2 or any(abs(dx * ux + dy * uy) / ln > 0.8 for ux, uy in dirs):
                continue
            span = {(int(pa[0] + dx * t / 10), int(pa[1] + dy * t / 10)) for t in range(11)}
            score = ln + 1.5 * len(span - covered) + rng.uniform(0.0, 1.0)
            if score > best_score:
                best, best_score = (ea, eb, span, (dx / ln, dy / ln)), score
        if not best:
            break
        ea, eb, span, d = best
        chosen.append((ea, eb))
        covered |= span
        dirs.append(d)
        used |= {ea[:2], eb[:2]}
    return chosen


def piece_boards(log):
    """The board after each piece as which piece each cell is from (k + 1, 0 empty)."""
    board = [[0] * W for _ in range(H)]
    out = []
    for k, p in enumerate(log):
        for c, r in SHAPES[p["kind"]][p["rot"]]:
            board[p["top"] - r][p["x"] + c] = k + 1
        full = {p["top"] - r for r in range(4) if (p["mask"] >> r) & 1}
        board = [row for y, row in enumerate(board) if y not in full] + [[0] * W for _ in full]
        out.append([row[:] for row in board[: len(p["rows"])]])
    return out


def events(index, stage, log):
    """Now and then a piece on the board lights up, what is left of it and
    still joined (3 or 4 cells): each event's start and length (seconds into
    the stage), the area's lowest row, its cells and arcs.
    It ends before the next clear moves the rows; between two there are at
    least two pieces, so each piece's slot sees one event at most."""
    rng = random.Random(1000 + stage["seed"] * 7 + index)
    slot = stage["slot"]
    d_lo, d_hi, g_lo, g_hi = EVENT_TIMES[index]

    def lock(k):
        return LEAD + k * slot + slot * LOCK_AT

    boards = piece_boards(log)
    out, free = [], LEAD + rng.uniform(g_lo * 0.5, g_hi * 0.5)
    for k, p in enumerate(log):
        start = lock(k) + (CLEAR_TIME + 0.08 if p["lines"] else 0.15)
        if start < free:
            continue
        nxt = next((lock(j) for j in range(k + 1, len(log)) if log[j]["lines"]), EVENTS_END)
        dur = min(rng.uniform(d_lo, d_hi), nxt - start - 0.05, EVENTS_END - start)
        if dur < 0.75 * d_lo:
            continue
        found = [a for a in areas(boards[k]) if len(a) >= 3]
        if not found:
            continue
        # rather a whole piece
        big = max(len(a) for a in found)
        area = rng.choice([a for a in found if len(a) == big])
        n = 2 if len(area) == 4 else 1
        out.append(dict(k=k, start=start, dur=dur, area=area, arcs=arcs(area, n, rng)))
        free = start + dur + rng.uniform(g_lo, g_hi)
    return out


EVENT_WORDS = 6


def pack_event(e):
    base = min(y for _, y in e["area"])
    mask = [0, 0]
    for x, y in e["area"]:
        r = y - base
        mask[r // 3] |= 1 << (10 * (r % 3) + x)
    packed = [sum((x | (y - base) << 4 | side << 7) << (9 * i) for i, (x, y, side) in enumerate(pair))
              for pair in e["arcs"]]
    packed += [0] * (3 - len(packed))
    w0 = (round(e["start"] * 16) | round(e["dur"] * 16) << 11 | base << 18 | len(e["arcs"]) << 23
          | min(len(e["area"]), 63) << 25)
    return [w0, mask[0], mask[1]] + packed


def pack_row(row):
    v = 0
    for x, c in enumerate(row):
        v |= c << (3 * x)
    return v


def generate():
    stages, pieces, rows, evs = [], [], [], [0] * EVENT_WORDS
    for index, stage in enumerate(STAGES):
        count = int((STAGE_SECONDS - LEAD - TAIL) // stage["slot"])
        log = play(stage, count)
        stages.append((stage, count, len(pieces) // 2, log))
        # each piece's slot: the event it sees (0: none)
        seen = [0] * count
        for e in events(index, stage, log):
            n = len(evs) // EVENT_WORDS
            evs += pack_event(e)
            for k in range(e["k"], count):
                if LEAD + k * stage["slot"] + stage["slot"] * LOCK_AT >= e["start"] + e["dur"]:
                    break
                seen[k] = n
        lines, cleared = 0, None
        for k, p in enumerate(log):
            if p["lines"]:
                cleared = k
            lines += p["lines"]
            offset = len(rows)
            rows += [pack_row(r) for r in p["rows"]]
            h0 = (TYPES.index(p["kind"]) | p["rot"] << 3 | (p["x"] + 2) << 5 | p["top"] << 9
                  | p["mask"] << 14 | len(p["rows"]) << 18 | p["lines"] << 23
                  | (63 if cleared is None else min(k - cleared, 63)) << 26)
            h1 = offset | min(lines, 255) << 16 | seen[k] << 24
            pieces += [h0, h1]
    if len(evs) // EVENT_WORDS > 255:
        raise SystemExit("more than 255 events")
    return stages, pieces, rows, evs


def stats(stages):
    for index, (stage, count, _, log) in enumerate(stages):
        es = events(index, stage, log)
        print(f"{stage['name']:7} {len(es)} events, areas {sorted(len(e['area']) for e in es)}")
    for stage, count, _, log in stages:
        hs = [len(p["rows"]) for p in log]
        kinds = [sum(1 for p in log if p["lines"] == n) for n in range(1, 5)]
        print(f"{stage['name']:7} {count:3} pieces, slot {stage['slot']:.2f} s; stack mean "
              f"{sum(hs) / len(hs):4.1f}, max {max(hs):2}; clears 1-4: {kinds}, "
              f"lines {sum(p['lines'] for p in log)}")


def numbers(values, per_line, fmt):
    out = []
    for i in range(0, len(values), per_line):
        out.append("    " + ", ".join(fmt(v) for v in values[i : i + per_line]))
    return ",\n".join(out)


def block(stages, pieces, rows, evs):
    shapes = []
    for kind in TYPES:
        for rot in range(4):
            v = 0
            for i, (c, r) in enumerate(SHAPES[kind][rot]):
                v |= (c | r << 2) << (4 * i)
            shapes.append(v)
    slots = ", ".join(f"{s['slot']:.2f}" for s, *_ in stages)
    counts = ", ".join(str(c) for _, c, _, _ in stages)
    firsts = ", ".join(str(f) for _, _, f, _ in stages)
    return f"""// ---- GAME DATA: written by tools/tetromino-game.py, do not edit ----
// Stages in order: {", ".join(s["name"] for s, *_ in stages)}.
const float STAGE_SLOT[6] = float[]({slots}); // seconds per piece
const int STAGE_PIECES[6] = int[]({counts});
const int STAGE_FIRST[6] = int[]({firsts}); // its first piece in PIECES
// Each type's four states, four cells of 4 bits: column, then row from the box's top.
const uint SHAPES[28] = uint[](
{numbers(shapes, 8, lambda v: f"0x{v:04x}u")});
// Per piece, two uints: type | rot << 3 | (x + 2) << 5 | top << 9 | rows cleared << 14
// (bit r: the box's row r) | the board's height after it << 18 | lines << 23 | pieces
// since the last that cleared lines, itself included (63: none or long ago) << 26; then
// where its board starts in ROWS | lines cleared in the stage so far << 16 | the
// event its slot sees << 24 (0: none).
const uint PIECES[{len(pieces)}] = uint[](
{numbers(pieces, 8, lambda v: f"0x{v:08x}u")});
// The boards after each piece, bottom row first, 3 bits a cell (0 empty, 1-7 the type + 1).
const uint ROWS[{len(rows)}] = uint[](
{numbers(rows, 10, lambda v: f"{v}u")});
// Events, a piece on the board (what is left of it, joined) lighting up: six uints each (the first unused):
// start | length << 11 (sixteenths of a second into the stage) | its lowest row << 18
// | arcs << 23 | cells << 25; its cells, three rows of 10 bits a word; then up to
// three arcs, a word each: two ends of 9 bits, a cell's column | its row above the
// lowest << 4 | the side of it the end is on << 7 (left, right, below, above).
const uint EVENTS[{len(evs)}] = uint[](
{numbers(evs, EVENT_WORDS, lambda v: f"0x{v:08x}u")});
// ---- end of GAME DATA ----
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--stats", action="store_true", help="print how each stage plays, write nothing")
    args = parser.parse_args()
    stages, pieces, rows, evs = generate()
    stats(stages)
    print(f"{len(pieces) // 2} pieces, {len(rows)} rows, {len(evs) // EVENT_WORDS - 1} events")
    if args.stats:
        return
    text = SHADER.read_text()
    pattern = re.compile(r"// ---- GAME DATA:.*?// ---- end of GAME DATA ----\n", re.S)
    if not pattern.search(text):
        raise SystemExit(f"{SHADER}: no GAME DATA markers")
    SHADER.write_text(pattern.sub(lambda _: block(stages, pieces, rows, evs), text))
    print(f"wrote {SHADER.relative_to(SHADER.parent.parent.parent)}")


if __name__ == "__main__":
    main()
