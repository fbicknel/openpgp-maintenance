#!/usr/bin/env bash
# Standalone diagnostic for the stock rescue session. No encrypted media writes.
set -euo pipefail
export LC_ALL=C
umask 077
die() { printf 'STOP: %s\n' "$*" >&2; exit 1; }

check_release() {
    local directory=$1/0.1.4 f
    [[ -d $directory && ! -L $directory ]] || die 'Missing or unsafe release directory'
    (
        cd "$directory"
        shopt -s nullglob dotglob
        local files=(*)
        [[ ${#files[@]} == 5 ]] || die 'Expected exactly five verification files'
        for f in bootstrap.sh ceremony.sh keyring.gpg verify-payload.sh verify-release.sh; do
            [[ -f $f && ! -L $f ]] || die "Missing or unsafe $f"
        done
        sha256sum -c - <<'HASHES'
faef974c93ea818099bd0d23a0f793db89e1d330037d92afd4b347ca50ada0bc  bootstrap.sh
57359d78649b0ba786066e03bd5ea02867b2e9091ad5c595f71b516a1c0843e4  ceremony.sh
4faca731ce9b5cf9dd29812008619eba860241c40a684fe7fecff66baeaf3800  keyring.gpg
081307fde96b333a4b8ec393c06fc402c7eb06f36a2700c3e27bc5e193c483e7  verify-payload.sh
93703b6e020a4f616959294b359e8ac007eb65134fd6aafd34c8ec0b6cd1bc50  verify-release.sh
HASHES
    )
}

cleanup_media() {
    if [[ $mounted == yes ]]; then
        umount "$mnt" || die 'Unmount failed. Leave media attached.'
        mounted=no
    fi
    if [[ -n $loop ]]; then
        losetup -d "$loop" || die 'Loop cleanup failed. Leave media attached.'
        loop=
    fi
    rmdir "$mnt" || die 'Check mount directory'
}

public() {
    local uuid serial dev disk mounts
    case $1 in
        1) uuid=7a194d33-0374-4182-8b91-7ed94302c485; serial=1120511247854140386 ;;
        2) uuid=9bb5b0f6-5d79-4771-8476-bc7e6dc383fc; serial=2990651495650493218 ;;
        *) die 'Invalid drive' ;;
    esac
    echo "Identifying GPG-VERIFY on drive $1..."
    dev=$(blkid -c /dev/null -t "UUID=$uuid" -o device) || die 'Public partition not found'
    [[ $dev =~ ^/dev/(sd[a-z]+)1$ ]] || die 'Wrong or ambiguous device'
    disk=/dev/${BASH_REMATCH[1]}
    [[ $(lsblk -dnro SERIAL "$disk") == "$serial" && $(lsblk -dnro TRAN "$disk") == usb &&
       $(blkid -p -s LABEL -o value "$dev") == GPG-VERIFY &&
       $(blkid -p -s TYPE -o value "$dev") == ext4 ]] || die 'Unexpected public media'
    mounts=$(lsblk -nrpo MOUNTPOINTS "$disk")
    [[ -z $mounts ]] || die 'Unmount this drive first'
    echo "Mounting $dev read-only and comparing 0.1.4 with the retained digests..."
    mounted=no
    loop=
    mnt=$(mktemp -d /tmp/check.XXXXXXXX)
    trap cleanup_media EXIT
    loop=$(losetup --find --show --read-only "$dev")
    mount -t ext4 -o ro,noload,nodev,nosuid,noexec "$loop" "$mnt"
    mounted=yes
    check_release "$mnt"
    echo 'Unmounting and releasing the loop...'
    cleanup_media
    trap - EXIT
    echo "PASS: drive $1 public release 0.1.4 matches. Unmounted."
}

fingerprints() {
    gpg --no-options --with-colons --with-subkey-fingerprint --list-secret-keys |
        awk -F: '
        BEGIN { curve["c"]=curve["s"]=curve["a"]="ed25519"; curve["e"]="cv25519" }
        $1=="sec" || $1=="ssb" {
            n++
            own=$12
            gsub(/[A-Z]/,"",own)
            if (pending || !(own in curve) || $1!=(own=="c"?"sec":"ssb") ||
                $17!=curve[own] || $15!="+" || $7+0<=$6+0) {
                print "Unexpected key metadata:",$1,$12,$17,$15 > "/dev/stderr"
                bad=1
            }
            pending=1
        }
        $1=="fpr" && pending {
            if ($10 !~ /^[A-F0-9]+$/ || length($10)!=40 || seen[$10]++ || own in fp) bad=1
            fp[own]=$10
            pending=0
        }
        END {
            if (pending || bad || n!=4 || length(fp)!=4) exit 1
            print fp["c"]; print fp["s"]; print fp["e"]; print fp["a"]
        }'
}

generate() {
    local primary
    echo '[1/5] Creating a disposable certification key. Use a NEW rehearsal-only passphrase.'
    gpg --no-options --yes --quick-generate-key 'Disposable rehearsal <rehearsal@example.invalid>' ed25519 cert 5y
    primary=$(gpg --no-options --with-colons --list-keys | awk -F: '$1=="fpr"{print $10}')
    [[ $primary =~ ^[A-F0-9]{40}$ ]] || die 'Unexpected primary fingerprint'
    echo '[2/5] Adding signing, encryption and authentication subkeys...'
    gpg --no-options --quick-add-key "$primary" ed25519 sign 1y
    gpg --no-options --quick-add-key "$primary" cv25519 encr 1y
    gpg --no-options --quick-add-key "$primary" ed25519 auth 1y
    echo '[3/5] Checking secret key roles, curves and fingerprints...'
    fingerprints > fingerprints.txt
    mapfile -t keys < fingerprints.txt
    [[ ${keys[0]} == "$primary" ]] || die 'Primary identity changed'
    echo '[4/5] Signing and verifying a fresh test challenge...'
    printf 'Disposable recovery challenge %s\n' "$(cat /proc/sys/kernel/random/uuid)" > challenge
    gpg --no-options --local-user "${keys[1]}!" --detach-sign challenge
    gpg --no-options --verify challenge.sig challenge
    echo '[5/5] Encrypting, decrypting and comparing the test message...'
    gpg --no-options --trust-model always --recipient "${keys[2]}!" --output challenge.gpg --encrypt challenge
    gpg --no-options --decrypt challenge.gpg | cmp - challenge
    gpgconf --kill all
    echo 'Fingerprints in order C, S, E, A'
    cat fingerprints.txt
    echo 'PASS: disposable identity and test evidence in RAM only. No backups written.'
}

new_keys() {
    [[ -t 0 && -t 1 && -x /usr/bin/pinentry-tty ]] || die 'Interactive pinentry-tty required'
    export GPG_TTY
    GPG_TTY=$(tty)
    mkdir -m 700 /tmp/gpg-rehearsal || die 'Workspace exists or cannot be created. Do not overwrite.'
    cd /tmp/gpg-rehearsal
    export GNUPGHOME=$PWD/home
    mkdir -m 700 "$GNUPGHOME"
    printf 'pinentry-program /usr/bin/pinentry-tty\n' > "$GNUPGHOME/gpg-agent.conf"
    trap 'echo "STOP: inspect partial RAM rehearsal before retrying" >&2; gpgconf --kill all' EXIT
    generate
    trap - EXIT
}

[[ $# == 1 && $EUID == 0 ]] || die 'Usage in rescue shell: bash /tmp/r 1|2|new'
[[ $(findmnt -n -o FSTYPE --target /tmp) == tmpfs &&
   $(findmnt -n -o FSTYPE --target /run/install/repo) == iso9660 ]] || die 'Expected RAM workspace and rescue DVD'
case $1 in
    1|2) public "$1" ;;
    new) new_keys ;;
    *) die 'Select 1, 2 or new' ;;
esac
