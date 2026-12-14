    [[ $# == 1 && ( $1 == copy || $1 == restore ) ]] || die 'Use copy or restore'
    [[ ! -e $base && ! -L $base ]] || die 'Use a fresh rescue session'
    work=$(mktemp -d /tmp/mirror.XXXXXXXX)
    mnt=$(mktemp -d /tmp/backup-mnt.XXXXXXXX)
    mapping=gpg-mirror-$$
    if [[ $1 == copy ]]; then
        transfer
        result='Drive 2 readback matches all three generations. Cold restore required.'
    else
        recover_pair 2
        result='Drive 2 generation three independently recovered. Retain OLD and NEW.'
    fi
}

recover_pair() {
    local peer target_serial=
    profile "$((3-$1))"
    peer=$serial
    select_drive "$1"
    banner "LUKS | Drive $1 read-only"
    open_selected read
    inventory "$mnt" restore
    second=$found2
    third=$found3
    read_set "$mnt/rehearsal-1" "$work/old"
    read_set "$mnt/$second" "$work/source"
    with_certificate read_set "$mnt/$third" "$work/new"
    release_drive
    banner "LOCKED | Drive $1. Compare each photo before MATCH."
    confirm_reference "$work/old" ORIGINAL
    confirm_reference "$work/source" "$second"
    confirm_reference "$work/new" "$third"
    check_pair "$work/old" "$work/source"
    verify_new
}

transfer() {
    local answer peer target_serial source_luks
    banner 'SOURCE | Drive 1 alone. Prior generation-three cold restore required.'
    read -r -p 'Type PASS to confirm that recovery: ' answer
    [[ $answer == PASS ]] || die 'Cancelled'
    recover_pair 1
    peer=$serial
    source_luks=$luks
    wait_for_drive_two
    select_drive 2
    target_serial=$serial
    [[ $luks != "$source_luks" ]] || die 'Duplicate LUKS identity'
    banner 'LUKS | Drive 2 read-only comparison of generations one and two'
    open_selected read
    previous_sets "$mnt" save
    release_drive
    banner "LOCKED | Drive 2 matches. Check the drive 1 photo for $third."
    show_reference "$work/new"
    read -r -p 'Type SAVE 2 to add this exact export: ' answer
    [[ $answer == 'SAVE 2' ]] || die 'Cancelled'
    banner 'LUKS | Drive 2 write'
    open_selected write
    publish_new "$mnt"
    release_drive
    banner 'LUKS | Drive 2 read-only verification of all three generations'
    open_selected read
    readback_new "$mnt"
    release_drive
}
main "$@"
