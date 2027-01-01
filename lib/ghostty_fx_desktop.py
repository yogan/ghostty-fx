"""A preset's wallpaper and accent color, on every Space and display.

macOS has no call for the wallpaper of a Space that is not showing, so this
edits the settings file its WallpaperAgent reads as it starts, and restarts
that agent: the desktop is plain gray for up to half a second each time.
Screen savers (the file's "Idle") are left alone.

What was there is kept in ~/.config/ghostty/fx-desktop/ and put back only where
a preset's picture still is: a wallpaper chosen meanwhile stays. A Space made
meanwhile, which has the picture too, gets what its display had elsewhere.

The system's Python (3.9) runs this, with a bare PATH.
"""

import contextlib
import copy
import ctypes
import fcntl
import hashlib
import json
import os
from pathlib import Path
import plistlib
import random
import re
import shutil
import subprocess
import tempfile
import time
from urllib.parse import unquote

# Apple's own accent colors: AppleAccentColor, and the highlight each brings.
# No others are possible there.
ACCENTS = {
    "red": (0, "1.000000 0.733333 0.721569 Red"),
    "orange": (1, "1.000000 0.874510 0.701961 Orange"),
    "yellow": (2, "1.000000 0.937255 0.690196 Yellow"),
    "green": (3, "0.752941 0.964706 0.678431 Green"),
    "blue": (4, "0.698039 0.843137 1.000000 Blue"),
    "purple": (5, "0.968627 0.831373 1.000000 Purple"),
    "pink": (6, "1.000000 0.749020 0.823529 Pink"),
    "graphite": (-1, "0.847059 0.847059 0.862745 Graphite"),
}
ACCENT_KEYS = (("AppleAccentColor", "-int"), ("AppleHighlightColor", "-string"))
WIDE = (2560, 1440)  # taken for a display never seen connected
SETTLE = 0.8  # seconds without another switch before the desktop follows
PICTURES = (".heic", ".jpg", ".jpeg", ".png")
# macOS's words for "fill the screen"
FILL = {"placement": {"picker": {"_0": {"id": "Crop"}}}}


def displays():
    """The connected displays: UUID -> [width, height] in pixels."""
    frameworks = "/System/Library/Frameworks/{0}.framework/{0}"
    cg, cf, sync = (ctypes.CDLL(frameworks.format(name)) for name in ("CoreGraphics", "CoreFoundation", "ColorSync"))
    ref = ctypes.c_void_p
    cg.CGDisplayCopyDisplayMode.restype = ref
    for call in (cg.CGDisplayModeGetPixelWidth, cg.CGDisplayModeGetPixelHeight):
        call.argtypes, call.restype = [ref], ctypes.c_size_t
    cg.CGDisplayModeRelease.argtypes = [ref]
    sync.CGDisplayCreateUUIDFromDisplayID.argtypes, sync.CGDisplayCreateUUIDFromDisplayID.restype = [ctypes.c_uint32], ref
    cf.CFUUIDCreateString.argtypes, cf.CFUUIDCreateString.restype = [ref, ref], ref
    cf.CFStringGetCString.argtypes = [ref, ctypes.c_char_p, ctypes.c_long, ctypes.c_uint32]
    cf.CFRelease.argtypes = [ref]
    ids, count, found = (ctypes.c_uint32 * 16)(), ctypes.c_uint32(), {}
    if cg.CGGetActiveDisplayList(16, ids, ctypes.byref(count)):
        return {}
    for display in ids[:count.value]:
        mode, uuid = cg.CGDisplayCopyDisplayMode(display), sync.CGDisplayCreateUUIDFromDisplayID(display)
        if mode and uuid:
            text, name = cf.CFUUIDCreateString(None, uuid), ctypes.create_string_buffer(64)
            cf.CFStringGetCString(text, name, 64, 0x08000100)
            found[name.value.decode()] = [cg.CGDisplayModeGetPixelWidth(mode), cg.CGDisplayModeGetPixelHeight(mode)]
            cf.CFRelease(text)
            cf.CFRelease(uuid)
        if mode:
            cg.CGDisplayModeRelease(mode)
    return found


def notify():
    """Tell the running apps that the accent color changed."""
    cf, ref = ctypes.CDLL("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation"), ctypes.c_void_p
    cf.CFNotificationCenterGetDistributedCenter.restype = ref
    cf.CFStringCreateWithCString.argtypes, cf.CFStringCreateWithCString.restype = [ref, ctypes.c_char_p, ctypes.c_uint32], ref
    cf.CFNotificationCenterPostNotification.argtypes = [ref, ref, ref, ref, ctypes.c_ubyte]
    for name in (b"AppleColorPreferencesChangedNotification", b"AppleAquaColorVariantChanged"):
        cf.CFNotificationCenterPostNotification(cf.CFNotificationCenterGetDistributedCenter(),
                                                cf.CFStringCreateWithCString(None, name, 0x08000100), None, None, 1)


def sized(folder):
    """A preset's pictures: (width, height) -> file, by their names."""
    found = {}
    for path in Path(folder).glob("*"):
        size = re.fullmatch(r"(\d+)x(\d+)\.(heic|jpg|png)", path.name)
        if size:
            found[int(size[1]), int(size[2])] = path
    return found


def own_pictures(folder, preset):
    """One's own pictures for a preset, all in the folder <preset> there. Each
    is for every display; macOS cuts it to shape."""
    return [path for path in sorted((Path(folder) / preset).glob("*"))
            if path.suffix.lower() in PICTURES and not path.name.startswith(".")]


def key(wallpaper):
    """What tells a wallpaper from another: a preset's folder by its name, one's own pictures by theirs."""
    if isinstance(wallpaper, list):
        return [f"{path.parent.name}/{path.name}" for path in wallpaper]
    return wallpaper and wallpaper.name


def best(pictures, size):
    """The picture for a display: its shape first, then its size."""
    shape = lambda of: of[0] / of[1]
    return pictures[min(pictures, key=lambda of: (round(abs(shape(of) - shape(size)), 2), abs(of[0] - size[0])))]


def entries(tree, path=()):
    """Every wallpaper in the settings: (its path, the dict holding it as "Desktop")."""
    for key, value in tree.items() if isinstance(tree, dict) else ():
        if key == "Desktop" and isinstance(value, dict) and "Content" in value:
            yield path, tree
        else:
            yield from entries(value, path + (key,))


def display_of(path):
    """The UUID of the display an entry is for, None for all."""
    return path[path.index("Displays") + 1] if "Displays" in path[:-1] else None


class Desktop:
    def __init__(self, config, home=None):
        home = home or Path.home()
        self.store = home / "Library/Application Support/com.apple.wallpaper/Store/Index.plist"
        self.own = config / "fx-desktop"
        self.saved, self.state = self.own / "Index.plist", self.own / "state.json"

    # what reaches beyond files, for the tests to replace
    displays = staticmethod(displays)
    notify = staticmethod(notify)

    def restart(self):
        subprocess.run(["/usr/bin/pkill", "-U", str(os.getuid()), "-x", "WallpaperAgent"])

    def default(self, *args):
        """macOS's global setting, None where it is not set."""
        out = subprocess.run(["/usr/bin/defaults", *args], capture_output=True, text=True)
        return out.stdout.strip() if out.returncode == 0 else None

    def on(self):
        try:
            return json.loads(self.state.read_text())
        except FileNotFoundError:
            return {}

    def behind(self, wallpaper, accent):
        """Whether the desktop shows something else than this. Never in a
        home without wallpaper settings, such as a test's."""
        if not self.store.is_file():
            return False
        on = self.on()
        return ("going" in on or (on.get("wallpaper"), on.get("accent")) != (key(wallpaper), accent)
                or isinstance(wallpaper, list) and on.get("shown") not in key(wallpaper)
                or bool(wallpaper) and not self.displays().keys() <= on["displays"].keys())

    @contextlib.contextmanager
    def lock(self):
        self.own.mkdir(exist_ok=True)
        with (self.own / "lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            yield

    def show(self, wallpaper, accent):
        """A preset's wallpaper and accent color, None for one's own. The
        wallpaper is a folder with a picture per size, or a list of pictures
        that do for all displays: one of them shows everywhere, picked anew at
        each switch to them. (macOS can rotate them itself, but then each Space
        and display has a different one.)"""
        if not self.store.is_file():
            return
        self.own.mkdir(exist_ok=True)
        on = self.on()
        known = {**on.get("displays", {}), **self.displays()}
        before = on.get("before") if on.get("accent") or "going" in on else None
        shown, last = None, on.get("last", {})  # last: the picture each preset had
        if isinstance(wallpaper, list):
            names = key(wallpaper)
            stays = on.get("wallpaper") == names and on.get("shown") in names
            path = wallpaper[names.index(on["shown"])] if stays else self.pick(wallpaper, last.get(wallpaper[0].parent.name))
            shown = key([path])[0]
            last = {**last, path.parent.name: path.name}
            self.wallpaper([path], known)
        else:
            self.wallpaper(wallpaper, known)
        before = self.accent(accent, on, before)
        self.write(self.state, json.dumps({"wallpaper": key(wallpaper), "shown": shown, "last": last,
                                           "accent": accent, "before": before, "displays": known}).encode())

    # ---------- wallpaper ----------

    def ours(self, holder):
        """The name of the preset's picture (or folder of them) an entry shows,
        None for one's own."""
        start = self.own.as_uri() + "/"
        for choice in holder["Desktop"]["Content"].get("Choices", ()):
            try:
                url = plistlib.loads(choice["Configuration"])["url"]["relative"]
            except (KeyError, TypeError, ValueError, plistlib.InvalidFileException):
                continue
            if url.startswith(start):
                return unquote(url[len(start):].strip("/"))
        return None

    def tidy(self, tree):
        """Remove copies that are of no more use: versions of a picture older
        than its last (that one stays, for when its source can't be read), and
        the folders of links from when macOS rotated them."""
        shown = {self.ours(holder) for _, holder in entries(tree)}
        copies = {}
        for path in self.own.iterdir():
            name = re.fullmatch(r"(.+)-[0-9a-f]{8}(\.\w+)?", path.name)
            if name and path.is_dir():
                if name[1] == "rotation" and path.name not in shown:
                    shutil.rmtree(path, ignore_errors=True)
            elif name and path.suffix.lower() in PICTURES:
                copies.setdefault(name.groups(), []).append(path)
        for versions in copies.values():
            for path in sorted(versions, key=lambda path: path.stat().st_mtime)[:-1]:
                if path.name not in shown:
                    path.unlink(missing_ok=True)

    def copied(self, path):
        """A copy of a picture, under a name of its own: neither another branch
        in the checkout nor macOS's cache can then change what shows. For one
        that can't be read (a cloud folder, offline) the copy from last time."""
        name = f"{path.parent.name}-{path.stem}-"
        try:
            data = path.read_bytes()
        except OSError:
            copies = [last for last in self.own.iterdir()
                      if re.fullmatch(re.escape(name) + "[0-9a-f]{8}" + re.escape(path.suffix), last.name)]
            if not copies:
                raise
            return max(copies, key=lambda last: last.stat().st_mtime)
        copy = self.own / f"{name}{hashlib.sha256(data).hexdigest()[:8]}{path.suffix}"
        if not copy.is_file():
            self.write(copy, data)
        return copy

    def pick(self, pictures, last):
        """One of them by chance, not the last one while there are others."""
        for path in sorted(pictures, key=lambda path: (path.name == last, random.random())):
            with contextlib.suppress(OSError):  # one that can't be read is left out
                self.copied(path)
                return path
        raise ValueError(f"cannot read the pictures in {pictures[0].parent}")

    def wallpaper(self, wallpaper, known):
        now = plistlib.loads(self.store.read_bytes())
        was = copy.deepcopy(now)
        saved = plistlib.loads(self.saved.read_bytes()) if self.saved.is_file() else {}
        if wallpaper:
            if isinstance(wallpaper, list):
                pictures = {WIDE: self.copied(wallpaper[0])}
            else:
                pictures = {size: self.copied(path) for size, path in sized(wallpaper).items()}
            if not pictures:
                raise ValueError(f"no wallpaper in {wallpaper} (<width>x<height>.heic)")
            # whatever is not a preset's is one's own: kept, also what is new since
            for path, holder in entries(now):
                if not self.ours(holder):
                    spot = saved
                    for key in path:
                        spot = spot.setdefault(key, {})
                    spot["Desktop"] = copy.deepcopy(holder["Desktop"])
            self.write(self.saved, plistlib.dumps(saved, fmt=plistlib.FMT_BINARY))
            for path, holder in entries(now):
                display = display_of(path)
                size = known.get(display, WIDE) if display else next(iter(self.displays().values()), WIDE)
                url = best(pictures, size).as_uri()
                content = holder["Desktop"]["Content"]
                content["EncodedOptionValues"] = plistlib.dumps({"values": FILL}, fmt=plistlib.FMT_BINARY)
                content["Choices"] = [{"Provider": "com.apple.wallpaper.choice.image", "Files": [], "Configuration":
                                       plistlib.dumps({"type": "imageFile", "url": {"relative": url}}, fmt=plistlib.FMT_BINARY)}]
        else:
            kept = {path: holder["Desktop"] for path, holder in entries(saved)}
            for path, holder in entries(now):
                if self.ours(holder):
                    # for a Space made meanwhile: what its display has elsewhere, else any
                    like = [old for at, old in kept.items() if display_of(at) == display_of(path)] or list(kept.values())
                    if path in kept or like:
                        holder["Desktop"] = copy.deepcopy(kept.get(path) or like[0])
        if now != was:
            self.write(self.store, plistlib.dumps(now, fmt=plistlib.FMT_BINARY))
            self.restart()
        self.tidy(now)
        if not wallpaper:
            self.saved.unlink(missing_ok=True)

    # ---------- accent color ----------

    def accent(self, accent, on, before):
        """Set it; what was there before, to keep. That is in the state before
        anything changes, with the color on its way ("going"), so that a switch
        cut short leaves no preset's color to be taken for one's own."""
        read = lambda: [self.default("read", "-g", key) for key, _ in ACCENT_KEYS]
        texts = lambda name: [str(value) for value in ACCENTS[name]]
        shown, going = on.get("accent"), on.get("going")
        if accent == shown and "going" not in on:
            return before
        now = read()
        # cut short, one key can be from before and the other not
        known = [texts(name) for name in (shown, going) if name] + [before or []]
        if not (shown or going) or not all(value in [of[i] for of in known if of] for i, value in enumerate(now)):
            before = now  # one's own, chosen meanwhile too
        values = texts(accent) if accent else before
        if values != now:
            self.write(self.state, json.dumps({**on, "before": before, "going": accent or going}).encode())
            for (key, kind), value in zip(ACCENT_KEYS, values):
                self.default(*(["write", "-g", key, kind, value] if value is not None else ["delete", "-g", key]))
            self.notify()
        return before if accent else None

    @staticmethod
    def write(path, data):
        fd, name = tempfile.mkstemp(dir=path.parent)
        with os.fdopen(fd, "wb") as file:
            file.write(data)
        if path.exists():
            shutil.copymode(path, name)
        os.replace(name, path)


def settle(path):
    """Wait until a file has not changed for a moment."""
    while path.exists() and (left := path.stat().st_mtime + SETTLE - time.time()) > 0:
        time.sleep(min(left, SETTLE))
