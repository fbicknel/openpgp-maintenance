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
confirm ERASE <<< ERASE
reject confirm ERASE <<< erase
reject confirm ERASE <<< 'ERASE '
reject confirm ERASE <<< YES
reject confirm ERASE < /dev/null
reject confirm MATCH <<< match
reject confirm MATCH <<< 'MATCH '
python3 - "$tmp/functions" <<'PY'
import os, pty, sys, signal
signal.alarm(10)
pid, fd = pty.fork()
if not pid:
    os.execlp("bash", "bash", "-c", 'source "$1"; shift; for word do confirm "$word"; done; echo FINISHED',
              "test", sys.argv[1], "MATCH", "SAVE 1", "DEVICE", "PASS", "RECORDED", "ERASE")
def expect(value):
    data = b""
    while value not in data:
        data += os.read(fd, 1)
for word in (b"MATCH", b"SAVE 1", b"DEVICE", b"PASS", b"RECORDED", b"ERASE"):
    expect(b"Type " + word + b" to continue: ")
    os.write(fd, word + b"\\n")
    expect(word + b"\\r\\n")
expect(b"FINISHED")
assert os.waitpid(pid, 0)[1] == 0
os.close(fd)
PY
declare -f prepare | awk '
    /cryptsetup luksFormat/ {format=NR}
    /same new passphrase again/ {notice=NR}
    /cryptsetup open/ {unlock=NR}
    END {exit !(format && format < notice && notice < unlock)}'
work=$tmp
truncate -s 2048 super
printf '\123\357\001\000' | dd of=super bs=1 seek=1080 conv=notrunc status=none
clean_ext4 super
printf '\004' | dd of=super bs=1 seek=1120 conv=notrunc status=none
reject clean_ext4 super
grep -F 'clean_ext4 "$mapped"' "$tmp/functions" | grep -c . | grep -Fx 2
mkdir practice practice/lost+found
for name in rehearsal-1 rehearsal-2-20261213 rehearsal-3-20261214; do
    (
        mkdir "practice/$name"
        cd "practice/$name"
        if [[ $name == rehearsal-3-* ]]; then files+=(public.gpg); fi
        for f in "${files[@]}"; do echo "$practice_fpr" > "$f"; done
        sha256sum "${files[@]}" > SHA256SUMS
    )
done
practice practice
touch practice/other
reject practice practice
rm practice/other
echo damage >> practice/rehearsal-1/secrets.gpg
reject practice practice
# No write if the physical selection or approval fails.
(
    target() { :; }
    bind_drive() { [[ $1 == read ]] || exit 91; }
    release_drive() { :; }
    cryptsetup() { touch unsafe; }
    mnt=practice
    reject prepare init 1
    [[ ! -e unsafe ]]
)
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
mnt=disk
read_generation
[[ $digest == "$expected" ]]
echo tamper >> disk/production-1/.hidden
reference disk/production-1
[[ $digest != "$expected" ]]
reject practice disk
mkdir mock mock/lost+found mock/.pending
reject empty_target mock
mkdir legacy legacy/data
(
    cd legacy/data
    for f in public-key.asc secret-key.ac secret-subkeys.asc abc.rev; do echo "$f" > "$f"; done
    sha256sum ./* > SHA256SUMS
)
plan "$tmp/legacy"
[[ $(cat legacy/key) == ./secret-key.ac ]]
cp legacy/data/SHA256SUMS sums
head -3 sums > legacy/data/SHA256SUMS
reject plan "$tmp/legacy"
cat sums sums > legacy/data/SHA256SUMS
reject plan "$tmp/legacy"
sed 's|./public-key.asc|../public-key.asc|' sums > legacy/data/SHA256SUMS
reject plan "$tmp/legacy"
cp sums legacy/data/SHA256SUMS
touch legacy/data/secret-key.asc
reject plan "$tmp/legacy"
rm legacy/data/secret-key.asc
echo bad >> legacy/data/public-key.asc
reject plan "$tmp/legacy"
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
mkdir set set/data actual actual/data
gpg --armor --export-secret-keys > actual/data/secret-key.asc
gpg --armor --export-secret-subkeys > actual/data/secret-subkeys.asc
gpg --armor --export > actual/data/public-key.asc
cp "$GNUPGHOME/openpgp-revocs.d/$fp.rev" actual/data/
(cd actual/data && sha256sum * > SHA256SUMS)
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
cd "$tmp"
work=$(mktemp -d "$tmp/w.XXXXXX")
plan "$tmp/actual"
prove "$tmp/actual" create
gpgconf --kill all
gpgconf --homedir "$work/revtest" --kill all
cd "$tmp"
sha256sum actual/challenge.* > saved
for n in 1 2; do
    work=$(mktemp -d "$tmp/w.XXXXXX")
    duplicate "$tmp/actual" "$work/set"
    prove "$work/set"
    gpgconf --kill all
    gpgconf --homedir "$work/revtest" --kill all
    cd "$tmp"
    sha256sum -c saved
done
echo bad > actual/challenge.sha256
work=$(mktemp -d "$tmp/w.XXXXXX")
reject prove "$tmp/actual"
gpgconf --homedir "$work/home" --kill all
echo 'Five-file source and saved migration challenge passed'
