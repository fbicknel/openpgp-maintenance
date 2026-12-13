#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 -B - <<'PY'
import copy
import importlib.util
import os
from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("gate", "boot/safestart-root-test-seal.py")
g = importlib.util.module_from_spec(spec)
spec.loader.exec_module(g)

def rejects(fn):
    try:
        fn()
    except (ValueError, OSError):
        return
    raise AssertionError("Expected rejection")

m = {"format": 1, "name": g.NAME, "uuid": g.UUID, "state": "poweroff",
     "slots": {"SATA-0-0": g.ISO}, "files": [
         {"path": str(g.ROOT / (g.NAME + ".nvram")), "size": 10, "sha256": "a"*64},
         {"path": str(g.ROOT / (g.NAME + ".vbox")), "size": 11, "sha256": "b"*64},
         {"path": g.ISO, "size": 943695872, "sha256": g.ISO_SHA}]}
# Mock only ownership for an ordinary-user fixture; actual file operations,
# permissions, descriptor-relative opens, fsync and rename remain real.
real_fstat = os.fstat
def root_owned(fd):
    s = real_fstat(fd)
    return SimpleNamespace(st_uid=0, st_gid=0, st_mode=s.st_mode,
                           st_dev=s.st_dev, st_size=s.st_size)
from contextlib import contextmanager
import json
import hashlib

session = "2026-12-12T12:00:00.123000000Z"
digest = hashlib.sha256(json.dumps(m, sort_keys=True).encode()).hexdigest()
import io
from contextlib import redirect_stdout, redirect_stderr, nullcontext

class USB:
    locked = staticmethod(nullcontext)
    fail_cleanup = False

    @contextmanager
    def mounted(self, mode):
        assert mode == "ro"
        yield target
        if self.fail_cleanup:
            raise OSError("unmount failure")

def snapshot():
    return {f.name: f.read_bytes() for f in folder.iterdir()}

def inspect(state, code, generation=1):
    before = snapshot()
    out = io.StringIO()
    with patch.object(g.sys, "argv", ["gate", "inspect"]), patch.object(g.os, "getuid", return_value=0), \
            patch.object(g.os, "geteuid", return_value=0), patch.object(g, "load_usb", return_value=usb), \
            patch.object(g, "worker", side_effect=AssertionError("unexpected worker")), \
            redirect_stdout(out), redirect_stderr(io.StringIO()):
        assert g.main() == code
    assert snapshot() == before
    if code == 1:
        assert not out.getvalue()
        return
    report = json.loads(out.getvalue().splitlines()[0])
    assert report["state"] == state and report["generation"] == generation
    assert "VMSEAL unmounted" in out.getvalue()
    assert "untrusted" not in out.getvalue()
    if state in ("active", "closing"):
        assert report["recorded_session"] == session
    else:
        assert "recorded_session" not in report
    return report

with TemporaryDirectory() as tmp, patch.object(g.os, "fstat", root_owned):
    target = Path(tmp)
    usb = USB()
    (target / g.STORE).mkdir(mode=0o700)
    g.enroll(target, m)
    folder = target / g.STORE / g.GROUP
    seal = folder / "seal.json"
    initial = seal.read_bytes()
    inspect("seal-only", 0)
    usb.fail_cleanup = True
    inspect(None, 1)
    usb.fail_cleanup = False
    seal.write_text("{")
    inspect("review-required", 2, None)
    seal.unlink()
    inspect("review-required", 2, None)
    seal.write_bytes(initial)
    seal.chmod(0o600)
    with g.directory(folder) as fd:
        g.mark(fd, "starting", digest)
        inspect("starting", 2)
        g.mark(fd, "active", digest, session)
        inspect("active", 0)
        marker = folder / "active.json"
        good = marker.read_bytes()
        marker.write_bytes(good.replace(digest.encode(), b"0"*64))
        inspect("review-required", 2)
        marker.write_bytes(good)
        g.mark(fd, "closing", digest, session)
        inspect("closing", 2)
        extra = folder / "untrusted"
        extra.write_text("untrusted")
        assert inspect("review-required", 2)["unexpected_entries"] == 1
        extra.unlink()
        pending = folder / ".pending"
        pending.write_text("partial")
        assert ".pending" in inspect("review-required", 2)["entries"]
        pending.unlink()
        g.publish(fd, g.baseline(fd), m)
        inspect("seal-only", 0, 2)
        g.mark(fd, "closing", digest, session)
        inspect("review-required", 2, 2)
print("Read-only recovery inspection checks passed")
PY
