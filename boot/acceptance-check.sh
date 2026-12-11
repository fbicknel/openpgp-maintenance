#!/usr/bin/env bash
# Read-only, isolated VM acceptance. Not a production ceremony authorization.
set -uo pipefail
export LC_ALL=C
has_option() { [[ ,$1, == *,"$2",* ]]; }
ram_path() {
    local type
    type=$(findmnt -n -o FSTYPE -T "$1") || return 1
    [[ $type == tmpfs || $type == ramfs ]]
}
ram_boot() { grep -Eq '(^|[[:space:]])rd\.live\.ram=1([[:space:]]|$)' /proc/cmdline; }
root_overlay() { [[ $(findmnt -n -o FSTYPE -M /) == overlay ]]; }
overlay_backing() {
    local opts lower upper work loop dev mounts opt
    opts=$(findmnt -n -o OPTIONS -M /) || return 1
    lower= upper= work=
    local -a options
    IFS=, read -ra options <<< "$opts"
    for opt in "${options[@]}"; do
        case "$opt" in
            lowerdir=*) lower=${opt#*=};;
            upperdir=*) upper=${opt#*=};;
            workdir=*) work=${opt#*=};;
        esac
    done
    [[ $lower == /* && $upper == /* && $work == /* && $lower != *:* ]] || return 1
    [[ $(findmnt -n -o FSTYPE -M "$lower") == squashfs ]] || return 1
    has_option "$(findmnt -n -o OPTIONS -M "$lower")" ro || return 1
    loop=$(findmnt -n -o SOURCE -M "$lower") || return 1
    [[ $loop =~ ^/dev/loop[0-9]+$ ]] || return 1
    [[ $(lsblk -dn -o RO "$loop") == 1 ]] || return 1
    # losetup's default table output pads BACK-MAJ:MIN (observed on AlmaLinux).
    dev=$(losetup -l -n --raw -O BACK-MAJ:MIN "$loop") || return 1
    # Allow horizontal padding only around exactly one device number.
    [[ $dev =~ ^[[:blank:]]*([0-9]+:[0-9]+)[[:blank:]]*$ ]] || return 1
    dev=${BASH_REMATCH[1]}
    mounts=$(findmnt -rn -t tmpfs,ramfs -o MAJ:MIN) || return 1
    grep -Fxq "$dev" <<< "$mounts" || return 1
    ram_path "$upper" && ram_path "$work"
}
tmp_check() {
    local type opts mode
    type=$(findmnt -n -o FSTYPE -M /tmp) || return 1
    opts=$(findmnt -n -o OPTIONS -M /tmp) || return 1
    mode=$(stat -c '%a %u:%g' /tmp) || return 1
    [[ $type == tmpfs && $mode == '1777 0:0' ]] &&
        has_option "$opts" nosuid && has_option "$opts" nodev
}
swap_check() {
    local swaps
    swaps=$(swapon --show --noheadings) || return 1
    [[ -z $swaps ]]
}
storage_check() {
    local rows
    rows=$(lsblk -rn -o TYPE,RO) || return 1
    [[ -n $rows ]] || return 1
    awk 'NF { n++; if ($1!="loop" && $1!="rom") bad=1; if ($1=="loop" && $2!="1") bad=1 } END {exit !(n && !bad)}' <<< "$rows"
}
interfaces_check() {
    local links
    links=$(ip -o link show) || return 1
    awk 'NF {n++; if ($2!="lo:") bad=1} END {exit !(n==1 && !bad)}' <<< "$links"
}
routes_check() {
    local routes
    routes=$(ip "$1" route show table all) || return 1
    awk 'NF {
        if ($1!="local" && $1!="broadcast") exit 1
        n=0
        for(i=1;i<=NF;i++) {
            if ($i=="dev") { if ($(i+1)!="lo") exit 1; n++ }
            if ($i=="via" || $i=="nexthop") exit 1
        }
        if(n!=1) exit 1
    }' <<< "$routes"
}
utilities_check() {
    local cmd
    for cmd in gpg gpgv gpgconf pinentry-tty cryptsetup mkfs.ext4 cmp ip checkisomd5; do
        command -v "$cmd" >/dev/null || return 1
    done
    rpm -q gnupg2 pinentry-tty cryptsetup e2fsprogs diffutils iproute isomd5sum
}
media_requested() { grep -Eq '(^|[[:space:]])rd\.live\.check(=1)?([[:space:]]|$)' /proc/cmdline; }
dracut_check() {
    local journal
    journal=$(journalctl -b --no-pager -q) || return 1
    [[ -n $journal ]] || return 1
    if grep -Ei 'get_url_handler.*command not found|parse-livenet.*(error|not found)' <<< "$journal"; then return 1; fi
    return 0
}
main() {
    [[ $# == 0 && $EUID == 0 ]] || { echo 'Run acceptance-check as root without arguments' >&2; return 2; }
    local pass=0 fail=0
    local label
    check() {
        label=$1; shift
        if "$@"; then printf 'PASS  %s\n' "$label"; ((pass+=1))
        else printf 'FAIL  %s\n' "$label"; ((fail+=1)); fi
    }
    echo 'OPENPGP LIVE - ISOLATED VM ACCEPTANCE'
    check 'RAM boot argument' ram_boot
    check 'Root overlay' root_overlay
    check 'RAM-backed lower, upper and work layers' overlay_backing
    check 'Dedicated /tmp and permissions' tmp_check
    check 'No active swap' swap_check
    check 'Read-only loops and optical devices only' storage_check
    check 'Loopback interface only' interfaces_check
    check 'IPv4 route policy' routes_check -4
    check 'IPv6 route policy' routes_check -6
    check 'Maintenance utilities and RPM inventory' utilities_check
    check 'Media-test boot requested' media_requested
    check 'No known Dracut error in available journal' dracut_check
    free -h
    printf '\n%d passed, %d failed, %d automated checks\n' "$pass" "$fail" "$((pass+fail))"
    echo 'MANUAL: confirm actual media-check PASS and VM isolation; verify ISO digest independently.'
    echo 'Not production qualification or authorization. Physical media checks are separate.'
    (( fail == 0 ))
}
if [[ ${BASH_SOURCE[0]} == "$0" ]]; then main "$@"; fi
