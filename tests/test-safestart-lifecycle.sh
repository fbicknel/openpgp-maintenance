#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 -B - <<'PY'
import contextlib
import copy
import importlib.util
from pathlib import Path
from tempfile import TemporaryDirectory

spec = importlib.util.spec_from_file_location("cycle", "boot/safestart-lifecycle.py")
c = importlib.util.module_from_spec(spec)
spec.loader.exec_module(c)
s = c.seal

def rejects(fn):
    try:
        fn()
    except (ValueError, OSError):
        return
    raise AssertionError("Expected rejection")

with TemporaryDirectory() as tmp:
    target = Path(tmp)
    events = []
    state = {"build": "saved", "acceptance": "poweroff"}
    sessions = {"build": "original", "acceptance": "original"}
    hashes = {"build": "a" * 64, "acceptance": "b" * 64}
    fail_start = False
    absent = False

    @contextlib.contextmanager
    def mounted(mode):
        if absent:
            raise ValueError("USB absent")
        events.append("mount-" + mode)
        try:
            yield target
        finally:
            events.append("unmount-" + mode)

    def candidate(group, home, progress=False):
        name, uuid = c.engine.MACHINES[group]
        assert progress and state[group] != "running"
        return {"format": 1, "name": name, "uuid": uuid, "state": state[group],
                "slots": {"SATA-0-0": "/fixture"}, "files": [
                    {"path": "/fixture", "size": 1, "sha256": hashes[group]}]}
    def live(group):
        return {"VMState": state[group], "VMStateChangeTime": sessions[group]}
    def invoke(group, action, env=None):
        record = s.current_record(target, group)
        if action in ("startup", "resume"):
            assert record["phase"] == "starting"
            events.append(action)
            if fail_start:
                raise ValueError("Simulated launch failure")
            state[group] = "running"
            sessions[group] += "-new"
        else:
            assert record["phase"] == "closing"
            events.append(action)
            state[group] = "saved" if action == "suspend" else "poweroff"
            hashes[group] = "c" * 64
    c.usb.mounted = mounted
    c.engine.manifest = candidate
    c.live = live
    c.fingerprint = lambda group, home: (state[group], hashes[group])
    c.invoke = invoke
    c.acceptance_env = lambda home: {}
    for group in state:
        s.enroll(target, group, target)
    old = s.current_record(target, "build")
    assert old["seal_format"] == 1
    absent = True
    rejects(lambda: c.cycle("build", "resume", target))
    absent = False
    hashes["build"] = "d" * 64
    rejects(lambda: c.cycle("build", "resume", target))
    assert s.current_record(target, "build") == old
    assert "resume" not in events
    hashes["build"] = "a" * 64
    events.clear()
    c.cycle("build", "resume", target)
    assert events == ["mount-ro", "unmount-ro", "mount-rw", "resume", "unmount-rw"]
    active = s.current_record(target, "build")
    assert active["phase"] == "active" and active["generation"] == 1
    assert active["manifest"] == old["manifest"]
    rejects(lambda: s.verify(target, "build", target))
    original_session = sessions["build"]
    sessions["build"] = "external-start"
    rejects(lambda: c.cycle("build", "suspend", target))
    assert s.current_record(target, "build") == active
    sessions["build"] = original_session
    c.cycle("build", "suspend", target)
    fresh = s.current_record(target, "build")
    assert fresh["phase"] == "sealed" and fresh["generation"] == 2
    assert fresh["manifest"]["files"][0]["sha256"] == "c" * 64
    assert fresh["enrolled_utc"] == old["enrolled_utc"]
    s.verify(target, "build", target)
    rejects(lambda: c.cycle("build", "suspend", target))
    # Cold boot and graceful poweroff use the same phase transitions.
    c.cycle("acceptance", "startup", target)
    c.cycle("acceptance", "poweroff", target)
    assert s.current_record(target, "acceptance")["generation"] == 2
    # A failed launch consumes permission and retains the prior baseline.
    fail_start = True
    rejects(lambda: c.cycle("build", "resume", target))
    starting = s.current_record(target, "build")
    assert starting["phase"] == "starting" and starting["manifest"] == fresh["manifest"]
    fail_start = False
    rejects(lambda: c.cycle("build", "resume", target))
    state["build"] = "running"
    rejects(lambda: c.cycle("build", "poweroff", target))
    assert s.current_record(target, "build") == starting
print("SafeStart managed lifecycle fixture checks passed")
PY
