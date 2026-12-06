#!/usr/bin/env bash
# Run only from an independently authenticated copy, on the offline host.
set -euo pipefail
export LC_ALL=C
die() { echo "FAIL: $*" >&2; exit 1; }
[[ $# == 2 ]] || die "Usage: bash mount-public.sh UUID command (absolute trusted executable)"
[[ $1 =~ ^[0-9a-fA-F-]{36}$ ]] || die "Invalid UUID"
[[ $2 == /* && -x $2 ]] || die "Expected absolute executable"
[[ $EUID == 0 ]] || die "Root required"
bash "$(dirname "$0")/maintain.sh" --check
devices=$(blkid -c /dev/null -t "UUID=$1" -o device) || die "UUID not found"
[[ -n $devices && $devices != *$'\n'* && -b $devices ]] || die "Ambiguous or invalid device"
[[ $(blkid -p -s TYPE -o value "$devices") == ext4 ]] || die "Expected ext4"
label=$(blkid -p -s LABEL -o value "$devices")
[[ $label == GPG-VERIFY || $label == GPG-TOOLKIT ]] || die "Unexpected label"
mountpoint=$(mktemp -d /tmp/gpg-media.XXXXXXXX)
loop=
mounted=0
cleanup() {
    local rc=$?
    trap - EXIT
    if (( mounted )); then umount "$mountpoint" || exit 1; fi
    if [[ -n $loop ]]; then losetup -d "$loop" || exit 1; fi
    rmdir "$mountpoint" || exit 1
    exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
loop=$(losetup --find --show --read-only "$devices")
mount -t ext4 -o ro,noload,nodev,nosuid,noexec "$loop" "$mountpoint"
mounted=1
"$2" "$mountpoint"
