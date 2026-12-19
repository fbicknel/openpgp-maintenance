#!/usr/bin/env bash
# Run on the trusted workstation. Only add a new standalone file on GPG-VERIFY.
set -euo pipefail
export LC_ALL=C
die() { echo "STOP: $*" >&2; exit 1; }
[[ ( $# == 1 || $# == 2 ) && $EUID != 0 ]] || die 'Usage as ordinary user: bash stage-backup-tool.sh 1|2 [rehearse|recovery|preview|update|copy|passphrase|persist|mirror|production]'
case "$1" in
    1) uuid=7a194d33-0374-4182-8b91-7ed94302c485; serial=1120511247854140386 ;;
    2) uuid=9bb5b0f6-5d79-4771-8476-bc7e6dc383fc; serial=2990651495650493218 ;;
    *) die 'Select drive 1 or 2' ;;
esac
cd "$(dirname "$0")"
case ${2-prepare} in
    production) file=$(mktemp); dest=prod3
        trap 'rm -f -- "$file"' EXIT
        bash bundle-production.sh > "$file" ;;
    prepare) file=prepare-backup.sh; dest=p54 ;;
    rehearse) file=rehearse.sh; dest=p55 ;;
    mirror) [[ $1 == 2 ]] || die "Stage the generation-three copy tool on drive 2 only"
        file=$(mktemp); dest=p67
        trap 'rm -f -- "$file"' EXIT
        bash bundle-mirror.sh > "$file" ;;
    persist) [[ $1 == 1 ]] || die "Stage generation three on drive 1 only"
        file=$(mktemp); dest=p66
        trap 'rm -f -- "$file"' EXIT
        bash bundle-persist.sh > "$file" ;;
    passphrase) [[ $1 == 2 ]] || die "Stage the passphrase rehearsal on drive 2 only"
        file=$(mktemp); dest=p64
        trap 'rm -f -- "$file"' EXIT
        bash bundle-passphrase.sh > "$file" ;;
    copy) [[ $1 == 2 ]] || die "Stage the copy tool on drive 2 only"
        file=$(mktemp); dest=p62
        trap 'rm -f -- "$file"' EXIT
        bash bundle-copy.sh > "$file" ;;
    update) [[ $1 == 1 ]] || die "Generation two is restricted to drive 1"
        file=$(mktemp); dest=p59
        trap 'rm -f -- "$file"' EXIT
        bash bundle-update.sh > "$file" ;;
    preview) file=$(mktemp); dest=p58
        trap 'rm -f -- "$file"' EXIT
        bash bundle-renewal.sh > "$file" ;;
    recovery) file=$(mktemp); dest=p56
        trap 'rm -f -- "$file"' EXIT
        bash bundle-rehearsal.sh > "$file" ;;
    *) die 'Unknown tool' ;;
esac
[[ -f $file && ! -L $file ]] || die 'Expected reviewed script'
bash -n "$file"
digest=$(sha256sum < "$file" | cut -d' ' -f1)
identify() {
    device=$(sudo blkid -c /dev/null -t "UUID=$uuid" -o device) || die 'Drive not found'
    [[ $device =~ ^/dev/(sd[a-z]+)1$ ]] || die 'Unexpected or ambiguous device'
    disk=/dev/${BASH_REMATCH[1]}
    [[ $(lsblk -dnro SERIAL "$disk") == "$serial" && $(lsblk -dnro TRAN "$disk") == usb ]] ||
        die 'Unexpected disk'
    [[ $(sudo blkid -p -s TYPE -o value "$device") == ext4 &&
       $(sudo blkid -p -s LABEL -o value "$device") == GPG-VERIFY ]] || die 'Unexpected filesystem'
    mounts=$(lsblk -nrpo MOUNTPOINTS "$disk")
    [[ -z $mounts ]] || die 'Unmount this drive first'
    nodes=$(lsblk -nrpo NAME "$disk")
    [[ $nodes == "$disk"$'\n'"$device"$'\n'"${disk}2" ]] || die 'Unexpected drive layout or open mapping'
    seq=$(cat "/sys/class/block/${disk##*/}/diskseq")
}
identify
original="$device/$seq"
echo "Add /$dest to public GPG-VERIFY on $device, serial $serial"
read -r -p 'Type yes to add this file: ' answer
[[ $answer == yes ]] || die 'Cancelled'
identify
[[ $device/$seq == "$original" ]] || die 'Device changed'
mnt=$(mktemp -d)
cleanup() {
    if [[ $dest == prod3 || $dest == p56 || $dest == p58 || $dest == p59 || $dest == p62 || $dest == p64 || $dest == p66 || $dest == p67 ]]; then rm -f -- "$file"; fi
    if mountpoint -q "$mnt"; then sudo umount "$mnt" || exit 1; fi
    rmdir "$mnt" || exit 1
}
trap cleanup EXIT
echo "Writing $file to /$dest on the public partition only..."
sudo mount -t ext4 -o rw,nodev,nosuid,noexec "$device" "$mnt"
sudo dd of="$mnt/$dest" conv=excl,fsync status=none < "$file"
sudo umount "$mnt"
identify
[[ $device/$seq == "$original" ]] || die 'Device changed'
echo "Checking the copy on a read-only mount..."
sudo mount -t ext4 -o ro,noload,nodev,nosuid,noexec "$device" "$mnt"
actual=$(sudo sha256sum "$mnt/$dest" | cut -d' ' -f1)
[[ $actual == "$digest" ]] || die 'Readback failed'
sudo umount "$mnt"
echo "PASS: /$dest verified and unmounted. Compare all 64 digits on the offline laptop."
echo "$digest"
