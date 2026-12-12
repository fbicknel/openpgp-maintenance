#!/usr/bin/python3 -I
"""Root-only VMSEAL mount qualification; never edits seal records."""
import argparse
from contextlib import contextmanager
import fcntl
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys

UUID = "34FF-FD62"
SERIAL = "3752941080225467299"
PARTUUID = "6684c5f0-01"
BASE = Path("/run/safestart")
TARGET = BASE / "vmseal"
ENV = {"PATH": "/usr/bin:/bin", "LC_ALL": "C"}
TOOLS = {"lsblk": "/usr/bin/lsblk", "udevadm": "/usr/bin/udevadm",
         "findmnt": "/usr/bin/findmnt", "mount": "/usr/bin/mount",
         "umount": "/usr/bin/umount"}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def run(tool, *args):
    return subprocess.run([TOOLS[tool], *args], env=ENV, cwd="/", check=True,
                          text=True, stdout=subprocess.PIPE).stdout


def properties(path):
    result = {}
    for line in run("udevadm", "info", "--query=property", "--name", path).splitlines():
        key, sep, value = line.partition("=")
        if sep:
            result[key] = value
    return result


def block(path, number):
    require(re.fullmatch(r"/dev/sd[a-z]+[0-9]*", path)
            and re.fullmatch(r"\d+:\d+", number), "Unexpected block device path or number")
    info = os.lstat(path)
    require(stat.S_ISBLK(info.st_mode) and info.st_uid == 0 and info.st_gid == 0
            and stat.S_IMODE(info.st_mode) == 0o600
            and f"{os.major(info.st_rdev)}:{os.minor(info.st_rdev)}" == number,
            "Block device ownership, mode or number mismatch: " + path)


def mounts(row):
    values = row.get("mountpoints")
    require(isinstance(values, list) and all(v is None or isinstance(v, str) for v in values),
            "Invalid mount inventory")
    return [v for v in values if v is not None]


def identify():
    rows = json.loads(run("lsblk", "--json", "--paths", "--tree", "--output",
                          "NAME,TYPE,TRAN,FSTYPE,LABEL,UUID,PARTUUID,MAJ:MIN,MOUNTPOINTS"))["blockdevices"]
    matches = []
    def visit(row, parent=None):
        if str(row.get("uuid") or "").upper() == UUID:
            matches.append((row, parent))
        for child in row.get("children", []):
            visit(child, row)
    for row in rows:
        visit(row)
    require(len(matches) == 1, "Expected exactly one VMSEAL UUID")
    part, disk = matches[0]
    require(disk is not None and disk.get("type") == "disk" and disk.get("tran") == "usb"
            and part.get("type") == "part" and part.get("fstype") == "vfat"
            and part.get("label") == "VMSEAL" and part.get("partuuid") == PARTUUID,
            "Unexpected VMSEAL partition or parent disk")
    require(disk.get("children") == [part] and not part.get("children") and not mounts(disk),
            "Unexpected additional partitions, mapped devices or whole-disk mount")
    for row in (disk, part):
        block(row["name"], row["maj:min"])
        props = properties(row["name"])
        require(all(props.get(k) == v for k, v in {
            "ID_BUS": "usb", "ID_SERIAL_SHORT": SERIAL, "ID_VENDOR_ID": "346d",
            "ID_MODEL_ID": "5678", "UDISKS_IGNORE": "1", "UDISKS_AUTO": "0"}.items()),
            "VMSEAL device identity or udev policy mismatch")
        require(re.fullmatch(r"\d+", props.get("DISKSEQ", "")), "Missing disk sequence")
        row["diskseq"] = props["DISKSEQ"]
    require(part["diskseq"] == disk["diskseq"], "Disk sequence mismatch")
    return {"device": part["name"], "number": part["maj:min"], "disk": disk["name"],
            "disk_number": disk["maj:min"], "diskseq": part["diskseq"], "mounts": mounts(part)}


def same(before, after):
    require(all(before[k] == after[k] for k in before if k != "mounts"),
            "VMSEAL device changed during operation")


def private_directory(path):
    info = path.lstat()
    require(stat.S_ISDIR(info.st_mode) and info.st_uid == 0 and info.st_gid == 0
            and stat.S_IMODE(info.st_mode) == 0o700 and path.resolve(strict=True) == path,
            "Unsafe private directory: " + str(path))


@contextmanager
def locked():
    require(os.getuid() == 0 and os.geteuid() == 0, "Administrator execution required")
    os.umask(0o077)
    BASE.mkdir(mode=0o700, exist_ok=True)
    private_directory(BASE)
    fd = os.open(BASE / "vmseal.lock", os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW | os.O_NONBLOCK, 0o600)
    try:
        info = os.fstat(fd)
        require(stat.S_ISREG(info.st_mode) and info.st_uid == 0 and info.st_gid == 0
                and stat.S_IMODE(info.st_mode) == 0o600, "Unsafe root lock")
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        yield
    finally:
        os.close(fd)


def mount_inventory():
    # Full inventory avoids treating findmnt errors as absence of a mount.
    return json.loads(run("findmnt", "--json", "--list", "--output",
                          "SOURCE,TARGET,FSTYPE,OPTIONS,MAJ:MIN,FSROOT"))["filesystems"]


def at_target():
    return [r for r in mount_inventory() if r["target"] == str(TARGET)
            or r["target"].startswith(str(TARGET) + "/")]


def checked(before, mode):
    current = identify()
    same(before, current)
    require(current["mounts"] == [str(TARGET)], "Unexpected VMSEAL mount inventory")
    rows = at_target()
    require(len(rows) == 1, "Unexpected nested or ambiguous mount")
    row = rows[0]
    require(row["target"] == str(TARGET) and row["source"] == before["device"]
            and row["maj:min"] == before["number"] and row["fstype"] == "vfat"
            and row["fsroot"] == "/", "VMSEAL mount identity mismatch")
    options = set(row["options"].split(","))
    require({mode, "nosuid", "nodev", "noexec", "fmask=0177", "dmask=0077"} <= options
            and ("rw" if mode == "ro" else "ro") not in options,
            "VMSEAL mount options mismatch")
    private_directory(TARGET)


@contextmanager
def mounted(mode):
    require(mode in ("ro", "rw"), "Invalid mount mode")
    before = identify()
    require(not before["mounts"] and not at_target(), "Pre-existing mount; administrative review required")
    TARGET.mkdir(mode=0o700, exist_ok=True)
    private_directory(TARGET)
    require(not any(TARGET.iterdir()), "Mountpoint is not empty")
    current = identify()
    same(before, current)
    require(not current["mounts"], "Device became mounted")
    # No fstab lookup, no desktop automount adoption, no forced or lazy unmount.
    run("mount", "-t", "vfat", "-o",
        mode + ",nosuid,nodev,noexec,uid=0,gid=0,fmask=0177,dmask=0077",
        before["device"], str(TARGET))
    try:
        checked(before, mode)
        yield TARGET
    finally:
        # Clean up only our exact mount. If its identity changed, fail closed.
        rows = at_target()
        require(len(rows) == 1 and rows[0]["target"] == str(TARGET)
                and rows[0]["source"] == before["device"]
                and rows[0]["maj:min"] == before["number"], "Unexpected mount during cleanup")
        run("umount", str(TARGET))
        require(not at_target(), "VMSEAL mount remains; do not remove device")
        current = identify()
        same(before, current)
        require(not current["mounts"], "VMSEAL remains mounted elsewhere")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("operation", choices=("probe", "check-ro", "check-rw"))
    args = parser.parse_args()
    try:
        with locked():
            if args.operation == "probe":
                print(json.dumps(identify(), indent=2))
            else:
                mode = args.operation.split("-")[1]
                with mounted(mode):
                    print(f"Verified root-only {mode} VMSEAL mount at {TARGET}", flush=True)
                print("VMSEAL unmounted; no seal files written.")
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as exc:
        print("FAIL: " + str(exc), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
