#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
die() { echo "FAIL: $*" >&2; exit 1; }
[[ $# == 2 ]] || die 'Usage: create-build-vm.sh PROFILE INPUT_DIRECTORY'
[[ $EUID != 0 ]] || die 'Run as ordinary user'
root=$(cd -- "$(dirname -- "$0")" && pwd)
command -v VBoxManage >/dev/null || die 'Missing VBoxManage'
name=OpenPGP-Build
if VBoxManage showvminfo "$name" >/dev/null 2>&1; then die 'Build VM already exists'; fi
bash "$root/verify-profile.sh" "$@"
iso_name=$(awk -F= '$1=="ISO"{print $2}' "$root/profiles/$1.conf")
iso=$(realpath -e -- "$2/$iso_name")
base=$(VBoxManage list systemproperties | sed -n 's/^Default machine folder:[[:space:]]*//p')
[[ -d "$base" && ! -e "$base/$name" ]] || die 'Missing machine folder or existing VM directory'
echo "Creating $name in $base using $iso"
VBoxManage createvm --name "$name" --ostype RedHat10_64 --basefolder "$base" --register
trap 'echo "FAIL: provisioning incomplete; inspect $name before retrying" >&2' ERR
VBoxManage modifyvm "$name" --cpus 8 --memory 8192 --firmware efi --nic1 nat --clipboard-mode disabled --drag-and-drop disabled --usb-ohci off --usb-ehci off --usb-xhci off --boot1 dvd --boot2 disk --boot3 none --boot4 none
VBoxManage createmedium disk --filename "$base/$name/build.vdi" --size 102400 --format VDI --variant Standard
VBoxManage storagectl "$name" --name SATA --add sata --controller IntelAhci --portcount 2
VBoxManage storageattach "$name" --storagectl SATA --port 0 --device 0 --type hdd --medium "$base/$name/build.vdi"
VBoxManage storageattach "$name" --storagectl SATA --port 1 --device 0 --type dvddrive --medium "$iso"
echo 'PASS: build VM provisioned; guest installation pending'
