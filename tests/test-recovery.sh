#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
bash bundle-rehearsal.sh > "$tmp/p56"
bash -n "$tmp/p56"
sed '$d' "$tmp/p56" > "$tmp/functions"
source "$tmp/functions"
cd "$tmp"
unset SSH_AUTH_SOCK SSH_AGENT_PID GPG_AGENT_INFO
export GNUPGHOME=$tmp/home
trap 'gpgconf --kill all || :; rm -rf -- "$tmp"' EXIT
mkdir fixture mock one two
for f in "${files[@]}"; do echo "$f" > "fixture/$f"; done
(cd fixture && sha256sum "${files[@]}" > SHA256SUMS)
reject() {
    local rc
    set +e
    ( set -e; "$@" )
    rc=$?
    set -e
    (( rc != 0 )) || die "Accepted $*"
}
mkdir mock/.rehearsal-pending
reject store_set fixture mock
rmdir mock/.rehearsal-pending
store_set fixture mock
reject store_set fixture mock
touch fixture/.extra
reject validate_set fixture
rm fixture/.extra fixture/dates
reject validate_set fixture
ln -s challenge fixture/dates
reject validate_set fixture
echo bad >> mock/rehearsal-1/challenge
reject read_set mock/rehearsal-1 copy
[[ ! -e copy ]]
echo 'Inventory, corruption and overwrite tests passed'
gpg() { command gpg --batch --pinentry-mode loopback --passphrase '' "$@"; }
setup_agent
generate
pack
store_set ready one
store_set ready two
rm -rf home ready fingerprints.txt challenge*
for drive in one two; do
    work=$(mktemp -d "$tmp/run.XXXXXX")
    read_set "$tmp/$drive/rehearsal-1" "$work/copy"
    cd "$work/copy"
    export GNUPGHOME=$work/home
    setup_agent
    exercise
    gpgconf --kill all
    cd "$tmp"
    rm -rf "$work"
done
echo 'Independent restores passed'
