#!/usr/bin/env bash
set -eo pipefail
cd "$(dirname "$0")/.."
bash -n boot/acceptance-check.sh
# Source only the functions; mock read-only queries, never inspect or mutate host disks.
source boot/acceptance-check.sh
set -e
reject() { if "$@"; then echo "Unexpected acceptance: $*" >&2; exit 1; fi; }
backdev=0:27
upper_type=tmpfs
tmp_mode='1777 0:0'
tmp_opts=rw,nosuid,nodev
rows=$'loop 1\nrom 0'
routes='local 127.0.0.1 dev lo table local'
links='1: lo: <LOOPBACK,UP>'
swaps=''
findmnt() {
    case "$*" in
        '-n -o FSTYPE -M /') echo overlay;;
        '-n -o OPTIONS -M /') echo rw,lowerdir=/run/rootfsbase,upperdir=/run/overlayfs,workdir=/run/ovlwork;;
        '-n -o FSTYPE -M /run/rootfsbase') echo squashfs;;
        '-n -o OPTIONS -M /run/rootfsbase') echo ro;;
        '-n -o SOURCE -M /run/rootfsbase') echo /dev/loop0;;
        '-rn -t tmpfs,ramfs -o MAJ:MIN') printf '0:25\n0:27\n';;
        '-n -o FSTYPE -T /run/overlayfs') echo "$upper_type";;
        '-n -o FSTYPE -T /run/ovlwork') echo tmpfs;;
        '-n -o FSTYPE -M /tmp') echo tmpfs;;
        '-n -o OPTIONS -M /tmp') echo "$tmp_opts";;
        *) return 1;;
    esac
}
losetup() { echo "$backdev"; }
lsblk() {
    case "$*" in
        '-dn -o RO /dev/loop0') echo 1;;
        '-rn -o TYPE,RO') echo "$rows";;
        *) return 1;;
    esac
}
stat() { echo "$tmp_mode"; }
ip() { if [[ $1 == -o ]]; then echo "$links"; else echo "$routes"; fi; }
swapon() { printf '%s' "$swaps"; }
root_overlay
overlay_backing
backdev=8:1; reject overlay_backing; backdev=0:27
upper_type=ext4; reject overlay_backing; upper_type=tmpfs
tmp_check
tmp_mode='755 0:0'; reject tmp_check; tmp_mode='1777 0:0'
tmp_opts=rw,nodev; reject tmp_check; tmp_opts=rw,nosuid,nodev
storage_check
rows=$'loop 1\nrom 0\ndisk 0'; reject storage_check
rows='loop 0'; reject storage_check
interfaces_check
links=$'1: lo: <LOOPBACK,UP>\n2: eth0: <DOWN>'; reject interfaces_check
routes_check -4
routes='default dev lo'; reject routes_check -4
routes='local ::1 dev lo nexthop dev eth0'; reject routes_check -6
routes='local ::1 dev lo'; routes_check -6
swap_check
swaps='/dev/sda2'; reject swap_check
echo 'Acceptance checker fixtures passed'
