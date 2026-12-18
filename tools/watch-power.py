"""Keeps a user-launched macOS compare-power.py campaign going: the sudo ticket
renewed and the Mac awake. Away from Ghostty or its fx-measure window, the run
pauses itself and continues on return; with the pointer on another Mac
(Universal Control) it goes on.

When it ends, it rebuilds the FX page (so the run's figures show there, as
trials of the release candidates) and sends an ntfy.sh message with the
results (compare-power.py summary: each preset's watts per display, against
the figures kept before and the budget); also one when
the run stays paused for a minute after measuring began. The topic: env
GHOSTTY_FX_NTFY, else git config ghostty-fx.ntfy, else
~/.config/agent-notify/ntfy-topic; --no-notify sends none. Other arguments go
to compare-power.py run."""

import ctypes
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import time
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
PROGRESS = Path.home() / ".config/ghostty/fx-measure.js"


def ntfy_topic():
    topic = os.environ.get("GHOSTTY_FX_NTFY") or subprocess.run(
        ["git", "-C", str(ROOT), "config", "ghostty-fx.ntfy"], capture_output=True, text=True
    ).stdout.strip()
    if not topic:
        try:
            topic = (Path.home() / ".config/agent-notify/ntfy-topic").read_text().strip()
        except OSError:
            pass
    return topic or None


def notify(topic, title, body, priority=3, tags=""):
    """One ntfy.sh message; never fails the run."""
    if not topic:
        return
    headers = {"Title": title, "Priority": str(priority)} | ({"Tags": tags} if tags else {})
    try:
        urllib.request.urlopen(
            urllib.request.Request(f"https://ntfy.sh/{topic}", data=body.encode(), headers=headers),
            timeout=10,
        ).read()
    except OSError as err:
        print(f"ntfy: {err}", file=sys.stderr)


def progress():
    """What compare-power.py run says it is doing (its fx-measure.js)."""
    import json

    try:
        text = PROGRESS.read_text()
        return json.loads(text.removeprefix("ghosttyFxMeasure(").rstrip().removesuffix(");"))
    except (OSError, ValueError):
        return {}


def rebuild_page():
    """The FX page, where the reference-transaction hook puts it."""
    out = os.environ.get("GHOSTTY_FX_PAGE") or subprocess.run(
        ["git", "-C", str(ROOT), "config", "ghostty-fx.page"], capture_output=True, text=True
    ).stdout.strip() or str(Path.home() / "Documents/claude-artifacts/ghostty-fx/ghostty-fx.html")
    done = subprocess.run(
        [sys.executable, str(ROOT / "tools/shader.py"), "page", "-o", out],
        cwd=ROOT, capture_output=True, text=True,
    )
    return out if done.returncode == 0 else None


def results(since):
    """compare-power.py summary of the runs since the stamp, (title, body), or None."""
    done = subprocess.run(
        [sys.executable, str(ROOT / "tools/compare-power.py"), "summary", "--since", since],
        cwd=ROOT, capture_output=True, text=True, timeout=300,
    )
    if done.returncode != 0 or not done.stdout.strip():
        return None
    title, _, body = done.stdout.strip().partition("\n")
    return title, body


def output(*command):
    return subprocess.check_output(command, text=True, timeout=4).strip()


class NotStarted(RuntimeError):
    pass


def seat():
    front = output("/usr/bin/lsappinfo", "front")
    # macOS 27 prints the whole record, bundleID="…"; before, "CFBundleIdentifier"="…"
    bundle = re.search(
        r'(?:"CFBundleIdentifier"|bundleID)="([^"]*)"',
        output("/usr/bin/lsappinfo", "info", "-only", "bundleid", front),
    )
    # Universal Control: the pointer is on another Mac already (compare-power.py
    # sees to it that Ghostty is the topmost window here)
    if not bundle or bundle[1] not in ("com.mitchellh.ghostty", "com.apple.universalcontrol"):
        raise RuntimeError(f"Ghostty lost focus: {bundle[1] if bundle else 'unknown application'}")
    session = output("/usr/sbin/ioreg", "-n", "Root", "-d1")
    if re.search(r'CGSSessionScreenIsLocked"\s*=\s*(?:Yes|true)', session):
        raise RuntimeError("screen locked")
    if 'CGSSessionOnConsoleKey"=Yes' not in session:
        raise RuntimeError("no active console session")
    saver = subprocess.run(
        ["/usr/bin/pgrep", "-x", "ScreenSaverEngine"], capture_output=True
    )
    if saver.returncode != 1:
        raise RuntimeError("screen saver active or could not check its state")


def main(topic=None):
    try:
        seat()
    except RuntimeError as err:
        raise NotStarted(str(err)) from None
    # Refresh local user activity periodically. caffeinate -u alone expires
    # after five seconds; do not change the user's persistent lock settings.
    cf = ctypes.CDLL(
        "/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation"
    )
    cf.CFStringCreateWithCString.argtypes = [
        ctypes.c_void_p,
        ctypes.c_char_p,
        ctypes.c_uint32,
    ]
    cf.CFStringCreateWithCString.restype = ctypes.c_void_p
    cf.CFRelease.argtypes = [ctypes.c_void_p]
    name = cf.CFStringCreateWithCString(
        None, b"Ghostty GPU power comparison", 0x08000100
    )
    io = ctypes.CDLL("/System/Library/Frameworks/IOKit.framework/IOKit")
    declare = io.IOPMAssertionDeclareUserActivity
    declare.argtypes = [
        ctypes.c_void_p,
        ctypes.c_uint32,
        ctypes.POINTER(ctypes.c_uint32),
    ]
    aid = ctypes.c_uint32()
    child = None

    def stop(*_):
        raise KeyboardInterrupt

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGHUP, stop)
    try:
        if declare(name, 0, ctypes.byref(aid)) != 0:
            raise RuntimeError("could not assert local user activity")
        # Separate group lets the guard interrupt both sudo/measure AND the
        # orchestrator, so the sampler restores the original selection.
        cmd = [
            sys.executable,
            str(Path(__file__).with_name("compare-power.py")),
            "run",
            *ARGS,
        ]
        # Keep the controlling tty: sudo -n needs the ticket from sudo -v in
        # this tmux pane. A new session would lose that association.
        child = subprocess.Popen(cmd, preexec_fn=os.setpgrp)
        last_activity = last_ticket = last_look = time.monotonic()
        measuring, paused_since, told = False, None, False
        # Ghostty or its fx-measure window losing the front pauses the run
        # (compare-power.py waits and continues), so only its start needs a seat
        while child.poll() is None:
            # Renew the sudo ticket from the start, so a long run (both displays,
            # one measure per stretch) never asks for the password again.
            if time.monotonic() - last_ticket >= 60:
                subprocess.run(["sudo", "-n", "-v"], capture_output=True)
                last_ticket = time.monotonic()
            if time.monotonic() - last_activity >= 20:
                if declare(name, 0, ctypes.byref(aid)) != 0:
                    raise RuntimeError("user-activity assertion failed")
                last_activity = time.monotonic()
            # a pause that lasts, once measuring began (not the wait at the start)
            if topic and time.monotonic() - last_look >= 15:
                last_look = time.monotonic()
                m = progress()
                measuring = measuring or m.get("done", 0) > 0 or bool(m.get("running") and m.get("step") and not m.get("paused"))
                if m.get("paused") and measuring:
                    paused_since = paused_since or time.monotonic()
                    if not told and time.monotonic() - paused_since > 60:
                        notify(topic, "Ghostty FX measurement paused",
                               f"{m['paused']} ({m.get('done')}/{m.get('total')} pairs, round {m.get('round')}/{m.get('rounds')})",
                               4, "pause_button")
                        told = True
                else:
                    paused_since, told = None, False
            try:
                child.wait(timeout=2)
            except subprocess.TimeoutExpired:
                pass
        return child.returncode
    finally:
        if child is not None and child.poll() is None:
            os.killpg(child.pid, signal.SIGINT)
            child.wait()
        if aid.value:
            io.IOPMAssertionRelease(aid.value)
        cf.CFRelease(name)


if __name__ == "__main__":
    if {"-h", "--help"} & set(sys.argv[1:]):
        print(__doc__, "\n", flush=True)
        sys.exit(subprocess.call([sys.executable, str(Path(__file__).with_name("compare-power.py")), "--help"]))
    # An observer can follow this small status file without drawing anything
    # in the measuring terminal or needing access to the privileged sampler.
    status = Path.home() / "Library/Caches/ghostty-power-watch.log"

    def report(event):
        with status.open("a", encoding="utf-8") as log:
            print(time.strftime("%Y-%m-%d %H:%M:%S"), os.getpid(), event, file=log)

    ARGS = [a for a in sys.argv[1:] if a != "--no-notify"]
    topic = None if "--no-notify" in sys.argv[1:] else ntfy_topic()

    def finish(title, body, priority=3, tags=""):
        page = rebuild_page()
        notify(topic, title, body + ("" if page else " The FX page did not rebuild."), priority, tags)

    report("starting")
    # the runs this one writes: their folders start with a UTC stamp, later than this
    since = time.strftime("%Y%m%dT%H%M%SZ", time.gmtime())
    try:
        code = main(topic)
        report("finished" if code == 0 else f"failed: sampler exit {code}")
        m = progress()
        try:
            found = results(since)
        except (OSError, subprocess.SubprocessError):
            found = None
        if code == 0:
            title, body = found or ("Ghostty FX measurement finished",
                                    f"{m.get('done')}/{m.get('total')} pairs; no results to sum up (see the FX page).")
            finish(title, body, 3, "white_check_mark")
        else:
            # a display's results are written when it is done: those that are
            body = f"compare-power.py exit {code}, {m.get('done')}/{m.get('total')} pairs."
            finish("Ghostty FX measurement failed", body + (f"\n{found[1]}" if found else ""), 4, "warning")
        sys.exit(code)
    except KeyboardInterrupt:
        report("interrupted")
        sys.exit(130)
    except NotStarted as err:
        report(f"not started: {err}")
        notify(topic, "Ghostty FX measurement did not start", f"{err}. Nothing was measured; start it again.", 4, "warning")
        sys.exit(f"Not started: {err}")
    except (RuntimeError, OSError, subprocess.SubprocessError) as err:
        report(f"failed: {err}")
        finish("Ghostty FX measurement failed", str(err), 4, "warning")
        sys.exit(str(err))
