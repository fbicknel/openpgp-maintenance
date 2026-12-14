    [[ $# == 1 && ( $1 == save || $1 == restore ) ]] || die 'Use save or restore on disposable drive 1'
    [[ ! -e $base && ! -L $base ]] || die 'Use a fresh rescue boot'
    work=$(mktemp -d /tmp/protect.XXXXXXXX)
    mnt=$(mktemp -d /tmp/backup-mnt.XXXXXXXX)
    mapping=gpg-protect-$$
    profile 2
    peer=$serial
    select_drive 1
    open_one read
    inventory "$mnt" "$1"
    second=$found2
    read_set "$mnt/rehearsal-1" "$work/old"
    read_set "$mnt/$second" "$work/source"
    if [[ $1 == restore ]]; then
        third=$found3
        with_certificate read_set "$mnt/$third" "$work/new"
    fi
    release_drive
    banner 'LOCKED | Check photographs. Only type MATCH here.'
    confirm_reference "$work/old" ORIGINAL
    confirm_reference "$work/source" "$second"
    check_pair "$work/old" "$work/source"
    if [[ $1 == restore ]]; then
        confirm_reference "$work/new" "$third"
        verify_new
        result='Drive 1 generation three recovered. Keep both older copies and credentials.'
    else
        prepare_new
        verify_new
        save_new
        result='All three generations verified on readback. Cold restore required.'
    fi
}

# Keep errors visible. GnuPG and Pinentry alone handle OpenPGP credentials.
gpg() { command gpg --quiet "$@"; }

caps_hint() {
    local led state
    echo 'Check Caps Lock. Repeated prompts can be for different subkeys.'
    for led in /sys/class/leds/*::capslock/brightness; do
        [[ -r $led ]] || continue
        if read -r state < "$led" && [[ $state == 1 ]]; then
            banner 'CAPS LOCK indicator is on. Check the keyboard before typing.'
            break
        fi
    done
}

open_one() {
    [[ $label == GPG-BACKUP1 ]] || die 'Wrong drive'
    only_selected
    banner "LUKS | Drive 1 disk unlock for $1"
    caps_hint
    bind_drive "$1"
}

inventory() {
    local root=$1 mode=$2 entry
    found2= found3=
    [[ -d $root/rehearsal-1 && ! -L $root/rehearsal-1 ]] || die 'Missing original'
    for entry in "$root"/* "$root"/.[!.]* "$root"/..?*; do
        [[ -e $entry || -L $entry ]] || continue
        [[ -d $entry && ! -L $entry ]] || die 'Unsafe root entry'
        entry=${entry##*/}
        case $entry in
            lost+found|rehearsal-1) ;;
            rehearsal-2-*)
                [[ -z $found2 && $entry =~ ^rehearsal-2-[0-9]{8}$ ]] || die 'Invalid generation two'
                found2=$entry ;;
            rehearsal-3-*)
                [[ $mode == restore && -z $found3 && $entry =~ ^rehearsal-3-[0-9]{8}$ ]] ||
                    die 'Existing or ambiguous generation three'
                found3=$entry ;;
            *) die 'Unexpected or pending data. Preserve it and stop.' ;;
        esac
    done
    [[ -n $found2 && ( $mode == save || -n $found3 ) ]] || die 'Incomplete generation inventory'
}

# Generation three binds the original public certificate to the new reference.
with_certificate() {
    local -a files=("${files[@]}" public.gpg)
    local -a all=("${files[@]}" SHA256SUMS)
    "$@"
}

compare_history() {
    local f rc
    validate_set "$work/source"
    with_certificate validate_set "$work/new"
    for f in fingerprints.txt dates challenge challenge.sig challenge.gpg revocation.rev; do
        cmp "$work/source/$f" "$work/new/$f" || die "Unexpected change to $f"
    done
    if cmp -s "$work/source/secrets.gpg" "$work/new/secrets.gpg"; then
        die 'Secret export unchanged'
    else
        rc=$?
        (( rc == 1 )) || die 'Cannot compare exports'
    fi
}

prepare_new() {
    local f
    cd "$work/source"
    export GNUPGHOME=$work/change
    setup_agent
    banner 'OLD | OpenPGP import and original E decryption'
    caps_hint
    gpg --no-options --import-options restore --import secrets.gpg
    require_test_identity
    gpg --no-options --export "${keys[0]}" > "$work/public.gpg"
    [[ -s $work/public.gpg ]] || die 'Missing public certificate'
    check_identity
    gpg --no-options --verify challenge.sig challenge
    gpg --no-options --decrypt challenge.gpg | cmp - challenge
    gpgconf --kill all
    banner 'CHANGE | OpenPGP in RAM only'
    caps_hint
    echo 'Unlock with OLD. When asked for a new passphrase enter and repeat NEW.'
    echo 'Use the same distinct, nonempty NEW rehearsal value for all four keys.'
    gpg --no-options --change-passphrase "${keys[0]}"
    gpgconf --kill all
    check_identity
    banner 'NEW | OpenPGP export of C, S, E and A. Cancel if rejected.'
    caps_hint
    mkdir -m 700 "$work/new"
    for f in fingerprints.txt dates challenge challenge.sig challenge.gpg revocation.rev; do
        cp "$f" "$work/new/"
    done
    cp "$work/public.gpg" "$work/new/"
    cd "$work/new"
    gpg --no-options --export-options backup --export-secret-keys "${keys[0]}" > secrets.gpg
    gpgconf --kill all
    sha256sum "${files[@]}" public.gpg > SHA256SUMS
    cmp "$work/public.gpg" public.gpg
}

verify_new() {
    compare_history
    # Exercise mutates its working directory. Keep the proposed backup pristine.
    with_certificate read_set "$work/new" "$work/test"
    cd "$work/test"
    if [[ -e $work/public.gpg ]]; then
        cmp "$work/public.gpg" public.gpg
    else
        cp public.gpg "$work/public.gpg"
    fi
    export GNUPGHOME=$work/home
    setup_agent
    banner 'NEW | Import in a fresh keyring. Use NEW even for SSH.'
    caps_hint
    exercise
    protected_keys
    gpgconf --kill all
}

previous_sets() {
    inventory "$1" "$2"
    [[ $found2 == "$second" ]] || die 'Generation two date changed'
    same_set "$work/old" "$1/rehearsal-1"
    same_set "$work/source" "$1/$second"
}

publish_new() {
    local root=$1 pending=$1/.rehearsal-pending
    [[ $third =~ ^rehearsal-3-[0-9]{8}$ ]] || die 'Invalid generation date'
    previous_sets "$root" save
    compare_history
    echo 'Adding generation three. Preserving both previous exports.'
    with_certificate read_set "$work/new" "$pending"
    with_certificate same_set "$work/new" "$pending"
    sync -f "$root"
    mv -Tn "$pending" "$root/$third"
    [[ ! -e $pending && ! -L $pending ]] || die 'Publication incomplete'
    sync -f "$root"
}

readback_new() {
    previous_sets "$1" restore
    [[ $found3 == "$third" ]] || die 'Generation three date changed'
    with_certificate same_set "$work/new" "$1/$third"
}

save_new() {
    local answer
    third=rehearsal-3-$(date -u +%Y%m%d)
    banner "PHOTO | Drive 1 $third"
    show_reference "$work/new"
    echo 'Keep OLD for generations 1 and 2. Check date and photograph this reference.'
    read -r -p 'If NEW was distinct and worked throughout recovery, type SAVE 1: ' answer
    [[ $answer == 'SAVE 1' ]] || die 'Cancelled'
    open_one write
    publish_new "$mnt"
    release_drive
    banner 'READBACK | Checking all three generations'
    open_one read
    readback_new "$mnt"
    release_drive
}
main "$@"
