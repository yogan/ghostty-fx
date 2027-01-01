"""A preset's theme in the running programs (lib/ghostty_fx_look.py), through
bin/ghostty-fx: in a home of its own and against a tmux server of its own, so
the user's programs are out of reach."""

import json
import os
import re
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
bat = unittest.skipUnless(looks.program("bat"), "needs bat")


def apart(one, other):
    """How different two colors look (distance in CIELAB): 10 shows side by side, 20 at a glance."""
    def lab(color):
        r, g, b = (c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in (int(color[i:i + 2], 16) / 255 for i in (0, 2, 4)))
        x, y, z = ((t ** (1 / 3) if t > 0.008856 else 7.787 * t + 16 / 116) for t in (
            (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.9505, 0.2126 * r + 0.7152 * g + 0.0722 * b, (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.089))
        return 116 * y - 16, 500 * (x - y), 200 * (y - z)
    return sum((a - b) ** 2 for a, b in zip(lab(one), lab(other))) ** 0.5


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
        # with a color scheme of its own for nvim
        (fx / "themes/painted").write_text((fx / "themes/two").read_text())
        (fx / "themes/painted.json").write_text(json.dumps({"Keyword": {"fg": "#112233"}, "New": {"fg": "#445566"}, "@kind": {"fg": "#778899"}}))
        (fx / "painted.glsl").write_text("// ghostty-fx: painted\n// ghostty-fx-theme: themes/painted\n")
        (fx / "plain.glsl").write_text("// ghostty-fx: plain\n")
        self.folder = self.config / "fx-theme"
        for name in ("tmux", "tmp"):
            (self.home / name).mkdir()
        env = {key: value for key, value in os.environ.items() if key not in ("TMUX", "XDG_RUNTIME_DIR", "XDG_CONFIG_HOME", "XDG_DATA_HOME")}
        env |= dict(HOME=str(self.home), TMUX_TMPDIR=str(self.home / "tmux"), TMPDIR=str(self.home / "tmp"),
                    GHOSTTY_FX_VARIANT="", GHOSTTY_FX_MEASURING="")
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
        self.assertRegex(text, r"palette = 60=#\w{6}\n")  # tig's selected line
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

    def test_files_with_a_theme_by_name(self):
        (self.home / "from").write_text('theme = "ayu"\nmode = "ayus"\n#cba6f7\n')
        (self.config / "fx-colors").write_text('file ~/from ~/to "ayu" "terminal"\nlook ~/from ~/new/extra\n')
        self.fx("one")
        self.assertEqual((self.home / "to").read_text(), 'theme = "terminal"\nmode = "ayus"\n#aaaaf0\n')
        self.assertEqual((self.home / "new/extra").read_text(), 'theme = "ayu"\nmode = "ayus"\n#aaaaf0\n')
        self.fx("off")
        self.assertEqual((self.home / "to").read_text(), (self.home / "from").read_text())
        self.assertEqual((self.home / "new/extra").read_text(), "")

    def test_what_an_app_saves_in_its_copy_stays(self):
        source, to = self.home / "from", self.home / "to"
        source.write_text('theme = "ayu"\nmode = "split"\na #cba6f7\nb #b4befe\n')
        (self.config / "fx-colors").write_text('file ~/from ~/to "ayu" "terminal"\n')
        self.fx("one")
        for was, end in (("split", "two"), ("two", "off"), ("off", "one")):
            with self.subTest(end):
                to.write_text(to.read_text().replace(f'"{was}"', f'"{end}"'))
                self.fx(end)
                self.assertEqual(source.read_text(), f'theme = "ayu"\nmode = "{end}"\na #cba6f7\nb #b4befe\n')
        # both changed: one's own file counts
        to.write_text("app\n")
        source.write_text("mine\n")
        self.fx("two")
        self.assertEqual([source.read_text(), to.read_text()], ["mine\n", "mine\n"])

    def test_a_typo_in_ones_own_colors_stops_no_effect(self):
        (self.config / "fx-colors").write_text("file ~/from\n")
        out = StringIO()
        with redirect_stdout(out):
            self.main(["one"])
        self.assertIn("not a line about a file", out.getvalue())
        self.assertIn("selected: one", (self.config / "fx.conf").read_text())

    def test_ones_own_file_keeps_its_colors_mode_and_link(self):
        real, source, to = self.home / "dotfiles", self.home / "from", self.home / "to"
        twins = [f"#{old} twin\n" for old in ("cba6f7", "b4befe")]  # one color in the look
        self.config.joinpath("fx-colors").write_text("file ~/from ~/to\nb4befe mauve\n")
        real.write_text("mode = 1\n" + "".join(twins))
        real.chmod(0o644)
        source.symlink_to(real)
        self.fx("one")
        self.assertEqual(len(set(to.read_text().split("\n")[1:3])), 1)
        to.write_text(to.read_text().replace("mode = 1", "mode = 2"))
        self.fx("off")
        self.assertTrue(source.is_symlink())
        self.assertEqual(real.read_text(), "mode = 2\n" + "".join(twins))
        self.assertEqual(real.stat().st_mode & 0o777, 0o644)

    def test_a_copy_cut_short_is_no_change_by_an_app(self):
        (self.home / "from").write_text("#cba6f7\n")
        (self.config / "fx-colors").write_text("file ~/from ~/to\n")
        self.fx("one")
        with mock.patch.object(looks.Look, "reloaded", side_effect=KeyboardInterrupt), self.assertRaises(KeyboardInterrupt):
            self.fx("two")
        self.fx("off")
        self.assertEqual([(self.home / name).read_text() for name in ("from", "to")], ["#cba6f7\n"] * 2)

    def test_colors_for_scripts(self):
        self.fx("one")
        self.assertEqual(json.loads((self.folder / "colors.json").read_text())["cba6f7"], AOC["mauve"])
        self.fx("plain")
        self.assertFalse((self.folder / "colors.json").exists())

    @bat
    def test_bat(self):
        themes = self.home / ".config/bat/themes"
        themes.mkdir(parents=True)
        (themes / "Own.tmTheme").write_text(
            '<?xml version="1.0"?><plist version="1.0"><dict><key>name</key><string>Own</string><key>settings</key>'
            '<array><dict><key>settings</key><dict><key>foreground</key><string>#CBA6F7</string></dict></dict></array></dict></plist>')
        run = lambda *args: subprocess.run([looks.program("bat"), *args], input="x", capture_output=True, text=True, check=True,
                                           env=os.environ | dict(COLORTERM="truecolor")).stdout
        shown = lambda: run("--theme=Own", "--color=always", "--style=plain")
        run("cache", "--build")
        before = shown()
        self.assertIn("38;2;203;166;247", before)
        (themes / "Gone.tmTheme").symlink_to(self.home / "nowhere")
        self.fx("one")
        self.assertIn("38;2;170;170;240", shown())
        table = self.config / "shaders/fx/themes/one"
        table.write_text(table.read_text() + "code mauve 9c9cd6\n")
        self.fx("theme")
        self.assertIn("38;2;156;156;214", shown())
        self.fx("off")
        self.assertEqual(shown(), before)
        self.assertEqual([path for path in (self.home / "tmp").iterdir() if path.name.startswith("ghostty-fx-")], [])

    def test_code_in_colors_of_its_own(self):
        self.assertEqual(looks.parse_code("blue 7ea6ff\ncode blue d0d07e\n"), {"blue": "d0d07e"})
        self.assertEqual(looks.parse_theme("blue 7ea6ff\ncode blue d0d07e\n")["blue"], "7ea6ff")
        for line in ("code blue", "code blue gold", "code blue d0d07e\ncode blue d0d07f"):
            with self.subTest(line), self.assertRaises(ValueError):
                looks.parse_code(line)

    def test_mixed_colors(self):
        swap = looks.swaps(AOC, "2a2b3c base 50 surface0")
        self.assertEqual(swap, {"2a2b3c": "181832"})
        for line in ("2a2b3c base 50", "2a2b3 base", "2a2b3c nothing"):
            with self.subTest(line), self.assertRaises(ValueError):
                looks.swaps(AOC, line)

    def test_what_a_theme_leaves_out_of_the_bar(self):
        theme = looks.parse_theme("green 00cc00\nyellow ffff66\nsapphire 333388\nsurface0 202040\nmarked ffff66\n")
        self.assertEqual(theme["session"], "00cc00")
        self.assertLessEqual(looks.luminance(theme["cpu"]), looks.QUIET)
        self.assertGreater(looks.luminance(theme["cpu"]), looks.QUIET - 0.02)
        self.assertNotEqual(theme["date"], theme["sapphire"])  # told apart when a config is read again
        self.assertEqual(looks.parse_theme("yellow ffff66\nsurface0 202040\ncpu 123456\n")["cpu"], "123456")

    def test_warnings(self):
        theme = looks.parse_theme("yellow ffff00\nred ff0000\n")
        self.assertEqual([theme[name] for name in ("warning", "high", "error")], ["ffff00", "ff8000", "ff0000"])
        theme = looks.parse_theme("yellow ffff00\nred ff0000\nwarning 0000ff\n")
        self.assertEqual([theme[name] for name in ("warning", "high", "error")], ["0000ff", "800080", "ff0000"])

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
        self.assertIn('--marker="*" --color=hl:#7ea6ff --color=bg+', self.options(socket)[-1])
        self.fx("two")  # straight to another
        self.assertEqual(value("-gwv", "mode-style"), f"bg=#{OTHER['surface0']}\n")
        self.assertEqual(self.options(socket)[-1].count("border:"), 1)
        self.fx("plain")
        self.assertEqual(self.options(socket), before)

    @tmux
    def test_a_server_that_does_not_answer_gets_its_own_back_later(self):
        socket = self.start_tmux()
        before = self.options(socket)
        self.fx("one")
        for step in ("tmux_plan", "tmux_set"):
            with self.subTest(step), mock.patch.object(looks, step, side_effect=subprocess.TimeoutExpired("tmux", 3)):
                self.fx("off")
            self.assertNotEqual(self.options(socket), before)
            self.fx("two")
            self.fx("off")
            self.assertEqual(self.options(socket), before)
            self.fx("one")
        self.fx("off")

    @tmux
    def test_tmux_config_read_again(self):
        socket = self.start_tmux()
        self.fx("one")
        looks.tmux(socket, "set-option", "-gw", "mode-style", "bg=#45475a")
        self.fx("theme")
        self.assertEqual(looks.tmux(socket, "show-options", "-gwv", "mode-style"), "bg=#34345a\n")
        self.fx("off")
        self.assertEqual(looks.tmux(socket, "show-options", "-gwv", "mode-style"), "bg=#45475a\n")

    def test_no_color_twice_in_the_bar(self):
        theme = looks.distinct({"teal": "c5c9c7", "text": "c5c9c7", "peach": "0000ff", "marked": "0000ff"})
        self.assertEqual(theme, {"teal": "c5c9c6", "text": "c5c9c7", "peach": "0000fe", "marked": "0000ff"})

    @tmux
    def test_colors_alike_in_a_look_come_back_apart(self):
        socket = self.start_tmux()
        table = self.config / "shaders/fx/themes/one"
        table.write_text(table.read_text().replace(f"text {AOC['text']}", f"text {AOC['teal']}"))
        for name, color in (("@text", "cdd6f4"), ("@teal", "94e2d5")):
            looks.tmux(socket, "set-option", "-g", name, "#" + color)
        self.fx("one")
        for name in ("text", "teal"):  # a config read again works these out from the ones in the look
            looks.tmux(socket, "set-option", "-gF", f"@from_{name}", f"fg=#{{@{name}}}")
        self.fx("theme")
        self.fx("off")
        self.assertEqual([looks.tmux(socket, "show-options", "-gv", f"@from_{name}") for name in ("text", "teal")],
                         ["fg=#cdd6f4\n", "fg=#94e2d5\n"])

    @tmux
    def test_an_option_new_in_a_config_read_again(self):
        # worked out from an option still in the theme, as set -F does
        socket = self.start_tmux()
        self.fx("one")
        looks.tmux(socket, "set-option", "-gF", "@new", "#[#{mode-style}]")
        self.fx("theme")
        self.fx("two")
        self.assertEqual(looks.tmux(socket, "show-options", "-gv", "@new"), f"#[bg=#{OTHER['surface0']}]\n")
        self.fx("off")
        self.assertEqual(looks.tmux(socket, "show-options", "-gv", "@new"), "#[bg=#313244]\n")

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
            local mauve = require("catppuccin.palettes").get_palette("mocha").mauve
            vim.api.nvim_set_hl(0, "Keyword", { fg = mauve })
            vim.api.nvim_set_hl(0, "@own", { fg = mauve })
            vim.api.nvim_set_hl(0, "@kind.part", { fg = mauve })""")
        folder = self.home / "tmp/nvim.me/x"
        folder.mkdir(parents=True)
        socket = str(folder / "nvim.1.0")
        nvim = subprocess.Popen([looks.program("nvim"), "--clean", "--headless", "--listen", socket, "--cmd",
                                 f"set rtp^={self.home}/nvim", "-c", "colorscheme catppuccin-mocha", "-c", "hi Plugin guifg=#cba6f7 guibg=#123456"],
                                stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.addCleanup(nvim.wait)
        self.addCleanup(nvim.kill)

        def shown():
            ask = "json_encode(map(['Keyword', 'Plugin', '@own', 'New', '@kind.part'], 'synIDattr(synIDtrans(hlID(v:val)), \"fg#\", \"gui\")'))"
            return subprocess.run([looks.program("nvim"), "--clean", "--server", socket, "--remote-expr", ask],
                                  capture_output=True, text=True).stdout.strip()
        end = time.monotonic() + 5
        while "cba6f7" not in shown() and time.monotonic() < end:
            time.sleep(0.05)
        two = "#" + OTHER["mauve"]
        # the scheme's highlights over the rest: what Catppuccin alone colors in code gives way, a plugin's stay
        # and a part that the scheme has no color for takes the whole's
        painted = ["#112233", two, "", "#445566", "#778899"]
        for effect, colors in (("one", ["#aaaaf0"] * 3 + ["", "#aaaaf0"]), ("painted", painted), ("two", [two] * 3 + ["", two]),
                               ("painted", painted), ("plain", ["#cba6f7"] * 3 + ["", "#cba6f7"])):
            self.fx(effect)
            self.assertEqual(json.loads(shown()), colors, effect)

        # from a ghostty-fx before the schemes: what it wrote, and a look it put on
        script = (self.home / "old.lua")
        script.write_text(f"local look = loadfile([[{looks.NVIM}]])\n"
                          "look('start', [==[{\"#cba6f7\": \"#aaaaf0\"}]==])\n_G.ghostty_fx_look.scheme = nil\n"
                          "vim.api.nvim_set_hl(0, 'New', { fg = '#aaaaf0' })\n")
        subprocess.run([looks.program("nvim"), "--clean", "--server", socket, "--remote-expr", f"execute('luafile {script}')"],
                       capture_output=True, check=True)
        self.assertEqual(json.loads(shown()), ["#aaaaf0"] * 5)
        self.fx("two")
        self.assertEqual(json.loads(shown())[:3], [two] * 3)

    @fish
    def test_fish(self):
        (self.home / ".config/fish").mkdir()
        say = "echo $fish_color_command $FZF_DEFAULT_OPTS $LS_COLORS"
        shell = lambda code: subprocess.run([looks.program("fish"), "-c", code], capture_output=True, text=True, check=True).stdout.split("\n")
        start = "set -g fish_color_command 123456; set -gx FZF_DEFAULT_OPTS --color=fg:#cdd6f4; set -gx LS_COLORS 'di=0;38;2;138;173;244:x=1'"
        self.fx("one")
        self.assertEqual(shell(f"{start}; source $ghostty_fx_colors; {say}; source $ghostty_fx_colors off; {say}")[:2],
                         [f"ffff66 --color=fg:#cccccc{looks.menu_options(AOC)} di=0;38;2;126;166;255:x=1", "123456 --color=fg:#cdd6f4 di=0;38;2;138;173;244:x=1"])
        self.fx("off")
        self.assertEqual(shell("echo $ghostty_fx_colors")[0], "")

    @fish
    def test_lists(self):
        (self.home / ".config/fish").mkdir()
        listed = looks.parse_list("text ffffff\nlist folder 010203\nlist small 040506\n")
        self.assertRaises(ValueError, looks.parse_list, "list huge 010203")
        script = self.home / "listed.fish"
        script.write_text(looks.fish_script(AOC, {"8aadf4": "aaaaaa"}, ["folder"], listed))
        say = "echo $LS_COLORS"
        out = subprocess.run([looks.program("fish"), "-c", f"set -gx LS_COLORS 'no=0:di=0;38;2;138;173;244:ex=1'; source {script}; {say}; source {script} off; {say}"],
                             capture_output=True, text=True, check=True).stdout.split()
        self.assertEqual(out, ["no=0:di=0;3;38;2;1;2;3:ex=1", "no=0:di=0;38;2;138;173;244:ex=1"])

    def test_names_are_brightest_in_lists(self):
        table = "\n".join(line for line in """user: "#{mauve}"
group: "#{yellow}"
date:
  hour-old: "#{teal}"
  day-old: "#{sky}"
  older: "#{sapphire}"
permission:
  read: "#{green}"
  no-access: "#{subtext0}"
size:
  small: "#{green}"
  medium: "#{yellow}"
  large: "#{peach}"
git-status:
  default: "#{text}"
  modified: "#{yellow}\"""".split("\n"))
        for path in (ROOT / "shaders/fx/themes").iterdir():
            if path.suffix or path.name == "catppuccin" or not path.is_file():
                continue
            theme, listed = looks.parse_theme(path.read_text()), looks.parse_list(path.read_text())
            out = looks.listing(table.format(**theme), theme, listed)
            names = min(looks.luminance(listed.get("folder", theme["blue"])), looks.luminance(theme["text"]))
            light = {line.split(":")[0].strip(): looks.luminance(line.split("#")[1][:6]) / names for line in out.split("\n") if "#" in line}
            self.assertLessEqual(max(light.values()), 0.9, path.name)
            self.assertLessEqual(light["default"], 0.35, path.name)
            self.assertEqual(len(light), 12)
            self.assertLess(light["older"], light["day-old"], path.name)
            self.assertLess(light["small"], light["large"], path.name)
            sizes = [re.search(f'{key}: "#(.{{6}})', out)[1] for key in ("small", "medium", "large")]
            least = {"crt-amber": 9, "thermal": 8, "crt-game": 11}.get(path.name, 20)  # these show strength, or brighten what is dim
            self.assertGreaterEqual(min(apart(*sizes[:2]), apart(*sizes[1:])), least, f"{path.name}: sizes look alike, {sizes}")
            self.assertLess(light["day-old"], light["hour-old"], path.name)
            self.assertLess(max(light[name] for name in ("user", "group", "read", "no-access", "default")), min(light["small"], light["older"]), path.name)
        small = lambda color, **listed: looks.listing(f'size:\n  small: "#{color}"', AOC, listed)
        self.assertEqual(small("a6e3a1", small="cc66cc"), small("cc66cc"))  # the theme's own line counts
        self.assertNotEqual(small("a6e3a1"), small("cc66cc"))

    def test_lists_with_a_preset_on_and_off(self):
        source, to = self.home / "lsd/normal.yaml", self.home / "lsd/colors.yaml"
        source.parent.mkdir()
        source.write_text('git-status:\n  default: "#cdd6f4"\n  modified: "#f9e2af"\n')
        (self.config / "fx-colors").write_text(f"file {source} {to}\n")
        said = []
        for look in ("one", "off"):
            self.fx(look)
            said.append([looks.luminance(color[:6]) for color in to.read_text().split("#")[1:]])
            self.assertLess(said[-1][0], said[-1][1])
            self.assertLess(said[-1][1], 0.5)
            to.write_text(to.read_text() + "# edited\n")
        self.assertNotEqual(*said)
        self.assertNotIn("edited", source.read_text())

    def test_lists_without_a_preset(self):
        theme = looks.normal("# x\nf38ba8 red\n1e1e2e base\n89b4fa blue\ncdd6f4 text\na6adc8 subtext0\ncdd6fa marked\ned8796 red\n2a2b3c base 50 text\n")
        self.assertEqual(theme["red"], "f38ba8")
        self.assertNotIn("marked", theme)
        out = looks.listing('git-status:\n  default: "#cdd6f4"\n', theme, {})
        self.assertLess(looks.luminance(out.split("#")[1][:6]), 0.36 * looks.luminance("89b4fa"))

    @fish
    def test_the_selection_in_menus(self):
        (self.home / ".config/fish").mkdir()
        shell = lambda code: subprocess.run([looks.program("fish"), "-c", code], capture_output=True, text=True, check=True).stdout.split("\n")
        say = 'echo "$fish_color_search_match $fish_pager_color_selected_completion" (string split -- " --color=" $FZF_DEFAULT_OPTS)[-1] "$fish_pager_color_selected_completion[1] "(set -q fish_pager_color_selected_description; and echo set)'
        start = "set -g fish_color_search_match --background=313244; set -gx FZF_DEFAULT_OPTS --color=bg+:#313244"
        self.fx("one")
        out = shell(f"{start}; source $ghostty_fx_colors; {say}; source $ghostty_fx_colors off; {say}; set -q fish_pager_color_selected_description; or echo gone")
        self.assertEqual(out[0], f"--background={AOC['menu']} {AOC['menu_text']} --bold {looks.menu_options(AOC).split('=')[1]} {AOC['menu_text']} set")
        self.assertEqual(out[-2], "gone")  # as it was: not set

    def test_selections_stand_out(self):
        for path in (ROOT / "shaders/fx/themes").iterdir():
            if path.suffix or path.name == "catppuccin" or not path.is_file():
                continue
            theme = looks.parse_theme(path.read_text())
            light = {name: looks.luminance(theme[name]) + 0.05 for name in ("base", "menu", "selection")}
            self.assertGreater(light["selection"] / light["base"], 1.1, path.name)
            if path.name not in ("crt-color", "crt-game"):  # which brighten it
                self.assertGreater(light["menu"] / light["base"], 1.15, path.name)

    @fish
    def test_open_shells_follow_a_script_that_changed_alone(self):
        (self.home / ".config/fish").mkdir()
        which = lambda: subprocess.run([looks.program("fish"), "-c", "echo $ghostty_fx_colors"], capture_output=True, text=True).stdout
        self.fx("one")
        before = which()
        with mock.patch.dict(looks.FISH, {"command": "red"}):
            self.fx("one")
        self.assertNotEqual(which(), before)

    @fish
    def test_cursive(self):
        (self.home / ".config/fish").mkdir()
        table = self.config / "shaders/fx/themes/one"
        table.write_text(table.read_text() + "cursive command folder prompt\n")
        say = "echo \"$fish_color_command, $fish_color_param, $(string escape -- $pure_color_primary | string join ' '), $LS_COLORS\""
        start = "function _pure_set_color; set_color $$argv[1]; end; set -g fish_color_command 123456; set -g pure_color_primary blue; set -gx LS_COLORS 'di=0;38;2;1;2;3:*.di=1:ln=4'"
        self.fx("one")
        out = subprocess.run([looks.program("fish"), "-c", f"{start}; source $ghostty_fx_colors; source $ghostty_fx_colors; {say}; source $ghostty_fx_colors off; {say}"],
                             capture_output=True, text=True, check=True).stdout.split("\n")
        self.assertEqual(out[0], f"ffff66 --italics, {AOC['flamingo']}, \\e\\[34m\\e\\[3m, di=0;3;38;2;1;2;3:*.di=1:ln=4")
        self.assertTrue(out[1].startswith("123456, ") and out[1].endswith(", blue, di=0;38;2;1;2;3:*.di=1:ln=4"), out[1])
        with self.assertRaises(ValueError):
            looks.parse_cursive("cursive nothing\n")


if __name__ == "__main__":
    unittest.main()
