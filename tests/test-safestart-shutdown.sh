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
changed = copy.deepcopy(m)
changed["files"][0]["size"] += 1

class USB:
    def identify(self):
        return 1

    def same(self, first, second):
        assert first == second

    @contextmanager
    def mounted(self, mode):
        assert mode == ("ro" if case == "check" else "rw")
        yield target

def simulate(op, *args):
    if op == "session":
        return {"session": session}
    assert json.loads((folder / "closing.json").read_bytes())["session"] == session
    if op == "shutdown":
        assert args == (session,)
        if case == "timeout":
            raise ValueError("timeout")
        if case == "tamper":
            (folder / "active.json").write_text("{}")
        return fresh
    assert op == "manifest"
    return m if case == "race" else fresh

for case in ("check", "missing", "mismatch", "pending", "timeout", "tamper", "race",
             "config", "replace", "cleanup", "ok"):
    with TemporaryDirectory() as tmp, patch.object(g.os, "fstat", root_owned), \
            patch.object(g, "worker", side_effect=simulate) as runner:
        target = Path(tmp)
        (target / g.STORE).mkdir(mode=0o700)
        g.enroll(target, m)
        folder = target / g.STORE / g.GROUP
        seal = folder / "seal.json"
        original = seal.read_bytes()
        fresh = copy.deepcopy(changed)
        if case == "config":
            fresh["files"][1]["size"] += 1
        with g.directory(folder) as fd:
            g.mark(fd, "starting", digest)
            if case != "missing":
                g.mark(fd, "active", digest, session if case != "mismatch" else "other")
            if case == "pending":
                g.mark(fd, "closing", digest, session)
        def attempt():
            return g.shutdown(USB(), check_only=case == "check")
        if case == "ok":
            assert attempt() == 2
            assert g.verify(target, fresh)["generation"] == 2
            rejects(lambda: g.verify(target, m))
            rejects(attempt)
            with g.directory(folder) as fd:
                digest2 = hashlib.sha256(json.dumps(fresh, sort_keys=True).encode()).hexdigest()
                g.mark(fd, "starting", digest2)
                g.mark(fd, "active", digest2, session)
            assert attempt() == 3
            assert g.verify(target, fresh)["generation"] == 3
            continue
        if case == "check":
            attempt()
        elif case in ("replace", "cleanup"):
            with patch.object(g.os, "replace" if case == "replace" else "unlink",
                              side_effect=OSError("interruption")):
                rejects(attempt)
        else:
            rejects(attempt)
        if case != "cleanup":
            assert seal.read_bytes() == original
        if case in ("check", "missing", "mismatch", "pending"):
            runner.assert_called_once_with("session")
            assert (folder / "closing.json").exists() == (case == "pending")
        else:
            assert (folder / "closing.json").exists()
            rejects(attempt)
            assert sum(c.args[0] == "shutdown" for c in runner.call_args_list) == 1
        rejects(lambda: g.verify(target, fresh))

spec = importlib.util.spec_from_file_location("worker", "boot/safestart-test-worker.py")
w = importlib.util.module_from_spec(spec)
spec.loader.exec_module(w)
info = [f'name="{w.NAME}"', f'UUID="{w.UUID}"', 'VMState="running"', 'vrde="off"',
        f'VMStateChangeTime="{session}"'] + [f'nic{i}="none"' for i in range(1, 9)]
running = "\n".join(info)
for state in ("poweroff", "saved", "paused", "running", "timeout", "wrong"):
    final = running.replace('"running"', '"' + state + '"')
    if state == "running":
        final = final.replace(session, "other")
    with patch.object(w, "vbox", side_effect=[running, "", final]) as cmd, \
            patch.object(w, "candidate", return_value=m) as collect, \
            patch.object(w.time, "monotonic", side_effect=[0, 61 if state == "timeout" else 1]):
        if state == "poweroff":
            assert w.shutdown(session) == m
            collect.assert_called_once_with(w.HOME, progress=False)
        else:
            rejects(lambda: w.shutdown("other" if state == "wrong" else session))
            collect.assert_not_called()
        actions = [c.args for c in cmd.call_args_list if c.args[0] != "showvminfo"]
        assert actions == ([] if state == "wrong" else [("controlvm", w.UUID, "acpipowerbutton")])
print("Disposable shutdown and resealing checks passed")
PY
