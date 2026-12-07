"""The scene measure runs on: a day's puzzle, as nvim shows it (see compare-power.py)."""

import unittest
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class Point:
    row: int
    col: int

    def neighbours(self) -> list["Point"]:
        return [
            Point(self.row + dr, self.col + dc)
            for dr, dc in ((-1, 0), (1, 0), (0, -1), (0, 1))
        ]


def parse(text: str) -> set[Point]:
    grid = set()
    for r, row in enumerate(text.splitlines()):
        for c, char in enumerate(row):
            if char == "#":
                grid.add(Point(r, c))
    return grid


def part1(grid: set[Point]) -> int:
    total = 0
    for p in grid:
        for d in {q.col - p.col for q in grid if q.row == p.row and q.col > p.col}:
            corners = {Point(p.row + d, p.col), Point(p.row, p.col + d)}
            if corners | {Point(p.row + d, p.col + d)} <= grid:
                total += 1
    return total


def part2(grid: set[Point]) -> int:
    seen, best = set(), 0
    for start in grid:
        if start in seen:
            continue
        stack, size = [start], 0
        while stack:
            p = stack.pop()
            if p in seen or p not in grid:
                continue
            seen.add(p)
            size += 1
            stack.extend(p.neighbours())
        best = max(best, size)
    return best


class Tests(unittest.TestCase):
    def test_part1(self):
        samples = [
            ("#...#\n.....\n.....\n.....\n#...#\n", 1),
            (".#...\n....#\n.....\n#....\n...#.\n", 1),
            ("..#..\n.....\n#...#\n.....\n..#..\n", 1),
        ]
        for i, (grid, expected) in enumerate(samples):
            with self.subTest(sample=i):
                self.assertEqual(part1(parse(grid)), expected, "\n" + grid)

    def test_part2(self):
        self.assertEqual(part2(parse("##.\n#..\n..#\n")), 3)


if __name__ == "__main__":
    text = Path("input.txt").read_text()
    print(f"Part 1: {part1(parse(text))}")
    print(f"Part 2: {part2(parse(text))}")
