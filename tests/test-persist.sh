#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
bash bundle-persist.sh > "$tmp/p66"
bash -n "$tmp/p66"
if grep -Eiq "caps[ _-]?lock|caps_hint|/sys/class/leds" "$tmp/p66"; then exit 1; fi
if grep -Eq 'luksFormat|--passphrase|--pinentry-mode|quick-set-expire|store_set|publish_one' "$tmp/p66"; then exit 1; fi
if bash stage-backup-tool.sh 2 persist </dev/null; then exit 1; fi
sed '$d' "$tmp/p66" > "$tmp/lib"
cd "$tmp"
source lib
work=$tmp/ram
second=rehearsal-2-20261213
third=rehearsal-3-20261214
mkdir -p ram/old drive/lost+found
for f in "${files[@]}"; do echo "$f" > "ram/old/$f"; done
printf '%040d\n' 1 2 3 4 > ram/old/fingerprints.txt
printf '%016d 1 5\n' 1 2 3 4 > ram/old/dates
(cd ram/old && sha256sum "${files[@]}" > SHA256SUMS)
read_set ram/old ram/source
sed -i '2s/5$/6/' ram/source/dates
(cd ram/source && sha256sum "${files[@]}" > SHA256SUMS)
check_pair ram/old ram/source
read_set ram/old drive/rehearsal-1
read_set ram/source "drive/$second"
read_set ram/source ram/new
echo cert > ram/new/public.gpg
rehash() { (cd ram/new && sha256sum "${files[@]}" public.gpg > SHA256SUMS); }
reject() {
    local rc
    set +e
    (set -e; "$@")
    rc=$?
    set -e
    (( rc != 0 )) || die "Accepted $*"
}
rehash
reject compare_history
echo changed > ram/new/secrets.gpg
rehash
compare_history
for f in dates fingerprints.txt challenge challenge.sig challenge.gpg revocation.rev; do
    echo changed >> "ram/new/$f"
    rehash
    reject publish_new drive
    cp "ram/source/$f" "ram/new/$f"
done
rehash
reject inventory drive restore
ln -s ../ram/new "drive/$third"
reject publish_new drive
rm "drive/$third"
interrupt_copy() {
    cp() { command cp "$@"; return 7; }
    publish_new drive
}
reject interrupt_copy
[[ -s drive/.rehearsal-pending/fingerprints.txt ]]
reject publish_new drive
reject inventory drive restore
mv drive/.rehearsal-pending partial
previous_sets drive save
publish_new drive
readback_new drive
reject publish_new drive
diff -r ram/new "drive/$third"
echo changed >> "drive/$third/public.gpg"
reject readback_new drive
previous_sets drive restore
profile 2
reject open_one write
echo 'Generation three preservation, interruption and refusal checks passed'
