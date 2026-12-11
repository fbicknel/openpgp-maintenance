#!/usr/bin/env bash
# Connected host convenience only. No VM integrity sealing is performed here.
set -euo pipefail
export LC_ALL=C
die() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
root=$(cd -- "$(dirname -- "$0")" && pwd)
[[ $# == 1 || $# == 2 ]] || die 'Specify build|acceptance and one optional operation'
group=$1
action=${2:-help}
case "$group" in
    build) vm=OpenPGP-Build;;
    acceptance) vm=OpenPGP-Acceptance;;
    *) die 'Unknown VM group';;
esac
case "$group:$action" in
    build:help|acceptance:help)
        printf 'Usage: make %s [startup|poweroff|status|help' "$group"
        if [[ $group == build ]]; then printf '|suspend|resume'; fi
        printf ']\n'
        exit 0;;
    build:startup|build:poweroff|build:status|build:suspend|build:resume|acceptance:startup|acceptance:poweroff|acceptance:status) ;;
    *) die "Unsupported operation for $group: $action";;
esac
command -v VBoxManage >/dev/null || die 'VBoxManage not found'
state() {
    local info
    info=$(VBoxManage showvminfo "$vm" --machinereadable) || return 1
    if [[ $info =~ (^|$'\n')VMState=\"([a-z]+)\"($'\n'|$) ]]; then
        printf '%s\n' "${BASH_REMATCH[2]}"
    else
        return 1
    fi
}
require_state() {
    local observed
    observed=$(state) || die "Cannot determine state of $vm"
    [[ $observed == "$1" ]] || die "$vm is $observed; $action requires $1"
}
wait_state() {
    local desired=$1 observed i
    for ((i=0; i<=120; i++)); do
        observed=$(state) || die "Cannot determine state of $vm"
        if [[ $observed == "$desired" ]]; then
            printf '%s: %s\n' "$vm" "$desired"
            return 0
        fi
        if ((i<120)); then sleep 1; fi
    done
    die "$vm did not reach $desired within 120 seconds (last state: $observed); no forced action taken"
}
case "$action" in
    status)
        observed=$(state) || die "Cannot determine state of $vm"
        printf '%s: %s\n' "$vm" "$observed";;
    poweroff)
        require_state running
        # Request ACPI shutdown instead of injecting a console command or cutting power.
        VBoxManage controlvm "$vm" acpipowerbutton
        wait_state poweroff;;
    suspend)
        require_state running
        VBoxManage controlvm "$vm" savestate
        wait_state saved;;
    resume)
        require_state saved
        VBoxManage startvm "$vm" --type headless
        wait_state running;;
    startup)
        require_state poweroff
        if [[ $group == acceptance ]]; then
            iso=${ISO:-}
            digest=${ISO_SHA256:-}
            if [[ -z $iso && -z $digest ]]; then
                read -r digest filename extra < "$root/acceptance-image.conf" || die 'Cannot read designated acceptance ISO'
                [[ -z $extra && $filename =~ ^[A-Za-z0-9._-]+\.iso$ && $digest =~ ^[0-9a-f]{64}$ ]] || die 'Invalid designated acceptance ISO record'
                iso="$HOME/Downloads/gpg-ceremony/$filename"
            elif [[ -z $iso || -z $digest ]]; then
                die 'Specify both ISO and ISO_SHA256, or neither'
            fi
            bash "$root/start-acceptance-vm.sh" "$iso" "$digest"
        else
            VBoxManage startvm "$vm" --type headless
        fi
        wait_state running;;
esac
