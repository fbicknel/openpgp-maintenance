#!/usr/bin/env python3
"""Read-only inventory and candidate manifest for the two experimental VMs.

This is not enrollment, USB sealing or authorization to start a VM.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys

MACHINES = {
    "build": ("OpenPGP-Build", "b64db276-5a44-470b-abf1-9f688f5154e9"),
    "acceptance": ("OpenPGP-Acceptance", "7e8a797c-a99e-48e7-985c-26930c1fbf52"),
}
BASE_UUID = "8cb2d1eb-67c9-4aea-95b1-bcdfd3acd98c"
DIFF_UUID = "ece7d4df-a0f8-44b0-8dcd-2de2e20382b9"
SNAP_UUID = "0e8b5711-0c39-49e9-970d-8d1e2d88009a"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def vbox(*args):
    return subprocess.run(["VBoxManage", *args], check=True, text=True,
                          stdout=subprocess.PIPE).stdout


def fields(output):
    result = {}
    for line in output.splitlines():
        match = re.fullmatch(r'("[^"]+"|[A-Za-z][A-Za-z0-9_-]*)="([^"]*)"', line)
        if match:
            key = match[1].strip('"')
            require(key not in result, "Duplicate VirtualBox field: " + key)
            result[key] = match[2]
    return result


def regular(path):
    require(path.is_absolute() and path.resolve(strict=True) == path,
            "Symlink or noncanonical path: " + str(path))
    info = path.lstat()
    require(stat.S_ISREG(info.st_mode), "Not a regular file: " + str(path))
    return info


def tree(root):
    require(root.is_dir() and root.resolve(strict=True) == root,
            "Missing or noncanonical VM directory")
    result = set()
    def walk_error(exc):
        raise exc
    for directory, dirs, files in os.walk(root, followlinks=False, onerror=walk_error):
        here = Path(directory)
        for name in dirs:
            p = here / name
            require(not p.is_symlink(), "Unexpected directory symlink: " + str(p))
        for name in files:
            p = here / name
            regular(p)
            if p.parent == root / "Logs" and re.fullmatch(r"VBox\.log(?:\.[0-9]+)?", name):
                continue
            result.add(p)
    return result


def disk_fields(output):
    return dict(line.split(": ", 1) for line in
                (re.sub(r":\s+", ": ", l.strip(), count=1)
                 for l in output.splitlines()) if ": " in line)


def collect(group, home):
    name, uuid = MACHINES[group]
    root = home / "VirtualBox VMs" / name
    info = fields(vbox("showvminfo", name, "--machinereadable"))
    require(info.get("UUID") == uuid and info.get("name") == name,
            "Unexpected VM identity")
    cfg = root / (name + ".vbox")
    nvram = root / (name + ".nvram")
    for key, expected in (("CfgFile", cfg), ("NvramFile", nvram),
                          ("SnapFldr", root / "Snapshots"), ("LogFldr", root / "Logs")):
        require(info.get(key) == str(expected), "Unexpected " + key)
    controllers = {k: v for k, v in info.items() if re.fullmatch(r"storagecontrollername[0-9]+", k)}
    require(controllers == {"storagecontrollername0": "SATA"}, "Unexpected controller layout")
    slots = {k: v for k, v in info.items() if re.fullmatch(r"SATA-[0-9]+-[0-9]+", k)
             and v not in ("none", "emptydrive")}
    paths = tree(root)
    require({cfg, nvram} <= paths, "Missing configuration or NVRAM")
    media_root = home / "Downloads" / "gpg-ceremony"
    if group == "build":
        base = root / "build.vdi"
        diff = root / "Snapshots" / ("{" + DIFF_UUID + "}.vdi")
        dvd = media_root / "AlmaLinux-10.3-x86_64_v2-dvd.iso"
        require(slots == {"SATA-0-0": str(diff), "SATA-1-0": str(dvd)},
                "Build storage layout changed")
        require(info.get("SATA-ImageUUID-0-0") == DIFF_UUID, "Active disk UUID changed")
        require(info.get("CurrentSnapshotUUID") == SNAP_UUID, "Snapshot changed")
        require({base, diff} <= paths, "Missing disk chain")
        for ident, parent, path in ((BASE_UUID, "base", base), (DIFF_UUID, BASE_UUID, diff)):
            disk = disk_fields(vbox("showmediuminfo", "disk", ident))
            require(disk.get("UUID") == ident and disk.get("Parent UUID") == parent
                    and disk.get("Location") == str(path), "Disk dependency changed")
        require(any(p.parent == root / "Snapshots" and p.suffix == ".nvram" for p in paths),
                "Missing snapshot NVRAM")
    else:
        require(set(slots) == {"SATA-0-0"}, "Acceptance is not diskless")
        require(not info.get("CurrentSnapshotUUID"), "Unexpected acceptance snapshot")
        dvd = Path(slots["SATA-0-0"])
        require(dvd.parent == media_root and dvd.suffix == ".iso", "Unexpected acceptance ISO path")
        require(all(info.get("nic" + str(n)) == "none" for n in range(1, 9)),
                "Acceptance networking is enabled")
    regular(dvd)
    paths.add(dvd)
    state = info.get("VMState")
    require(state is not None, "Missing VM state")
    if state == "saved":
        require(group == "build" and any(p.suffix == ".sav" for p in paths),
                "Saved VM without saved-state file")
    return {"name": name, "uuid": uuid, "state": state, "slots": slots,
            "files": sorted(paths)}


def stamp(info):
    return (info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns, info.st_ctime_ns)


def digest(path, expected):
    h = hashlib.sha256()
    with os.fdopen(os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb") as source:
        before = os.fstat(source.fileno())
        require(stat.S_ISREG(before.st_mode) and stamp(before) == expected, "File changed: " + str(path))
        for block in iter(lambda: source.read(8 * 1024 * 1024), b""):
            h.update(block)
        require(stamp(os.fstat(source.fileno())) == expected, "File changed while hashing: " + str(path))
    return h.hexdigest()


def manifest(group, home):
    first = collect(group, home)
    require(first["state"] in ("poweroff", "saved"), "VM must be powered off or saved before hashing")
    stamps = {p: stamp(regular(p)) for p in first["files"]}
    records = [{"path": str(p), "size": stamps[p][2], "sha256": digest(p, stamps[p])}
               for p in first["files"]]
    require(first == collect(group, home), "VM inventory or state changed while hashing")
    require(all(stamp(regular(p)) == s for p, s in stamps.items()), "File changed while hashing")
    return {"format": 1, "name": first["name"], "uuid": first["uuid"],
            "state": first["state"], "slots": first["slots"], "files": records}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("operation", choices=("inventory", "manifest"))
    parser.add_argument("machine", choices=sorted(MACHINES))
    args = parser.parse_args()
    try:
        home = Path.home().resolve(strict=True)
        if args.operation == "inventory":
            result = collect(args.machine, home)
            result["files"] = [str(p) for p in result["files"]]
        else:
            result = manifest(args.machine, home)
        print(json.dumps(result, indent=2, sort_keys=True))
    except (OSError, ValueError, subprocess.CalledProcessError) as exc:
        print("FAIL: " + str(exc), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
