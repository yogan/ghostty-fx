"""lib/ghostty_fx_desktop.py: a preset's wallpaper and accent color on every
Space and display, and one's own back. Nothing here reaches the real desktop."""

import copy
import itertools
import json
import os
import plistlib
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "lib"))
import ghostty_fx_desktop as fx

LAPTOP, MONITOR, UNSEEN = "37D8", "B407", "F875"


def picture(name, style=b"dynamic"):
    return {"Content": {"Choices": [{"Provider": "com.apple.wallpaper.choice.image", "Files": [],
                                     "Configuration": plistlib.dumps({"type": "imageFile", "url": {"relative": f"file:///{name}"}},
                                                                     fmt=plistlib.FMT_BINARY)}],
                        "EncodedOptionValues": style, "Shuffle": "$null"}}


def space(name, *displays):
    return {"Default": {"Desktop": picture(name), "Idle": picture("saver")},
            "Displays": {display: {"Desktop": picture(f"{name}-{display}"), "Idle": picture("saver")} for display in displays}}


class Fake(fx.Desktop):
    """Without macOS: its settings in a dict, its restarts and notices counted."""

    def __init__(self, home):
        super().__init__(home / "config", home)
        self.connected, self.settings, self.restarts, self.notices = {LAPTOP: [3024, 1964]}, {}, 0, 0

    def displays(self):
        return self.connected

    def restart(self):
        self.restarts += 1

    def notify(self):
        self.notices += 1

    def default(self, what, _, key, kind=None, value=None):
        if what == "read":
            return self.settings.get(key)
        self.settings.pop(key, None)
        if what == "write":
            self.settings[key] = value


class DesktopTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        home = Path(folder.name)
        (home / "config").mkdir()
        self.presets = {}
        for name in ("amber", "blue"):
            self.presets[name] = home / "wallpapers" / name
            self.presets[name].mkdir(parents=True)
            for size in ("3024x1964", "2560x1440"):
                (self.presets[name] / f"{size}.heic").write_bytes(f"{name} {size}".encode())
        self.desktop = Fake(home)
        self.before = {"AllSpacesAndDisplays": {"Type": "idle", "Idle": picture("saver")},
                       "SystemDefault": {"Desktop": picture("default"), "Idle": picture("saver")},
                       "Displays": {LAPTOP: {"Desktop": picture("laptop")}},
                       "Spaces": {"one": space("one", LAPTOP, MONITOR), "two": space("two", LAPTOP, UNSEEN)}}
        self.desktop.store.parent.mkdir(parents=True)
        self.put(self.before)

    def put(self, tree):
        self.desktop.store.write_bytes(plistlib.dumps(tree, fmt=plistlib.FMT_BINARY))

    def now(self):
        return plistlib.loads(self.desktop.store.read_bytes())

    def shown(self, tree=None):
        """Each entry's picture, by name."""
        return {path: plistlib.loads(holder["Desktop"]["Content"]["Choices"][0]["Configuration"])["url"]["relative"].rsplit("/", 1)[1]
                for path, holder in fx.entries(tree or self.now())}

    def test_every_space_gets_the_picture_for_its_display(self):
        self.desktop.connected[MONITOR] = [2560, 1440]
        self.desktop.show(self.presets["amber"], None)
        shown = self.shown()
        self.assertEqual(shown.keys(), self.shown(self.before).keys())
        for path, name in shown.items():
            wide = fx.display_of(path) in (MONITOR, UNSEEN)
            self.assertTrue(name.startswith("amber-2560x1440-" if wide else "amber-3024x1964-"), (path, name))
            self.assertTrue((self.desktop.own / name).is_file())
        self.assertEqual(self.now()["Spaces"]["one"]["Default"]["Idle"], picture("saver"))
        self.assertEqual(self.desktop.restarts, 1)

    def test_all_comes_back_exactly(self):
        self.desktop.show(self.presets["amber"], "orange")
        self.desktop.show(self.presets["blue"], "blue")
        self.assertTrue(all(name.startswith("blue-") for name in self.shown().values()))
        self.desktop.show(None, None)
        self.assertEqual(self.now(), self.before)
        self.assertEqual(self.desktop.settings, {})
        self.assertFalse(self.desktop.saved.exists())

    def test_copies_of_no_more_use_go(self):
        mine = self.presets["amber"].parent / "mine"
        mine.mkdir()
        for name in ("a", "b c"):
            (mine / f"{name}.png").write_bytes(name.encode())
        for name in ("b c.png", "a.png"):
            self.desktop.show([mine / name], None)
        rotation = self.desktop.own / "rotation-0123abcd"  # from when macOS rotated them
        rotation.mkdir()
        old, = self.desktop.own.glob("mine-a-*")
        os.utime(old, (1, 1))
        (mine / "a.png").write_bytes(b"another")
        self.desktop.show([mine / "a.png"], None)
        self.assertFalse(old.exists() or rotation.exists())
        self.desktop.show(None, None)
        # a last version of each stays, for when its source can't be read
        self.assertEqual(sorted(path.name[:-13] for path in self.desktop.own.glob("*.png")), ["mine-a", "mine-b c"])

    def test_what_was_chosen_meanwhile_stays(self):
        self.desktop.show(self.presets["amber"], "orange")
        tree = self.now()
        tree["Spaces"]["one"]["Displays"][LAPTOP]["Desktop"] = picture("chosen")
        self.put(tree)
        self.desktop.settings["AppleAccentColor"] = "6"
        self.desktop.show(self.presets["blue"], "blue")  # over it, but kept
        self.desktop.show(None, None)
        self.before["Spaces"]["one"]["Displays"][LAPTOP]["Desktop"] = picture("chosen")
        self.assertEqual(self.now(), self.before)
        self.assertEqual(self.desktop.settings["AppleAccentColor"], "6")

    def test_a_new_space_gets_ones_own(self):
        self.desktop.show(self.presets["amber"], None)
        tree = self.now()
        tree["Spaces"]["new"] = copy.deepcopy(tree["Spaces"]["one"])
        self.put(tree)
        self.desktop.show(None, None)
        own = set(self.shown(self.before).values())
        shown = self.shown()
        self.assertLessEqual(set(shown.values()), own)
        self.assertTrue(shown["Spaces", "new", "Displays", MONITOR].endswith(MONITOR))

    def test_an_own_accent_comes_back(self):
        own = {"AppleAccentColor": "5", "AppleHighlightColor": "0.9 0.8 1.0 Purple"}
        self.desktop.settings = dict(own)
        self.desktop.show(None, "orange")
        self.assertEqual(self.desktop.settings["AppleAccentColor"], "1")
        self.desktop.show(None, None)
        self.assertEqual(self.desktop.settings, own)
        self.assertEqual((self.desktop.notices, self.desktop.restarts), (2, 0))

    def test_an_own_accent_survives_a_switch_cut_short(self):
        own = {"AppleAccentColor": "5", "AppleHighlightColor": "0.9 0.8 1.0 Purple"}
        whole = self.desktop.default

        def after(writes):
            def default(what, *args):
                nonlocal writes
                if what != "read":
                    if not writes:
                        raise KeyboardInterrupt
                    writes -= 1
                return whole(what, *args)
            return default
        for first, writes, then in itertools.product((None, "green"), (0, 1, 2), ("orange", "blue", None)):
            with self.subTest(first=first, writes=writes, then=then):
                self.desktop.settings = dict(own)
                self.desktop.show(None, first)
                with mock.patch.object(self.desktop, "default", after(writes)), \
                        mock.patch.object(self.desktop, "notify", side_effect=KeyboardInterrupt), self.assertRaises(KeyboardInterrupt):
                    self.desktop.show(None, "orange")
                self.assertTrue(self.desktop.behind(None, first))
                self.desktop.show(None, then)
                self.assertEqual(self.desktop.settings["AppleAccentColor"], str(fx.ACCENTS[then][0]) if then else "5")
                self.desktop.show(None, None)
                self.assertEqual(self.desktop.settings, own)

    def test_nothing_happens_twice(self):
        amber = self.presets["amber"]
        self.assertTrue(self.desktop.behind(amber, "orange"))
        self.desktop.show(amber, "orange")
        self.assertFalse(self.desktop.behind(amber, "orange"))
        self.desktop.show(amber, "orange")
        self.assertEqual((self.desktop.notices, self.desktop.restarts), (1, 1))
        self.desktop.connected[MONITOR] = [2560, 1440]  # one never seen: its shape is news
        self.assertTrue(self.desktop.behind(amber, "orange"))

    def test_one_picture_of_ones_own_does_for_every_display(self):
        folder = self.desktop.own.parent / "fx-wallpapers"
        (folder / "matrix").mkdir(parents=True)
        (folder / "matrix/city.jpeg").write_bytes(b"city")
        (folder / "matrix/city.txt").write_bytes(b"where from")
        own = fx.own_pictures(folder, "matrix")
        self.assertEqual(([path.name for path in own], fx.own_pictures(folder, "amber")), (["city.jpeg"], []))
        self.desktop.show(own, "green")
        self.assertEqual(len(set(self.shown().values())), 1)
        self.assertFalse(self.desktop.behind(own, "green"))
        self.desktop.show(None, None)
        self.assertEqual(self.now(), self.before)

    def test_a_picture_that_cannot_be_read_now_shows_from_last_time(self):
        folder = self.desktop.own.parent / "fx-wallpapers" / "matrix"
        folder.mkdir(parents=True)
        picture = folder / "city.jpeg"
        picture.write_bytes(b"city")
        self.desktop.show([picture], "green")
        shown = self.shown()
        self.desktop.show(None, None)
        picture.chmod(0)  # as a cloud folder's file, offline
        self.desktop.show([picture], "green")
        self.assertEqual(self.shown(), shown)

    def test_one_of_several_pictures_shows_everywhere(self):
        folder = self.desktop.own.parent / "fx-wallpapers" / "aoc"
        folder.mkdir(parents=True)
        for name in ("snow.png", "snow night.png", "tree.jpg", ".hidden.png", "notes.txt"):
            (folder / name).write_bytes(name.encode())
        own = fx.own_pictures(folder.parent, "aoc")
        self.assertEqual([path.name for path in own], ["snow night.png", "snow.png", "tree.jpg"])
        self.desktop.connected[MONITOR] = [2560, 1440]

        def one():
            name, = set(self.shown().values())  # the same on every Space and display
            picture = (self.desktop.own / unquote(name)).read_text()
            self.assertEqual(self.desktop.on()["shown"], f"aoc/{picture}")
            return picture
        self.desktop.show(own, None)
        first = one()
        # it stays, also through a call to show it again
        self.assertFalse(self.desktop.behind(own, None))
        self.desktop.show(own, None)
        self.assertEqual((one(), self.desktop.restarts), (first, 1))
        # another at the next switch to them
        self.desktop.show(None, None)
        self.assertEqual(self.now(), self.before)
        self.assertIsNone(self.desktop.on()["shown"])
        self.desktop.show(own, None)
        self.assertNotEqual(one(), first)
        # one of them, to stay with
        self.assertTrue(self.desktop.behind(own[1:2], None))
        self.desktop.show(own[1:2], None)
        self.assertEqual(one(), "snow.png")
        # one gone, one not to be read and never seen: one of the others
        (folder / "new.png").write_bytes(b"new")
        (folder / "new.png").chmod(0)
        (folder / "tree.jpg").unlink()
        for _ in range(4):
            self.desktop.show(None, None)
            self.desktop.show(fx.own_pictures(folder.parent, "aoc"), None)
            self.assertIn(one(), ("snow night.png", "snow.png"))

    def test_from_when_macos_rotated_them(self):
        mine = [path for path in self.presets["amber"].iterdir()]
        self.desktop.show(mine, None)
        state = self.desktop.on()
        del state["shown"], state["last"]
        self.desktop.state.write_text(json.dumps(state))
        self.assertTrue(self.desktop.behind(mine, None))
        self.desktop.show(mine, None)
        self.assertFalse(self.desktop.behind(mine, None))

    def test_a_home_without_settings_is_left_alone(self):
        self.desktop.store.unlink()
        self.assertFalse(self.desktop.behind(self.presets["amber"], "orange"))
        self.desktop.show(self.presets["amber"], "orange")
        self.assertEqual((self.desktop.settings, self.desktop.restarts), ({}, 0))


if __name__ == "__main__":
    unittest.main()
