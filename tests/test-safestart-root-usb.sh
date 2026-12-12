#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 -B - <<'PY'
import copy
import importlib.util
import json
from pathlib import Path
from tempfile import TemporaryDirectory

spec = importlib.util.spec_from_file_location("usb", "boot/safestart-root-usb.py")
u = importlib.util.module_from_spec(spec)
spec.loader.exec_module(u)

def rejects(fn):
    try:
        fn()
    except ValueError:
        return
    raise AssertionError("Expected rejection")

with TemporaryDirectory() as tmp:
    u.BASE = Path(tmp)
    u.TARGET = u.BASE / "vmseal"
    part = {"name": "/dev/sdz1", "type": "part", "fstype": "vfat", "label": "VMSEAL",
            "uuid": u.UUID, "partuuid": u.PARTUUID, "maj:min": "65:145", "mountpoints": [None]}
    disk = {"name": "/dev/sdz", "type": "disk", "tran": "usb", "maj:min": "65:144",
            "mountpoints": [None], "children": [part]}
    devices = [disk]
    rows = []
    events = []
    bad_options = False
    serial = u.SERIAL
    seq = "139"
    def run(tool, *args):
        events.append(tool)
        if tool == "lsblk":
            return json.dumps({"blockdevices": devices})
        if tool == "udevadm":
            return ("ID_BUS=usb\nID_SERIAL_SHORT=" + serial + "\nID_VENDOR_ID=346d\n"
                    "ID_MODEL_ID=5678\nUDISKS_IGNORE=1\nUDISKS_AUTO=0\nDISKSEQ=" + seq + "\n")
        if tool == "findmnt":
            return json.dumps({"filesystems": rows})
        if tool == "mount":
            assert args[-2:] == ("/dev/sdz1", str(u.TARGET))
            part["mountpoints"] = [str(u.TARGET)]
            opts = args[3]
            rows.append({"target": str(u.TARGET), "source": "/dev/sdz1", "maj:min": "65:145",
                         "fstype": "vfat", "fsroot": "/", "options": opts if not bad_options else "rw"})
            return ""
        if tool == "umount":
            assert args == (str(u.TARGET),)
            part["mountpoints"] = [None]
            rows.clear()
            return ""
        raise AssertionError(tool)
    u.run = run
    u.block = lambda path, number: None
    u.private_directory = lambda path: None
    assert u.identify()["diskseq"] == "139"
    for mode in ("ro", "rw"):
        with u.mounted(mode) as path:
            assert path == u.TARGET
        assert not rows
    def attempt():
        with u.mounted("ro"):
            raise AssertionError("Unexpected mount")
    bad_options = True
    rejects(attempt)
    assert not rows
    bad_options = False
    try:
        with u.mounted("ro"):
            raise RuntimeError("work failed")
    except RuntimeError:
        pass
    assert not rows
    for bad in ("wrong-serial", "wrong-part", "duplicate", "extra-part", "pre-mounted"):
        before = events.count("mount")
        original = copy.deepcopy(devices)
        if bad == "wrong-serial":
            serial = "other"
        elif bad == "wrong-part":
            part["partuuid"] = "other"
        elif bad == "duplicate":
            devices.append(copy.deepcopy(disk))
        elif bad == "extra-part":
            disk["children"].append({"name": "/dev/sdz2"})
        else:
            part["mountpoints"] = ["/elsewhere"]
        rejects(attempt)
        assert events.count("mount") == before
        serial = u.SERIAL
        devices[:] = original
        disk = devices[0]
        part = disk["children"][0]
    old = u.identify()
    seq = "140"
    rejects(lambda: u.same(old, u.identify()))
    seq = "139"
    rows.append({"target": str(u.TARGET), "source": "/dev/other"})
    rejects(attempt)
    rows.clear()
    (u.TARGET / "unexpected").write_text("do not mount over this")
    rejects(attempt)
print("Root-only USB fixture checks passed")
PY
