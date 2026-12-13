#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
bash bundle-update.sh > "$tmp/p59"
bash -n "$tmp/p59"
sed '$d' "$tmp/p59" > "$tmp/lib"
bash bundle-rehearsal.sh | sed '$d' > "$tmp/gen"
if bash stage-backup-tool.sh 2 update </dev/null; then exit 1; fi
cd "$tmp"
unset SSH_AUTH_SOCK SSH_AGENT_PID GPG_AGENT_INFO
export GNUPGHOME=$tmp/original
trap 'gpgconf --kill all || :; rm -rf -- "$tmp"' EXIT
source "$tmp/lib"
reject() {
    local rc
    set +e
    ( set -e; "$@" )
    rc=$?
    set -e
    (( rc != 0 )) || die "Unexpected success: $*"
}
hash_set() { (cd "$1" && sha256sum "${files[@]}" > SHA256SUMS); }
work=$tmp/fixture
mkdir -p "$work/old" media/lost+found
for f in "${files[@]}"; do echo "$f" > "$work/old/$f"; done
printf '%040d\n' 1 2 3 4 > "$work/old/fingerprints.txt"
printf '%016d 1 5\n' 1 2 3 4 > "$work/old/dates"
hash_set "$work/old"
read_set "$work/old" media/rehearsal-1
read_set "$work/old" "$work/candidate"
reject check_pair "$work/old" "$work/candidate"
sed -i '2s/5$/6/' "$work/candidate/dates"
hash_set "$work/candidate"
check_pair "$work/old" "$work/candidate"
stamp=20261213
final=media/rehearsal-2-$stamp
# A wrong unlock must stop before mounting.
bad_unlock() {
    profile 1
    dev=/dev/test
    luks=test
    mapping=test
    identity() { :; }
    same_disk() { :; }
    cryptsetup() {
        if [[ $1 == luksUUID ]]; then echo test; else return 2; fi
    }
    mount() { touch attempted; }
    bind_drive write
}
reject bad_unlock
[[ ! -e attempted ]]
# Fail after the first component. Preserve the partial directory and refuse retry.
interrupted() {
    cp() { command cp "$@"; return 9; }
    publish_one media "$stamp"
}
reject interrupted
[[ -s media/.rehearsal-pending/fingerprints.txt && ! -e $final ]]
reject publish_one media "$stamp"
reject layout media complete
same_set "$work/old" media/rehearsal-1
mv media/.rehearsal-pending partial
ln -s ../partial media/.rehearsal-pending
reject publish_one media "$stamp"
rm media/.rehearsal-pending
echo changed >> media/rehearsal-1/challenge
hash_set media/rehearsal-1
reject publish_one media "$stamp"
[[ ! -e $final ]]
mv media/rehearsal-1 changed
read_set "$work/old" media/rehearsal-1
publish_one media "$stamp"
readback media "$stamp"
reject publish_one media "$stamp"
reject publish_one media 20261214
mkdir media/rehearsal-2-20261214
reject layout media complete
rmdir media/rehearsal-2-20261214
echo bad >> "$final/challenge.gpg"
reject readback media "$stamp"
hash_set "$final"
reject check_pair "$work/old" "$final"
same_set "$work/old" media/rehearsal-1
echo 'Interruption, refusal, preservation and readback checks passed'
gpg() { command gpg --batch --pinentry-mode loopback --passphrase '' "$@"; }
(
    source "$tmp/gen"
    setup_agent
    generate
    pack
)
rm -rf original
mkdir drive
read_set ready drive/rehearsal-1
work=$tmp/writer
mkdir "$work"
read_set ready "$work/old"
build_candidate "$work/old"
test_candidate
publish_one "$tmp/drive" "$stamp"
readback "$tmp/drive" "$stamp"
cd "$tmp"
rm -rf writer
work=$tmp/cold
mkdir "$work"
layout drive complete
read_set drive/rehearsal-1 "$work/old"
read_set "drive/$generation" "$work/candidate"
same_set ready "$work/old"
test_candidate
echo 'Independent generation-two restore passed'
