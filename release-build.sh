#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
[[ $# == 3 ]] || { echo 'Usage: bash release-build.sh VERSION NEW_DIRECTORY SIGNING_FINGERPRINT' >&2; exit 1; }
[[ $1 =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && $3 =~ ^[A-Fa-f0-9]{40}$ ]] || exit 1
src=$(cd "$(dirname "$0")" && pwd)
umask 077
mkdir -- "$2"
out=$(realpath -- "$2")
for f in maintain.sh mount-public.sh; do cp -- "$src/$f" "$out/$f"; done
printf '%s\n' "$1" > "$out/VERSION"
cd "$out"
sha256sum VERSION maintain.sh mount-public.sh > SHA256SUMS
gpg --batch --local-user "$3!" --armor --detach-sign --output SHA256SUMS.asc SHA256SUMS
sha256sum SHA256SUMS
