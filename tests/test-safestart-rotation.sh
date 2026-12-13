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

spec = importlib.util.spec_from_file_location("worker", "boot/safestart-test-worker.py")
w = importlib.util.module_from_spec(spec)
spec.loader.exec_module(w)
before = "2026-12-12T03:26:00Z"
after = "2026-12-13T02:45:26Z"
off = after[:-1] + ".000000000"
prev = (f'<VirtualBox xmlns="urn:fixture"><Machine uuid="{{{w.UUID}}}" name="{w.NAME}" '
        f'lastStateChange="{before}"><Network enabled="false"/></Machine></VirtualBox>').encode()
cur = prev.replace(before.encode(), after.encode())
assert w.check_rotation(prev, cur, off) == (before, after)
for bad in (cur.replace(b"false", b"true"), cur + b" ", cur.replace(b"SafeStart", b"Other"),
            cur.replace(b"02:45", b"02:44"), cur.replace(b"<Network", b"<!--lastStateChange--><Network")):
    rejects(lambda: w.check_rotation(prev, bad, off))
rejects(lambda: w.check_rotation(prev, cur, off + "X"))

class USB:
    @contextmanager
    def mounted(self, mode):
        assert mode == "ro"
        yield target

with TemporaryDirectory() as tmp, patch.object(g.os, "fstat", root_owned):
    target = Path(tmp)
    (target / g.STORE).mkdir(mode=0o700)
    folder = target / g.STORE / g.GROUP
    home = target / "home"
    root = home / "VirtualBox VMs" / w.NAME
    root.mkdir(parents=True)
    (root / (w.NAME + ".vbox-prev")).write_bytes(prev)
    (root / (w.NAME + ".vbox")).write_bytes(cur)
    info = f'name="{w.NAME}"\nUUID="{w.UUID}"\nVMState="poweroff"\nVMStateChangeTime="{off}"'
    with patch.object(os, "fstat", real_fstat), patch.object(w, "HOME", home), patch.object(w, "vbox", return_value=info):
        proof = w.rotation()
    m["files"][1].update(sha256=proof["previous"], size=len(prev))
    m["files"].insert(2, dict(m["files"][1], path=m["files"][1]["path"]+"-prev", sha256="f"*64))
    m["files"].insert(3, {"path": str(g.ROOT / "other"), "size": 1, "sha256": "e"*64})
    digest = hashlib.sha256(json.dumps(m, sort_keys=True).encode()).hexdigest()
    g.enroll(target, m)
    fresh = copy.deepcopy(m)
    fresh["files"][0]["size"] += 1
    fresh["files"][1]["sha256"] = proof["current"]
    fresh["files"][2]["sha256"] = proof["previous"]
    def check(candidate=fresh, result=proof, final=fresh):
        with patch.object(g, "candidate", side_effect=[candidate, final]), \
                patch.object(g, "worker", return_value=result) as runner:
            g.check_first_rotation(USB())
            runner.assert_called_once_with("rotation")
    with g.directory(folder) as fd:
        g.mark(fd, "starting", digest)
        g.mark(fd, "active", digest, g.FIRST_SESSION)
        rejects(check)
        g.mark(fd, "closing", digest, g.FIRST_SESSION)
        snapshot = {p.name: p.read_bytes() for p in folder.iterdir()}
        check()
        for i in (1, 2, 3):
            bad = copy.deepcopy(fresh)
            bad["files"][i]["sha256"] = "0"*64
            rejects(lambda: check(bad))
        rejects(lambda: check(result=dict(proof, poweroff=off+"Z")))
        rejects(lambda: check(final=m))
        rejects(lambda: g.publish(fd, g.baseline(fd), fresh))
        assert snapshot == {p.name: p.read_bytes() for p in folder.iterdir()}
print("Read-only first rotation comparison passed")
PY
