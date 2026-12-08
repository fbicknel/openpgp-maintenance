#!/usr/bin/env bash
# Verify an upstream ISO against a signed checksum document and independently pinned vendor keyring.
set -euo pipefail
export LC_ALL=C
die() { echo "FAIL: $*" >&2; exit 1; }
[[ $# == 4 ]] || die 'Usage: verify-upstream.sh ISO SIGNED_CHECKSUM KEYRING KEYRING_SHA256'
iso=$(realpath -e -- "$1")
signed=$(realpath -e -- "$2")
keyring=$(realpath -e -- "$3")
[[ $4 =~ ^[0-9a-f]{64}$ ]] || die 'Invalid pinned keyring digest'
[[ $(sha256sum < "$keyring" | cut -d ' ' -f1) == "$4" ]] || die 'Vendor keyring digest mismatch'
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir -m 700 "$work/gnupg"
gpgv --homedir "$work/gnupg" --keyring "$keyring" --output "$work/checksums" "$signed"
name=$(basename "$iso")
expected=$(awk -v name="$name" '
$1=="SHA256" && $2=="(" name ")" && $3=="=" {print $4}
$2==name || $2=="*" name {print $1}
' "$work/checksums")
[[ $expected =~ ^[0-9a-fA-F]{64}$ ]] || die 'Missing or ambiguous signed ISO checksum'
echo "Verifying $name..."
actual=$(dd if="$iso" bs=4M status=progress | sha256sum | cut -d ' ' -f1)
[[ $actual == "${expected,,}" ]] || die 'ISO digest mismatch'
echo "PASS: authenticated upstream ISO: $actual"
