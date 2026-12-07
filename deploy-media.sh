#!/usr/bin/env bash
# Connected workstation only. Run as ordinary user with sudo available.
set -euo pipefail
export LC_ALL=C
die() { echo "FAIL: $*" >&2; exit 1; }
[[ $# == 2 ]] || die 'Usage: deploy-media.sh toolkit|1|2 RELEASE_DIRECTORY'
[[ $EUID != 0 ]] || die 'Run as ordinary user'
release=$(realpath -e -- "$2")
version=$(cat "$release/toolkit/VERSION")
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die 'Invalid version'
case "$1" in
 toolkit) uuid=1fc95c0a-ac88-4720-8e6a-c03c0221204f; serial=0347523100001648; label=GPG-TOOLKIT; part=3; src="$release/toolkit";;
 1) uuid=7a194d33-0374-4182-8b91-7ed94302c485; serial=1120511247854140386; label=GPG-VERIFY; part=1; src="$release/verification";;
 2) uuid=9bb5b0f6-5d79-4771-8476-bc7e6dc383fc; serial=2990651495650493218; label=GPG-VERIFY; part=1; src="$release/verification";;
 *) die 'Unknown target';;
esac
[[ -d "$src" && -f "$release/TRUST-RECORD.txt" ]] || die 'Incomplete release'
dev=$(sudo blkid -c /dev/null -t "UUID=$uuid" -o device)
[[ -b "$dev" && "$dev" != *$'\n'* ]] || die 'Missing or ambiguous target'
disk=/dev/$(lsblk -ndo PKNAME "$dev")
[[ $(lsblk -ndo SERIAL "$disk") == "$serial" ]] || die 'Serial mismatch'
[[ $(lsblk -ndo LABEL "$dev") == "$label" ]] || die 'Label mismatch'
[[ $(lsblk -nrdo PARTN "$dev") == "$part" ]] || die 'Partition mismatch'
[[ $(lsblk -ndo TRAN "$disk") == usb ]] || die 'Not USB'
boot_check() {
    [[ $(sudo blockdev --getsz "$disk") == 250626566 ]] || die 'Unexpected boot disk size'
    local actual
    echo 'Verifying ISO partition (approximately 10 GiB)...'
    actual=$(sudo dd if="${disk}1" bs=4M status=progress | sha256sum | cut -d ' ' -f1)
    [[ $actual == 9ac4034bc979ddc014af3fb9222ce5afa2234cfb0f0d1ad45583da58b8403e52 ]] || die 'ISO partition mismatch'
    echo 'Verifying EFI partition...'
    actual=$(sudo sha256sum "${disk}2" | cut -d ' ' -f1)
    [[ $actual == aa66ea549a745bb788144276cf1473aa269a94fb0a404b26f1e712395bbfe00b ]] || die 'EFI partition mismatch'
    echo 'Verifying primary boot structures...'
    actual=$(sudo dd if="$disk" bs=512 count=64 status=none | sha256sum | cut -d ' ' -f1)
    [[ $actual == ca28c0dca1d9c71d2ead7f09e345dc012588b01c0d9ee3a8db482773a20b7420 ]] || die 'Primary GPT mismatch'
    echo 'Verifying secondary GPT...'
    actual=$(sudo dd if="$disk" bs=512 skip=250626503 count=63 status=none | sha256sum | cut -d ' ' -f1)
    [[ $actual == ae441810ba48563264a7a257402e59fde76228ad048293e4a12527d3fb9e3dd4 ]] || die 'Secondary GPT mismatch'
    echo 'Boot-region integrity: PASS'
}
echo "Target: $dev ($label, $serial); release: $version"
read -r -p 'Type yes to deploy: ' answer
[[ $answer == yes ]] || die 'Cancelled'
if [[ $1 == toolkit ]]; then
    echo 'Pre-deployment boot verification:'
    boot_check
    if findmnt -rn -S "${disk}1" >/dev/null; then sudo umount "${disk}1"; fi
fi
if findmnt -rn -S "$dev" >/dev/null; then die 'Target already mounted'; fi
mnt=$(mktemp -d)
cleanup() {
    if mountpoint -q "$mnt"; then sudo umount "$mnt" || { echo 'FAIL: unmount failed' >&2; return 1; }; fi
    rmdir "$mnt"
}
trap cleanup EXIT
sudo mount -t ext4 -o rw,nodev,nosuid,noexec "$dev" "$mnt"
sudo mkdir -m 700 "$mnt/$version"
sudo cp -v -- "$src/"* "$mnt/$version/"
sync
sudo umount "$mnt"
sudo mount -t ext4 -o ro,noload,nodev,nosuid,noexec "$dev" "$mnt"
sudo diff -r "$src" "$mnt/$version"
sudo umount "$mnt"
if [[ $1 == toolkit ]]; then
    echo 'Post-deployment boot verification:'
    boot_check
fi
echo "Deployment $1 $version read-back: PASS"
