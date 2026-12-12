#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 -B - <<'PY'
import copy
import importlib.util
import json
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory

spec = importlib.util.spec_from_file_location("usb", "boot/safestart-usb.py")
u = importlib.util.module_from_spec(spec)
spec.loader.exec_module(u)

def rejects(fn):
    try:
        fn()
    except (ValueError, subprocess.CalledProcessError):
        return
    raise AssertionError("Expected rejection")

with TemporaryDirectory() as tmp:
    part = {"name": "/dev/sdz1", "type": "part", "fstype": "vfat",
            "label": u.LABEL, "uuid": u.UUID, "maj:min": "65:145", "mountpoints": [None]}
    disk = {"name": "/dev/sdz", "type": "disk", "tran": "usb", "children": [part]}
    fixture = [disk]
    commands = []
    bad_options = False
    bad_source = False
    busy = False
    mode = None
    def run(*args):
        global mode
        commands.append(args)
        if args[0] == "lsblk":
            return json.dumps({"blockdevices": fixture})
        if args[0] == "udisksctl":
            assert args[3] == "/dev/sdz1"
            if args[1] == "mount":
                assert args[4] == "--options"
                mode = args[5].split(",")[0]
                part["mountpoints"] = [tmp]
            else:
                assert args[1] == "unmount"
                assert "--force" not in args
                if busy:
                    raise subprocess.CalledProcessError(1, args)
                part["mountpoints"] = [None]
            return ""
        assert args[0] == "findmnt"
        return json.dumps({"filesystems": [{"source": "/dev/other" if bad_source else "/dev/sdz1", "target": tmp,
                           "fstype": "vfat", "maj:min": "65:145", "fsroot": "/",
                           "options": "rw,nosuid,nodev,noexec" if bad_options else
                           mode + ",nosuid,nodev,noexec"}]})
    u.run = run
    assert u.identify()["mountpoints"] == []
    for requested in ("ro", "rw"):
        with u.mounted(requested) as path:
            assert path == Path(tmp)
            assert mode == requested
        assert u.identify()["mountpoints"] == []
    try:
        with u.mounted("ro"):
            raise RuntimeError("operation failed")
    except RuntimeError:
        pass
    assert u.identify()["mountpoints"] == []
    bad_options = True
    def check():
        with u.mounted("ro"):
            raise AssertionError("Unexpected mount")
    rejects(check)
    assert u.identify()["mountpoints"] == []
    bad_options = False
    part["mountpoints"] = [tmp]
    before = len([c for c in commands if c[0] == "udisksctl"])
    rejects(check)
    assert len([c for c in commands if c[0] == "udisksctl"]) == before
    # A verified conventional desktop mount is released, never adopted.
    u.desktop_mountpoints = lambda: {Path(tmp)}
    mode = "rw"
    before = len(commands)
    with u.mounted("ro") as path:
        assert path == Path(tmp)
        assert mode == "ro"
    calls = [c[1] for c in commands[before:] if c[0] == "udisksctl"]
    assert calls == ["unmount", "mount", "unmount"]
    assert u.identify()["mountpoints"] == []
    # Busy desktop mount fails without force or subsequent mount.
    part["mountpoints"] = [tmp]
    busy = True
    before = len(commands)
    rejects(check)
    assert [c[1] for c in commands[before:] if c[0] == "udisksctl"] == ["unmount"]
    assert u.identify()["mountpoints"] == [tmp]
    busy = False
    # Mismatched source or multiple mounts must not trigger unmount.
    bad_source = True
    before = len(commands)
    rejects(check)
    assert not [c for c in commands[before:] if c[0] == "udisksctl"]
    bad_source = False
    part["mountpoints"] = [tmp, "/other"]
    before = len(commands)
    rejects(check)
    assert not [c for c in commands[before:] if c[0] == "udisksctl"]
    part["mountpoints"] = [None]
    part["label"] = "OTHER"
    rejects(u.identify)
    part["label"] = u.LABEL
    disk["tran"] = "sata"
    rejects(u.identify)
    disk["tran"] = "usb"
    fixture.append(copy.deepcopy(disk))
    rejects(u.identify)
    fixture.clear()
    rejects(u.identify)
print("SafeStart USB mount fixture checks passed")
PY
