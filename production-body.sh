# This kit has one whole-device master and two partitioned destinations.
banner() { printf '\n\n\033[7m %s \033[0m\n\n' "$*"; }
confirm() {
    local reply
    read -rs -p "Type $1 to continue (hidden): " reply
    echo
    [[ $reply == "$1" ]] || die 'Cancelled'
}

# Accept ordinary data only. Hash names and empty directories too. Never
# execute a source config or feed a supplied checksum file to sha256sum -c.
scan() (
    cd "$1"
    find . -mindepth 1 -print0 | sort -z > "$work/paths"
    count=0 total=0
    while IFS= read -rd '' p; do
        [[ $p =~ ^[[:alnum:]_./@+[:blank:]=-]+$ && $p != *$'\t'* && ! -L $p ]] ||
            die 'Unsupported name or link'
        (( ++count <= 2048 )) || die 'Too many entries'
        if [[ -d $p ]]; then
            printf 'DIR %s\n' "$p"
        else
            [[ -f $p && $(stat -c %h "$p") == 1 ]] || die 'Special or linked file'
            size=$(stat -c %s "$p")
            total=$((total+size))
            (( total <= 67108864 )) || die 'Source exceeds 64 MiB'
            sha256sum -- "$p"
        fi
    done < "$work/paths"
    (( total > 0 )) || die 'Empty tree'
)
duplicate() {
    scan "$1" > "$work/before"
    mkdir -m700 "$2"
    cp -R -P -- "$1/." "$2/"
    chmod 700 "$2"
    scan "$2" | cmp - "$work/before" || die 'Copy differs'
}
reference() {
    scan "$1" > "$work/manifest"
    digest=$(sha256sum < "$work/manifest")
    digest=${digest%% *}
    banner "GENERATION 1 | $digest"
}

# Selection numbers are local to the immutable, sorted snapshot.
catalog() {
    scan "$1" > "$work/catalog"
    candidates=()
    while IFS= read -rd '' p; do
        [[ -f $1/$p ]] || continue
        candidates+=("$p")
        printf '%4d  %s\n' "${#candidates[@]}" "$p"
    done < "$work/paths"
}
choose() {
    local n
    read -rp "$1 file number: " n
    [[ $n =~ ^[1-9][0-9]{0,3}$ && $n -le ${#candidates[@]} ]] || die 'Invalid selection'
    selected=${candidates[n-1]}
}
# Legacy export profile. Compare locally generated checksums, never
# interpret paths supplied by the backup or execute source configuration.
legacy_layout() (
    cd "$1"
    shopt -s nullglob dotglob
    local f got name hash
    local -a revs=(*.rev)
    local -A expected=() seen=()
    [[ ${#revs[@]} == 1 ]] || die 'Expected one revocation file'
    if [[ -f secret-key.asc ]]; then f=secret-key.asc; else f=secret-key.ac; fi
    for name in "$f" public-key.asc secret-subkeys.asc "${revs[0]}" SHA256SUMS; do
        [[ -s $name && -f $name && ! -L $name && $name != -* ]] || die 'Missing export component'
        expected[$name]=1
    done
    for name in *; do
        if [[ $name == lost+found && -d $name && ! -L $name ]]; then
            local contents=(lost+found/*)
            [[ ${#contents[@]} == 0 ]] || die 'Recovery data present'
        else
            [[ ${expected[$name]:-} ]] || die 'Unexpected export component'
        fi
    done
    tr -d '\000' < SHA256SUMS | cmp - SHA256SUMS || die 'Binary checksum list'
    while IFS= read -r got || [[ -n $got ]]; do
        [[ $got =~ ^([a-fA-F0-9]{64})[[:blank:]][\ *](.*)$ ]] || die 'Malformed checksum entry'
        hash=${BASH_REMATCH[1]}
        name=${BASH_REMATCH[2]#./}
        [[ $name =~ ^[a-zA-Z0-9._-]+$ && $name != SHA256SUMS && ${expected[$name]:-} && ! ${seen[$name]:-} ]] ||
            die 'Unknown or repeated checksum entry'
        seen[$name]=1
        [[ $(sha256sum < "$name" | cut -d' ' -f1) == "${hash,,}" ]] || die 'Original checksum mismatch'
    done < SHA256SUMS
    [[ ${#seen[@]} == 4 ]] || die 'Incomplete original checksum list'
    printf './%s\n' "$f" "${revs[0]}"
)
legacy_paths() {
    local -a pair
    banner 'Checking original SHA256SUMS against all four export files'
    legacy_layout "$1/data" > "$work/verified-paths"
    mapfile -t pair < "$work/verified-paths"
    [[ ${#pair[@]} == 2 ]] || die 'Missing export pair'
    printf '%s\n' "${pair[0]}" > "$work/expected-key"
    printf '%s\n' "${pair[1]}" > "$work/expected-rev"
    echo 'Found full secret export, public key, secret subkeys and revocation certificate.'
}
challenge_test() {
    local root=$1 mode=$2 f
    for f in public-key.asc secret-subkeys.asc; do
        gpg --no-options --with-colons --with-subkey-fingerprint --show-keys "$root/data/$f" |
            awk -F: '$1=="fpr"{print $10}' | sort > exported
        sort fingerprints.txt | cmp - exported || die 'Exported fingerprint set differs'
    done
    if [[ $mode == create ]]; then
        banner 'E | Creating a new recovery challenge in RAM'
        cat /proc/sys/kernel/random/uuid > plain
        sha256sum < plain > "$root/challenge.sha256"
        gpg --no-options --no-encrypt-to --trust-model always --recipient "${keys[2]}!" \
            --output "$root/challenge.gpg" --encrypt plain
    fi
    banner 'E | Decrypting the saved migration challenge and comparing automatically'
    gpg --no-options --status-fd 3 --decrypt "$root/challenge.gpg" 3>status |
        sha256sum | cmp - "$root/challenge.sha256" || die 'Migration challenge failed'
    echo 'Migration challenge matched. Historical decryption remains untested.'
}

plan() {
    local root=$1
    if [[ -e $root/data/SHA256SUMS || -e $root/data/secret-key.ac || -e $root/data/secret-key.asc ]]; then
        legacy_paths "$root"
        cp "$work/expected-key" "$root/key"
        cp "$work/expected-rev" "$root/rev"
        return
    fi
    catalog "$root/data"
    choose 'Full secret export or pubring.kbx'
    printf '%s\n' "$selected" > "$root/key"
    choose 'Revocation certificate'
    printf '%s\n' "$selected" > "$root/rev"
    choose 'Known historical ciphertext'
    printf '%s\n' "$selected" > "$root/message"
}
resolve() {
    local value
    value=$(cat "$1/$2")
    [[ -n $value && $value == ./* && $value != */../* && -f $1/data/$value ]] || die 'Invalid source selection'
    selected=$1/data/$value
}
load_identity() {
    local key=$1 home f
    if [[ ${key##*/} == pubring.kbx ]]; then
        home=${key%/*}
        cp -- "$key" "$GNUPGHOME/pubring.kbx"
        mkdir "$GNUPGHOME/private-keys-v1.d"
        for f in "$home"/private-keys-v1.d/*.key; do
            [[ ${f##*/} =~ ^[0-9A-F]{40}\.key$ && -f $f ]] || die 'Missing or invalid private key files'
            cp -- "$f" "$GNUPGHOME/private-keys-v1.d/"
        done
    else
        gpg --no-options --import-options restore --import "$key"
    fi
    fingerprints > fingerprints.txt
    mapfile -t keys < fingerprints.txt
    [[ ${keys[0]} == "$primary" && ${keys[1]} == "$signing" ]] || die 'Wrong primary or signing key'
    gpg --no-options --with-colons --list-keys |
        awk -F: '$1=="pub" || $1=="sub" {if ($2 ~ /^[redi]$/) exit 1; n++} END {if(n!=4) exit 1}'
    banner 'Compare C S E A and expirations with independent inventory'
    cat fingerprints.txt
    gpg --no-options --with-subkey-fingerprint --list-keys
    confirm MATCH
}
prove() {
    local root=$1 mode=${2:-restore} legacy=no
    if [[ -e $root/data/SHA256SUMS || -e $root/data/secret-key.ac || -e $root/data/secret-key.asc ]]; then
        legacy=yes
        legacy_paths "$root"
        cmp "$work/expected-key" "$root/key"
        cmp "$work/expected-rev" "$root/rev"
    fi
    mkdir "$work/check"
    cd "$work/check"
    export GNUPGHOME=$work/home
    setup_agent
    [[ -d $root/data && ! -L $root/data ]] || die 'Bad generation structure'
    resolve "$root" key
    banner 'OPENPGP | Existing key credentials'
    load_identity "$selected"
    if [[ $legacy == yes ]]; then
        challenge_test "$root" "$mode"
    else
        resolve "$root" message
        banner 'E | Compare plaintext SHA-256 with independent known value'
        gpg --no-options --status-fd 3 --decrypt "$selected" 3>status | sha256sum
        confirm MATCH
    fi
    grep -Fq "[GNUPG:] DECRYPTION_KEY ${keys[2]} ${keys[0]} " status || die 'Unexpected decryption key'
    banner 'S | Sign and verify fresh challenge'
    cat /proc/sys/kernel/random/uuid > fresh
    gpg --no-options --local-user "${keys[1]}!" --detach-sign fresh
    gpg --no-options --verify fresh.sig fresh
    banner 'A | OpenPGP credential for local SSH test'
    auth_test
    banner 'C | Temporary certification and isolated revocation'
    mkdir "$work/revtest"
    gpg --no-options --export "$primary" | gpg --no-options --homedir "$work/revtest" --import
    gpg --no-options --quick-add-uid "$primary" 'Restore test <restore@example.invalid>'
    gpg --no-options --with-colons --list-keys "$primary" |
        awk -F: '$1=="uid" && $10=="Restore test <restore@example.invalid>" {ok=1} END{exit !ok}'
    resolve "$root" rev
    sed -n '/^:\?-----BEGIN PGP PUBLIC KEY BLOCK-----/,$p' "$selected" |
        sed '1s/^://' | gpg --no-options --homedir "$work/revtest" --import
    gpg --no-options --homedir "$work/revtest" --with-colons --list-keys "$primary" |
        awk -F: '$1=="pub" && $2=="r"{ok=1} END{exit !ok}'
    cd "$work"
}

alone() {
    local listing
    listing=$(lsblk -dnro TRAN,SERIAL)
    awk -v wanted="$1" -v boot="$boot" '
        $1=="usb" {if ($2==wanted) n++; else if ($2==boot) b++; else exit 1}
        END {if(n!=1 || b!=1) exit 1}' <<< "$listing" || die 'Expected only boot and selected USB'
}
# ext4 superblock starts at 1024. Require VALID_FS alone, ext magic,
# and no needs_recovery bit (incompat feature 0x04), even with noload.
clean_ext4() {
    local bytes
    bytes=$(od -An -tu1 -j1080 -N42 "$1")
    set -- $bytes
    [[ $# == 42 && $1 == 83 && $2 == 239 && $3 == 1 && $4 == 0 ]] ||
        die 'Unsupported or unclean ext4 filesystem'
    (( (${41} & 4) == 0 )) || die 'Journal recovery needed'
}
source_read() {
    local metadata mapped seq
    alone "$master"
    dev=$(blkid -c /dev/null -t "UUID=$source_uuid" -o device)
    [[ $dev =~ ^/dev/sd[a-z]+$ && $(lsblk -dnro TRAN "$dev") == usb && $(lsblk -dnro SERIAL "$dev") == "$master" &&
       $(lsblk -nrpo NAME "$dev") == "$dev" && -z $(lsblk -nrpo MOUNTPOINTS "$dev") ]] ||
        die 'Master identity or use mismatch'
    local loops
    loops=$(losetup -j "$dev")
    [[ -z $loops ]] || die 'Source loop in use'
    seq=$(cat "/sys/class/block/${dev##*/}/diskseq")
    [[ $(cryptsetup luksUUID "$dev") == "$source_uuid" ]] || die 'Wrong source'
    banner 'SOURCE | Read-only LUKS unlock'
    cryptsetup open --type luks --readonly "$dev" "$mapping"
    opened=yes
    mapped=$(readlink -e "/dev/mapper/$mapping")
    [[ -e /sys/class/block/${mapped##*/}/slaves/${dev##*/} &&
       $(cat "/sys/class/block/${dev##*/}/diskseq") == "$seq" &&
       $(lsblk -dnro RO "$mapped") == 1 ]] || die 'Wrong mapping'
    metadata=$(blkid -p -o export "$mapped")
    field TYPE ext4
    field UUID "$source_fs"
    field LABEL GPG-BACKUP1
    clean_ext4 "$mapped"
    mount -t ext4 -o ro,noload,nodev,nosuid,noexec "$mapped" "$mnt"
    mounted=yes
}
target() {
    select_drive "$1"
    alone "$serial"
    banner "LUKS | $label / $serial / $luks"
}
# This is the only destructive path. Require exactly the completed
# rehearsal layout and three internally consistent disposable sets.
practice() {
    local dir
    inventory "$1" restore
    [[ -n $found3 ]] || die 'Missing rehearsal three'
    validate_set "$1/rehearsal-1"
    validate_set "$1/$found2"
    with_certificate validate_set "$1/$found3"
    for dir in rehearsal-1 "$found2" "$found3"; do
        [[ $practice_fpr != "$primary" && $(head -n1 "$1/$dir/fingerprints.txt") == "$practice_fpr" ]] ||
            die 'Unrecognized practice key'
    done
    local recovered
    [[ -d $1/lost+found && ! -L $1/lost+found ]] || die 'Missing lost+found'
    recovered=$(find "$1/lost+found" -mindepth 1 -print -quit)
    [[ -z $recovered ]] || die 'Recovery files present'
}
confirm_erase() {
    local reply
    IFS= read -r -p 'Type ERASE to continue: ' reply || die 'Cancelled'
    [[ $reply == ERASE ]] || die 'Cancelled'
}

prepare() {
    local mode=$1 number=$2 link mapped
    target "$number"
    bind_drive read
    practice "$mnt"
    release_drive
    result="Practice layout confirmed on $label. No changes."
    [[ $mode == init ]] || return 0
    banner "ERASE $label partition 2 ONLY | serial $serial | old LUKS $luks"
    command -v mkfs.ext4 >/dev/null || die 'Missing mkfs.ext4'
    confirm_erase
    alone "$serial"
    identity
    same_disk
    link=/dev/disk/by-partuuid/$part
    [[ $(readlink -e "$link") == "$dev" && $(cryptsetup luksUUID "$link") == "$luks" ]] ||
        die 'Device changed'
    banner "NEW LUKS | $label"
    echo 'At the overwrite prompt type YES. Enter a new disk passphrase twice.'
    cryptsetup luksFormat --type luks2 --verify-passphrase "$link"
    identity
    same_disk
    luks=$(check_luks)
    [[ $luks =~ ^[a-f0-9-]{36}$ && $(readlink -e "$link") == "$dev" ]] || die 'New LUKS identity missing'
    banner "UNLOCK | $label"
    echo 'Enter the same new passphrase again to unlock the drive and create ext4.'
    cryptsetup open --type luks2 "$link" "$mapping"
    opened=yes
    mapped=$(readlink -e "/dev/mapper/$mapping")
    [[ -e /sys/class/block/${mapped##*/}/slaves/${dev##*/} &&
       $(cat "/sys/class/block/${dev##*/}/../diskseq") == "$initial" &&
       $(cryptsetup luksUUID "$dev") == "$luks" ]] || die 'Mapping changed'
    mkfs.ext4 -L "$label" "$mapped"
    release_drive
    result="$label initialized and closed.
PRODUCTION-RECORD.txt | Drive $number | LUKS UUID
$luks
Leave the boot drive connected. Unplug drive $number and plug it back in.
Run: p empty $number"
}
empty_target() (
    cd "$1"
    shopt -s dotglob nullglob
    entries=(*)
    [[ ${#entries[@]} == 1 && -d lost+found && ! -L lost+found ]] || die 'Destination not empty'
    entries=(lost+found/*)
    [[ ${#entries[@]} == 0 ]] || die 'Unexpected recovered data'
)
publish() {
    empty_target "$2"
    duplicate "$1" "$2/.pending"
    mv -T "$2/.pending" "$2/production-1"
    sync -f "$2"
}
read_generation() {
    local entries
    entries=$(find "$mnt" -mindepth 1 -maxdepth 1 ! -name lost+found -printf '%f/')
    [[ $entries == production-1/ && -d $mnt/production-1 && ! -L $mnt/production-1 ]] ||
        die 'Unexpected generation inventory'
    reference "$mnt/production-1"
}
wait_target() {
    local listing
    profile "$1"
    banner "Remove closed drive. Insert $label alone. Wait without typing. Ctrl+C cancels."
    while :; do
        listing=$(lsblk -dnro SERIAL)
        if grep -Fxq "$serial" <<< "$listing" && [[ -b /dev/disk/by-partuuid/$part ]]; then break; fi
        sleep 1
    done
    target "$1"
    confirm DEVICE
}
save() {
    local number=$1 expected=$digest
    wait_target "$number"
    bind_drive read
    empty_target "$mnt"
    release_drive
    banner "SAVE $number | $label | $serial | $luks"
    confirm "SAVE $number"
    alone "$serial"
    bind_drive write
    publish "$work/set" "$mnt"
    release_drive
    banner 'LUKS | Reopening read-only for full readback'
    bind_drive read
    read_generation
    [[ $digest == "$expected" ]] || die 'Readback differs'
    release_drive
    result="Drive $number readback only. Power off for independent restore."
}
restore() {
    local number=$1 expected
    target "$number"
    confirm DEVICE
    bind_drive read
    read_generation
    confirm MATCH
    expected=$digest
    duplicate "$mnt/production-1" "$work/set"
    release_drive
    reference "$work/set"
    [[ $digest == "$expected" ]] || die 'RAM copy differs'
    prove "$work/set"
    result="Drive $number functional recovery passed."
}
main() {
    [[ $EUID == 0 && -t 0 && -t 1 && -x /usr/bin/pinentry-tty &&
       $(findmnt -n -o FSTYPE --target /run/install/repo) == iso9660 ]] || die 'Offline DVD console required'
    unset GNUPGHOME GPG_AGENT_INFO SSH_AUTH_SOCK SSH_AGENT_PID
    export GPG_TTY
    GPG_TTY=$(tty)
    check
    for tool in od cryptsetup lsblk find sort gpg gpgconf gpg-connect-agent ssh-keygen cmp sha256sum; do
        command -v "$tool" >/dev/null || die "Missing $tool"
    done
    [[ $# == 1 || ( $# == 2 && $1 =~ ^(check|init|empty|restore)$ && $2 =~ ^[12]$ ) ]] ||
        die 'Unexpected arguments'
    [[ $1 =~ ^[a-z]+$ ]] || die 'Invalid operation'
    opened=no mounted=no work= mnt= mapping=production-$$
    trap cleanup_run EXIT
    trap 'exit 130' INT TERM HUP
    work=$(mktemp -d /tmp/prod.XXXXXXXX)
    mnt=$(mktemp -d /tmp/backup.XXXXXXXX)
    case "$*" in
        inventory|inspect|migrate)
            source_read
            if [[ $1 == inventory ]]; then
                catalog "$mnt"
                du -sk "$mnt"
                release_drive
                result='File inventory only. No keys tested.'
            else
                mkdir "$work/set"
                duplicate "$mnt" "$work/set/data"
                release_drive
                plan "$work/set"
                prove "$work/set" create
                result='Source functional checks passed. No backups written.'
                if [[ $1 == migrate ]]; then
                    reference "$work/set"
                    confirm RECORDED
                    save 1
                fi
            fi ;;
        'check 1'|'check 2'|'init 1'|'init 2') prepare "$@" ;;
        'empty 1'|'empty 2')
            target "$2"
            confirm DEVICE
            bind_drive read
            empty_target "$mnt"
            release_drive
            result="Empty $label verified." ;;
        'restore 1'|'restore 2') restore "$2" ;;
        copy)
            banner 'Confirm prior independent drive 1 cold recovery'
            confirm PASS
            restore 1
            save 2 ;;
        *) die 'Use inventory, inspect, check N, init N, empty N, migrate, restore N or copy' ;;
    esac
}
main "$@"
