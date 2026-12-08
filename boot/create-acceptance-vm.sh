#!/usr/bin/env bash
set -euo pipefail
[[ $# == 2 ]] || { echo "Usage: $0 ISO EXPECTED_SHA256" >&2; exit 1; }
iso=$(realpath -e -- "$1")
[[ -f "$iso" && $2 =~ ^[0-9a-f]{64}$ ]] || exit 1
[[ $(sha256sum < "$iso" | cut -d ' ' -f1) == "$2" ]] || { echo "ISO digest mismatch" >&2; exit 1; }
name=OpenPGP-Acceptance
if VBoxManage showvminfo "$name" >/dev/null 2>&1; then
    echo "VM already exists; refusing to modify it" >&2
    exit 1
fi
VBoxManage createvm --name "$name" --ostype RedHat10_64 --register
VBoxManage modifyvm "$name" --memory 4096 --cpus 2 --firmware efi --boot1 dvd --boot2 none --boot3 none --boot4 none --nic1 none --nic2 none --nic3 none --nic4 none --nic5 none --nic6 none --nic7 none --nic8 none --usb off --usbehci off --usbxhci off --clipboard-mode disabled --drag-and-drop disabled
VBoxManage storagectl "$name" --name SATA --add sata --controller IntelAhci
VBoxManage storageattach "$name" --storagectl SATA --port 0 --device 0 --type dvddrive --medium "$iso"
VBoxManage showvminfo "$name" --machinereadable
echo "Acceptance VM created; inspect configuration before starting."
