#!/usr/bin/env bash
# Host only: attach a verified experimental ISO to the existing isolated VM.
set -euo pipefail
export LC_ALL=C
die() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
[[ $# == 2 && $2 =~ ^[0-9a-f]{64}$ ]] || die 'Usage: start-acceptance-vm.sh ISO EXPECTED_SHA256'
iso=$(realpath -e -- "$1") || die 'ISO not found'
[[ -f $iso && $iso == *.iso && $iso != *[![:print:]]* && $iso != *'"'* && $iso != *\\* ]] || die 'Expected an ISO with a simple printable pathname'
digest=$(sha256sum < "$iso")
[[ ${digest%% *} == "$2" ]] || die 'ISO SHA256 mismatch'
vm=OpenPGP-Acceptance
info=$(VBoxManage showvminfo "$vm" --machinereadable) || die 'Cannot inspect acceptance VM'
grep -Fxq 'VMState="poweroff"' <<< "$info" || die 'Acceptance VM must be fully powered off (not saved or running)'
for n in {1..8}; do
    grep -Fxq "nic$n=\"none\"" <<< "$info" || die "Network adapter $n is not disabled"
done
grep -Fxq 'storagecontrollername0="SATA"' <<< "$info" || die 'Expected SATA controller'
if grep -Eq '^storagecontrollername[1-9][0-9]*=' <<< "$info"; then
    die 'Unexpected additional storage controller'
fi
# Only the known optical slot may have a medium. No other disks or media.
awk -F= '/^"SATA-[0-9]+-[0-9]+"=/ {
    if ($1 == "\"SATA-0-0\"") {
        seen++
        if ($2 != "\"emptydrive\"" && $2 !~ /\.iso"$/) bad=1
    } else if ($2 != "\"none\"" && $2 != "\"emptydrive\"") bad=1
} END {exit !(seen==1 && !bad)}' <<< "$info" || die 'Unexpected SATA attachments'
# Do not change isolation settings; operator still verifies full VM configuration.
VBoxManage storageattach "$vm" --storagectl SATA --port 0 --device 0 --type dvddrive --medium "$iso"
info=$(VBoxManage showvminfo "$vm" --machinereadable) || die 'Cannot verify attached ISO'
grep -Fxq "\"SATA-0-0\"=\"$iso\"" <<< "$info" || die 'Attached ISO does not match requested path'
grep -Fxq 'VMState="poweroff"' <<< "$info" || die 'VM state changed during attachment'
VBoxManage startvm "$vm" --type gui
printf 'Started %s with verified ISO %s\n' "$vm" "$iso"
echo 'Select the media-test GRUB entry; confirm actual media-check PASS.'
echo 'Operator must verify full VM isolation (USB, sharing, clipboard, remote access, etc.).'
