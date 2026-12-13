# Appended to the reviewed rehearsal functions by bundle-rehearsal.sh.
base=/tmp/gpg-rehearsal
files=(fingerprints.txt dates challenge challenge.sig challenge.gpg secrets.gpg revocation.rev)
all=("${files[@]}" SHA256SUMS)

setup_agent() {
    mkdir -m 700 "$GNUPGHOME"
    printf 'pinentry-program /usr/bin/pinentry-tty\nenable-ssh-support\n' > "$GNUPGHOME/gpg-agent.conf"
}

dates() {
    gpg --no-options --with-colons --list-secret-keys |
        awk -F: '$1=="sec" || $1=="ssb" {print $5,$6,$7}' | sort
}

require_test_identity() {
    local uid
    uid=$(gpg --no-options --with-colons --list-keys | awk -F: '$1=="uid" {print $10}')
    [[ $uid == 'Disposable rehearsal <rehearsal@example.invalid>' ]] || die 'Unexpected identity'
    fingerprints | cmp - fingerprints.txt || die 'Key inventory differs'
    mapfile -t keys < fingerprints.txt
}

pack() {
    echo 'Preparing one complete disposable export in RAM for both drives...'
    require_test_identity
    mkdir -m 700 pending
    cp fingerprints.txt challenge challenge.sig challenge.gpg pending/
    cp "$GNUPGHOME/openpgp-revocs.d/${keys[0]}.rev" pending/revocation.rev
    dates > pending/dates
    gpg --no-options --export-options backup --export-secret-keys "${keys[0]}" > pending/secrets.gpg
    [[ -s pending/secrets.gpg ]] || die 'Empty secret export'
    (cd pending && sha256sum "${files[@]}" > SHA256SUMS)
    mv -T pending ready
    gpgconf --kill all
    echo 'Record this manifest SHA256 independently for both cold restores:'
    sha256sum ready/SHA256SUMS
}

validate_set() {
    local dir=$1 f
    [[ -d $dir && ! -L $dir ]] || die 'Missing or unsafe backup directory'
    (
        cd "$dir"
        shopt -s dotglob nullglob
        local list=(*)
        [[ ${#list[@]} == ${#all[@]} ]] || die 'Unexpected backup inventory'
        for f in "${all[@]}"; do
            [[ -f $f && ! -L $f && -s $f && $(stat -c %s "$f") -le 1048576 ]] ||
                die "Invalid backup component: $f"
        done
        sha256sum "${files[@]}" | cmp - SHA256SUMS || die 'Backup integrity check failed'
    )
}

store_set() {
    local src=$1 root=$2 f
    validate_set "$src"
    [[ ! -e $root/rehearsal-1 && ! -L $root/rehearsal-1 ]] || die 'Backup exists. Refusing overwrite'
    mkdir -m 700 "$root/.rehearsal-pending"
    for f in "${all[@]}"; do
        cp -- "$src/$f" "$root/.rehearsal-pending/$f"
    done
    sync -f "$root"
    validate_set "$root/.rehearsal-pending"
    cmp "$src/SHA256SUMS" "$root/.rehearsal-pending/SHA256SUMS"
    mv -Tn "$root/.rehearsal-pending" "$root/rehearsal-1"
    [[ ! -e $root/.rehearsal-pending ]] || die 'Incomplete publication'
    sync -f "$root"
}

read_set() {
    local src=$1 dst=$2 f
    validate_set "$src"
    mkdir -m 700 "$dst"
    for f in "${all[@]}"; do cp -- "$src/$f" "$dst/$f"; done
    validate_set "$dst"
}

release_drive() {
    if [[ $mounted == yes ]]; then
        echo 'Unmounting backup filesystem...'
        umount "$mnt" || die 'Unmount failed. Leave the drive attached.'
        mounted=no
    fi
    if [[ $opened == yes ]]; then
        echo 'Closing encrypted mapping...'
        cryptsetup close "$mapping" || die "Cannot close $mapping. Leave the drive attached."
        opened=no
    fi
}

cleanup_run() {
    local rc=$?
    trap - EXIT
    trap "" HUP INT TERM
    release_drive
    if [[ -n $mnt ]]; then rmdir "$mnt" || rc=1; fi
    if [[ -n $work && -d $work/revtest ]]; then gpgconf --homedir "$work/revtest" --kill all || rc=1; fi
    if [[ -n ${GNUPGHOME:-} && -d $GNUPGHOME ]]; then gpgconf --kill all || rc=1; fi
    [[ -z $work ]] || rm -rf -- "$work" || rc=1
    if (( rc != 0 )); then echo 'STOP: incomplete operation. Inspect the last step before retrying.' >&2; fi
    if (( rc == 0 )); then echo "PASS: $result"; fi
    exit "$rc"
}

bind_drive() {
    local mode=$1 metadata mapped
    local opts=ro,noload,nodev,nosuid,noexec
    local flags=(--readonly)
    identity
    same_disk
    [[ $(cryptsetup luksUUID "$dev") == "$luks" ]] || die 'LUKS identity changed'
    if [[ $mode == write ]]; then opts=rw,nodev,nosuid,noexec; flags=(); fi
    echo "Unlocking $label for $mode. Enter its LUKS passphrase."
    cryptsetup open "${flags[@]}" --type luks2 "$dev" "$mapping"
    opened=yes
    mapped=$(readlink -e "/dev/mapper/$mapping")
    [[ $mapped =~ ^/dev/dm-[0-9]+$ && -e /sys/class/block/${mapped##*/}/slaves/${dev##*/} &&
       $(cat "/sys/class/block/${dev##*/}/../diskseq") == "$initial" ]] || die 'Mapping mismatch'
    metadata=$(blkid -p -o export "$mapped")
    field TYPE ext4
    field LABEL "$label"
    mount -t ext4 -o "$opts" "$mapped" "$mnt"
    mounted=yes
}

auth_test() {
    local grip
    echo 'A: testing the authentication subkey with a local SSH challenge...'
    grip=$(gpg --no-options --with-colons --with-keygrip --list-secret-keys |
        awk -F: -v wanted="${keys[3]}" '$1=="fpr"{use=($10==wanted)} $1=="grp" && use {print $10}')
    [[ $grip =~ ^[A-F0-9]{40}$ ]] || die 'Missing authentication keygrip'
    gpg --no-options --export-ssh-key "${keys[3]}!" > auth.pub
    printf 'rehearsal %s\n' "$(cat auth.pub)" > allowed
    gpgconf --kill gpg-agent
    printf '%s\n' "$grip" > "$GNUPGHOME/sshcontrol"
    gpg-connect-agent updatestartuptty /bye
    unset SSH_AGENT_PID
    export SSH_AUTH_SOCK
    SSH_AUTH_SOCK=$(gpgconf --list-dirs agent-ssh-socket)
    [[ -S $SSH_AUTH_SOCK ]] || die 'No isolated SSH agent'
    ssh-keygen -Y sign -f auth.pub -n openpgp-rehearsal < fresh > auth.sig
    ssh-keygen -Y verify -f allowed -I rehearsal -n openpgp-rehearsal -s auth.sig < fresh
}

exercise() {
    echo 'Restoring only into the new private RAM keyring...'
    gpg --no-options --import-options restore --import secrets.gpg
    require_test_identity
    dates | cmp - dates || die 'Key dates differ'
    echo 'Checking original signature and fingerprints (C S E A)...'
    cat fingerprints.txt
    gpg --no-options --verify challenge.sig challenge
    echo 'E: decrypting the original ciphertext...'
    gpg --no-options --decrypt challenge.gpg | cmp - challenge
    echo 'S: signing and verifying a new random challenge...'
    cat /proc/sys/kernel/random/uuid > fresh
    gpg --no-options --local-user "${keys[1]}!" --detach-sign fresh
    gpg --no-options --verify fresh.sig fresh
    auth_test
    echo 'C: certifying an additional test UID on the temporary copy...'
    gpg --no-options --quick-add-uid "${keys[0]}" 'Restore test <restore@example.invalid>'
    gpg --no-options --with-colons --list-keys | awk -F: '$1=="uid" && $10=="Restore test <restore@example.invalid>" {ok=1} END {exit !ok}'
    echo 'Checking revocation certificate on a separate public-only RAM copy...'
    mkdir -m 700 "$work/revtest"
    gpg --no-options --export "${keys[0]}" | gpg --no-options --homedir "$work/revtest" --import
    sed -n '/^:-----BEGIN PGP PUBLIC KEY BLOCK-----/,$p' revocation.rev |
        sed '1s/^://' | gpg --no-options --homedir "$work/revtest" --import
    gpg --no-options --homedir "$work/revtest" --with-colons --list-keys "${keys[0]}" |
        awk -F: '$1=="pub" && $2=="r"{ok=1} END{exit !ok}'
    gpgconf --homedir "$work/revtest" --kill all
}

run_drive() {
    local action=$1 answer
    profile "$2"
    echo "Identifying $label and its encrypted partition..."
    identity
    original=$dev
    initial=$sequence
    luks=$(check_luks)
    [[ $luks =~ ^[0-9a-f-]{36}$ ]] || die 'Missing LUKS UUID'
    echo "Drive $2, serial $serial, $dev, LUKS $luks"
    mnt=$(mktemp -d /tmp/backup-mnt.XXXXXXXX)
    mapping=gpg-rehearsal-$$
    if [[ $action == save ]]; then
        [[ -d $base && ! -L $base && $(stat -c %u:%a "$base") == 0:700 ]] || die 'Missing private rehearsal'
        validate_set "$base/ready"
        sha256sum "$base/ready/SHA256SUMS"
        read -r -p "Type SAVE $2 to add the disposable backup: " answer
        [[ $answer == "SAVE $2" ]] || die 'Cancelled'
        bind_drive write
        echo 'Writing an exclusive backup directory and checking every file...'
        store_set "$base/ready" "$mnt"
        release_drive
        echo 'Reopening read-only for independent readback...'
        bind_drive read
        validate_set "$mnt/rehearsal-1"
        cmp "$base/ready/SHA256SUMS" "$mnt/rehearsal-1/SHA256SUMS"
        release_drive
        result="Drive $2 written and checked. Cold restore still required."
    else
        [[ ! -e $base && ! -L $base ]] || die 'Restore requires a fresh boot without the generating workspace'
        bind_drive read
        echo 'Checking backup inventory and copying to private RAM...'
        read_set "$mnt/rehearsal-1" "$work/copy"
        release_drive
        cd "$work/copy"
        sha256sum SHA256SUMS
        read -r -p 'Compare ALL digits to your independent record. Type MATCH to import: ' answer
        [[ $answer == MATCH ]] || die 'Cancelled'
        export GNUPGHOME=$work/home
        setup_agent
        exercise
        result="Drive $2 restored and exercised all four roles in RAM."
    fi
}

main() {
    [[ $EUID == 0 && -t 0 && -t 1 && -x /usr/bin/pinentry-tty ]] || die 'Offline rescue terminal required'
    [[ $(findmnt -n -o FSTYPE --target /run/install/repo) == iso9660 ]] || die 'Expected rescue DVD'
    unset GNUPGHOME GPG_AGENT_INFO SSH_AUTH_SOCK SSH_AGENT_PID
    export GPG_TTY
    GPG_TTY=$(tty)
    for tool in gpg gpgconf gpg-connect-agent ssh-keygen cryptsetup cmp sha256sum; do
        command -v "$tool" >/dev/null || die "Missing $tool"
    done
    check
    if [[ $# == 1 && $1 =~ ^[12]$ ]]; then public "$1"; return; fi
    opened=no mounted=no work= mnt=
    trap cleanup_run EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    trap "exit 129" HUP
    case "$*" in
        new) new_keys; cd "$base"; trap cleanup_run EXIT; pack; result="Disposable export ready in RAM. No backups written." ;;
        'save 1'|'save 2'|'restore 1'|'restore 2') [[ $# == 2 ]] || die 'Expected drive number'; work=$(mktemp -d /tmp/recover.XXXXXXXX); run_drive "$@" ;;
        *) die 'Usage: bash /tmp/r new | save 1|2 | restore 1|2 | 1 | 2' ;;
    esac
}
main "$@"
