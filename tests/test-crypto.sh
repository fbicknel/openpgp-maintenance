#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
repo=$PWD
work=$(mktemp -d)
export GNUPGHOME="$work/gnupg"
mkdir -m 700 "$GNUPGHOME"
trap 'gpgconf --kill all; rm -rf -- "$work"' EXIT
gpg --batch --passphrase '' --quick-generate-key 'Disposable release test' ed25519 cert 1d
primary=$(gpg --with-colons -K | awk -F: '$1=="fpr" {print $10; exit}')
gpg --batch --passphrase '' --quick-add-key "$primary" ed25519 sign 1d
signer=$(gpg --with-colons -K | awk -F: '$1=="fpr" {f=$10} END {print f}')
gpg --export "$primary" > "$work/keyring.gpg"
bash release-build.sh 0.0.1 "$work/good" "$signer"
hash() { sha256sum "$1" | cut -d ' ' -f1; }
manifest=$(hash "$work/good/SHA256SUMS")
keyhash=$(hash "$work/keyring.gpg")
verify() { bash "$repo/verify-payload.sh" "$@"; }
payload=$(verify "$work/good" "$work/keyring.gpg" "$manifest" "$keyhash" "$signer" 0.0.1)
cmp "$payload/maintain.sh" maintain.sh
rm -rf -- "$(dirname "$payload")"
reject() {
    local expected=$1 output
    shift
    if output=$(verify "$@" 2>&1); then
        rm -rf -- "$(dirname "$output")"
        echo 'Unexpected acceptance' >&2; exit 1
    fi
    grep -Fq "$expected" <<< "$output" || { echo "$output" >&2; exit 1; }
}
reset() { rm -rf "$work/bad"; cp -a "$work/good" "$work/bad"; }
bad() { reject "$1" "$work/bad" "$work/keyring.gpg" "$manifest" "$keyhash" "$signer" 0.0.1; }
reset; echo tampered >> "$work/bad/maintain.sh"; bad 'Payload mismatch'
reset; echo tampered >> "$work/bad/SHA256SUMS"; bad 'Manifest digest mismatch'
reset; echo invalid > "$work/bad/SHA256SUMS.asc"; bad 'Signature verification failed'
printf invalid > "$work/other.gpg"
reject 'Keyring digest mismatch' "$work/good" "$work/other.gpg" "$manifest" "$keyhash" "$signer" 0.0.1
reject 'Unexpected signer' "$work/good" "$work/keyring.gpg" "$manifest" "$keyhash" "$primary" 0.0.1
reject 'Version mismatch' "$work/good" "$work/keyring.gpg" "$manifest" "$keyhash" "$signer" 0.0.2
reset; touch "$work/bad/extra"; bad 'Unexpected or missing files'
reset; rm "$work/bad/maintain.sh"; ln -s "$work/good/maintain.sh" "$work/bad/maintain.sh"; bad 'Not a regular file'
reset; rm "$work/bad/VERSION"; bad 'Unexpected or missing files'
reset; echo >> "$work/bad/SHA256SUMS"
gpg --batch --yes --local-user "$signer!" --armor --detach-sign --output "$work/bad/SHA256SUMS.asc" "$work/bad/SHA256SUMS"
reject 'Payload mismatch' "$work/bad" "$work/keyring.gpg" "$(hash "$work/bad/SHA256SUMS")" "$keyhash" "$signer" 0.0.1
bash "$repo/prepare-deployment.sh" 0.0.1 "$work/deploy" "$primary" "$signer"
record="$work/deploy/TRUST-RECORD.txt"
grep -Fq "Signing fingerprint: $signer" "$record"
grep -Fq "Manifest SHA256: $(hash "$work/deploy/toolkit/SHA256SUMS")" "$record"
grep -Fq "Keyring SHA256: $(hash "$work/deploy/verification/keyring.gpg")" "$record"
for f in verify-release.sh verify-payload.sh; do
    grep -Fq "Verifier SHA256 ($f): $(hash "$work/deploy/verification/$f")" "$record"
done
bash -n "$work/deploy/verification/bootstrap.sh"
grep -Fq "Bootstrap SHA256: $(hash "$work/deploy/verification/bootstrap.sh")" "$record"
bash -n "$work/deploy/verification/ceremony.sh"
grep -Fq "Ceremony SHA256: $(hash "$work/deploy/verification/ceremony.sh")" "$record"
if bash "$work/deploy/verification/ceremony.sh" unexpected >"$work/ceremony-error" 2>&1; then
    echo 'Unexpected ceremony argument acceptance' >&2; exit 1
fi
grep -Fq 'Run as root without arguments' "$work/ceremony-error"
route_check() { bash "$repo/maintain.sh" --check-routes; }
printf '%s\n' 'local 127.0.0.0/8 dev lo table local proto kernel scope host src 127.0.0.1' 'broadcast 127.255.255.255 dev lo table local proto kernel scope link src 127.0.0.1' 'local ::1 dev lo table local proto kernel metric 0' | route_check
printf '' | route_check
for route in 'default via 192.0.2.1 dev eth0' 'local 192.0.2.2 dev eth0 table local' 'default dev lo' 'local ::1 dev lo nexthop dev eth0'; do
    if printf '%s\n' "$route" | route_check; then
        echo "Unexpected route acceptance: $route" >&2; exit 1
    fi
done
echo 'Route policy regression tests passed'
echo 'Deployment preparation test passed'
echo 'Cryptographic integration tests passed (1 acceptance, 10 rejections)'
