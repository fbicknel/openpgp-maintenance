#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 -B - <<'PY'
import base64
import importlib.util
from pathlib import Path
import sys
import tempfile
import types

def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module

b = load("broker", "boot/safestart-test-console-broker.py")
# GUI runtime is qualified on the host, not the headless CI runner.
sys.modules["tkinter"] = types.ModuleType("tkinter")
v = load("viewer", "boot/safestart-test-console.py")

def rejects(fn):
    try:
        fn()
    except ValueError:
        return
    raise AssertionError("Expected rejection")

for symbol, state, codes in [
    ("a", 0, ["1e", "9e"]), ("A", 1, ["2a", "1e", "9e", "aa"]),
    ("c", 4, ["1d", "2e", "ae", "9d"]), ("Return", 0, ["1c", "9c"]),
    ("Up", 0, ["e0", "48", "e0", "c8"]), ("F12", 0, ["58", "d8"]),
    ("question", 1, ["2a", "35", "b5", "aa"]),
    ("bar", 1, ["2a", "2b", "ab", "aa"]),
    ("Delete", 12, ["1d", "38", "e0", "53", "e0", "d3", "b8", "9d"]),
]:
    assert b.chord(v.key_request(symbol, state)) == codes, symbol
for symbol in ("Shift_L", "Super_L", "é", "Caps_Lock"):
    assert v.key_request(symbol, 0) is None
assert len(v.SHIFTED) == 21
for symbol in v.SHIFTED:
    b.chord(v.key_request(symbol, 0))
request = v.key_request("a", 0)
for change in ({"code": True}, {"code": 255}, {"code": 0x1d},
               {"extended": True}, {"shift": 1}, {"vm": "other"}):
    rejects(lambda: b.chord(dict(request, **change)))

with tempfile.TemporaryDirectory() as folder:
    calls = []
    state = "running"
    vrde = "off"
    name = "SafeStart-Test"
    def run(*args):
        calls.append(args)
        if args[0] == "showvminfo":
            return ('name="' + name + '"\nUUID="' + b.VM + '"\nVMState="' +
                    state + '"\nvrde="' + vrde + '"\n').encode()
        assert args[0:2] == ("controlvm", b.VM)
        if args[2] == "screenshotpng":
            assert Path(args[3]).parent == Path(folder)
            Path(args[3]).write_bytes(b"\x89PNG\r\n\x1a\nfixture")
        else:
            assert args[2:] == ("keyboardputscancode", "1e", "9e")
    b.run = run
    assert base64.b64decode(b.dispatch({"op": "screen"}, folder)["png"]).endswith(b"fixture")
    assert b.dispatch(request, folder) == {"ok": True}
    before = len(calls)
    for bad in ({"op": "startup"}, {"op": "poweroff"}, {"op": "screen", "path": "/etc/passwd"},
                {"op": "key", "code": 1}, []):
        rejects(lambda: b.dispatch(bad, folder))
    assert len(calls) == before
    for state, vrde, name in (("poweroff", "off", "SafeStart-Test"),
                              ("running", "on", "SafeStart-Test"),
                              ("running", "off", "wrong")):
        rejects(lambda: b.dispatch(request, folder))
        assert calls[-1][0] == "showvminfo"
print("Restricted console protocol and key mapping fixtures passed")
PY
