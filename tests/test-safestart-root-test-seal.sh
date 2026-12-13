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
assert g.validate(m) == m
rejects(lambda: g.decode(b'{"x":1,"x":2}'))
rejects(lambda: g.decode(b"x" * (g.MAX + 1)))
for mutation in (
    lambda x: x.update(format=True),
    lambda x: x.update(state="running"),
    lambda x: x.update(uuid="other"),
    lambda x: x.update(slots={}),
    lambda x: x["files"][0].update(path="/etc/shadow"),
    lambda x: x["files"][0].update(path=str(g.ROOT / "../other")),
    lambda x: x["files"][0].update(path=str(g.ROOT / "bad\nfile")),
    lambda x: x["files"][0].update(size=True),
    lambda x: x["files"][0].update(sha256="bad"),
    lambda x: x["files"][2].update(sha256="a"*64),
    lambda x: x["files"][2].update(size=1),
    lambda x: x["files"].append(x["files"][0]),
    lambda x: x["files"].reverse(),
    lambda x: x["files"].pop(0),
):
    bad = copy.deepcopy(m)
    mutation(bad)
    rejects(lambda: g.validate(bad))

# Mock only ownership for an ordinary-user fixture; actual file operations,
# permissions, descriptor-relative opens, fsync and rename remain real.
real_fstat = os.fstat
def root_owned(fd):
    s = real_fstat(fd)
    return SimpleNamespace(st_uid=0, st_gid=0, st_mode=s.st_mode,
                           st_dev=s.st_dev, st_size=s.st_size)

with TemporaryDirectory() as tmp, patch.object(g.os, "fstat", root_owned):
    target = Path(tmp)
    store = target / g.STORE
    store.mkdir(mode=0o700)
    for group in ("build", "acceptance"):
        (store / group).mkdir(mode=0o700)
        (store / group / "seal.json").write_text("existing seal fixture")
    rejects(lambda: g.verify(target, m))
    g.enroll(target, m)
    seal = store / g.GROUP / "seal.json"
    original = seal.read_bytes()
    g.verify(target, m)
    rejects(lambda: g.enroll(target, m))
    changed = copy.deepcopy(m)
    changed["files"][0]["sha256"] = "c"*64
    rejects(lambda: g.verify(target, changed))
    assert seal.read_bytes() == original
    pending = seal.parent / ".pending"
    pending.write_text("incomplete transaction")
    rejects(lambda: g.verify(target, m))
    rejects(lambda: g.enroll(target, m))
    pending.unlink()
    seal.chmod(0o644)
    rejects(lambda: g.verify(target, m))
    seal.chmod(0o600)
    seal.unlink()
    seal.symlink_to(store / "build/seal.json")
    rejects(lambda: g.verify(target, m))
    for group in ("build", "acceptance"):
        assert (store / group / "seal.json").read_text() == "existing seal fixture"
print("Root disposable seal fixture checks passed")
PY
