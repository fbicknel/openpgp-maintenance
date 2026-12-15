#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export MASTER_SERIAL=1111111111111111 BOOT_SERIAL=2222222222222222
export MASTER_UUID=00000000-0000-0000-0000-000000000001 MASTER_FS=00000000-0000-0000-0000-000000000002
export PRACTICE_FPR=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
bash bundle-production.sh > "$tmp/tool"
bash -n "$tmp/tool"
sed '$d' "$tmp/tool" > "$tmp/functions"
source "$tmp/functions"
for fn in check check_routes profile identity same_disk check_luks bind_drive select_drive inventory with_certificate fingerprints setup_agent auth_test cleanup_run; do
    declare -F "$fn"
done
cd "$tmp"
reject() {
    local rc
    set +e
    (set -e; "$@")
    rc=$?
    set -e
    ((rc != 0)) || die "Accepted $1"
}
work=$tmp
mkdir data data/sub disk disk/lost+found
echo sample > 'data/sub/file one'
echo hidden > data/.hidden
ln -s / data/link
reject scan data
rm data/link
mkfifo data/pipe
reject scan data
rm data/pipe
ln data/.hidden data/hard
reject scan data
rm data/hard
reference data
expected=$digest
publish data disk
reject publish data disk
reference disk/production-1
[[ $digest == "$expected" ]]
echo tamper >> disk/production-1/.hidden
reference disk/production-1
[[ $digest != "$expected" ]]
reject practice disk
mkdir mock mock/lost+found mock/.pending
reject empty_target mock
echo 'Layout and integrity refusals passed'
# Real disposable key and two input formats. The shipped tool contains
# no identity override, key generation or passphrase injection option.
gpg() { command gpg --batch --pinentry-mode loopback --passphrase '' "$@"; }
export GNUPGHOME=$tmp/original
setup_agent
trap 'gpgconf --kill all || :; rm -rf -- "$tmp"' EXIT
gpg --quick-generate-key 'Migration fixture <fixture@example.invalid>' ed25519 cert 5y
fp=$(gpg --with-colons --list-keys | awk -F: '$1=="fpr"{print $10; exit}')
gpg --quick-add-key "$fp" ed25519 sign 1y
gpg --quick-add-key "$fp" cv25519 encr 1y
gpg --quick-add-key "$fp" ed25519 auth 1y
fingerprints > ids
mkdir set set/data
gpg --export-secret-keys > set/data/export
cp "$GNUPGHOME/openpgp-revocs.d/$fp.rev" set/data/revoke
echo known | gpg --trust-model always --recipient "$fp" --encrypt > set/data/cipher
echo ./revoke > set/rev
echo ./cipher > set/message
echo ./export > set/key
gpgconf --kill all
cp -R original set/data/home
confirm() { [[ $1 == MATCH ]]; }
work=$(mktemp -d "$tmp/w.XXXXXX")
reject prove "$tmp/set"
gpgconf --homedir "$work/home" --kill all
primary=$fp
signing=$(sed -n 2p ids)
for file in export home/pubring.kbx; do
    cd "$tmp"
    echo "./$file" > set/key
    work=$(mktemp -d "$tmp/w.XXXXXX")
    prove "$tmp/set"
    gpgconf --kill all
    gpgconf --homedir "$work/revtest" --kill all
done
echo 'Both production source formats recovered using disposable keys'
