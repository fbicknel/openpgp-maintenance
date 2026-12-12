#!/usr/bin/env python3
"""Identify VMSEAL and test controlled mount/unmount; no seal files are written."""
import argparse
from contextlib import contextmanager
import json
import os
import pwd
from pathlib import Path
import re
import subprocess
import sys

UUID = "34FF-FD62"
LABEL = "VMSEAL"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def run(*args):
    return subprocess.run(args, check=True, text=True, stdout=subprocess.PIPE).stdout


def devices():
    return json.loads(run("lsblk", "--json", "--paths", "--tree", "--output",
                          "NAME,TYPE,TRAN,FSTYPE,LABEL,UUID,MAJ:MIN,MOUNTPOINTS"))["blockdevices"]


def identify():
    matches = []

    def visit(node, parent=None):
        if str(node.get("uuid") or "").upper() == UUID:
            matches.append((node, parent))
        for child in node.get("children", []):
            visit(child, node)

    for node in devices():
        visit(node)
    require(len(matches) == 1, "Expected exactly one device with VMSEAL UUID " + UUID)
    node, parent = matches[0]
    require(node.get("label") == LABEL and node.get("fstype") == "vfat",
            "VMSEAL label or filesystem mismatch")
    require(node.get("type") == "part" and parent is not None
            and parent.get("type") == "disk" and parent.get("tran") == "usb",
            "VMSEAL must be a partition on a USB disk")
    name = node.get("name", "")
    number = node.get("maj:min", "")
    require(re.fullmatch(r"/dev/[A-Za-z0-9._/-]+", name) and re.fullmatch(r"\d+:\d+", number),
            "Invalid VMSEAL block-device identity")
    mounts = node.get("mountpoints")
    require(isinstance(mounts, list) and all(v is None or isinstance(v, str) for v in mounts),
            "Invalid mount information")
    return {"device": name, "major_minor": number, "uuid": UUID, "label": LABEL,
            "mountpoints": [v for v in mounts if v is not None]}


def same_device(before, after):
    require(all(before[k] == after[k] for k in ("device", "major_minor", "uuid", "label")),
            "VMSEAL device identity changed during operation")


def checked_mount(before, mode=None):
    current = identify()
    same_device(before, current)
    require(len(current["mountpoints"]) == 1, "Expected exactly one VMSEAL mount")
    target = Path(current["mountpoints"][0])
    require(target.is_absolute() and target.resolve(strict=True) == target and target.is_dir(),
            "VMSEAL mountpoint is not a canonical directory")
    entries = json.loads(run("findmnt", "--json", "--list", "--mountpoint", str(target),
                             "--output", "SOURCE,TARGET,FSTYPE,OPTIONS,MAJ:MIN,FSROOT"))["filesystems"]
    require(len(entries) == 1, "Ambiguous VMSEAL mount")
    row = entries[0]
    require(row.get("source") == before["device"] and row.get("target") == str(target)
            and row.get("maj:min") == before["major_minor"] and row.get("fstype") == "vfat"
            and row.get("fsroot") == "/", "VMSEAL mount source or filesystem mismatch")
    options = set(row.get("options", "").split(","))
    if mode is not None:
        other = "rw" if mode == "ro" else "ro"
        require({mode, "nosuid", "nodev", "noexec"} <= options and other not in options,
                "VMSEAL mount options do not meet policy")
    return target


def desktop_mountpoints():
    user = pwd.getpwuid(os.getuid()).pw_name
    return {Path(prefix) / user / label
            for prefix in ("/run/media", "/media") for label in (LABEL, UUID)}


def prepare_unmounted(before):
    if not before["mountpoints"]:
        return before
    # Do not use the existing mount for seal access. Only release a single,
    # verified whole-filesystem mount at a conventional desktop location.
    target = checked_mount(before)
    require(target in desktop_mountpoints(),
            "VMSEAL mounted at an unexpected location; unmount it manually")
    print(f"Unmounting desktop-mounted {LABEL} at {target}...", file=sys.stderr, flush=True)
    # No forced/lazy unmount: a busy filesystem must block the operation.
    run("udisksctl", "unmount", "--block-device", before["device"], "--no-user-interaction")
    current = identify()
    same_device(before, current)
    require(not current["mountpoints"], "VMSEAL remains mounted; refusing to proceed")
    return current


@contextmanager
def mounted(mode):
    require(mode in ("ro", "rw"), "Invalid VMSEAL mount mode")
    before = prepare_unmounted(identify())
    # Never adopt a desktop mount or read seals from it.
    run("udisksctl", "mount", "--block-device", before["device"], "--options",
        mode + ",nosuid,nodev,noexec", "--no-user-interaction")
    try:
        target = checked_mount(before, mode)
        yield target
    finally:
        current = identify()
        same_device(before, current)
        require(current["mountpoints"], "VMSEAL disappeared or was externally unmounted")
        run("udisksctl", "unmount", "--block-device", before["device"], "--no-user-interaction")
        current = identify()
        same_device(before, current)
        require(not current["mountpoints"], "VMSEAL remains mounted; do not remove it")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("operation", choices=("probe", "check-ro", "check-rw"))
    args = parser.parse_args()
    try:
        if args.operation == "probe":
            print(json.dumps(identify(), indent=2))
        else:
            mode = args.operation.split("-")[1]
            with mounted(mode) as target:
                print(f"Verified {LABEL} ({UUID}) mounted {mode} at {target}", flush=True)
            print("VMSEAL unmounted; no seal files written.")
    except (OSError, ValueError, KeyError, TypeError, subprocess.CalledProcessError) as exc:
        print("FAIL: " + str(exc), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
