#!/usr/bin/python3 -I
"""Disposable SafeStart-Test console broker. No lifecycle or arbitrary paths."""
import base64
import json
import os
from pathlib import Path
import pwd
import re
import subprocess
import sys
import tempfile

VM = "ec9e8a7a-30b8-4435-b595-37b49e82d4a6"
HOME = "/var/lib/safestart"
VBOX = "/usr/bin/VBoxManage"
LIMIT = 8 * 1024 * 1024
ENV = {"HOME": HOME, "USER": "safestart", "LOGNAME": "safestart",
       "PATH": "/usr/bin:/bin", "LC_ALL": "C", "VBOX_USER_HOME": HOME + "/.config/VirtualBox"}
# PC set-1 make codes, including a small explicit extended-key set.
KEYS = (set(range(1, 0x54)) - {0x1d, 0x2a, 0x36, 0x38, 0x3a, 0x45, 0x46}) | {0x57, 0x58}
EXT = {0x1c, 0x35, 0x47, 0x48, 0x49, 0x4b, 0x4d, 0x4f, 0x50, 0x51, 0x52, 0x53}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def run(*args):
    return subprocess.run([VBOX, *args], env=ENV, cwd=HOME, check=True,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=8).stdout


def running():
    info = run("showvminfo", VM, "--machinereadable").decode()
    for field in ('name="SafeStart-Test"', 'UUID="' + VM + '"', 'VMState="running"'):
        require(field in info.splitlines(), "Unexpected VM identity or state")
    require('vrde="off"' in info.splitlines(), "VRDE must be disabled")


def chord(request):
    require(set(request) == {"op", "code", "extended", "shift", "ctrl", "alt"}, "Invalid key fields")
    code = request["code"]
    require(type(code) is int and all(type(request[k]) is bool for k in
                                    ("extended", "shift", "ctrl", "alt")), "Invalid key values")
    ext = request["extended"]
    require(code in (EXT if ext else KEYS), "Unsupported key")
    mods = [v for k, v in (("ctrl", 0x1d), ("shift", 0x2a), ("alt", 0x38)) if request[k]]
    sequence = mods + ([0xe0] if ext else []) + [code]
    sequence += ([0xe0] if ext else []) + [code | 0x80]
    sequence += [v | 0x80 for v in reversed(mods)]
    return [f"{v:02x}" for v in sequence]


def dispatch(request, folder):
    require(isinstance(request, dict), "Expected request object")
    if request == {"op": "screen"}:
        running()
        path = Path(folder) / "screen.png"
        path.unlink(missing_ok=True)
        run("controlvm", VM, "screenshotpng", str(path))
        require(0 < path.stat().st_size <= LIMIT, "Invalid screenshot size")
        data = path.read_bytes()
        require(data.startswith(b"\x89PNG\r\n\x1a\n"), "Invalid screenshot")
        return {"png": base64.b64encode(data).decode("ascii")}
    if request.get("op") == "key":
        codes = chord(request)
        running()
        run("controlvm", VM, "keyboardputscancode", *codes)
        return {"ok": True}
    raise ValueError("Unsupported operation")


def main():
    require(len(sys.argv) == 1, "No arguments accepted")
    account = pwd.getpwnam("safestart")
    require(os.getuid() == account.pw_uid and os.geteuid() == account.pw_uid
            and account.pw_dir == HOME, "Must run as safestart, never root")
    os.umask(0o077)
    with tempfile.TemporaryDirectory(prefix="console-", dir=HOME) as folder:
        while True:
            line = sys.stdin.buffer.readline(1025)
            if not line:
                return
            if len(line) > 1024 or not line.endswith(b"\n"):
                raise ValueError("Invalid request length")
            try:
                response = dispatch(json.loads(line), folder)
            except (ValueError, OSError, subprocess.SubprocessError) as exc:
                response = {"error": str(exc)}
            print(json.dumps(response, separators=(",", ":")), flush=True)


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, KeyError) as exc:
        print("FAIL: " + str(exc), file=sys.stderr)
        sys.exit(1)
