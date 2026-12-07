"""Keeps a user-launched macOS compare-power.py campaign going: the sudo ticket
renewed and the Mac awake. Away from Ghostty or its fx-measure window, the run
pauses itself and continues on return."""

import ctypes
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import time


def output(*command):
    return subprocess.check_output(command, text=True, timeout=4).strip()


def seat():
    front = output("/usr/bin/lsappinfo", "front")
    bundle = output("/usr/bin/lsappinfo", "info", "-only", "bundleid", front)
    if bundle != '"CFBundleIdentifier"="com.mitchellh.ghostty"':
        raise RuntimeError(f"Ghostty lost focus: {bundle or 'unknown application'}")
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


def main():
    seat()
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
            *sys.argv[1:],
        ]
        # Keep the controlling tty: sudo -n needs the ticket from sudo -v in
        # this tmux pane. A new session would lose that association.
        child = subprocess.Popen(cmd, preexec_fn=os.setpgrp)
        last_activity = last_ticket = time.monotonic()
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
    # An observer can follow this small status file without drawing anything
    # in the measuring terminal or needing access to the privileged sampler.
    status = Path.home() / "Library/Caches/ghostty-power-watch.log"

    def report(event):
        with status.open("a", encoding="utf-8") as log:
            print(time.strftime("%Y-%m-%d %H:%M:%S"), os.getpid(), event, file=log)

    report("starting")
    try:
        code = main()
        report("finished" if code == 0 else f"failed: sampler exit {code}")
        sys.exit(code)
    except KeyboardInterrupt:
        report("interrupted")
        sys.exit(130)
    except (RuntimeError, OSError, subprocess.SubprocessError) as err:
        report(f"failed: {err}")
        sys.exit(str(err))
