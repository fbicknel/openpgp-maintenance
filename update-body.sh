    [[ $# == 1 && ( $1 == update || $1 == restore ) ]] || die 'Use update or restore (drive 1 only)'
    [[ ! -e $base && ! -L $base ]] || die 'Use a fresh rescue boot'
    work=$(mktemp -d /tmp/update.XXXXXXXX)
    mnt=$(mktemp -d /tmp/backup-mnt.XXXXXXXX)
    mapping=gpg-update-$$
    profile 1
    identity
    original=$dev
    initial=$sequence
    luks=$(check_luks)
    [[ $luks =~ ^[0-9a-f-]{36}$ ]] || die 'Missing LUKS UUID'
    echo "Drive 1 only, serial $serial, $dev, LUKS $luks"
    bind_drive read
    if [[ $1 == update ]]; then
        layout "$mnt" empty
        read_set "$mnt/rehearsal-1" "$work/old"
        release_drive
        confirm_reference "$work/old" 'ORIGINAL'
        update_one
        result='Drive 1 readback passed. Cold restore required. Keep drive 2 disconnected.'
    else
        layout "$mnt" complete
        read_set "$mnt/rehearsal-1" "$work/old"
        read_set "$mnt/$generation" "$work/candidate"
        release_drive
        confirm_reference "$work/old" 'ORIGINAL'
        confirm_reference "$work/candidate" "$generation"
        test_candidate
        result='Drive 1 generation two recovered, including original ciphertext. Stop here.'
    fi
}

confirm_reference() {
    local answer
    echo "$2"
    show_reference "$1"
    read -r -p 'Compare all fingerprints and digest to independent photo. Type MATCH: ' answer
    [[ $answer == MATCH ]] || die 'Cancelled'
}

layout() {
    local root=$1 state=$2 entry found=
    [[ -d $root/rehearsal-1 && ! -L $root/rehearsal-1 ]] || die 'Missing original'
    for entry in "$root"/* "$root"/.[!.]* "$root"/..?*; do
        [[ -e $entry || -L $entry ]] || continue
        [[ -d $entry && ! -L $entry ]] || die 'Unexpected root entry'
        case ${entry##*/} in
            lost+found|rehearsal-1) ;;
            *) [[ $state == complete && -z $found && ${entry##*/} =~ ^rehearsal-2-[0-9]{8}$ ]] ||
                   die 'Unexpected, pending or duplicate generation. Stop and inspect.'
               found=${entry##*/} ;;
        esac
    done
    if [[ $state == complete ]]; then
        [[ -n $found ]] || die 'Missing generation two'
        generation=$found
    fi
}

same_set() {
    validate_set "$1"
    validate_set "$2"
    cmp "$1/SHA256SUMS" "$2/SHA256SUMS" || die 'Backup differs from RAM copy'
}

check_pair() {
    local old=$1 next=$2 f signing
    validate_set "$old"
    validate_set "$next"
    for f in fingerprints.txt challenge challenge.sig challenge.gpg revocation.rev; do
        cmp "$old/$f" "$next/$f" || die "Changed historical evidence: $f"
    done
    signing=$(sed -n '2p' "$old/fingerprints.txt")
    [[ $signing =~ ^[A-F0-9]{40}$ ]] || die 'Missing signing fingerprint'
    check_dates "$old/dates" "$next/dates" "${signing: -16}"
}

test_candidate() {
    check_pair "$work/old" "$work/candidate"
    echo 'Exercising the updated export in a separate RAM keyring...'
    read_set "$work/candidate" "$work/test"
    cd "$work/test"
    export GNUPGHOME=$work/home
    setup_agent
    exercise
    gpgconf --kill all
}

publish_one() {
    local root=$1 stamp=$2 pending=$1/.rehearsal-pending
    [[ $stamp =~ ^[0-9]{8}$ ]] || die 'Invalid date'
    layout "$root" empty
    same_set "$work/old" "$root/rehearsal-1"
    check_pair "$work/old" "$work/candidate"
    echo 'Adding generation two in a new directory. Preserve any partial write.'
    read_set "$work/candidate" "$pending"
    same_set "$work/candidate" "$pending"
    sync -f "$root"
    mv -Tn "$pending" "$root/rehearsal-2-$stamp"
    [[ ! -e $pending && ! -L $pending ]] || die 'Publication incomplete'
    sync -f "$root"
}

readback() {
    layout "$1" complete
    [[ $generation == "rehearsal-2-$2" ]] || die 'Wrong generation date'
    same_set "$work/old" "$1/rehearsal-1"
    same_set "$work/candidate" "$1/$generation"
}

update_one() {
    local stamp answer
    stamp=$(date -u +%Y%m%d)
    echo 'Testing original ciphertext and renewing only the signing subkey in RAM...'
    build_candidate "$work/old"
    test_candidate
    echo "Drive 1 rehearsal-2-$stamp • photograph this NEW reference before writing"
    show_reference "$work/candidate"
    read -r -p 'Check date and photo. Type SAVE 1 to add generation two: ' answer
    [[ $answer == 'SAVE 1' ]] || die 'Cancelled'
    bind_drive write
    publish_one "$mnt" "$stamp"
    release_drive
    echo 'Reopening read-only and comparing both generations...'
    bind_drive read
    readback "$mnt" "$stamp"
    release_drive
}
main "$@"
