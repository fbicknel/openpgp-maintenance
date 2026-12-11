#!/usr/bin/env bash
# Host-only console convenience. Never type secrets or use on production media.
set -euo pipefail
export LC_ALL=C
die() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
[[ $# == 2 || $# == 3 ]] || die 'Usage: vm-console.sh type|run TEXT [DELAY] | screenshot NEW_PNG'
action=$1
value=$2
delay=${3:-0}
case "$action" in
    type|run)
        [[ -n $value && $value != *[![:print:]]* ]] || die 'Text must be nonempty printable ASCII'
        [[ $delay =~ ^[0-9]+([.][0-9]+)?$ ]] || die 'Delay must be a nonnegative number of seconds'
        ;;
    screenshot)
        [[ $# == 2 && -n $value && $value == *.png ]] || die 'Specify a new PNG pathname'
        ;;
    *) die 'Unknown console operation';;
esac
# Deliberately fixed target: do not accidentally inject into the builder.
vm=OpenPGP-Acceptance
command -v VBoxManage >/dev/null || die 'VBoxManage not found'
info=$(VBoxManage showvminfo "$vm" --machinereadable) || die 'Cannot inspect acceptance VM'
grep -Fxq 'VMState="running"' <<< "$info" || die 'Acceptance VM is not running'
case "$action" in
    type|run)
        printf 'Target: %s; ensure the guest is at an empty shell prompt.\n' "$vm" >&2
        for ((i=0; i<${#value}; i++)); do
            VBoxManage controlvm "$vm" keyboardputstring "${value:i:1}" || die "Injection failed at character $((i+1)); clear guest line before retry"
            if [[ $delay != 0 ]]; then sleep "$delay"; fi
        done
        if [[ $action == run ]]; then
            VBoxManage controlvm "$vm" keyboardputscancode 1c 9c
            echo 'Enter sent; inspect guest output to confirm execution.' >&2
        else
            echo 'Inspect guest input before pressing Enter.' >&2
        fi
        ;;
    screenshot)
        umask 077
        # Reserve the output exclusively to avoid replacing existing captures.
        (set -o noclobber; : > "$value") || die 'Cannot reserve new screenshot path'
        if ! VBoxManage controlvm "$vm" screenshotpng "$value"; then
            rm -f -- "$value"
            die 'Screenshot failed'
        fi
        [[ -s $value ]] || { rm -f -- "$value"; die 'Empty screenshot'; }
        printf 'Captured %s\n' "$value"
        ;;
esac
