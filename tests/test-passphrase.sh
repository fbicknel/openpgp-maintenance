#!/usr/bin/env bash
set -euo pipefail
if [[ ${1:-} != --bounded ]]; then exec timeout -k 5 90 bash "$0" --bounded; fi
cd "$(dirname "$0")/.."
gpg --version | sed -n "1,2p"
if command -v dpkg-query >/dev/null; then dpkg-query -W libgcrypt20 || :; fi
tmp=$(mktemp -d)
bash bundle-passphrase.sh > "$tmp/p64"
bash -n "$tmp/p64"
grep -Fq 'flags=(--readonly)' "$tmp/p64"
grep -Fq 'opts=ro,noload,nodev,nosuid,noexec' "$tmp/p64"
if grep -Eq 'rw,|bind_drive write|luksFormat|--passphrase|--pinentry-mode loopback|store_set|publish_one' "$tmp/p64"; then exit 1; fi
if bash stage-backup-tool.sh 1 passphrase </dev/null; then exit 1; fi
sed '$d' "$tmp/p64" > "$tmp/lib"
bash bundle-persist.sh | sed '$d' > "$tmp/persist"
bash bundle-rehearsal.sh | sed '$d' > "$tmp/gen"
cd "$tmp"
unset SSH_AUTH_SOCK SSH_AGENT_PID GPG_AGENT_INFO
export GNUPGHOME=$tmp/original
work=$tmp
trap 'for dir in original change home revtest; do if [[ -d $tmp/$dir ]]; then gpgconf --homedir "$tmp/$dir" --kill all || :; fi; done; rm -rf -- "$tmp"' EXIT
source "$tmp/lib"
(
    gpg-connect-agent() { cat metadata; }
    printf 'S KEYINFO %040d D - - - P - - -\n' 1 2 3 4 > good
    cp good metadata
    protected_keys
    for edit in '1d' '2s/ P / C /' '2s/ D / T /' '2s/2 /1 /'; do
        sed "$edit" good > metadata
        if (protected_keys); then exit 1; fi
    done
)
echo 'Read-only bundle and unprotected key refusals passed'
# Synthetic Pinentry only for generated, throwaway CI material. No operator
# credentials, logs, or interaction with the workstation's real agent.
cat > pin <<'PIN'
#!/bin/bash
echo OK
repeat=no
while IFS= read -r cmd; do
    case $cmd in
        SETREPEAT*) repeat=yes ;;
        GETPIN*)
            if [[ $repeat == yes ]]; then echo "S PIN_REPEATED"; fi
            if [[ $repeat == yes || -e $0.changed ]]; then
                echo 'D synthetic-new-phrase-84'
            else
                echo 'D synthetic-old-phrase-73'
            fi ;;
        BYE*) echo OK; exit ;;
    esac
    echo OK
done
PIN
chmod 700 pin
(
    source "$tmp/gen"
    gpg() { command gpg --batch --pinentry-mode loopback --passphrase synthetic-old-phrase-73 "$@"; }
    setup_agent
    echo "s2k-count 65536" >> "$GNUPGHOME/gpg-agent.conf"
    generate
    pack
)
mv ready source
cp -r source baseline
# Exercise both scripts with the same synthetic Pinentry implementation.
cat > "$tmp/fixture" <<'FIXTURE'
setup_agent() {
    mkdir -m 700 "$GNUPGHOME"
    printf 'pinentry-program %s/pin\nenable-ssh-support\ns2k-count 65536\n' "$tmp" > "$GNUPGHOME/gpg-agent.conf"
}
gpg() {
    timeout 25 gpg --quiet "$@" || return $?
    if [[ $2 == --change-passphrase ]]; then touch "$tmp/pin.changed"; fi
}
FIXTURE
source "$tmp/fixture"
rehearse_change
diff -r "$tmp/source" "$tmp/baseline"
# No warm agent. The old test passphrase must fail, and the new must succeed.
decrypt() {
    command gpg --batch --pinentry-mode loopback --passphrase "$1" --decrypt challenge.gpg
}
if decrypt synthetic-old-phrase-73 >/dev/null 2>"$tmp/rejection"; then exit 1; fi
grep -Fq "Bad passphrase" "$tmp/rejection" || { cat "$tmp/rejection" >&2; exit 1; }
gpgconf --kill all
decrypt synthetic-new-phrase-84 | cmp - challenge
echo 'Protected export, fresh restore and incorrect credential checks passed'
# Build the renewed generation with the original fixture credential.
gpgconf --kill all
cd "$tmp"
rm -rf change home revtest pin.changed
mv source old
export GNUPGHOME=$tmp/original
(
    source "$tmp/gen"
    gpg() { command gpg --batch --pinentry-mode loopback --passphrase synthetic-old-phrase-73 "$@"; }
    mapfile -t ids < fingerprints.txt
    gpg --no-options --quick-set-expire "${ids[0]}" 2y "${ids[1]}"
    pack
)
mv ready source
mkdir drive
source "$tmp/persist"
source "$tmp/fixture"
second=rehearsal-2-20261213
third=rehearsal-3-20261214
check_pair old source
read_set old drive/rehearsal-1
read_set source "drive/$second"
prepare_new
verify_new
publish_new "$tmp/drive"
readback_new "$tmp/drive"
# Discard every producer keyring before exercising the persisted export.
cd "$tmp"
rm -rf original old source change home revtest new test public.gpg
inventory drive restore
read_set drive/rehearsal-1 old
read_set "drive/$found2" source
with_certificate read_set "drive/$found3" new
check_pair old source
verify_new
if decrypt synthetic-old-phrase-73 >/dev/null 2>"$tmp/rejection"; then exit 1; fi
grep -Fq "Bad passphrase" "$tmp/rejection" || { cat "$tmp/rejection" >&2; exit 1; }
gpgconf --kill all
decrypt synthetic-new-phrase-84 | cmp - challenge
echo 'Persisted passphrase change recovered in isolation'
