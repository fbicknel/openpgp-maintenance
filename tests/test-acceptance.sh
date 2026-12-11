#!/usr/bin/env bash
set -eo pipefail
cd "$(dirname "$0")/.."
bash -n boot/acceptance-check.sh
# Source only the functions; mock read-only queries, never inspect or mutate host disks.
# Prefix mock state to avoid Bash dynamic-scope collisions with checker locals.
source boot/acceptance-check.sh
set -e
reject() { if "$@"; then echo "Unexpected acceptance: $*" >&2; exit 1; fi; }
fixture_backdev=0:27
fixture_upper_type=tmpfs
fixture_tmp_mode='1777 0:0'
fixture_tmp_opts=rw,nosuid,nodev
fixture_rows=$'loop 1\nrom 0'
fixture_routes='local 127.0.0.1 dev lo table local'
fixture_links='1: lo: <LOOPBACK,UP>'
fixture_swaps=''
findmnt() {
    case "$*" in
        '-n -o FSTYPE -M /') echo overlay;;
        '-n -o OPTIONS -M /') echo rw,lowerdir=/run/rootfsbase,upperdir=/run/overlayfs,workdir=/run/ovlwork;;
        '-n -o FSTYPE -M /run/rootfsbase') echo squashfs;;
        '-n -o OPTIONS -M /run/rootfsbase') echo ro;;
        '-n -o SOURCE -M /run/rootfsbase') echo /dev/loop0;;
        '-rn -t tmpfs,ramfs -o MAJ:MIN') printf '0:25\n0:27\n';;
        '-n -o FSTYPE -T /run/overlayfs') echo "$fixture_upper_type";;
        '-n -o FSTYPE -T /run/ovlwork') echo tmpfs;;
        '-n -o FSTYPE -M /tmp') echo tmpfs;;
        '-n -o OPTIONS -M /tmp') echo "$fixture_tmp_opts";;
        *) return 1;;
    esac
}
losetup() {
    [[ $* == '-l -n --raw -O BACK-MAJ:MIN /dev/loop0' ]] || return 1
    printf '%s\n' "$fixture_backdev"
}
lsblk() {
    case "$*" in
        '-dn -o RO /dev/loop0') echo 1;;
        '-rn -o TYPE,RO') echo "$fixture_rows";;
        *) return 1;;
    esac
}
stat() { echo "$fixture_tmp_mode"; }
ip() { if [[ $1 == -o ]]; then echo "$fixture_links"; else echo "$fixture_routes"; fi; }
swapon() { printf '%s' "$fixture_swaps"; }
root_overlay
overlay_backing
fixture_backdev='      0:27 '; overlay_backing
fixture_backdev=
fixture_upper_type=ext4; reject overlay_backing; fixture_upper_type=tmpfs
tmp_check
fixture_tmp_mode='755 0:0'; reject tmp_check; fixture_tmp_mode='1777 0:0'
fixture_tmp_opts=rw,nodev; reject tmp_check; fixture_tmp_opts=rw,nosuid,nodev
storage_check
fixture_rows=$'loop 1\nrom 0\ndisk 0'; reject storage_check
fixture_rows='loop 0'; reject storage_check
interfaces_check
fixture_links=$'1: lo: <LOOPBACK,UP>\n2: eth0: <DOWN>'; reject interfaces_check
routes_check -4
fixture_routes='default dev lo'; reject routes_check -4
fixture_routes='local ::1 dev lo nexthop dev eth0'; reject routes_check -6
fixture_routes='local ::1 dev lo'; routes_check -6
swap_check
fixture_swaps='/dev/sda2'; reject swap_check
echo 'Acceptance checker fixtures passed'
\t0:27\t'; overlay_backing
fixture_backdev=' 8:1 '; reject overlay_backing
fixture_backdev='0: 27'; reject overlay_backing
fixture_backdev='0:27 0:25'; reject overlay_backing
fixture_backdev=
fixture_upper_type=ext4; reject overlay_backing; fixture_upper_type=tmpfs
tmp_check
fixture_tmp_mode='755 0:0'; reject tmp_check; fixture_tmp_mode='1777 0:0'
fixture_tmp_opts=rw,nodev; reject tmp_check; fixture_tmp_opts=rw,nosuid,nodev
storage_check
fixture_rows=$'loop 1\nrom 0\ndisk 0'; reject storage_check
fixture_rows='loop 0'; reject storage_check
interfaces_check
fixture_links=$'1: lo: <LOOPBACK,UP>\n2: eth0: <DOWN>'; reject interfaces_check
routes_check -4
fixture_routes='default dev lo'; reject routes_check -4
fixture_routes='local ::1 dev lo nexthop dev eth0'; reject routes_check -6
fixture_routes='local ::1 dev lo'; routes_check -6
swap_check
fixture_swaps='/dev/sda2'; reject swap_check
echo 'Acceptance checker fixtures passed'
0:27\n0:25'; reject overlay_backing
fixture_backdev=''; reject overlay_backing
fixture_backdev=0:27
fixture_upper_type=ext4; reject overlay_backing; fixture_upper_type=tmpfs
tmp_check
fixture_tmp_mode='755 0:0'; reject tmp_check; fixture_tmp_mode='1777 0:0'
fixture_tmp_opts=rw,nodev; reject tmp_check; fixture_tmp_opts=rw,nosuid,nodev
storage_check
fixture_rows=$'loop 1\nrom 0\ndisk 0'; reject storage_check
fixture_rows='loop 0'; reject storage_check
interfaces_check
fixture_links=$'1: lo: <LOOPBACK,UP>\n2: eth0: <DOWN>'; reject interfaces_check
routes_check -4
fixture_routes='default dev lo'; reject routes_check -4
fixture_routes='local ::1 dev lo nexthop dev eth0'; reject routes_check -6
fixture_routes='local ::1 dev lo'; routes_check -6
swap_check
fixture_swaps='/dev/sda2'; reject swap_check
echo 'Acceptance checker fixtures passed'
