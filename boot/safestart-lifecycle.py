#!/usr/bin/env python3
"""SafeStart managed lifecycle. VMSEAL required for state-changing operations."""
import argparse
import os
from pathlib import Path
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
import importlib.util

sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("seal", Path(__file__).with_name("safestart-seal.py"))
seal = importlib.util.module_from_spec(spec)
spec.loader.exec_module(seal)
engine, usb, require = seal.engine, seal.usb, seal.require
ROOT = Path(__file__).resolve().parent


def live(group):
    name, uuid = engine.MACHINES[group]
    info = engine.fields(engine.vbox("showvminfo", name, "--machinereadable"))
    require(info.get("name") == name and info.get("UUID") == uuid, "Unexpected VM identity")
    require(bool(info.get("VMStateChangeTime")), "Missing VM state-change time")
    return info


def running_session(group):
    info = live(group)
    require(info.get("VMState") == "running", "VM is not running")
    return info["VMStateChangeTime"]


def fingerprint(group, home):
    info = engine.collect(group, home)
    return info, {p: engine.stamp(engine.regular(p)) for p in info["files"]}


def invoke(group, action, env=None):
    subprocess.run(["bash", str(ROOT / "vm-lifecycle.sh"), group, action], check=True, env=env)


def acceptance_env(home):
    env = os.environ.copy()
    iso, digest = env.get("ISO", ""), env.get("ISO_SHA256", "")
    if not iso and not digest:
        digest, filename = (ROOT / "acceptance-image.conf").read_text().split()
        require(re.fullmatch(r"[A-Za-z0-9._-]+\.iso", filename), "Invalid designated ISO filename")
        iso = str(home / "Downloads/gpg-ceremony" / filename)
    require(bool(iso) and re.fullmatch(r"[0-9a-f]{64}", digest), "Specify ISO and ISO_SHA256 together")
    path = Path(iso).resolve(strict=True)
    require(path.parent == home / "Downloads/gpg-ceremony" and path.suffix == ".iso"
            and all(32 <= ord(c) < 127 and c not in '"\\' for c in str(path)),
            "Unexpected acceptance ISO path")
    require(engine.digest(path, engine.stamp(engine.regular(path))) == digest, "Replacement ISO SHA256 mismatch")
    env.update(ISO=str(path), ISO_SHA256=digest)
    return env


def cycle(group, action, home):
    if action in ("startup", "resume"):
        desired = "saved" if action == "resume" else "poweroff"
        require(live(group).get("VMState") == desired, f"{action} requires {desired}")
        env = acceptance_env(home) if group == "acceptance" else None
        before = fingerprint(group, home)
        with usb.mounted("ro") as target:
            record = seal.verified_record(target, group, home)
        require(record["manifest"]["state"] == desired, "Seal state does not authorize operation")
        # No changes between verification, consumption and launch are allowed.
        # Cooperating invocations hold the same host operation lock.
        with usb.mounted("rw") as target:
            require(fingerprint(group, home) == before, "VM changed since verification")
            starting = seal.transition(target, group, record, "starting")
            require(fingerprint(group, home) == before, "VM changed before launch")
            invoke(group, action, env)
            session = running_session(group)
            seal.transition(target, group, starting, "active", session=session)
        print(f"PASS: {group} {action}; previous seal consumed; VMSEAL unmounted.")
    else:
        desired = "saved" if action == "suspend" else "poweroff"
        session = running_session(group)
        with usb.mounted("rw") as target:
            record = seal.current_record(target, group)
            require(record.get("phase") == "active" and record["session"] == session,
                    "No matching managed running session; refusing to reseal")
            closing = seal.transition(target, group, record, "closing", session=session)
            require(running_session(group) == session, "Running session changed before shutdown")
            invoke(group, action)
            candidate = engine.manifest(group, home, progress=True)
            require(candidate["state"] == desired, "Unexpected final VM state")
            seal.transition(target, group, closing, "sealed", candidate=candidate)
        print(f"PASS: {group} {action}; new seal committed; VMSEAL unmounted.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("machine", choices=sorted(engine.MACHINES))
    parser.add_argument("action", choices=("startup", "resume", "poweroff", "suspend"))
    args = parser.parse_args()
    try:
        require(args.machine == "build" or args.action in ("startup", "poweroff"),
                "Acceptance VM supports cold boot and shutdown only")
        with seal.operation_lock():
            cycle(args.machine, args.action, Path.home().resolve(strict=True))
    except (OSError, ValueError, KeyError, TypeError, ET.ParseError, subprocess.CalledProcessError) as exc:
        print("FAIL: " + str(exc), file=sys.stderr)
        print("No automatic recovery or reseal. Inspect VM state and VMSEAL before retrying.", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
