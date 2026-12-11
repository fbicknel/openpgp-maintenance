#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 -B - <<'PY'
import copy
import importlib.util
import json
from pathlib import Path
from tempfile import TemporaryDirectory

spec = importlib.util.spec_from_file_location("seal", "boot/safestart-seal.py")
s = importlib.util.module_from_spec(spec)
spec.loader.exec_module(s)

def rejects(fn):
    try:
        fn()
    except (ValueError, OSError):
        return
    raise AssertionError("Expected rejection")

with TemporaryDirectory() as tmp:
    target = Path(tmp)
    name, uuid = s.engine.MACHINES["build"]
    manifest = {"format": 1, "name": name, "uuid": uuid, "state": "saved",
                "slots": {"SATA-0-0": "/fixture.vdi"},
                "files": [{"path": "/fixture.vdi", "size": 1, "sha256": "a" * 64}]}
    calls = []
    def candidate(group, home, progress=False):
        assert group == "build" and progress
        calls.append(group)
        return copy.deepcopy(manifest)
    s.engine.manifest = candidate
    rejects(lambda: s.verify(target, "build", target))
    timestamp = s.enroll(target, "build", target)
    record = target / s.STORE / "build" / s.RECORD
    original = record.read_bytes()
    assert s.verify(target, "build", target) == timestamp
    assert record.read_bytes() == original
    before = len(calls)
    rejects(lambda: s.enroll(target, "build", target))
    assert len(calls) == before
    manifest["files"][0]["sha256"] = "b" * 64
    rejects(lambda: s.verify(target, "build", target))
    assert record.read_bytes() == original
    rejects(lambda: s.enroll(target, "build", target))
    manifest["files"][0]["sha256"] = "a" * 64
    manifest["files"].append({"path": "/extra", "size": 1, "sha256": "c" * 64})
    rejects(lambda: s.verify(target, "build", target))
    manifest["files"].pop()
    manifest["state"] = "poweroff"
    rejects(lambda: s.verify(target, "build", target))
    manifest["state"] = "saved"
    (record.parent / ".pending").write_text("partial")
    rejects(lambda: s.verify(target, "build", target))
    (record.parent / ".pending").unlink()
    assert s.verify(target, "build", target) == timestamp
    assert record.read_bytes() == original
    altered = json.loads(original)
    altered["device_uuid"] = "OTHER"
    record.write_text(json.dumps(altered))
    rejects(lambda: s.verify(target, "build", target))
    record.write_bytes(original)
    # An existing incomplete per-machine directory cannot be enrolled over.
    (target / s.STORE / "acceptance").mkdir()
    rejects(lambda: s.enroll(target, "acceptance", target))
    rejects(lambda: s.verify(target, "acceptance", target))
    record.unlink()
    record.symlink_to(target / "missing")
    rejects(lambda: s.verify(target, "build", target))
print("SafeStart enrollment and verification fixture checks passed")
PY
