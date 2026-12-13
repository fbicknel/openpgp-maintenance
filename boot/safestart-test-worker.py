#!/usr/bin/python3 -I
"""Unprivileged integrity worker for the disposable SafeStart-Test VM only."""
import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import pwd
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location(
    "manifest", Path(__file__).resolve().with_name("safestart-manifest.py"))
engine = importlib.util.module_from_spec(spec)
spec.loader.exec_module(engine)
NAME = "SafeStart-Test"
UUID = "ec9e8a7a-30b8-4435-b595-37b49e82d4a6"
HOME = Path("/var/lib/safestart")
ISO_SHA256 = "9630245662b42dfe188a1e843560e0584c2516ca0e3e48a0a58f3ecc258efc0f"
ENV = {"HOME": str(HOME), "USER": "safestart", "LOGNAME": "safestart",
       "PATH": "/usr/bin:/bin", "LC_ALL": "C",
       "VBOX_USER_HOME": str(HOME / ".config/VirtualBox")}
require = engine.require


def vbox(*args):
    return subprocess.run(["/usr/bin/VBoxManage", *args], env=ENV, cwd=HOME,
                          check=True, text=True, stdout=subprocess.PIPE, timeout=30).stdout


def collect(group, home):
    require(group == "test", "Only the disposable VM is supported")
    root = home / "VirtualBox VMs" / NAME
    cfg = root / (NAME + ".vbox")
    nvram = root / (NAME + ".nvram")
    dvd = home / "test-boot.iso"
    info = engine.fields(vbox("showvminfo", UUID, "--machinereadable"))
    require(info.get("name") == NAME and info.get("UUID") == UUID, "Unexpected VM identity")
    for key, expected in (("CfgFile", cfg), ("NvramFile", nvram),
                          ("SnapFldr", root / "Snapshots"), ("LogFldr", root / "Logs")):
        require(info.get(key) == str(expected), "Unexpected " + key)
    require(info.get("VMState") == "poweroff", "Disposable VM must be powered off")
    require(info.get("vrde") == "off", "VRDE must be disabled")
    require(all(info.get("nic" + str(n)) == "none" for n in range(1, 9)),
            "Disposable VM networking is enabled")
    controllers = {k: v for k, v in info.items() if re.fullmatch(r"storagecontrollername[0-9]+", k)}
    require(controllers == {"storagecontrollername0": "SATA"}, "Unexpected controller layout")
    slots = {k: v for k, v in info.items() if re.fullmatch(r"SATA-[0-9]+-[0-9]+", k)
             and v not in ("none", "emptydrive")}
    require(slots == {"SATA-0-0": str(dvd)}, "Unexpected disposable VM media")
    require(not info.get("CurrentSnapshotUUID"), "Unexpected snapshot")
    paths = engine.tree(root)
    require({cfg, nvram} <= paths, "Missing configuration or NVRAM")
    require(not any(p.suffix in (".sav", ".vdi", ".vmdk", ".vhd") for p in paths),
            "Unexpected disk or saved-state file")
    engine.regular(dvd)
    paths.add(dvd)
    # Reuse the reviewed diskless XML dependency checks, only in this process.
    engine.MACHINES["test"] = (NAME, UUID)
    engine.xml_dependencies(cfg, root, group, UUID, "poweroff", slots, paths)
    return {"name": NAME, "uuid": UUID, "state": "poweroff", "slots": slots, "files": sorted(paths)}


def candidate(home, progress=True):
    original = engine.collect
    try:
        engine.collect = collect
        result = engine.manifest("test", home, progress=progress)
    finally:
        engine.collect = original
    iso = next(row for row in result["files"] if row["path"] == str(home / "test-boot.iso"))
    require(iso["sha256"] == ISO_SHA256, "Disposable boot ISO SHA256 mismatch")
    return result


def launch(expected, *, check_only):
    fresh = candidate(HOME, progress=False)
    digest = hashlib.sha256(json.dumps(fresh, sort_keys=True).encode()).hexdigest()
    require(digest == expected, "Manifest changed before launch")
    if check_only:
        return {"checked": expected}
    subprocess.run(["/usr/bin/VBoxManage", "startvm", UUID, "--type", "headless"],
                   env=ENV, cwd=HOME, check=True, timeout=60,
                   stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return running()


def running():
    info = engine.fields(vbox("showvminfo", UUID, "--machinereadable"))
    require(info.get("name") == NAME and info.get("UUID") == UUID
            and info.get("VMState") == "running" and info.get("vrde") == "off"
            and all(info.get("nic" + str(i)) == "none" for i in range(1, 9))
            and info.get("VMStateChangeTime"), "Running session unconfirmed")
    return {"session": info["VMStateChangeTime"]}


def shutdown(expected):
    require(running()["session"] == expected, "Running session changed")
    vbox("controlvm", UUID, "acpipowerbutton")
    deadline = time.monotonic() + 60
    while time.monotonic() < deadline:
        info = engine.fields(vbox("showvminfo", UUID, "--machinereadable"))
        require(info.get("name") == NAME and info.get("UUID") == UUID, "VM identity changed")
        if info.get("VMState") == "poweroff":
            return candidate(HOME, progress=False)
        require(info.get("VMState") in ("running", "stopping"), "Unexpected shutdown state")
        if info["VMState"] == "running":
            require(info.get("VMStateChangeTime") == expected, "Running session changed")
        time.sleep(1)
    raise ValueError("Graceful shutdown timed out")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("operation", choices=("inventory", "manifest", "check", "launch", "session", "shutdown"))
    parser.add_argument("expected", nargs="?")
    args = parser.parse_args()
    try:
        account = pwd.getpwnam("safestart")
        require(os.getuid() == account.pw_uid and os.geteuid() == account.pw_uid
                and account.pw_dir == str(HOME), "Must run as safestart, never root")
        require(HOME.resolve(strict=True) == HOME, "Noncanonical service home")
        require(account.pw_uid != 0, "Invalid service identity")
        if args.operation in ("check", "launch"):
            require(re.fullmatch("[a-f0-9]{64}", args.expected or ""), "Missing manifest digest")
            result = launch(args.expected, check_only=args.operation == "check")
        elif args.operation == "shutdown":
            require(bool(args.expected), "Missing running session")
            result = shutdown(args.expected)
        elif args.expected is not None:
            raise ValueError("Unexpected argument")
        elif args.operation == "session":
            result = running()
        elif args.operation == "inventory":
            result = collect("test", HOME)
            result["files"] = [str(p) for p in result["files"]]
        else:
            result = candidate(HOME)
        print(json.dumps(result, indent=2, sort_keys=True))
    except (OSError, ValueError, KeyError, ET.ParseError, subprocess.SubprocessError) as exc:
        print("FAIL: " + str(exc), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
