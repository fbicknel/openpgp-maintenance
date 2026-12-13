#!/usr/bin/env bash
# Existing two-device rehearsal kit only. No partition-table operations.
set -euo pipefail
export LC_ALL=C
umask 077
die() { printf 'STOP: %s\n' "$*" >&2; exit 1; }

profile() {
    case "$1" in
        1) serial=1120511247854140386
           public=7a194d33-0374-4182-8b91-7ed94302c485
           part=2a317382-fcd3-4743-b72a-aac379005ad4
           sectors=3665920 ;;
        2) serial=2990651495650493218
           public=9bb5b0f6-5d79-4771-8476-bc7e6dc383fc
           part=e0a398ab-757f-4297-851b-6abaf12d514d
           sectors=3624960 ;;
        *) die 'Select kit drive 1 or 2' ;;
    esac
    label=GPG-BACKUP$1
}

field() {
    grep -Fxq -- "$1=$2" <<< "$metadata" || die "Unexpected $1"
}

identity() {
    local first disk name metadata links node
    first=$(blkid -c /dev/null -t "UUID=$public" -o device) || die 'Missing public partition'
    [[ $first =~ ^/dev/(sd[a-z]+)1$ ]] || die 'Ambiguous or unexpected verification device'
    name=${BASH_REMATCH[1]}
    disk=/dev/$name
    dev=${disk}2
    [[ -b $disk && -b $dev && -b $first ]] || die 'Missing block device'
    [[ $(lsblk -dnro TRAN "$disk") == usb && $(lsblk -dnro SERIAL "$disk") == "$serial" ]] ||
        die 'Wrong transport or serial'
    [[ $(lsblk -dnro PKNAME "$first") == "$name" && $(lsblk -dnro PKNAME "$dev") == "$name" ]] ||
        die 'Wrong parent'
    [[ $(lsblk -dnro TYPE "$dev") == part && $(lsblk -dnro RO "$dev") == 0 ]] ||
        die 'Not a writable partition'
    sequence=$(cat "/sys/class/block/$name/diskseq")
    [[ $sequence =~ ^[0-9]+$ ]] || die 'Missing disk sequence'
    metadata=$(blkid -p -o export "$first") || die 'Cannot probe public partition'
    field TYPE ext4
    field LABEL GPG-VERIFY
    field UUID "$public"
    field PART_ENTRY_NUMBER 1
    metadata=$(blkid -p -o export "$dev") || die 'Cannot identify backup partition'
    field PART_ENTRY_SCHEME gpt
    field PART_ENTRY_NUMBER 2
    field PART_ENTRY_NAME "$label"
    field PART_ENTRY_UUID "$part"
    field PART_ENTRY_TYPE ca7d7ccb-63ed-4c53-861c-1742536059cc
    field PART_ENTRY_OFFSET 264192
    field PART_ENTRY_SIZE "$sectors"
    [[ $(cat "/sys/class/block/${name}2/size") == "$sectors" ]] || die 'Kernel size differs'
    links=$(lsblk -nrpo NAME "$disk")
    [[ $links == "$disk"$'\n'"$first"$'\n'"$dev" ]] || die 'Unexpected partitions or active mapping'
    local mounts loops
    mounts=$(lsblk -nrpo MOUNTPOINTS "$disk")
    [[ -z $mounts ]] || die 'Unmount all partitions on this drive first'
    for node in "$disk" "$first" "$dev"; do
        loops=$(losetup -j "$node")
        [[ -z $loops ]] || die 'Device in use by a loop'
    done
    [[ $(cat "/sys/class/block/$name/diskseq") == "$sequence" ]] || die 'Device changed during probe'
    signature=$metadata
}

unused() {
    identity
    if grep -Eq '^(TYPE|USAGE|PTTYPE|UUID|LABEL)=' <<< "$signature"; then
        die 'Existing content detected. No overwrite'
    fi
    local marks
    marks=$(wipefs --no-act --noheadings --output TYPE "$dev")
    [[ -z $marks ]] || die 'Existing signatures detected'
    if cryptsetup isLuks "$dev"; then die 'Already encrypted'; else
        [[ $? == 1 ]] || die 'LUKS probe failed'
    fi
}

same_disk() {
    [[ $dev == "$original" && $sequence == "$initial" ]] || die 'Device changed'
}

close_ours() {
    if [[ $opened == yes ]]; then
        cryptsetup close "$mapping" || die "Close failed: $mapping"
        opened=no
    fi
}

initialize() {
    local answer
    [[ $(findmnt -n -o FSTYPE --target /run/install/repo) == iso9660 ]] ||
        die 'Initialization requires the stock DVD rescue session'
    printf 'ERASE ALL DATA on %s only. Empty signatures do not establish expendability.\n' "$dev"
    read -r -p "Type ERASE $label to confirm expendable test media: " answer
    [[ $answer == "ERASE $label" ]] || die 'Cancelled'
    unused
    same_disk
    local target=/dev/disk/by-partuuid/$part
    [[ $(readlink -e "$target") == "$dev" ]] || die 'Unexpected partition link'
    cryptsetup luksFormat --type luks2 --verify-passphrase "$target"
    identity
    same_disk
    check_luks
    mapping="gpg-rehearsal-$$"
    opened=no
    trap close_ours EXIT
    cryptsetup open --type luks2 "$target" "$mapping"
    opened=yes
    local mapped
    mapped=$(readlink -e "/dev/mapper/$mapping")
    [[ $mapped =~ ^/dev/dm-[0-9]+$ &&
       -e /sys/class/block/${mapped##*/}/slaves/${original##*/} &&
       $(cat "/sys/class/block/${original##*/}/../diskseq") == "$initial" ]] || die 'Mapping changed'
    mkfs.ext4 -L "$label" "/dev/mapper/$mapping"
    close_ours
    trap - EXIT
    echo 'Initialized. Disconnect, reconnect and run verify on the same drive.'
}

check_luks() {
    grep -Fxq TYPE=crypto_LUKS <<< "$signature" || die 'Expected LUKS'
    cryptsetup isLuks --type luks2 "$dev" || die 'Expected LUKS2'
    cryptsetup luksUUID "$dev"
}

verify() {
    check_luks
    mapping="gpg-rehearsal-$$"
    opened=no
    trap close_ours EXIT
    cryptsetup open --readonly --type luks2 "$dev" "$mapping"
    opened=yes
    local metadata
    metadata=$(blkid -p -o export "/dev/mapper/$mapping")
    field TYPE ext4
    field LABEL "$label"
    close_ours
    trap - EXIT
    echo 'PASS: LUKS2 unlocked, filesystem identified and mapping closed. No key contents tested.'
}

main() {
    [[ $# == 1 || $# == 2 ]] || die 'Usage: bash /tmp/p 1|2 [init|verify]'
    profile "$1"
    [[ $EUID == 0 && $(findmnt -n -o FSTYPE --target /tmp) == tmpfs ]] || die 'Use offline rescue root'
    for cmd in cryptsetup blkid lsblk losetup grep wipefs mkfs.ext4 readlink; do
        command -v "$cmd" >/dev/null || die "Missing $cmd"
    done
    case ${2-check} in
        check|init) unused ;;
        verify) identity ;;
        *) die 'Unknown operation' ;;
    esac
    original=$dev
    initial=$sequence
    printf '%s  USB serial %s  %s  %s sectors\nPARTUUID %s\n' "$label" "$serial" "$dev" "$sectors" "$part"
    case ${2-check} in
        check) echo 'PASS: expected partition, no recognized signatures. No writes. Inspect before initializing.' ;;
        init)
            [[ -t 0 && -t 1 ]] || die 'Interactive terminal required'
            initialize ;;
        verify) verify ;;
    esac
}
main "$@"
