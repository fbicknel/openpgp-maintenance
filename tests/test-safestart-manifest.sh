#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 -B - <<'PY'
import importlib.util
import hashlib
from pathlib import Path
from tempfile import TemporaryDirectory

spec = importlib.util.spec_from_file_location("manifest", "boot/safestart-manifest.py")
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)

def rejects(fn):
    try:
        fn()
    except (ValueError, OSError):
        return
    raise AssertionError("Expected rejection")

with TemporaryDirectory() as tmp:
    home = Path(tmp)
    media = home / "Downloads/gpg-ceremony"
    media.mkdir(parents=True)
    for group, (name, uuid) in m.MACHINES.items():
        root = home / "VirtualBox VMs" / name
        (root / "Logs").mkdir(parents=True)
        (root / "Snapshots").mkdir()
        cfg = root / (name + ".vbox")
        nvram = root / (name + ".nvram")
        prev = root / (name + ".vbox-prev")
        for p in (cfg, nvram, prev, root / "Logs/VBox.log.1"):
            p.write_bytes(b"fixture")
        state = "poweroff"
        info = dict(name=name, UUID=uuid, CfgFile=str(cfg), NvramFile=str(nvram),
                    SnapFldr=str(root / "Snapshots"), LogFldr=str(root / "Logs"),
                    storagecontrollername0="SATA")
        disks = {}
        if group == "build":
            base = root / "build.vdi"
            diff = root / "Snapshots" / ("{" + m.DIFF_UUID + "}.vdi")
            old_nvram = root / "Snapshots/old.nvram"
            for p in (base, diff, old_nvram):
                p.write_bytes(b"disk or nvram fixture")
            dvd = media / "AlmaLinux-10.3-x86_64_v2-dvd.iso"
            info.update({"SATA-0-0": str(diff), "SATA-1-0": str(dvd),
                         "SATA-ImageUUID-0-0": m.DIFF_UUID, "CurrentSnapshotUUID": m.SNAP_UUID})
            disks = {m.BASE_UUID: ("base", base), m.DIFF_UUID: (m.BASE_UUID, diff)}
        else:
            dvd = media / "prototype.iso"
            info["SATA-0-0"] = str(dvd)
            info.update({"nic" + str(n): "none" for n in range(1, 9)})
        dvd.write_bytes(b"ISO fixture")

        def vbox(*args):
            if args[0] == "showvminfo":
                assert args[1] == name
                return "\n".join(f'"{k}"="{v}"' for k, v in dict(info, VMState=state).items())
            assert args[:2] == ("showmediuminfo", "disk")
            parent, path = disks[args[2]]
            return f"UUID:           {args[2]}\nParent UUID:    {parent}\nLocation:       {path}\n"

        m.vbox = vbox
        baseline = m.manifest(group, home)
        files = {r["path"]: r for r in baseline["files"]}
        assert baseline["uuid"] == uuid
        assert str(prev) in files and str(dvd) in files
        assert str(root / "Logs/VBox.log.1") not in files
        assert files[str(dvd)]["sha256"] == hashlib.sha256(b"ISO fixture").hexdigest()
        cfg.write_bytes(b"changed")
        assert m.manifest(group, home) != baseline
        extra = root / "unexpected"
        extra.write_bytes(b"new")
        assert str(extra) in {r["path"] for r in m.manifest(group, home)["files"]}
        extra.unlink()
        extra.symlink_to(dvd)
        rejects(lambda: m.manifest(group, home))
        extra.unlink()
        state = "running"
        assert m.collect(group, home)["state"] == "running"
        rejects(lambda: m.manifest(group, home))
        state = "saved"
        rejects(lambda: m.manifest(group, home))
        if group == "build":
            saved = root / "Snapshots/state.sav"
            saved.write_bytes(b"saved fixture")
            assert str(saved) in {r["path"] for r in m.manifest(group, home)["files"]}
            assert {str(base), str(diff), str(old_nvram)} <= set(files)
            disks[m.DIFF_UUID] = ("wrong", diff)
            rejects(lambda: m.manifest(group, home))
        else:
            state = "poweroff"
            info["nic1"] = "nat"
            rejects(lambda: m.manifest(group, home))
            info["nic1"] = "none"
            info["SATA-1-0"] = str(dvd)
            rejects(lambda: m.manifest(group, home))
print("SafeStart candidate manifest fixture checks passed")
PY
