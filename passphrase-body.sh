    [[ $# == 1 && $1 == rehearse ]] || die 'Usage: bash /tmp/r rehearse'
    [[ ! -e $base && ! -L $base ]] || die 'Start with a fresh session'
    work=$(mktemp -d /tmp/change.XXXXXXXX)
    mnt=$(mktemp -d /tmp/backup-mnt.XXXXXXXX)
    mapping=gpg-change-$$
    profile 1
    peer=$serial
    select_drive 2
    only_selected
    bind_drive read
    layout "$mnt" complete
    read_set "$mnt/rehearsal-1" "$work/old"
    read_set "$mnt/$generation" "$work/source"
    release_drive
    echo 'Drive 2 locked. Compare both independent photographs.'
    confirm_reference "$work/old" ORIGINAL
    confirm_reference "$work/source" "$generation"
    check_pair "$work/old" "$work/source"
    rehearse_change
    result='Temporary export recovered. Both saved generations still use the OLD passphrase.'
}

# Read only protection metadata. Fail on missing, duplicate, shadowed,
# cleartext or unexpected keys in this private agent.
protected_keys() {
    gpg-connect-agent 'KEYINFO --list' /bye | awk '
        $1=="S" && $2=="KEYINFO" {
            if (length($3)!=40 || $3!~/^[A-F0-9]+$/ || seen[$3]++ ||
                $4!="D" || $8!="P") bad=1
            n++
        }
        $1=="ERR" {bad=1}
        END {exit (bad || n!=4)}' || die 'Expected four protected private keys'
}

check_identity() {
    require_test_identity
    dates | cmp - dates || die 'Key dates changed'
    protected_keys
    gpg --no-options --export "${keys[0]}" | cmp - "$work/public.gpg" ||
        die 'Public certificate changed'
}

banner() {
    printf '\n\n\033[7m  %s  \033[0m\n\n' "$1"
}

rehearse_change() {
    local f
    cd "$work/source"
    export GNUPGHOME=$work/change
    setup_agent
    banner '1/3  OLD disposable passphrase only'
    gpg --no-options --import-options restore --import secrets.gpg
    require_test_identity
    gpg --no-options --export "${keys[0]}" > "$work/public.gpg"
    [[ -s $work/public.gpg ]] || die 'Missing certificate'
    check_identity
    gpg --no-options --verify challenge.sig challenge
    gpg --no-options --decrypt challenge.gpg | cmp - challenge
    gpgconf --kill all

    banner '2/3  Change the RAM copy only. Follow each Pinentry prompt.'
    echo 'Unlock with OLD when asked. Choose a distinct, nonempty NEW test passphrase.'
    gpg --no-options --change-passphrase "${keys[0]}"
    gpgconf --kill all
    check_identity
    banner '3/3  NEW disposable passphrase only. Cancel if rejected.'
    mkdir -m 700 "$work/check"
    for f in fingerprints.txt dates challenge challenge.sig challenge.gpg revocation.rev; do
        cp "$f" "$work/check/"
    done
    gpg --no-options --export-options backup --export-secret-keys "${keys[0]}" > "$work/check/secrets.gpg"
    gpgconf --kill all
    cd "$work/check"
    sha256sum "${files[@]}" > SHA256SUMS
    validate_set "$PWD"
    export GNUPGHOME=$work/home
    setup_agent
    exercise
    protected_keys
    gpgconf --kill all
}
main "$@"
