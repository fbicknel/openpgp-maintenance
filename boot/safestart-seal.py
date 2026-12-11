#!/usr/bin/env python3
"""Initial VMSEAL enrollment and independent read-only verification.

Does not start or stop VMs; no routine resealing or recovery operation yet.
"""
import argparse
from contextlib import contextmanager
from datetime import datetime, timezone
import importlib.util
import fcntl
import json
import os
from pathlib import Path
import stat
import re
import subprocess
import sys
import xml.etree.ElementTree as ET


def load(name):
    spec = importlib.util.spec_from_file_location(name, Path(__file__).with_name(name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


sys.dont_write_bytecode = True
usb = load("safestart-usb")
engine = load("safestart-manifest")
STORE = "safestart-v1"
RECORD = "seal.json"
MAX_RECORD = 1024 * 1024
DIR_FLAGS = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW


def require(condition, message):
    if not condition:
        raise ValueError(message)


@contextmanager
def directory(parent, name=None):
    fd = os.open(parent, DIR_FLAGS) if name is None else os.open(name, DIR_FLAGS, dir_fd=parent)
    try:
        if name is not None:
            require(os.fstat(fd).st_dev == os.fstat(parent).st_dev,
                    "Unexpected nested filesystem in VMSEAL store")
        yield fd
    finally:
        os.close(fd)


def exists(parent, name):
    try:
        os.stat(name, dir_fd=parent, follow_symlinks=False)
        return True
    except FileNotFoundError:
        return False


def unique_keys(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, "Duplicate JSON key in seal")
        result[key] = value
    return result


def read_record(folder):
    fd = os.open(RECORD, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=folder)
    with os.fdopen(fd, "rb") as source:
        info = os.fstat(source.fileno())
        require(stat.S_ISREG(info.st_mode) and info.st_dev == os.fstat(folder).st_dev
                and 0 < info.st_size <= MAX_RECORD, "Invalid seal file")
        data = source.read(MAX_RECORD + 1)
        require(len(data) == info.st_size, "Seal changed while reading")
        return json.loads(data, object_pairs_hook=unique_keys)


def record_for(group, manifest):
    return {"seal_format": 1, "device_uuid": usb.UUID,
            "enrolled_utc": datetime.now(timezone.utc).isoformat(timespec="seconds"),
            "group": group, "manifest": manifest}


def validate_record(record, group):
    base = {"seal_format", "device_uuid", "enrolled_utc", "group", "manifest"}
    require(isinstance(record, dict), "Invalid seal structure")
    version = record.get("seal_format")
    require(type(version) is int and version in (1, 2), "Unsupported seal format")
    require(set(record) == (base if version == 1 else base | {"phase", "generation", "session", "updated_utc"}),
            "Invalid seal structure")
    if version == 2:
        require(record["phase"] in ("sealed", "starting", "active", "closing")
                and type(record["generation"]) is int and record["generation"] >= 1,
                "Invalid seal lifecycle state")
        require((isinstance(record["session"], str) and bool(record["session"]))
                if record["phase"] in ("active", "closing") else record["session"] is None,
                "Invalid seal session")
        updated = datetime.fromisoformat(record["updated_utc"])
        require(updated.utcoffset() == timezone.utc.utcoffset(None), "Update time must be UTC")
    require(record["device_uuid"] == usb.UUID
            and record["group"] == group, "Seal identity or format mismatch")
    timestamp = datetime.fromisoformat(record["enrolled_utc"])
    require(timestamp.utcoffset() == timezone.utc.utcoffset(None), "Seal timestamp must be UTC")
    m = record["manifest"]
    name, uuid = engine.MACHINES[group]
    require(isinstance(m, dict) and m.get("name") == name and m.get("uuid") == uuid
            and m.get("format") == 1 and m.get("state") in ("poweroff", "saved"),
            "Manifest machine identity or format mismatch")
    require(group == "build" or m["state"] == "poweroff", "Invalid acceptance seal state")
    require(set(m) == {"format", "name", "uuid", "state", "slots", "files"}
            and isinstance(m["slots"], dict) and isinstance(m["files"], list)
            and m["files"], "Invalid manifest structure")
    seen = set()
    for row in m["files"]:
        require(isinstance(row, dict) and set(row) == {"path", "size", "sha256"}
                and isinstance(row["path"], str) and Path(row["path"]).is_absolute()
                and type(row["size"]) is int and row["size"] >= 0
                and isinstance(row["sha256"], str)
                and re.fullmatch(r"[0-9a-f]{64}", row["sha256"])
                and row["path"] not in seen, "Invalid or duplicate file record")
        seen.add(row["path"])
    return m


def enroll(target, group, home):
    # Directory creation is exclusive per machine. A partial enrollment is
    # deliberately left blocked for operator investigation, never auto-retried.
    with directory(target) as root:
        if not exists(root, STORE):
            os.mkdir(STORE, dir_fd=root)
            os.fsync(root)
        with directory(root, STORE) as store:
            require(not exists(store, group), "Existing or incomplete enrollment; refusing overwrite")
            candidate = engine.manifest(group, home, progress=True)
            record = record_for(group, candidate)
            validate_record(record, group)
            payload = (json.dumps(record, indent=2, sort_keys=True) + "\n").encode()
            require(len(payload) <= MAX_RECORD, "Seal record too large")
            os.mkdir(group, dir_fd=store)
            os.fsync(store)
            with directory(store, group) as folder:
                fd = os.open(".pending", os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW,
                             0o600, dir_fd=folder)
                with os.fdopen(fd, "wb") as output:
                    output.write(payload)
                    output.flush()
                    os.fsync(output.fileno())
                # This directory was reserved exclusively for this enrollment.
                require(not exists(folder, RECORD), "Unexpected seal appeared during enrollment")
                os.rename(".pending", RECORD, src_dir_fd=folder, dst_dir_fd=folder)
                os.fsync(folder)
                require(read_record(folder) == record, "Seal readback mismatch")
            os.fsync(store)
    return record["enrolled_utc"]


def verified_record(target, group, home):
    with directory(target) as root, directory(root, STORE) as store, directory(store, group) as folder:
        record = read_record(folder)
        expected = validate_record(record, group)
        require(record.get("phase", "sealed") == "sealed", "Seal already consumed or transition incomplete")
        require(not exists(folder, ".pending"), "Incomplete enrollment or seal update")
        actual = engine.manifest(group, home, progress=True)
        require(read_record(folder) == record, "Seal changed during verification")
        if actual != expected:
            old = {r["path"]: r for r in expected["files"]}
            new = {r["path"]: r for r in actual["files"]}
            for p in sorted(old.keys() - new.keys()):
                print("MISSING: " + p, file=sys.stderr)
            for p in sorted(new.keys() - old.keys()):
                print("ADDED: " + p, file=sys.stderr)
            for p in sorted(old.keys() & new.keys()):
                if old[p] != new[p]:
                    print("CHANGED: " + p, file=sys.stderr)
            for key in ("state", "slots", "uuid", "name", "format"):
                if actual.get(key) != expected.get(key):
                    print("CHANGED manifest field: " + key, file=sys.stderr)
            raise ValueError("Integrity verification failed; existing seal retained")
    return record


def verify(target, group, home):
    return verified_record(target, group, home)["enrolled_utc"]


@contextmanager
def operation_lock():
    # All supported public lifecycle/seal commands serialize on the host.
    # Direct VirtualBox control is outside this cooperative lock.
    root = Path("/run/user") / str(os.getuid())
    with directory(root) as folder:
        info = os.fstat(folder)
        require(info.st_uid == os.getuid() and not info.st_mode & 0o077,
                "Unsafe user runtime directory")
        fd = os.open("openpgp-vmseal.lock", os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW | os.O_NONBLOCK,
                     0o600, dir_fd=folder)
        try:
            info = os.fstat(fd)
            require(stat.S_ISREG(info.st_mode) and info.st_uid == os.getuid()
                    and not info.st_mode & 0o077, "Unsafe VMSEAL lock file")
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError as exc:
                raise ValueError("Another VMSEAL operation is in progress") from exc
            yield
        finally:
            os.close(fd)


def current_record(target, group):
    with directory(target) as root, directory(root, STORE) as store, directory(store, group) as folder:
        require(not exists(folder, ".pending"), "Incomplete seal update; administrative review required")
        record = read_record(folder)
        validate_record(record, group)
        return record


def transition(target, group, old, phase, session=None, candidate=None):
    # The previous trusted manifest remains in the record until a complete
    # managed shutdown/suspend finishes. Failed transitions never reauthorize.
    allowed = {"sealed": "starting", "starting": "active", "active": "closing", "closing": "sealed"}
    require(allowed.get(old.get("phase", "sealed")) == phase, "Invalid seal lifecycle transition")
    require((candidate is not None) == (phase == "sealed"), "Invalid replacement manifest")
    new = dict(old, seal_format=2, phase=phase, session=session,
               generation=old.get("generation", 1) + (phase == "sealed"),
               updated_utc=datetime.now(timezone.utc).isoformat(timespec="seconds"))
    if candidate is not None:
        new["manifest"] = candidate
    validate_record(new, group)
    payload = (json.dumps(new, indent=2, sort_keys=True) + "\n").encode()
    require(len(payload) <= MAX_RECORD, "Seal record too large")
    with directory(target) as root, directory(root, STORE) as store, directory(store, group) as folder:
        require(not exists(folder, ".pending") and read_record(folder) == old,
                "Seal changed or update incomplete")
        fd = os.open(".pending", os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW,
                     0o600, dir_fd=folder)
        with os.fdopen(fd, "wb") as output:
            output.write(payload)
            output.flush()
            os.fsync(output.fileno())
        os.fsync(folder)
        require(read_record(folder) == old, "Seal changed during update")
        os.replace(".pending", RECORD, src_dir_fd=folder, dst_dir_fd=folder)
        os.fsync(folder)
        require(read_record(folder) == new, "Seal transition readback mismatch")
    return new


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("operation", choices=("enroll", "verify"))
    parser.add_argument("machine", choices=sorted(engine.MACHINES))
    parser.add_argument("--confirm", help="Initial enrollment only: exact value TRUST-INITIAL-BASELINE")
    args = parser.parse_args()
    try:
        if args.operation == "enroll":
            require(args.confirm == "TRUST-INITIAL-BASELINE",
                    "Inspect the inactive VM first; explicit --confirm TRUST-INITIAL-BASELINE required")
        else:
            require(args.confirm is None, "--confirm applies only to enrollment")
        home = Path.home().resolve(strict=True)
        with operation_lock(), usb.mounted("rw" if args.operation == "enroll" else "ro") as target:
            timestamp = (enroll if args.operation == "enroll" else verify)(target, args.machine, home)
        print(f"PASS: {args.machine} {args.operation}; seal enrolled {timestamp}; VMSEAL unmounted.")
        print("No VM state changed.")
    except (OSError, ValueError, KeyError, TypeError, ET.ParseError, subprocess.CalledProcessError) as exc:
        print("FAIL: " + str(exc), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
