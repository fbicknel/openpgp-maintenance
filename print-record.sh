#!/usr/bin/env bash
# THIS only. Format public references completely before invoking lp.
set -euo pipefail
shopt -s inherit_errexit
export LC_ALL=C
umask 077
cd "$(dirname "$0")"
die() { echo "STOP: $*" >&2; exit 1; }
primary=BF3D477CBF25853AC9AB77FFE3776DA97E689D63
signer=D97FA5A7BA6F8ACE01717598D96F3E5CF4AAEFD7
release=$HOME/Downloads/openpgp-maintenance-0.1.4
hash() { sha256sum < "$1" | cut -d' ' -f1; }
roles() {
    awk -F: -v c="$primary" -v s="$signer" '
    $1=="pub" || $1=="sub" {
        if (pending) bad=1
        role=$12
        gsub(/[A-Z]/,"",role)
        if (role !~ /^[csea]$/ || ($1=="pub")!=(role=="c") ||
            role in key || $17!=(role=="e"?"cv25519":"ed25519")) bad=1
        pending=1
    }
    $1=="fpr" && pending {
        if (length($10)!=40 || $10 !~ /^[A-F0-9]+$/ || seen[$10]++) bad=1
        key[role]=$10
        pending=0
    }
    END {
        if (bad || pending || length(key)!=4 || key["c"]!=c || key["s"]!=s) exit 1
        print "C  " key["c"]; print "S  " key["s"]
        print "E  " key["e"]; print "A  " key["a"]
    }'
}
keys() {
    local ring=$release/verification/keyring.gpg
    [[ $(hash "$ring") == 4faca731ce9b5cf9dd29812008619eba860241c40a684fe7fecff66baeaf3800 ]] ||
        die 'Unexpected release keyring'
    echo 'OPENPGP    PUBLIC FINGERPRINTS    0.1.4 reference'
    echo
    gpg --no-options --batch --no-autostart --with-colons --with-subkey-fingerprint --show-keys "$ring" |
        roles || die 'Expected exactly the approved C S E A identity'
}
device_serials() {
    local n serial
    echo 'USB SERIALS    lsblk -d -o NAME,SIZE,SERIAL'
    printf '%-20s %s\n' 'Boot drive' "$BOOT_SERIAL" 'Original backup 1' "$MASTER_SERIAL"
    for n in 1 2; do
        serial=$(sed -n "s/^ *$n) serial=//p" prepare-backup.sh)
        [[ $serial =~ ^[0-9]{19}$ ]] || die "Missing or ambiguous drive $n serial"
        printf '%-20s %s\n' "Drive $n" "$serial"
    done
}
kit() {
    local record=$release/TRUST-RECORD.txt f value driver commit
    [[ $(hash "$release/toolkit/SHA256SUMS") == 6abe3fb9701693adf41088f9b47ccb8f6d4b78a9aa6f5b3db5b956154572095e &&
       $(hash "$release/verification/ceremony.sh") == 57359d78649b0ba786066e03bd5ea02867b2e9091ad5c595f71b516a1c0843e4 ]] ||
        die 'Unexpected release manifest or ceremony'
    git diff --quiet HEAD -- || die 'Use a clean reviewed checkout'
    commit=$(git rev-parse HEAD)
    driver=$(bash bundle-production.sh | sha256sum | cut -d' ' -f1) || die "Cannot build prod3"
    echo
    echo "prod3 commit $commit"
    echo 'SHA-256    Compare every digit before use'
    echo 'RAM /tmp/c    0.1.4 ceremony'
    hash "$release/verification/ceremony.sh"
    echo 'RAM /tmp/p    prod3'
    echo "$driver"
    echo 'Release keyring'
    hash "$release/verification/keyring.gpg"
    echo 'Signed toolkit manifest'
    hash "$release/toolkit/SHA256SUMS"
    echo
    device_serials
    echo
    echo 'Locally retained boot references'
    [[ $(grep '^Serial: ' "$record") == "Serial: $BOOT_SERIAL" ]] || die 'Wrong boot serial'
    for f in 'Primary boot structures' 'ISO9660 partition' 'EFI partition' 'Secondary GPT'; do
        value=$(awk -v label="$f (" 'index($0,label)==1 {if(getline!=1) exit 1; print}' "$record")
        [[ $value =~ ^[0-9a-f]{64}$ ]] || die "Missing or ambiguous $f"
        echo "$f"
        echo "$value"
    done
    echo 'Verify the boot layout and record independently before use.'
}
main() {
    [[ $# == 1 || ( $# == 2 && $2 == --print ) ]] || die 'Use keys|kit [--print]'
    case "$1" in keys|kit) ;; *) die 'Use keys|kit [--print]' ;; esac
    local page
    page=$(keys)
    if [[ $1 == kit ]]; then
        local extra
        extra=$(kit)
        page+=$'\n'"$extra"
    fi
    if [[ ${2:-} == --print ]]; then
        printf '%s\n' "$page" | lp -t OpenPGP-references -o media=Letter -o cpi=10 -o lpi=6
    else
        printf '%s\n' "$page"
    fi
}
main "$@"
