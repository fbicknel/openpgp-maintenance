#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 -B - <<'PY'
import importlib.util
import hashlib
import contextlib
import io
import xml.etree.ElementTree as ET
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

        # Reproduce the observed XML layout, including unattached historical media.
        doc = ET.Element("VirtualBox", xmlns="http://www.virtualbox.org/")
        machine = ET.SubElement(doc, "Machine", uuid="{" + uuid + "}", name=name,
                                snapshotFolder="Snapshots")
        registry = ET.SubElement(machine, "MediaRegistry")
        hdds = ET.SubElement(registry, "HardDisks")
        dvds = ET.SubElement(registry, "DVDImages")
        optical_id = "{fixture-dvd}"
        optical = ET.SubElement(dvds, "Image", uuid=optical_id, location=str(dvd))
        def controller(node):
            hw = ET.SubElement(node, "Hardware")
            return ET.SubElement(ET.SubElement(hw, "StorageControllers"), "StorageController", name="SATA")
        def attach(ctl, kind, port, ident=None):
            dev = ET.SubElement(ctl, "AttachedDevice", type=kind, port=str(port), device="0")
            if ident:
                ET.SubElement(dev, "Image", uuid=ident)
            return dev
        if group == "build":
            base_xml = ET.SubElement(hdds, "HardDisk", uuid="{" + m.BASE_UUID + "}", location="build.vdi")
            diff_xml = ET.SubElement(base_xml, "HardDisk", uuid="{" + m.DIFF_UUID + "}",
                                     location=str(diff.relative_to(root)))
            machine.set("currentSnapshot", "{" + m.SNAP_UUID + "}")
            snap = ET.SubElement(machine, "Snapshot", uuid="{" + m.SNAP_UUID + "}")
            ctl = controller(snap)
            attach(ctl, "HardDisk", 0, "{" + m.BASE_UUID + "}")
            historical_dvd = attach(ctl, "DVD", 1)
            snap_nvram = ET.SubElement(snap.find("Hardware"), "NVRAM", path="Snapshots/old.nvram")
            ctl = controller(machine)
            attach(ctl, "HardDisk", 0, "{" + m.DIFF_UUID + "}")
            attach(ctl, "DVD", 1, optical_id)
        else:
            ET.SubElement(dvds, "Image", uuid="{old-dvd}", location=str(media / "unattached.iso"))
            attach(controller(machine), "DVD", 0, optical_id)
        def write_xml():
            ET.ElementTree(doc).write(cfg, encoding="utf-8", xml_declaration=True)
        write_xml()

        def vbox(*args):
            if args[0] == "showvminfo":
                assert args[1] == name
                return "\n".join(f'"{k}"="{v}"' for k, v in dict(info, VMState=state).items())
            assert args[:2] == ("showmediuminfo", "disk")
            parent, path = disks[args[2]]
            return f"UUID:           {args[2]}\nParent UUID:    {parent}\nLocation:       {path}\n"

        m.vbox = vbox
        baseline = m.manifest(group, home)
        stderr = io.StringIO()
        stdout = io.StringIO()
        with contextlib.redirect_stderr(stderr), contextlib.redirect_stdout(stdout):
            assert m.manifest(group, home, progress=True) == baseline
        assert not stdout.getvalue()
        assert "[1/" in stderr.getvalue() and "Done (" in stderr.getvalue()
        assert "Rechecking VM inventory" in stderr.getvalue()
        files = {r["path"]: r for r in baseline["files"]}
        assert baseline["uuid"] == uuid
        assert str(prev) in files and str(dvd) in files
        assert str(root / "Logs/VBox.log.1") not in files
        assert files[str(dvd)]["sha256"] == hashlib.sha256(b"ISO fixture").hexdigest()
        machine.set("lastStateChange", "changed")
        write_xml()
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
            rejects(lambda: m.manifest(group, home))
            machine.set("stateFile", "Snapshots/missing.sav")
            write_xml()
            rejects(lambda: m.manifest(group, home))
            machine.set("stateFile", "Snapshots/state.sav")
            write_xml()
            assert str(saved) in {r["path"] for r in m.manifest(group, home)["files"]}
            assert {str(base), str(diff), str(old_nvram)} <= set(files)
            snap_nvram.set("path", "Snapshots/missing.nvram")
            write_xml()
            rejects(lambda: m.manifest(group, home))
            snap_nvram.set("path", "Snapshots/old.nvram")
            ET.SubElement(historical_dvd, "Image", uuid=optical_id)
            write_xml()
            rejects(lambda: m.manifest(group, home))
            historical_dvd.remove(historical_dvd.find("Image"))
            write_xml()
            disks[m.DIFF_UUID] = ("wrong", diff)
            rejects(lambda: m.manifest(group, home))
        else:
            state = "poweroff"
            info["nic1"] = "nat"
            rejects(lambda: m.manifest(group, home))
            info["nic1"] = "none"
            optical.set("location", str(media / "missing.iso"))
            write_xml()
            rejects(lambda: m.manifest(group, home))
            optical.set("location", str(dvd))
            write_xml()
            info["SATA-1-0"] = str(dvd)
            rejects(lambda: m.manifest(group, home))
print("SafeStart candidate manifest fixture checks passed")
PY
