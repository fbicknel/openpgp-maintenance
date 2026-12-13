    [[ $# == 1 && $1 == preview ]] || die 'Usage: bash /tmp/r preview'
    [[ ! -e $base && ! -L $base ]] || die 'Start with a fresh session'
    work=$(mktemp -d /tmp/preview.XXXXXXXX)
    mnt=$(mktemp -d /tmp/backup-mnt.XXXXXXXX)
    mapping=gpg-preview-$$
    fetch_original 1
    show_reference "$work/1"
    read -r -p 'Compare full original digest and fingerprints with photo. Type MATCH: ' answer
    [[ $answer == MATCH ]] || die 'Cancelled'
    read -r -p 'Remove drive 1, insert drive 2 alone and press Enter. ' answer
    fetch_original 2
    preview "$work/1" "$work/2"
    result='Signing renewal exercised in RAM. Both originals remain unchanged.'
}

fetch_original() {
    profile "$1"
    echo "Checking drive $1, serial $serial, read-only..."
    identity
    original=$dev
    initial=$sequence
    luks=$(check_luks)
    [[ $luks =~ ^[0-9a-f-]{36}$ ]] || die 'Missing LUKS UUID'
    bind_drive read
    read_set "$mnt/rehearsal-1" "$work/$1"
    release_drive
    echo "Drive $1 unmounted and locked."
}

show_reference() {
    echo 'C S E A and manifest SHA256'
    # Never display arbitrary media text on the operator terminal.
    awk 'length!=40 || /[^A-F0-9]/ {exit 1} {print} END {if(NR!=4) exit 1}' "$1/fingerprints.txt"
    sha256sum < "$1/SHA256SUMS"
}

same_originals() {
    validate_set "$1" || die "Invalid drive 1"
    validate_set "$2" || die "Invalid drive 2"
    cmp "$1/SHA256SUMS" "$2/SHA256SUMS" || die 'Different originals'
}

check_dates() {
    awk -v id="$3" '
        NF!=3 || $2!~/^[0-9]+$/ || $3!~/^[0-9]+$/ {exit 1}
        NR==FNR {if ($1 in born) exit 1; born[$1]=$2; expiry[$1]=$3; next}
        !($1 in born) || born[$1]!=$2 {exit 1}
        $1==id {if ($3<=expiry[id]) exit 1; changed=1}
        $1!=id && $3!=expiry[$1] {exit 1}
        {delete born[$1]}
        END {if (NR!=8 || length(born) || !changed) exit 1}
    ' "$1" "$2" || die 'Expected only a later signing expiration'
}

preview() {
    local a=$1 b=$2 f
    same_originals "$a" "$b"
    echo 'Both originals match. Testing original ciphertext before renewal...'
    export GNUPGHOME=$work/source
    setup_agent
    cd "$a"
    gpg --no-options --import-options restore --import secrets.gpg
    require_test_identity
    dates | cmp - dates
    gpg --no-options --verify challenge.sig challenge
    gpg --no-options --decrypt challenge.gpg | cmp - challenge
    echo 'Extending just the signing subkey to two years from today in RAM...'
    gpg --no-options --quick-set-expire "${keys[0]}" 2y "${keys[1]}"
    require_test_identity
    mkdir -m 700 "$work/candidate"
    for f in fingerprints.txt challenge challenge.sig challenge.gpg revocation.rev; do
        cp "$f" "$work/candidate/"
    done
    cd "$work/candidate"
    dates > dates
    check_dates "$a/dates" dates "${keys[1]: -16}"
    gpg --no-options --export-options backup --export-secret-keys "${keys[0]}" > secrets.gpg
    sha256sum "${files[@]}" > SHA256SUMS
    validate_set "$PWD"
    gpgconf --kill all
    echo 'Testing the candidate export in another empty keyring...'
    export GNUPGHOME=$work/home
    setup_agent
    exercise
    echo 'Original reference for both drives. Preview will be discarded.'
    show_reference "$a"
}
main "$@"
