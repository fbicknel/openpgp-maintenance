#!/usr/bin/env bash
# Run on trusted workstation, from reviewed checkout.
set -euo pipefail
export LC_ALL=C
umask 077
[[ $# == 4 ]] || { echo 'Usage: prepare-deployment.sh VERSION NEW_DIRECTORY PRIMARY_FPR SIGNER_FPR' >&2; exit 1; }
[[ $1 =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && $3 =~ ^[A-F0-9]{40}$ && $4 =~ ^[A-F0-9]{40}$ ]] || exit 1
src=$(cd "$(dirname "$0")" && pwd)
mkdir -- "$2"
out=$(realpath -- "$2")
mkdir "$out/verification"
bash "$src/release-build.sh" "$1" "$out/toolkit" "$4"
gpg --export "$3" > "$out/verification/keyring.gpg"
[[ -s "$out/verification/keyring.gpg" ]]
for f in verify-release.sh verify-payload.sh; do cp -- "$src/$f" "$out/verification/$f"; done
hash() { sha256sum "$1" | cut -d ' ' -f1; }
manifest=$(hash "$out/toolkit/SHA256SUMS")
keyhash=$(hash "$out/verification/keyring.gpg")
payload=$(bash "$src/verify-payload.sh" "$out/toolkit" "$out/verification/keyring.gpg" "$manifest" "$keyhash" "$4" "$1")
rm -rf -- "$(dirname "$payload")"
{
    printf 'OPENPGP MAINTENANCE — CRYPTOGRAPHIC TRUST RECORD\n'
    printf 'Version: %s\nPrimary fingerprint: %s\nSigning fingerprint: %s\n' "$1" "$3" "$4"
    printf 'Manifest SHA256: %s\nKeyring SHA256: %s\n' "$manifest" "$keyhash"
    printf 'Verifier SHA256 (verify-release.sh): %s\n' "$(hash "$out/verification/verify-release.sh")"
    printf 'Verifier SHA256 (verify-payload.sh): %s\n' "$(hash "$out/verification/verify-payload.sh")"
    printf 'Boot media hashes: independently record and verify before use.\n'
    printf 'Review and print on trusted workstation; never trust a replacement record from USB.\n'
} > "$out/TRUST-RECORD.txt"
cat "$out/TRUST-RECORD.txt"
