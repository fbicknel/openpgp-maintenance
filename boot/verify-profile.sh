#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
die() { echo "FAIL: $*" >&2; exit 1; }
[[ $# == 2 ]] || die 'Usage: verify-profile.sh PROFILE INPUT_DIRECTORY'
[[ $1 =~ ^[a-zA-Z0-9._-]+$ && $1 != . && $1 != .. ]] || die 'Invalid profile'
root=$(cd -- "$(dirname -- "$0")" && pwd)
inputs=$(realpath -e -- "$2")
field() {
    local value
    value=$(awk -F= -v k="$2" '$1==k {print substr($0,length(k)+2)}' "$1")
    [[ -n "$value" && "$value" != *$'\n'* ]] || die "Missing or duplicate field: $2"
    printf '%s\n' "$value"
}
filename() {
    [[ $1 =~ ^[a-zA-Z0-9._-]+$ && $1 != . && $1 != .. ]] || die 'Invalid filename'
}
profile="$root/profiles/$1.conf"
vendor=$(field "$profile" VENDOR_PROFILE)
filename "$vendor"
trust="$root/profiles/$vendor.conf"
iso=$(field "$profile" ISO)
checksum=$(field "$profile" CHECKSUM)
keyring=$(field "$trust" VENDOR_KEYRING)
for name in "$iso" "$checksum" "$keyring"; do filename "$name"; done
pin=$(field "$trust" VENDOR_KEYRING_SHA256)
expected=$(field "$profile" ISO_SHA256)
[[ $expected =~ ^[0-9a-f]{64}$ ]] || die 'Invalid ISO pin'
result=$(bash "$root/verify-upstream.sh" "$inputs/$iso" "$inputs/$checksum" "$inputs/$keyring" "$pin")
printf '%s\n' "$result"
[[ ${result##*$'\n'} == "PASS: authenticated upstream ISO: $expected" ]] || die 'ISO differs from accepted profile'
echo 'PASS: pinned build profile'
