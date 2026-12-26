"""A preset's theme in the running programs (lib/ghostty_fx_look.py), through
bin/ghostty-fx: in a home of its own and against a tmux server of its own, so
the user's programs are out of reach."""

import os
import runpy
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from contextlib import ExitStack, redirect_stdout
from io import StringIO
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "lib"))
import ghostty_fx_look as looks

TABLE = (ROOT / "shaders/fx/themes/catppuccin").read_text()
AOC = looks.parse_theme((ROOT / "shaders/fx/themes/aoc").read_text())
OTHER = {name: f"10{i:02x}{255 - i:02x}" for i, name in enumerate(AOC)}
fish = unittest.skipUnless(looks.program("fish"), "needs fish")
tmux = unittest.skipUnless(looks.program("tmux"), "needs tmux")


class LookTest(unittest.TestCase):
    def setUp(self):
        stack = ExitStack()
        self.addCleanup(stack.close)
        self.home = Path(stack.enter_context(tempfile.TemporaryDirectory())).resolve()
        self.config = self.home / ".config/ghostty"
        fx = self.config / "shaders/fx"
        (fx / "themes").mkdir(parents=True)
        (fx / "themes/catppuccin").write_text(TABLE)
        for name, theme in (("one", AOC), ("two", OTHER)):
            (fx / f"themes/{name}").write_text("".join(f"{key} {value}\n" for key, value in theme.items()))
            (fx / f"{name}.glsl").write_text(f"// ghostty-fx: {name}\n// ghostty-fx-theme: themes/{name}\n")
        (fx / "plain.glsl").write_text("// ghostty-fx: plain\n")
        self.folder = self.config / "fx-theme"
        for name in ("tmux", "tmp"):
            (self.home / name).mkdir()
        env = {key: value for key, value in os.environ.items() if key not in ("TMUX", "XDG_RUNTIME_DIR", "XDG_CONFIG_HOME", "XDG_DATA_HOME")}
        env |= dict(HOME=str(self.home), TMUX_TMPDIR=str(self.home / "tmux"), TMPDIR=str(self.home / "tmp"),
                    GHOSTTY_FX_ACCENTS="", GHOSTTY_FX_MEASURING="")
        stack.enter_context(mock.patch.dict(os.environ, env, clear=True))
        stack.enter_context(mock.patch.object(tempfile, "tempdir", str(self.home / "tmp")))
        # the signal to Ghostty stays here
        real = subprocess.run
        self.signals = []

        def run(args, **options):
            if args[0] in ("pkill", "pgrep"):
                self.signals.append(args)
                return subprocess.CompletedProcess(args, 1, "", "")
            return real(args, **options)
        stack.enter_context(mock.patch("subprocess.run", run))
        self.main = runpy.run_path(str(ROOT / "bin/ghostty-fx"))["main"]
        self.main.__globals__["pushed_text"] = lambda name: (fx / name).read_text() if (fx / name).is_file() else None

    def fx(self, *args):
        with redirect_stdout(StringIO()):
            self.main(list(args))

    def test_ghostty(self):
        self.fx("one")
        text = (self.config / "fx.conf").read_text()
        self.assertIn("background = #0f0f23\n", text)
        self.assertIn("palette = 2=#00cc00\n", text)
        self.fx("plain")
        self.assertNotIn("background", (self.config / "fx.conf").read_text())

    def test_nothing_to_do_asks_no_program(self):
        with mock.patch.object(looks, "tmux_sockets", side_effect=AssertionError):
            self.fx("plain")
            self.fx("off")
            self.fx("theme")

    def test_a_new_nvim_finds_the_look_that_is_on(self):
        self.fx("one")
        self.assertIn('"#cba6f7": "#aaaaf0"', (self.folder / "nvim.lua").read_text())
        self.fx("off")
        self.assertFalse((self.folder / "nvim.lua").exists())

    def test_files(self):
        (self.home / "from").write_text('a: "#CBA6F7"\nb: "#80faff"\nc: "#123456"\n')
        (self.config / "fx-colors").write_text("# own\nfile ~/from ~/to\n80faff marked\n")
        self.fx("one")
        self.assertEqual((self.home / "to").read_text(), 'a: "#aaaaf0"\nb: "#ffff66"\nc: "#123456"\n')
        self.fx("off")
        self.assertEqual((self.home / "to").read_text(), (self.home / "from").read_text())

    def test_mixed_colors(self):
        swap = looks.swaps(AOC, "2a2b3c base 50 surface0")
        self.assertEqual(swap, {"2a2b3c": "181832"})
        for line in ("2a2b3c base 50", "2a2b3 base", "2a2b3c nothing"):
            with self.subTest(line), self.assertRaises(ValueError):
                looks.swaps(AOC, line)

    def start_tmux(self):
        folder = self.home / f"tmux/tmux-{os.getuid()}"
        folder.mkdir(mode=0o700, exist_ok=True)
        socket = str(folder / "s")
        subprocess.run([looks.program("tmux"), "-S", socket, "-f", "/dev/null", "new-session", "-d", "cat"], check=True)
        self.addCleanup(subprocess.run, [looks.program("tmux"), "-S", socket, "kill-server"], capture_output=True)
        looks.tmux_set(socket, [["-g", "@odd", "#{?x,#[fg=#CDD6F4]󱙺,'\"$HOME\\} ;"], ["-g", "@lines", "#cdd6f4\n#f38ba8"],
                                ["-gw", "mode-style", "bg=#313244"], ["-g", "@other", "#123456"],
                                ["env", "FZF_DEFAULT_OPTS", '--marker="*" --color=hl:#89b4fa']])
        return socket

    def options(self, socket):
        return [looks.tmux(socket, "show-options", scope) for scope in looks.SCOPES] + [
            looks.tmux(socket, "show-environment", "-g", "FZF_DEFAULT_OPTS")]

    @tmux
    def test_tmux(self):
        socket = self.start_tmux()
        before = self.options(socket)
        value = lambda *args: looks.tmux(socket, "show-options", *args)
        self.fx("one")
        self.assertEqual(value("-gwv", "mode-style"), "bg=#222240\n")
        self.assertEqual(value("-gv", "@lines"), "#cccccc\n#ff6b6b\n")
        self.assertEqual(value("-gv", "@odd"), "#{?x,#[fg=#cccccc]󱙺,'\"$HOME\\} ;\n")
        self.assertIn('--marker="*" --color=hl:#7ea6ff', self.options(socket)[-1])
        self.fx("two")  # straight to another
        self.assertEqual(value("-gwv", "mode-style"), f"bg=#{OTHER['surface0']}\n")
        self.fx("plain")
        self.assertEqual(self.options(socket), before)

    @tmux
    def test_tmux_config_read_again(self):
        socket = self.start_tmux()
        self.fx("one")
        looks.tmux(socket, "set-option", "-gw", "mode-style", "bg=#45475a")
        self.fx("theme")
        self.assertEqual(looks.tmux(socket, "show-options", "-gwv", "mode-style"), "bg=#34345a\n")
        self.fx("off")
        self.assertEqual(looks.tmux(socket, "show-options", "-gwv", "mode-style"), "bg=#45475a\n")

    @tmux
    def test_a_new_tmux_server_gets_only_its_own_back(self):
        socket = self.start_tmux()
        self.fx("one")
        looks.tmux(socket, "kill-server")
        socket = self.start_tmux()
        before = self.options(socket)
        self.fx("off")
        self.assertEqual(self.options(socket), before)

    @tmux
    def test_after_a_switch_cut_short(self):
        socket = self.start_tmux()
        before = self.options(socket)

        def cut(look, *_):
            if look.timer:
                look.timer.join()  # a process that ends takes it along
            for other in look.others:
                other.go()
                other.finish()
            raise KeyboardInterrupt
        for step in ("reloaded", "finish"):
            with self.subTest(step), mock.patch.object(looks.Look, step, cut), self.assertRaises(KeyboardInterrupt):
                self.fx("one")
            self.fx("off")
            self.assertEqual(self.options(socket), before)

    @unittest.skipUnless(looks.program("nvim"), "needs nvim")
    def test_nvim(self):
        # a stand-in for Catppuccin, with the parts nvim-look.lua uses
        lua = self.home / "nvim/lua/catppuccin"
        (lua / "lib").mkdir(parents=True)
        (lua / "init.lua").write_text("""return { flavour = "mocha", flavours = { mocha = 1 }, options = {
            color_overrides = {}, highlight_overrides = {}, compile_path = vim.fn.tempname() } }""")
        (lua / "palettes.lua").write_text("""return { get_palette = function(flavour)
            local own = require("catppuccin").options.color_overrides[flavour] or {}
            return vim.tbl_extend("force", { mauve = "#cba6f7", base = "#1e1e2e" }, own) end }""")
        (lua / "lib/compiler.lua").write_text("return { compile = function() end }")
        (self.home / "nvim/colors").mkdir()
        (self.home / "nvim/colors/catppuccin-mocha.lua").write_text("""vim.cmd("hi clear")
            vim.g.colors_name = "catppuccin-mocha"
            vim.api.nvim_set_hl(0, "Keyword", { fg = require("catppuccin.palettes").get_palette("mocha").mauve })""")
        folder = self.home / "tmp/nvim.me/x"
        folder.mkdir(parents=True)
        socket = str(folder / "nvim.1.0")
        nvim = subprocess.Popen([looks.program("nvim"), "--clean", "--headless", "--listen", socket, "--cmd",
                                 f"set rtp^={self.home}/nvim", "-c", "colorscheme catppuccin-mocha", "-c", "hi Plugin guifg=#cba6f7 guibg=#123456"],
                                stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.addCleanup(nvim.wait)
        self.addCleanup(nvim.kill)

        def shown():
            ask = "json_encode(map(['Keyword', 'Plugin'], 'synIDattr(hlID(v:val), \"fg#\", \"gui\")'))"
            return subprocess.run([looks.program("nvim"), "--clean", "--server", socket, "--remote-expr", ask],
                                  capture_output=True, text=True).stdout.strip()
        end = time.monotonic() + 5
        while "cba6f7" not in shown() and time.monotonic() < end:
            time.sleep(0.05)
        for effect, color in (("one", "#aaaaf0"), ("two", "#" + OTHER["mauve"]), ("plain", "#cba6f7")):
            self.fx(effect)
            self.assertEqual(shown(), f'["{color}", "{color}"]', effect)

    @fish
    def test_fish(self):
        (self.home / ".config/fish").mkdir()
        say = "echo $fish_color_command $FZF_DEFAULT_OPTS $LS_COLORS"
        shell = lambda code: subprocess.run([looks.program("fish"), "-c", code], capture_output=True, text=True, check=True).stdout.split("\n")
        start = "set -g fish_color_command 123456; set -gx FZF_DEFAULT_OPTS --color=fg:#cdd6f4; set -gx LS_COLORS 'di=0;38;2;138;173;244:x=1'"
        self.fx("one")
        self.assertEqual(shell(f"{start}; source $ghostty_fx_colors; {say}; source $ghostty_fx_colors off; {say}")[:2],
                         ["ffff66 --color=fg:#cccccc di=0;38;2;126;166;255:x=1", "123456 --color=fg:#cdd6f4 di=0;38;2;138;173;244:x=1"])
        self.fx("off")
        self.assertEqual(shell("echo $ghostty_fx_colors")[0], "")


if __name__ == "__main__":
    unittest.main()
