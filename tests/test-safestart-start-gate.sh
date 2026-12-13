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
        return self.device

    def same(self, before, after):
        if before != after:
            raise ValueError("device changed")

    @contextmanager
    def mounted(self, mode):
        modes.append(mode)
        if mode == "rw" and case == "record":
            record = json.loads(seal.read_bytes())
            record["enrolled_utc"] = "2000-01-01T00:00:00+00:00"
            seal.write_text(json.dumps(record))
        if mode == "rw" and case == "swap":
            self.device += 1
        yield target
        if case == "cleanup":
            raise OSError("unmount failure")

def launch(op, value):
    if op == "check":
        assert value == digest
        return {"checked": "bad" if case == "race" else digest}
    launches.append(value)
    assert op == "launch" and value == digest
    assert json.loads((folder / "starting.json").read_bytes())["phase"] == "starting"
    assert not (folder / "active.json").exists()
    if case == "failed":
        raise OSError("launch failure")
    return {"session": "invalid" if case == "invalid" else session}

for case in ("check", "mismatch", "race", "swap", "record", "cleanup", "failed", "invalid", "ok"):
    with TemporaryDirectory() as tmp, patch.object(g.os, "fstat", root_owned), \
            patch.object(g, "worker", side_effect=launch) as runner:
        target = Path(tmp)
        (target / g.STORE).mkdir(mode=0o700)
        g.enroll(target, m)
        folder = target / g.STORE / g.GROUP
        seal = folder / "seal.json"
        original = seal.read_bytes()
        modes = []
        launches = []
        usb = USB()
        usb.device = 1
        def attempt():
            g.startup(usb, changed if case == "mismatch" else m, check_only=case == "check")
        if case in ("ok", "check"):
            attempt()
        else:
            rejects(attempt)
        if case != "record":
            assert seal.read_bytes() == original
        if case in ("check", "mismatch", "race", "cleanup"):
            assert modes == ["ro"]
        else:
            assert modes == ["ro", "rw"]
        if case in ("failed", "invalid", "ok"):
            rejects(attempt)
            assert launches == [digest]
            assert (folder / "starting.json").exists()
        else:
            assert not launches
            if case == "check":
                runner.assert_called_once_with("check", digest)
            assert not (folder / "starting.json").exists()
        active = folder / "active.json"
        assert active.exists() == (case == "ok")
        if active.exists():
            assert json.loads(active.read_bytes())["session"] == session

spec = importlib.util.spec_from_file_location("worker", "boot/safestart-test-worker.py")
w = importlib.util.module_from_spec(spec)
spec.loader.exec_module(w)
info = [f'name="{w.NAME}"', f'UUID="{w.UUID}"', 'VMState="running"', 'vrde="off"',
        f'VMStateChangeTime="{session}"'] + [f'nic{i}="none"' for i in range(1, 9)]
with patch.object(w, "candidate", return_value=m), patch.object(w.subprocess, "run") as run, \
        patch.object(w, "vbox", return_value="\n".join(info)) as show:
    rejects(lambda: w.launch("0"*64, check_only=False))
    assert w.launch(digest, check_only=True) == {"checked": digest}
    run.assert_not_called()
    assert w.launch(digest, check_only=False) == {"session": session}
    assert run.call_args.args[0] == ["/usr/bin/VBoxManage", "startvm", w.UUID, "--type", "headless"]
    show.return_value = "\n".join(info[:-1])
    rejects(lambda: w.launch(digest, check_only=False))
print("Disposable startup authorization checks passed")
PY
