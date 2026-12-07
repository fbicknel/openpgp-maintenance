#!/usr/bin/env bash
# Diagnostic-only bootstrap; never run an unauthenticated release offline.
set -euo pipefail
export LC_ALL=C
die() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
check_routes() {
    local routes=$1 family=$2
    # Only kernel local/broadcast routes on loopback are permitted.
    awk 'NF {
        if ($1 != "local" && $1 != "broadcast") exit 1
        n=0
        for(i=1;i<=NF;i++) {
            if ($i=="dev") { if ($(i+1)!="lo") exit 1; n++ }
            if ($i=="via" || $i=="nexthop") exit 1
        }
        if(n!=1) exit 1
    }' <<< "$routes" || die "$family non-loopback or unexpected routes present"
}
check() {
    local routes iface state swaps source fstype
    for cmd in ip findmnt lsblk awk; do
        command -v "$cmd" >/dev/null || die "Missing command: $cmd"
    done
    routes=$(ip -4 route show table all) || die "Cannot inspect IPv4 routes"
    check_routes "$routes" IPv4
    routes=$(ip -6 route show table all) || die "Cannot inspect IPv6 routes"
    check_routes "$routes" IPv6
    for iface in /sys/class/net/*; do
        [[ -e "$iface" ]] || die "Cannot inspect network interfaces"
        [[ ${iface##*/} == lo ]] && continue
        state=$(cat "$iface/flags") || die "Cannot read interface flags"
        [[ "$state" =~ ^0x[0-9a-fA-F]+$ ]] || die "Invalid interface flags"
        (( (state & 1) == 0 )) || die "Interface administratively up: ${iface##*/}"
    done
    swaps=$(awk 'NR>1 {print $1}' /proc/swaps) || die "Cannot inspect swap"
    while IFS= read -r source; do
        [[ -z "$source" ]] && continue
        [[ "$source" =~ ^/dev/zram[0-9]+$ ]] || die "Non-zram swap: $source"
        [[ -r "/sys/block/${source##*/}/backing_dev" ]] || die "Cannot verify zram backing device"
        [[ $(cat "/sys/block/${source##*/}/backing_dev") == none ]] || die "zram has backing storage"
    done <<< "$swaps"
    fstype=$(findmnt -n -o FSTYPE --target /tmp) || die "Cannot inspect /tmp"
    [[ "$fstype" == tmpfs ]] || die "/tmp is not tmpfs"
    printf '%s\n' 'Diagnostic checks passed. Manual isolation and media verification still required.'
}
case "${1:-}" in
    --check-routes) [[ $# == 1 ]] || die "Unexpected arguments"; check_routes "$(cat)" test ;;
    --check) [[ $# == 1 ]] || die "Unexpected arguments"; check ;;
    --help|-h) printf '%s\n' 'Usage: bash maintain.sh --check | --help' ;;
    *) die "Use --help; no production operations implemented" ;;
esac
