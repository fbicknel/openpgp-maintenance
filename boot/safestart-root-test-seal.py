#!/usr/bin/python3 -I
"""Administrator-only seal and lifecycle operations for disposable SafeStart-Test."""
import argparse
import hashlib
from contextlib import contextmanager
from datetime import datetime, timezone
from importlib.machinery import SourceFileLoader
import importlib.util
import json
import os
from pathlib import Path
import re
import selectors
import stat
import subprocess
import sys
import time

sys.dont_write_bytecode = True
NAME = "SafeStart-Test"
UUID = "ec9e8a7a-30b8-4435-b595-37b49e82d4a6"
ISO = "/var/lib/safestart/test-boot.iso"
ISO_SHA = "9630245662b42dfe188a1e843560e0584c2516ca0e3e48a0a58f3ecc258efc0f"
ROOT = Path("/var/lib/safestart/VirtualBox VMs/SafeStart-Test")
STORE = "safestart-v1"
GROUP = "test"
MAX = 1024 * 1024
FLAGS = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW
WORKER = "/usr/local/libexec/safestart-worker/safestart-test-worker"


def require(ok, message):
    if not ok:
        raise ValueError(message)


def load_usb():
    path = "/usr/local/libexec/safestart-root-usb"
    loader = SourceFileLoader("root_usb", path)
    spec = importlib.util.spec_from_loader(loader.name, loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


def unique(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, "Duplicate JSON key")
        result[key] = value
    return result


def decode(payload):
    require(0 < len(payload) <= MAX, "Invalid JSON payload size")
    return json.loads(payload, object_pairs_hook=unique)


def validate(m):
    require(isinstance(m, dict) and set(m) == {"format", "name", "uuid", "state", "slots", "files"}
            and type(m["format"]) is int and m["format"] == 1
            and m["name"] == NAME and m["uuid"] == UUID and m["state"] == "poweroff"
            and m["slots"] == {"SATA-0-0": ISO}
            and isinstance(m["files"], list) and 3 <= len(m["files"]) <= 4096,
            "Invalid disposable manifest")
    paths = []
    for row in m["files"]:
        require(isinstance(row, dict) and set(row) == {"path", "size", "sha256"}
                and isinstance(row["path"], str) and 0 < len(row["path"]) <= 4096
                and type(row["size"]) is int and 0 <= row["size"] < 2**63
                and isinstance(row["sha256"], str) and re.fullmatch(r"[0-9a-f]{64}", row["sha256"]),
                "Invalid manifest file record")
        p = Path(row["path"])
        require(str(p) == row["path"] and ".." not in p.parts
                and not any(ord(c) < 32 or ord(c) == 127 for c in row["path"])
                and (str(p) == ISO or (p.is_relative_to(ROOT) and p != ROOT)),
                "Unexpected manifest file path")
        if str(p) == ISO:
            require(row["sha256"] == ISO_SHA and row["size"] == 943695872,
                    "Unexpected disposable ISO digest or size")
        paths.append(str(p))
    require(paths == sorted(set(paths)) and {ISO, str(ROOT / (NAME + ".vbox")),
            str(ROOT / (NAME + ".nvram"))} <= set(paths), "Missing, duplicate or unordered file paths")
    return m


def worker(operation, *extra):
    # Root never opens VM paths. The only data channel is bounded JSON.
    args = ["/usr/sbin/runuser", "-u", "safestart", "--", WORKER, operation, *extra]
    env = {"PATH": "/usr/bin:/bin", "LC_ALL": "C", "HOME": "/root"}
    deadline = time.monotonic() + 120
    with subprocess.Popen(args, env=env, cwd="/", stdin=subprocess.DEVNULL,
                          stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) as proc:
        try:
            data = bytearray()
            with selectors.DefaultSelector() as sel:
                sel.register(proc.stdout, selectors.EVENT_READ)
                while True:
                    remaining = deadline - time.monotonic()
                    require(remaining > 0 and sel.select(remaining), "Worker output timed out")
                    block = os.read(proc.stdout.fileno(), min(65536, MAX + 1 - len(data)))
                    if not block:
                        break
                    data.extend(block)
                    require(len(data) <= MAX, "Worker output exceeded limit")
            require(proc.wait(timeout=max(0.1, deadline - time.monotonic())) == 0,
                    "Worker failed; inspect VM and seal state before further operations")
            return decode(data)
        finally:
            if proc.poll() is None:
                proc.kill()
                proc.wait()


@contextmanager
def directory(parent, name=None):
    fd = os.open(parent, FLAGS) if name is None else os.open(name, FLAGS, dir_fd=parent)
    try:
        info = os.fstat(fd)
        require(info.st_uid == 0 and info.st_gid == 0 and stat.S_IMODE(info.st_mode) == 0o700
                and (name is None or info.st_dev == os.fstat(parent).st_dev),
                "Unsafe seal directory")
        yield fd
    finally:
        os.close(fd)


def exists(folder, name):
    try:
        os.stat(name, dir_fd=folder, follow_symlinks=False)
        return True
    except FileNotFoundError:
        return False


def record_for(m):
    return {"seal_format": 1, "device_uuid": "34FF-FD62", "group": GROUP,
            "enrolled_utc": datetime.now(timezone.utc).isoformat(timespec="seconds"), "manifest": m}


def read_json(folder, name):
    fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=folder)
    with os.fdopen(fd, "rb") as stream:
        info = os.fstat(stream.fileno())
        require(stat.S_ISREG(info.st_mode) and info.st_uid == 0 and info.st_gid == 0
                and stat.S_IMODE(info.st_mode) == 0o600 and info.st_dev == os.fstat(folder).st_dev
                and 0 < info.st_size <= MAX, "Invalid seal file")
        data = stream.read(MAX + 1)
        require(len(data) == info.st_size, "Seal size changed")
    return decode(data)


def read(folder):
    require(set(os.listdir(folder)) == {"seal.json"}, "Consumed, incomplete or unexpected seal directory")
    return baseline(folder)


def baseline(folder):
    result = read_json(folder, "seal.json")
    keys = {"seal_format", "device_uuid", "group", "enrolled_utc", "manifest"}
    require(isinstance(result, dict) and type(result.get("seal_format")) is int
            and result["seal_format"] in (1, 2), "Invalid seal format")
    if result["seal_format"] == 2:
        keys.add("generation")
        require(type(result.get("generation")) is int and 2 <= result["generation"] < 2**63,
                "Invalid seal generation")
    require(set(result) == keys and result["device_uuid"] == "34FF-FD62"
            and result["group"] == GROUP, "Invalid disposable seal")
    require(isinstance(result["enrolled_utc"], str)
            and datetime.fromisoformat(result["enrolled_utc"]).utcoffset() == timezone.utc.utcoffset(None),
            "Invalid seal timestamp")
    validate(result["manifest"])
    return result


def enroll(target, m):
    validate(m)
    record = record_for(m)
    payload = (json.dumps(record, indent=2, sort_keys=True) + "\n").encode()
    require(len(payload) <= MAX, "Seal exceeds maximum size")
    with directory(target) as root, directory(root, STORE) as store:
        require(not exists(store, GROUP), "Existing or incomplete disposable enrollment; refusing overwrite")
        os.mkdir(GROUP, mode=0o700, dir_fd=store)
        os.fsync(store)
        with directory(store, GROUP) as folder:
            fd = os.open(".pending", os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW,
                         0o600, dir_fd=folder)
            with os.fdopen(fd, "wb") as output:
                output.write(payload)
                output.flush()
                os.fsync(output.fileno())
            require(not exists(folder, "seal.json"), "Unexpected seal appeared")
            os.rename(".pending", "seal.json", src_dir_fd=folder, dst_dir_fd=folder)
            os.fsync(folder)
            require(read(folder) == record, "Seal readback mismatch")


def candidate():
    return validate(worker("manifest"))


def verify(target, m):
    validate(m)
    with directory(target) as root, directory(root, STORE) as store, directory(store, GROUP) as folder:
        record = read(folder)
    expected = record["manifest"]
    if expected != m:
        old = {row["path"]: row for row in expected["files"]}
        new = {row["path"]: row for row in m["files"]}
        for key in sorted(old.keys() | new.keys()):
            if key not in old:
                print("ADDED: " + key, file=sys.stderr)
            elif key not in new:
                print("MISSING: " + key, file=sys.stderr)
            elif old[key] != new[key]:
                print("CHANGED: " + key, file=sys.stderr)
        raise ValueError("Disposable VM seal mismatch")
    return record


def mark(folder, phase, digest, session=None):
    # Exclusive sidecars preserve the enrolled baseline even on interrupted writes.
    name = phase + ".json"
    data = json.dumps({"phase": phase, "manifest_sha256": digest, "session": session}).encode()
    fd = os.open(name, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW,
                 0o600, dir_fd=folder)
    with os.fdopen(fd, "wb") as out:
        out.write(data)
        out.flush()
        os.fsync(out.fileno())
    os.fsync(folder)
    fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=folder)
    with os.fdopen(fd, "rb") as inp:
        require(inp.read(len(data) + 1) == data, "Transition readback failed")


def startup(usb, m, *, check_only):
    before = usb.identify()
    with usb.mounted("ro") as target:
        usb.same(before, usb.identify())
        baseline = verify(target, m)
    digest = hashlib.sha256(json.dumps(m, sort_keys=True).encode()).hexdigest()
    require(worker("check", digest) == {"checked": digest}, "Startup recheck failed")
    usb.same(before, usb.identify())
    if check_only:
        return
    with usb.mounted("rw") as target:
        usb.same(before, usb.identify())
        with directory(target) as root, directory(root, STORE) as store, directory(store, GROUP) as folder:
            require(read(folder) == baseline, "Seal changed between mounts")
            mark(folder, "starting", digest)
            print("Startup consumed. On failure inspect VM and seal before recovery.", flush=True)
            usb.same(before, usb.identify())
            result = worker("launch", digest)
            session = session_time(result)
            usb.same(before, usb.identify())
            mark(folder, "active", digest, session)


def session_time(result):
    require(isinstance(result, dict) and set(result) == {"session"}
            and isinstance(result["session"], str)
            and re.fullmatch(r"[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(?:[.][0-9]{1,9})?Z?",
                             result["session"]), "Invalid running session")
    datetime.fromisoformat(result["session"].replace("Z", "+00:00"))
    return result["session"]


def active(folder, session, *, closing=False):
    phases = ["starting", "active"] + (["closing"] if closing else [])
    require(set(os.listdir(folder)) == {"seal.json", *(phase + ".json" for phase in phases)},
            "No complete managed session or interrupted transition")
    record = baseline(folder)
    digest = hashlib.sha256(json.dumps(record["manifest"], sort_keys=True).encode()).hexdigest()
    for phase in phases:
        expected = {"phase": phase, "manifest_sha256": digest,
                    "session": None if phase == "starting" else session}
        require(read_json(folder, phase + ".json") == expected, "Session or seal mismatch")
    return record, digest


def publish(folder, old, fresh):
    # This diskless prototype may persist EFI variables. Never bless other changes.
    nvram = str(ROOT / (NAME + ".nvram"))

    def fixed(m):
        return [row for row in m["files"] if row["path"] != nvram]

    require(fixed(old["manifest"]) == fixed(fresh), "Unexpected changes outside NVRAM")
    generation = old.get("generation", 1) + 1
    require(generation < 2**63, "Generation exhausted")
    record = dict(old, seal_format=2, generation=generation, manifest=fresh)
    data = json.dumps(record, sort_keys=True).encode()
    require(len(data) <= MAX, "New seal too large")
    fd = os.open(".pending", os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW,
                 0o600, dir_fd=folder)
    with os.fdopen(fd, "wb") as stream:
        stream.write(data)
        stream.flush()
        os.fsync(stream.fileno())
    os.fsync(folder)
    require(read_json(folder, ".pending") == record, "Pending seal mismatch")
    os.replace(".pending", "seal.json", src_dir_fd=folder, dst_dir_fd=folder)
    os.fsync(folder)
    require(baseline(folder) == record, "Published seal mismatch")
    # Closing is the last interlock removed, only after durable replacement.
    for phase in ("active", "starting", "closing"):
        os.unlink(phase + ".json", dir_fd=folder)
        os.fsync(folder)
    require(read(folder) == record, "Final seal mismatch")
    return generation


def shutdown(usb, *, check_only):
    session = session_time(worker("session"))
    before = usb.identify()
    with usb.mounted("ro" if check_only else "rw") as target:
        usb.same(before, usb.identify())
        with directory(target) as root, directory(root, STORE) as store, directory(store, GROUP) as folder:
            old, digest = active(folder, session)
            if check_only:
                return
            mark(folder, "closing", digest, session)
            usb.same(before, usb.identify())
            fresh = validate(worker("shutdown", session))
            require(candidate() == fresh, "Post-shutdown manifest changed")
            usb.same(before, usb.identify())
            require(active(folder, session, closing=True) == (old, digest), "Seal changed during shutdown")
            return publish(folder, old, fresh)


def inspect_folder(folder):
    # Report only fixed names and validated metadata, never raw media contents.
    entries = set(os.listdir(folder))
    known = {"seal.json", "starting.json", "active.json", "closing.json", ".pending"}
    report = {"state": "review-required", "entries": sorted(entries & known),
              "unexpected_entries": len(entries - known), "generation": None}
    try:
        record = baseline(folder)
        report["generation"] = record.get("generation", 1)
        if entries == {"seal.json"}:
            report["state"] = "seal-only"
        elif entries == {"seal.json", "starting.json"}:
            digest = hashlib.sha256(json.dumps(record["manifest"], sort_keys=True).encode()).hexdigest()
            require(read_json(folder, "starting.json") == {
                "phase": "starting", "manifest_sha256": digest, "session": None},
                "Invalid startup marker")
            report["state"] = "starting"
        elif entries in ({"seal.json", "starting.json", "active.json"},
                         {"seal.json", "starting.json", "active.json", "closing.json"}):
            closing = "closing.json" in entries
            marker = read_json(folder, "active.json")
            require(isinstance(marker, dict), "Invalid active marker")
            session = session_time({"session": marker.get("session")})
            active(folder, session, closing=closing)
            report.update(state="closing" if closing else "active", recorded_session=session)
    except (ValueError, KeyError, TypeError, RecursionError, FileNotFoundError):
        report["state"] = "review-required"
    return report


def inspect_seal(usb):
    with usb.mounted("ro") as target:
        with directory(target) as root, directory(root, STORE) as store, directory(store, GROUP) as folder:
            return inspect_folder(folder)


# Temporary exception for the witnessed first launch only. Remove after qualification.
FIRST_SESSION = "2026-12-13T02:38:13.466000000"


def first_session():
    require(session_time(worker("session")) == FIRST_SESSION, "First running session no longer matches")


def interrupted(folder):
    report = inspect_folder(folder)
    require(report["state"] == "starting" and report["generation"] == 1,
            "Expected only the original seal and matching starting marker")
    return baseline(folder), read_json(folder, "starting.json")


def recover_first(usb, *, check_only):
    first_session()
    before = usb.identify()
    with usb.mounted("ro") as target:
        usb.same(before, usb.identify())
        with directory(target) as root, directory(root, STORE) as store, directory(store, GROUP) as folder:
            original = interrupted(folder)
    usb.same(before, usb.identify())
    first_session()
    if check_only:
        return
    with usb.mounted("rw") as target:
        usb.same(before, usb.identify())
        with directory(target) as root, directory(root, STORE) as store, directory(store, GROUP) as folder:
            require(interrupted(folder) == original, "Interrupted record changed between mounts")
            first_session()
            usb.same(before, usb.identify())
            mark(folder, "active", original[1]["manifest_sha256"], FIRST_SESSION)
            require(active(folder, FIRST_SESSION)[0] == original[0], "Active record mismatch")
            first_session()
            usb.same(before, usb.identify())


def check_first_rotation(usb):
    fresh = candidate()
    proof = worker("rotation")
    require(isinstance(proof, dict) and set(proof) == {"previous", "current", "old_time", "new_time", "poweroff"}
            and proof["old_time"] == "2026-12-12T03:26:00Z"
            and proof["new_time"] == "2026-12-13T02:45:26Z"
            and proof["poweroff"] == "2026-12-13T02:45:26.000000000",
            "Unexpected first shutdown evidence")
    with usb.mounted("ro") as target:
        with directory(target) as root, directory(root, STORE) as store, directory(store, GROUP) as folder:
            record, _ = active(folder, FIRST_SESSION, closing=True)
            require(record["seal_format"] == 1, "Expected original enrollment")
    old = {row["path"]: row for row in record["manifest"]["files"]}
    new = {row["path"]: row for row in fresh["files"]}
    cfg = str(ROOT / (NAME + ".vbox"))
    prev = cfg + "-prev"
    nvram = str(ROOT / (NAME + ".nvram"))
    require(old.keys() == new.keys() and prev in old, "Inventory changed")
    require(new[prev]["sha256"] == old[cfg]["sha256"] == proof["previous"]
            and new[prev]["size"] == old[cfg]["size"] == new[cfg]["size"]
            and new[cfg]["sha256"] == proof["current"] != proof["previous"],
            "Rotation does not match sealed configuration")
    require(all(old[path] == new[path] for path in old if path not in (cfg, prev, nvram)),
            "Other sealed files changed")
    require(candidate() == fresh, "Manifest changed during inspection")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("operation", choices=("check-first-rotation", "check-first-session", "recover-first-session",
                                               "inspect", "enroll", "verify", "check-start", "start", "check-shutdown", "shutdown"))
    parser.add_argument("--confirm", choices=("TRUST-DISPOSABLE-BASELINE", "WITNESSED-FIRST-LAUNCH"))
    args = parser.parse_args()
    try:
        require(os.getuid() == 0 and os.geteuid() == 0, "Administrator execution required")
        confirmations = {"enroll": "TRUST-DISPOSABLE-BASELINE",
                         "recover-first-session": "WITNESSED-FIRST-LAUNCH"}
        require(args.confirm == confirmations.get(args.operation), "Missing or unexpected confirmation")
        usb = load_usb()
        with usb.locked():
            if args.operation == "check-first-rotation":
                check_first_rotation(usb)
                print("PASS: sealed configuration rotation and poweroff timestamp matched; no write; VMSEAL unmounted.")
                return 0
            if args.operation in ("check-first-session", "recover-first-session"):
                check = args.operation == "check-first-session"
                recover_first(usb, check_only=check)
                print("PASS: " + ("first session matched, no write" if check else "first session recorded")
                      + "; VMSEAL unmounted.")
                return 0
            if args.operation == "inspect":
                report = inspect_seal(usb)
                print(json.dumps(report, sort_keys=True))
                print("VMSEAL unmounted. Media inspection only. VM state and integrity unchecked.")
                return 0 if report["state"] in ("seal-only", "active") else 2
            if args.operation in ("check-shutdown", "shutdown"):
                check = args.operation == "check-shutdown"
                generation = shutdown(usb, check_only=check)
                print("PASS: " + ("managed session confirmed, no shutdown" if check else
                                  f"disposable VM powered off, sealed generation {generation}")
                      + "; VMSEAL unmounted.")
                return 0
            print("Generating disposable integrity manifest as safestart...", flush=True)
            m = candidate()
            if args.operation in ("check-start", "start"):
                check = args.operation == "check-start"
                startup(usb, m, check_only=check)
                print("PASS: " + ("startup checks passed, no launch" if check else "disposable VM started")
                      + "; VMSEAL unmounted.")
                return 0
            with usb.mounted("rw" if args.operation == "enroll" else "ro") as target:
                if args.operation == "enroll":
                    enroll(target, m)
                else:
                    verify(target, m)
            print("PASS: disposable seal " + ("enrolled" if args.operation == "enroll" else "verified")
                  + "; VMSEAL unmounted.")
    except (OSError, ValueError, KeyError, TypeError, RecursionError, subprocess.SubprocessError) as exc:
        print("FAIL: " + str(exc), file=sys.stderr)
        if args.operation in ("shutdown", "recover-first-session"):
            print("Inspect VM, mount and seal state before recovery. Do not retry.", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
