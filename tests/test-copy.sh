#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
mode=${1:-copy}
case $mode in
    copy) bash bundle-copy.sh > "$tmp/tool" ;;
    mirror) bash bundle-mirror.sh > "$tmp/tool" ;;
    *) exit 1 ;;
esac
bash -n "$tmp/tool"
if grep -Eq 'quick-set-expire|export-secret|build_candidate|update_one|luksFormat|change-passphrase|caps_hint' "$tmp/tool"; then exit 1; fi
if bash stage-backup-tool.sh 1 "$mode" </dev/null; then exit 1; fi
sed '$d' "$tmp/tool" > "$tmp/lib"
cd "$tmp"
source "$tmp/lib"
mkdir -p A/rehearsal-1 B
gen=rehearsal-2-20261213
rehash() { (cd "$1" && sha256sum "${files[@]}" > SHA256SUMS); }
for f in "${files[@]}"; do echo "$f" > "A/rehearsal-1/$f"; done
printf '%040d\n' 1 2 3 4 > A/rehearsal-1/fingerprints.txt
printf '%016d 1 5\n' 1 2 3 4 > A/rehearsal-1/dates
rehash A/rehearsal-1
read_set A/rehearsal-1 B/rehearsal-1
read_set A/rehearsal-1 "A/$gen"
sed -i '2s/5$/6/' "A/$gen/dates"
echo updated > "A/$gen/secrets.gpg"
rehash "A/$gen"
if [[ $mode == mirror ]]; then
    read_set "A/$gen" "B/$gen"
    latest=rehearsal-3-20261214
    read_set "A/$gen" "A/$latest"
    echo reprotected > "A/$latest/secrets.gpg"
    echo certificate > "A/$latest/public.gpg"
    with_certificate rehash "A/$latest"
fi
cp -r A snapshot
cp -r B baseline
# Simulate only hardware and the crypto exercise (covered with real keys
# in test-update). Run actual prompts, inventory, publication and readback.
identity() {
    dev=/dev/mock
    sequence=42
    echo "$label" >> "$tmp/selections"
}
check_luks() {
    if [[ $label == GPG-BACKUP1 || $fault == clone ]]; then
        echo 11111111-1111-1111-1111-111111111111
    else
        echo 22222222-2222-2222-2222-222222222222
    fi
}
blkid() { echo /dev/sdz1; }
lsblk() {
    case $1 in
        -dnrpo) echo "/dev/sdz $serial"; return ;;
        -nrpo) echo /dev/sdz2; return ;;
    esac
    echo "$serial"
    if [[ $fault == both && $label == GPG-BACKUP2 ]]; then echo "$peer"; fi
}
bind_drive() {
    echo "$label $1" >> "$tmp/opens"
    case $label in
        GPG-BACKUP1) [[ $1 == read ]] || die 'Source write'; mnt=$tmp/A ;;
        GPG-BACKUP2) mnt=$tmp/B ;;
        *) die 'Unexpected drive' ;;
    esac
    if [[ $fault == unlock && $label == GPG-BACKUP1 ]]; then return 2; fi
}
release_drive() { mnt=; }
setup_agent() { :; }
gpgconf() { :; }
exercise() {
    [[ $PWD == "$work/test" ]] || die "Expected isolated test copy"
    echo evidence > fresh
    [[ $fault != crypto ]] || die "Failed source exercise"
}
protected_keys() { :; }
matches=$'MATCH\nMATCH'
if [[ $mode == mirror ]]; then matches+=$'\nMATCH'; fi
answers=$'PASS\n'"$matches"$'\nSAVE 2'
attempt() {
    local fault=$1
    work=$(mktemp -d "$tmp/work.XXXXXX")
    : > opens
    : > selections
    transfer <<< "${2-$answers}"
    cd "$tmp"
}
reject() {
    local rc
    set +e
    (set -e; attempt "$@")
    rc=$?
    set -e
    (( rc != 0 )) || die "Unexpected success: $1"
    if grep -q write opens; then die 'Unexpected write'; fi
    diff -r A snapshot
    diff -r B baseline
}
reject missing NO
reject unlock
reject mismatch $'PASS\nMATCH\nNO'
reject crypto
if grep -q GPG-BACKUP2 selections; then die 'Selected B after A failed'; fi
reject both
reject clone
reject cancel $'PASS\n'"$matches"$'\nNO'
if [[ $mode == mirror ]]; then
    reject mismatch3 $'PASS\nMATCH\nMATCH\nNO'
    echo different >> "B/$gen/dates"
    rehash "B/$gen"
    cp -r "B/$gen/." "baseline/$gen/"
    reject changed_second
    cp -r "A/$gen/." "B/$gen/"
    cp -r "B/$gen/." "baseline/$gen/"
fi
echo altered > B/rehearsal-1/challenge
rehash B/rehearsal-1
cp -r B/rehearsal-1/. baseline/rehearsal-1/
reject different
cp -r A/rehearsal-1/. B/rehearsal-1/
attempt success
diff -r A snapshot
diff -r A B
[[ $(cat opens) == $'GPG-BACKUP1 read\nGPG-BACKUP2 read\nGPG-BACKUP2 write\nGPG-BACKUP2 read' ]]
cp -r B/. baseline/
reject duplicate
mv A disconnected
work=$(mktemp -d "$tmp/cold.XXXXXX")
fault=none
: > opens
recover_pair 2 <<< "$matches"
cd "$tmp"
[[ $(cat opens) == 'GPG-BACKUP2 read' ]]
if [[ $mode == mirror ]]; then
    diff -r "$work/new" "snapshot/$latest"
    cmp "$work/public.gpg" "snapshot/$latest/public.gpg"
else
    diff -r "$work/candidate" "snapshot/$gen"
fi
echo 'Drive 2 transfer, refusal and separate restore checks passed'
