#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
sed '$d' print-record.sh > "$tmp/functions"
source "$tmp/functions"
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
