#!/usr/bin/env bash
# Embedded into the independently authenticated ceremony bootstrap.
set -euo pipefail
export LC_ALL=C
umask 077
die() { echo "FAIL: $*" >&2; exit 1; }
[[ $# == 0 && $EUID == 0 ]] || die 'Run as root without arguments'
[[ $(findmnt -n -o FSTYPE --target /tmp) == tmpfs ]] || die '/tmp must be tmpfs'
work=$(mktemp -d /tmp/ceremony.XXXXXXXX)
loops=()
mounts=()
payload=
cleanup() {
    local rc=$? i failed=0
    trap - EXIT
    if [[ -n ${GNUPGHOME:-} && $GNUPGHOME == "$work/gnupg" ]]; then
        gpgconf --kill all || failed=1
    fi
    for ((i=${#mounts[@]}-1;i>=0;i--)); do
        umount "${mounts[i]}" || failed=1
    done
    if ((failed == 0)); then
        for i in "${loops[@]}"; do losetup -d "$i" || failed=1; done
    fi
    if ((failed == 0)); then
        [[ -z "$payload" ]] || rm -rf -- "$(dirname "$payload")"
        rm -rf -- "$work"
    else
        echo "FAIL: cleanup incomplete; power off before removing media" >&2
        rc=1
    fi
    exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
