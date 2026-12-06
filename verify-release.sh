#!/usr/bin/env bash
# This verifier must itself be independently authenticated before execution.
set -euo pipefail
export LC_ALL=C
umask 077
die() { echo "FAIL: $*" >&2; exit 1; }
[[ $# == 6 ]] || die 'Usage: verify-release.sh SOURCE KEYRING MANIFEST_SHA KEYRING_SHA SIGNER_FPR VERSION'
[[ $3 =~ ^[a-f0-9]{64}$ && $4 =~ ^[a-f0-9]{64}$ && $5 =~ ^[A-F0-9]{40}$ && $6 =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die 'Invalid trust record'
[[ $(findmnt -n -o FSTYPE --target /tmp) == tmpfs ]] || die '/tmp is not tmpfs'
work=$(mktemp -d /tmp/gpg-release.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
[[ -d $1 && ! -L $1 && -f $2 && ! -L $2 ]] || die 'Invalid source or keyring'
expected=$(printf '%s\n' SHA256SUMS SHA256SUMS.asc VERSION maintain.sh mount-public.sh | sort)
actual=$(find "$1" -mindepth 1 -maxdepth 1 -printf '%f\n' | sort)
[[ $actual == "$expected" ]] || die 'Unexpected or missing files'
mkdir "$work/payload" "$work/gnupg"
chmod 700 "$work/gnupg"
for f in SHA256SUMS SHA256SUMS.asc VERSION maintain.sh mount-public.sh; do
    [[ -f $1/$f && ! -L $1/$f ]] || die "Not a regular file: $f"
    cp -- "$1/$f" "$work/payload/$f"
done
cp -- "$2" "$work/keyring.gpg"
cd "$work/payload"
[[ $(sha256sum SHA256SUMS | cut -d ' ' -f1) == "$3" ]] || die 'Manifest digest mismatch'
[[ $(sha256sum "$work/keyring.gpg" | cut -d ' ' -f1) == "$4" ]] || die 'Keyring digest mismatch'
gpgv --homedir "$work/gnupg" --keyring "$work/keyring.gpg" --status-fd 1 SHA256SUMS.asc SHA256SUMS > "$work/status" || die 'Signature verification failed'
awk -v f="$5" '$1=="[GNUPG:]" && $2=="VALIDSIG" {n++; if ($3==f) good++} END {exit !(n==1 && good==1)}' "$work/status" || die 'Unexpected signer'
# Reconstruct the exact canonical manifest rather than interpret untrusted paths.
sha256sum VERSION maintain.sh mount-public.sh > "$work/expected"
cmp -s SHA256SUMS "$work/expected" || die 'Payload mismatch or noncanonical manifest'
printf '%s\n' "$6" > "$work/version"
cmp -s VERSION "$work/version" || die 'Version mismatch'
bash maintain.sh --check >&2
trap - EXIT
printf '%s\n' "$work/payload"
