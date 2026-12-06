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
# Generate a single self-contained bootstrap with pinned data and embedded verifier.
{
    cat <<'BOOT'
#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
umask 077
die() { echo "FAIL: $*" >&2; exit 1; }
[[ $# == 1 ]] || die 'Usage: bootstrap.sh VERIFICATION_RELEASE_DIRECTORY'
[[ $(findmnt -n -o FSTYPE --target /tmp) == tmpfs ]] || die '/tmp is not tmpfs'
verification=$(realpath -- "$1")
work=$(mktemp -d /tmp/bootstrap.XXXXXXXX)
loop=
cleanup() {
    if mountpoint -q "$work/toolkit"; then umount "$work/toolkit" || return 1; fi
    if [[ -n "$loop" ]]; then losetup -d "$loop" || return 1; fi
    rm -rf -- "$work"
}
trap cleanup EXIT
mkdir "$work/toolkit"
dev=$(blkid -c /dev/null -t UUID=1fc95c0a-ac88-4720-8e6a-c03c0221204f -o device)
[[ -b "$dev" && "$dev" != * MAINTENANCE — CRYPTOGRAPHIC TRUST RECORD\n'
    printf 'Version: %s\nPrimary fingerprint: %s\nSigning fingerprint: %s\n' "$1" "$3" "$4"
    printf 'Manifest SHA256: %s\nKeyring SHA256: %s\n' "$manifest" "$keyhash"
    printf 'Verifier SHA256 (verify-release.sh): %s\n' "$(hash "$out/verification/verify-release.sh")"
    printf 'Verifier SHA256 (verify-payload.sh): %s\n' "$(hash "$out/verification/verify-payload.sh")"
    printf 'Bootstrap SHA256: %s\n' "$(hash "$out/verification/bootstrap.sh")"
    printf 'Boot media hashes: independently record and verify before use.\n'
    printf 'Review and print on trusted workstation; never trust a replacement record from USB.\n'
} > "$out/TRUST-RECORD.txt"
cat "$out/TRUST-RECORD.txt"
\n'* ]] || die 'Ambiguous toolkit device'
loop=$(losetup --find --show --read-only "$dev")
mount -t ext4 -o ro,noload,nodev,nosuid,noexec "$loop" "$work/toolkit"
BOOT
    for f in verify-release.sh verify-payload.sh; do
        printf "cat > \"\\$work/%s\" <<'EMBEDDED_SCRIPT'\\n" "$f"
        cat "$src/$f"
        printf 'EMBEDDED_SCRIPT\n'
    done
    printf 'bash "$work/verify-release.sh" "$work/toolkit/%s" "$verification/keyring.gpg" %s %s %s %s\n' "$1" "$manifest" "$keyhash" "$4" "$1"
} > "$out/verification/bootstrap.sh"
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
