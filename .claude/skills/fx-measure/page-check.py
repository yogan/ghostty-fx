"""Whether the FX page's previews compile in WebGL: each preset given (default
all) and its variants' and as-pushed chains, in headless Chromium.

Run from the repo root, while no measurement runs (it uses the GPU):
  uv run -q --with playwright python .claude/skills/fx-measure/page-check.py [PAGE] [--presets a b]
PAGE defaults to the page the hook builds. Exits 1 on any compile error.
"""

import argparse
import asyncio
from pathlib import Path
import sys

from playwright.async_api import async_playwright


async def main(page, presets):
    async with async_playwright() as p:
        browser = await p.chromium.launch()
        pg = await browser.new_page(viewport={"width": 1500, "height": 1000})
        errors = []
        pg.on("console", lambda m: errors.append(m.text) if m.type == "error" else None)
        pg.on("pageerror", lambda e: errors.append(str(e)))
        await pg.goto(page.resolve().as_uri())
        await pg.wait_for_timeout(1500)
        keys = await pg.evaluate("Object.keys(CHAINS)")
        if presets:
            keys = [k for k in keys if k.split("~")[0].rstrip("@") in presets]
        failed = 0
        for key in keys:
            seen = len(errors)
            await pg.evaluate(f"setEffect({key!r})")
            await pg.wait_for_timeout(700)
            if len(errors) > seen:
                failed += 1
                print(f"{key}: ERROR {errors[seen].splitlines()[0][:200]}")
            else:
                print(f"{key}: ok")
        await browser.close()
        return failed


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("page", nargs="?", type=Path,
                        default=Path.home() / "Documents/claude-artifacts/ghostty-fx/ghostty-fx.html")
    parser.add_argument("--presets", nargs="+")
    args = parser.parse_args()
    sys.exit(1 if asyncio.run(main(args.page, set(args.presets or []))) else 0)
