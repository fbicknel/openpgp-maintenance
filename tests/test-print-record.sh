#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
sed '$d' print-record.sh > "$tmp/functions"
root=$PWD
source "$tmp/functions"
cd "$root"
BOOT_SERIAL=0123456789012345 MASTER_SERIAL=0123456789012346 device_serials > "$tmp/devices"
awk 'NR==2 && $1=="Boot" && $NF=="0123456789012345" {ok++}
     NR==3 && $1=="Original" && $NF=="0123456789012346" {ok++}
     NR==4 && $2==1 && $NF=="1120511247854140386" {ok++}
     NR==5 && $2==2 && $NF=="2990651495650493218" {ok++}
     END {exit !(ok==4)}' "$tmp/devices"
row() {
    printf '%s:::::::::::%s:::::%s\nfpr:::::::::%s:\n' "$1" "$2" "$3" "$4"
}
fixture() {
    row pub cESCA ed25519 "$primary"
    row sub s ed25519 "$signer"
    row sub a ed25519 AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
    row sub e cv25519 EEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEE
}
fixture | roles > "$tmp/expected"
[[ $(cut -c1 "$tmp/expected" | paste -sd '') == CSEA ]]
if fixture | head -6 | roles; then exit 1; fi
if fixture | sed 's/EEEE/AAAA/g' | roles; then exit 1; fi
if fixture | sed 's/BF3D/0000/' | roles; then exit 1; fi
lp() { cat > "$tmp/job"; }
keys() { fixture | roles; }
main keys > "$tmp/preview"
[[ ! -e $tmp/job ]]
main keys --print
cmp "$tmp/preview" "$tmp/job"
rm "$tmp/job"
kit() { echo partial; false; echo incomplete; }
set +e
(set -e; main kit --print)
rc=$?
set -e
[[ $rc != 0 && ! -e $tmp/job ]]
echo 'Fingerprint ordering, refusal and print preview passed'
