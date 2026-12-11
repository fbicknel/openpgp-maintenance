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
import time
import xml.etree.ElementTree as ET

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


def xml_dependencies(cfg, root, group, uuid, state, slots, paths):
    # VirtualBox uses a default XML namespace; strip it for the observed schema.
    raw = cfg.read_bytes()
    require(b"<!DOCTYPE" not in raw and b"<!ENTITY" not in raw, "Unexpected XML declaration")
    document = ET.fromstring(raw)
    for node in document.iter():
        node.tag = node.tag.rsplit("}", 1)[-1]
    machines = document.findall("Machine")
    require(len(machines) == 1, "Expected one XML Machine")
    machine = machines[0]
    require(machine.get("uuid") == "{" + uuid + "}" and machine.get("name") == MACHINES[group][0],
            "XML machine identity changed")
    require(machine.get("snapshotFolder") == "Snapshots", "XML snapshot folder changed")

    def path_of(value):
        require(bool(value), "Missing XML dependency path")
        p = Path(value)
        if not p.is_absolute():
            p = root / p
        regular(p)
        return p

    snapshots = list(machine.iter("Snapshot"))
    expected_snapshots = ["{" + SNAP_UUID + "}"] if group == "build" else []
    require([node.get("uuid") for node in snapshots] == expected_snapshots,
            "XML snapshot inventory changed")
    require(machine.get("currentSnapshot") == (expected_snapshots[0] if expected_snapshots else None),
            "XML current snapshot changed")
    state_file = machine.get("stateFile")
    if state == "saved":
        require(group == "build" and bool(state_file), "Missing XML saved-state reference")
    elif state == "poweroff":
        require(state_file is None, "Powered-off VM has XML saved-state reference")
    for node in [machine, *snapshots]:
        if node.get("stateFile") is not None:
            p = path_of(node.get("stateFile"))
            require(p.parent == root / "Snapshots" and p.suffix == ".sav" and p in paths,
                    "Unexpected XML saved-state path")
    for node in machine.iter("NVRAM"):
        p = path_of(node.get("path"))
        require(p in paths and p.suffix == ".nvram", "Unexpected XML NVRAM path")
    for snap in snapshots:
        require(len(list(snap.iter("NVRAM"))) == 1, "Missing snapshot XML NVRAM reference")

    registry = machine.find("MediaRegistry")
    require(registry is not None, "Missing XML media registry")
    disks = {}
    for disk in registry.iter("HardDisk"):
        ident = disk.get("uuid")
        require(ident and ident not in disks, "Duplicate or missing XML disk UUID")
        disks[ident] = path_of(disk.get("location"))
    expected_disks = ({
        "{" + BASE_UUID + "}": root / "build.vdi",
        "{" + DIFF_UUID + "}": root / "Snapshots" / ("{" + DIFF_UUID + "}.vdi"),
    } if group == "build" else {})
    require(disks == expected_disks, "XML disk registry changed")
    if group == "build":
        base = registry.find("HardDisks/HardDisk")
        require(base is not None and base.get("uuid") == "{" + BASE_UUID + "}"
                and [n.get("uuid") for n in base.findall("HardDisk")] == ["{" + DIFF_UUID + "}"],
                "XML disk parent chain changed")
    optical = {}
    for image in registry.findall("DVDImages/Image"):
        ident = image.get("uuid")
        require(ident and ident not in optical and ident not in disks, "Duplicate XML medium UUID")
        optical[ident] = image.get("location")

    # Only attached media are execution dependencies. Unattached historical ISOs
    # remain listed in the hashed configuration, but their contents are not read.
    def attached(node):
        controllers = node.findall("Hardware/StorageControllers/StorageController")
        require(len(controllers) == 1 and controllers[0].get("name") == "SATA",
                "Unexpected XML storage controller")
        result = {}
        seen = set()
        for device in controllers[0].findall("AttachedDevice"):
            kind = device.get("type")
            require(kind in ("HardDisk", "DVD"), "Unexpected XML attachment type")
            port, unit = device.get("port"), device.get("device")
            require(port is not None and unit is not None and port.isdecimal() and unit.isdecimal(),
                    "Invalid XML attachment slot")
            key = "SATA-" + port + "-" + unit
            require(key not in seen, "Duplicate XML attachment slot")
            seen.add(key)
            images = device.findall("Image")
            require(len(images) <= 1 and (images or kind == "DVD"), "Invalid XML medium reference")
            if not images:
                continue
            ident = images[0].get("uuid")
            if kind == "HardDisk":
                require(ident in disks, "Unknown XML hard disk")
                p = disks[ident]
            else:
                require(ident in optical, "Unknown XML DVD")
                p = path_of(optical[ident])
            require(p in paths, "Unprotected XML attachment: " + str(p))
            result[key] = str(p)
        return result

    require(attached(machine) == slots, "XML and live attachment inventory disagree")
    if group == "build":
        require(attached(snapshots[0]) == {"SATA-0-0": str(root / "build.vdi")},
                "Historical snapshot attachments changed")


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
    xml_dependencies(cfg, root, group, uuid, state, slots, paths)
    return {"name": name, "uuid": uuid, "state": state, "slots": slots,
            "files": sorted(paths)}


def stamp(info):
    return (info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns, info.st_ctime_ns)


def digest(path, expected, progress=False):
    h = hashlib.sha256()
    with os.fdopen(os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb") as source:
        before = os.fstat(source.fileno())
        require(stat.S_ISREG(before.st_mode) and stamp(before) == expected, "File changed: " + str(path))
        done = 0
        last_report = time.monotonic()
        for block in iter(lambda: source.read(8 * 1024 * 1024), b""):
            h.update(block)
            done += len(block)
            now = time.monotonic()
            if progress and now - last_report >= 3:
                print(f"    {100 * done / before.st_size:5.1f}% ({done:,}/{before.st_size:,} bytes)",
                      file=sys.stderr, flush=True)
                last_report = now
        require(done == before.st_size, "File size changed while hashing")
        require(stamp(os.fstat(source.fileno())) == expected, "File changed while hashing: " + str(path))
    return h.hexdigest()


def manifest(group, home, progress=False):
    first = collect(group, home)
    require(first["state"] in ("poweroff", "saved"), "VM must be powered off or saved before hashing")
    stamps = {p: stamp(regular(p)) for p in first["files"]}
    records = []
    count = len(first["files"])
    for index, p in enumerate(first["files"], 1):
        started = time.monotonic()
        if progress:
            print(f"[{index}/{count}] Hashing {p} ({stamps[p][2]:,} bytes)",
                  file=sys.stderr, flush=True)
        value = digest(p, stamps[p], progress)
        records.append({"path": str(p), "size": stamps[p][2], "sha256": value})
        if progress:
            print(f"    Done ({time.monotonic() - started:.2f} s)", file=sys.stderr, flush=True)
    if progress:
        print("Rechecking VM inventory and file metadata...", file=sys.stderr, flush=True)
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
            result = manifest(args.machine, home, progress=True)
        print(json.dumps(result, indent=2, sort_keys=True))
    except (OSError, ValueError, ET.ParseError, subprocess.CalledProcessError) as exc:
        print("FAIL: " + str(exc), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
