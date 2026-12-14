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

# Readiness is only a hint. select_drive and open_selected independently
# validate the complete device identity and layout before unlocking it.
wait_for_drive_two() (
    local peer=$serial listing disk first rc saved=
    profile 2
    if [[ -t 0 ]]; then
        saved=$(stty -g)
        # Keep ISIG enabled. Discard accidental keystrokes before the next
        # prompt, including a partial line, and restore the original tty.
        trap 'stty -echo -icanon min 0 time 0 && cat >/dev/null || :; stty "$saved" || exit 1' EXIT
        trap 'exit 130' INT
        trap 'exit 143' TERM
        trap 'exit 129' HUP
        stty -echo -icanon isig min 0 time 0
    fi
    printf '\n\n\033[7m  DRIVE 1 VERIFIED  •  Remove drive 1. Insert drive 2 alone.  \033[0m\n\n'
    printf 'Waiting for drive 2 automatically. No typing needed. Ctrl+C cancels.\n\n'
    while :; do
        listing=$(lsblk -dnrpo NAME,SERIAL) || die 'Cannot enumerate disks'
        disk=$(awk -v src="$peer" -v dst="$serial" '
            $2==src {present=1}
            $2==dst {target=$1; n++}
            END {if(n>1) exit 1; if(!present && n==1) print target}
        ' <<< "$listing") || die 'Ambiguous drive 2 serial'
        if [[ $disk =~ ^/dev/sd[a-z]+$ ]]; then
            if first=$(blkid -c /dev/null -t "UUID=$public" -o device); then
                [[ $first == "${disk}1" ]] || die 'Ambiguous or misplaced public partition'
                if lsblk -nrpo NAME "$disk" | grep -Fx "${disk}2" >/dev/null; then
                    printf 'Drive 2 detected. Checking its identity before unlock...\n'
                    break
                fi
            else
                rc=$?
                (( rc == 2 )) || die 'Cannot probe public partition'
            fi
        fi
        sleep 1
    done
)

transfer() {
    local answer peer target_serial stamp source_luks
    read -r -p 'After drive 1 cold recovery PASS, attach drive 1 alone. Type PASS: ' answer
    [[ $answer == PASS ]] || die 'Prior cold restore required'
    recover_pair 1
    peer=$serial
    source_luks=$luks
    stamp=${generation#rehearsal-2-}
    wait_for_drive_two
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
