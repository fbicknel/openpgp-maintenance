#!/usr/bin/env bash
# Publish only the authenticated, reviewed toolkit. Never upload ceremony media.
set -euo pipefail
export LC_ALL=C
umask 077
die() { echo "FAIL: $*" >&2; exit 1; }
[[ $# == 7 ]] || die 'Usage: publish-release.sh VERSION TOOLKIT_DIR KEYRING MANIFEST_SHA KEYRING_SHA SIGNER_FPR YES'
[[ $1 =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && $4 =~ ^[a-f0-9]{64}$ && $5 =~ ^[a-f0-9]{64}$ && $6 =~ ^[A-F0-9]{40}$ ]] || die 'Invalid version or trust record'
[[ $7 == YES ]] || die 'Explicit CONFIRM=YES required'
src=$(cd "$(dirname "$0")" && pwd)
tag="v$1"
dirty=$(git -C "$src" status --porcelain) || die 'Cannot inspect checkout'
[[ -z $dirty ]] || die 'Publication requires a clean checkout'
[[ $(git -C "$src" cat-file -t "refs/tags/$tag" 2>/dev/null) == tag ]] || die 'Existing annotated release tag required'
[[ $(git -C "$src" rev-parse "refs/tags/$tag^{commit}") == "$(git -C "$src" rev-parse HEAD)" ]] || die 'Release tag must identify HEAD'
status=$(git -C "$src" -c gpg.format=openpgp -c gpg.program=gpg verify-tag --raw "refs/tags/$tag" 2>&1) || die 'Tag signature verification failed'
awk -v f="$6" '$1=="[GNUPG:]" && $2=="VALIDSIG" {n++; if ($3==f) good++} END {exit !(n==1 && good==1)}' <<< "$status" || die 'Unexpected tag signer'
command -v gh >/dev/null || die 'GitHub CLI (gh) required'
local_tag=$(git -C "$src" rev-parse "refs/tags/$tag")
remote_tag=$(git -C "$src" ls-remote --exit-code https://github.com/fbicknel/openpgp-maintenance.git "refs/tags/$tag") || die 'Signed tag must already be pushed to GitHub'
[[ $remote_tag == "$local_tag"
# Inputs must come from the independently retained trust record.
payload=$(bash "$src/verify-payload.sh" "$2" "$3" "$4" "$5" "$6" "$1")
trap 'rm -rf -- "$(dirname "$payload")"' EXIT
for f in maintain.sh mount-public.sh; do
    git -C "$src" show "refs/tags/$tag:$f" | cmp -s - "$payload/$f" || die "Payload differs from tagged source: $f"
done
# --verify-tag prevents creation of an unsigned tag by GitHub.
# No globbing, no trust record, keyring, bootstrap, media or private files.
gh release create "$tag" --repo fbicknel/openpgp-maintenance --verify-tag \
    --title "OpenPGP maintenance $tag" \
    --notes 'Signed toolkit payload. Authenticate against an independently retained trust record before use. This is not a boot image or authorization for a production ceremony.' \
    "$payload/VERSION" "$payload/maintain.sh" "$payload/mount-public.sh" \
    "$payload/SHA256SUMS" "$payload/SHA256SUMS.asc"
\t'"refs/tags/$tag" ]] || die 'Remote tag differs from verified local tag'
# Inputs must come from the independently retained trust record.
payload=$(bash "$src/verify-payload.sh" "$2" "$3" "$4" "$5" "$6" "$1")
trap 'rm -rf -- "$(dirname "$payload")"' EXIT
for f in maintain.sh mount-public.sh; do
    git -C "$src" show "refs/tags/$tag:$f" | cmp -s - "$payload/$f" || die "Payload differs from tagged source: $f"
done
# --verify-tag prevents creation of an unsigned tag by GitHub.
# No globbing, no trust record, keyring, bootstrap, media or private files.
gh release create "$tag" --repo fbicknel/openpgp-maintenance --verify-tag \
    --title "OpenPGP maintenance $tag" \
    --notes 'Signed toolkit payload. Authenticate against an independently retained trust record before use. This is not a boot image or authorization for a production ceremony.' \
    "$payload/VERSION" "$payload/maintain.sh" "$payload/mount-public.sh" \
    "$payload/SHA256SUMS" "$payload/SHA256SUMS.asc"
