    [[ $# == 1 && ( $1 == copy || $1 == restore ) ]] || die 'Use copy or restore'
    [[ ! -e $base && ! -L $base ]] || die 'Use a fresh rescue boot'
    work=$(mktemp -d /tmp/transfer.XXXXXXXX)
    mnt=$(mktemp -d /tmp/backup-mnt.XXXXXXXX)
    mapping=gpg-transfer-$$
    if [[ $1 == copy ]]; then
        transfer
        result='Drive 2 readback matches both drive 1 generations. Cold restore required.'
    else
        recover_pair 2
        result='Drive 2 independently restored generation two and decrypted the original ciphertext.'
    fi
}

select_drive() {
    profile "$1"
    identity
    original=$dev
    initial=$sequence
    luks=$(check_luks)
    [[ $luks =~ ^[0-9a-f-]{36}$ ]] || die 'Missing LUKS UUID'
    echo "Drive $1, serial $serial, $dev, LUKS $luks"
}

# Require exactly the selected kit drive, even if device names are reused.
only_selected() {
    local listing
    listing=$(lsblk -dnro SERIAL) || die 'Cannot enumerate disks'
    awk -v selected="$serial" -v other="$peer" '
        $1==selected {n++}
        $1==other {exit 1}
        END {if (n!=1) exit 1}
    ' <<< "$listing" || die 'Attach only the requested kit drive'
}

open_selected() {
    local mode=$1
    only_selected
    if [[ $mode == write ]]; then
        [[ $serial == "$target_serial" && $label == GPG-BACKUP2 ]] || die 'Drive 2 only'
    fi
    bind_drive "$mode"
}

recover_pair() {
    local peer target_serial=
    profile "$((3-$1))"
    peer=$serial
    select_drive "$1"
    open_selected read
    layout "$mnt" complete
    read_set "$mnt/rehearsal-1" "$work/old"
    read_set "$mnt/$generation" "$work/candidate"
    release_drive
    echo "Drive $1 locked. Check against the two original photographs."
    confirm_reference "$work/old" ORIGINAL
    confirm_reference "$work/candidate" "$generation"
    test_candidate
}

transfer() {
    local answer peer target_serial stamp source_luks
    read -r -p 'After drive 1 cold recovery PASS, attach drive 1 alone. Type PASS: ' answer
    [[ $answer == PASS ]] || die 'Prior cold restore required'
    recover_pair 1
    peer=$serial
    source_luks=$luks
    stamp=${generation#rehearsal-2-}
    echo 'Drive 1 verified. Remove it now and insert drive 2 alone.'
    read -r -p 'Press Enter when ready. ' answer
    select_drive 2
    target_serial=$serial
    [[ $luks != "$source_luks" ]] || die 'Duplicate LUKS identity'
    open_selected read
    layout "$mnt" empty
    same_set "$work/old" "$mnt/rehearsal-1"
    release_drive
    echo "Drive 2 original matches. Adding $generation without replacing it."
    show_reference "$work/candidate"
    read -r -p 'Compare the generation-two photo again. Type SAVE 2 to write: ' answer
    [[ $answer == 'SAVE 2' ]] || die 'Cancelled'
    open_selected write
    publish_one "$mnt" "$stamp"
    release_drive
    echo 'Reopening drive 2 read-only and comparing both manifests and contents...'
    open_selected read
    readback "$mnt" "$stamp"
    release_drive
}
main "$@"
