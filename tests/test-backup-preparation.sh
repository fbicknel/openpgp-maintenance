#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
bash -n prepare-backup.sh
bash -n stage-backup-tool.sh
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
# No real disks, root privileges, passphrases, mounts or cryptsetup calls.
# Substitute only shell device/tty predicates and the root check in the fixture.
sed -e 's@-e /sys/class/block/.*slaves/.* \&\&@1 == 1 \&\&@' -e 's/\[\[ -b .* \]\] || die/true || die/' -e 's/\[\[ -t 0 .* \]\] || die/true || die/' \
    -e 's/\$EUID == 0/1 == 1/' prepare-backup.sh > "$tmp/tool"
export log="$tmp/log"
cat >"$tmp/mock" <<'MOCK'
findmnt() { if [[ ${!#} == /tmp ]]; then echo tmpfs; else echo iso9660; fi; }
readlink() { if [[ $2 == /dev/mapper/* ]]; then echo /dev/dm-0; else echo /dev/sdz2; fi; }
cat() {
    case "$1" in
      */diskseq) if [[ $scenario == swap && -e $log.second ]]; then echo 8; else echo 7; fi ;;
      */size) echo "$sectors" ;;
      *) exit 97 ;;
    esac
}
lsblk() {
    case "$2" in
      TRAN) if [[ $scenario == internal ]]; then echo sata; else echo usb; fi ;;
      SERIAL) if [[ $scenario == wrong ]]; then echo 0347523100001648; else echo "$serial"; fi ;;
      TYPE) echo part ;;
      PKNAME) if [[ $3 == /dev/mapper/* ]]; then echo sdz2; else echo sdz; fi ;;
      RO) echo 0 ;;
      NAME) printf '/dev/sdz\n/dev/sdz1\n/dev/sdz2\n'; if [[ $scenario == mapped ]]; then echo /dev/dm-1; fi ;;
      MOUNTPOINTS) if [[ $scenario == mounted ]]; then echo /boot; fi ;;
      *) exit 98 ;;
    esac
}
blkid() {
    case "${!#}" in
      device) echo /dev/sdz1
              if [[ $scenario == duplicate ]]; then echo /dev/sdy1; fi
              if [[ -e $log.first ]]; then touch "$log.second"; else touch "$log.first"; fi ;;
      /dev/sdz1) printf 'TYPE=ext4\nLABEL=GPG-VERIFY\nUUID=%s\nPART_ENTRY_NUMBER=1\n' "$public" ;;
      /dev/sdz2)
          printf 'PART_ENTRY_SCHEME=gpt\nPART_ENTRY_NUMBER=2\nPART_ENTRY_NAME=%s\nPART_ENTRY_UUID=%s\n' "$label" "$part"
          echo PART_ENTRY_TYPE=ca7d7ccb-63ed-4c53-861c-1742536059cc
          echo PART_ENTRY_OFFSET=264192
          if [[ $scenario == size ]]; then echo PART_ENTRY_SIZE=1; else echo PART_ENTRY_SIZE="$sectors"; fi
          if [[ $scenario == exists || -e $log.formatted ]]; then echo TYPE=crypto_LUKS; fi ;;
      /dev/mapper/*) printf 'TYPE=ext4\nLABEL=%s\n' "$label" ;;
      *) exit 99 ;;
    esac
}
wipefs() { if [[ $scenario == dirty ]]; then echo ext4; fi; }
losetup() { if [[ $scenario == loop ]]; then echo /dev/loop0; fi; }
cryptsetup() {
    case "$1" in
      isLuks) [[ $scenario == exists || -e $log.formatted ]] ;;
      luksFormat) echo "$*" >> "$log"; touch "$log.formatted" ;;
      open|close|luksUUID) echo "$*" >> "$log" ;;
      *) exit 96 ;;
    esac
}
mkfs.ext4() { echo "mkfs $*" >> "$log"; [[ $scenario != failmkfs ]]; }
MOCK
run() {
    rm -f "$log" "$log".*
    local scenario=$1
    shift
    scenario="$scenario" BASH_ENV="$tmp/mock" bash "$tmp/tool" "$@"
}
for n in 1 2; do run ok "$n"; [[ ! -e $log ]]; done
for reason in internal wrong duplicate size mounted mapped exists dirty loop swap; do
    if run "$reason" 1 init <<< 'ERASE GPG-BACKUP1'; then exit 1; fi
    [[ ! -e $log ]]
done
if run ok 2 init <<< 'ERASE GPG-BACKUP1'; then exit 1; fi
[[ ! -e $log ]]
run ok 1 init <<< 'ERASE GPG-BACKUP1'
grep -q '^luksFormat --type luks2 --verify-passphrase /dev/disk/by-partuuid/2a317382-fcd3-4743-b72a-aac379005ad4$' "$log"
grep -q '^mkfs -L GPG-BACKUP1 /dev/mapper/' "$log"
grep -q '^close ' "$log"
if run failmkfs 2 init <<< 'ERASE GPG-BACKUP2'; then exit 1; fi
grep -q '^close ' "$log"
run exists 2 verify
grep -q '^open --readonly ' "$log"
grep -q '^close ' "$log"
! grep -Eq 'luksFormat|mkfs' "$log"
echo 'Backup preparation fixture checks passed'

# Exercise transfer with a private directory and ordinary files only.
cp prepare-backup.sh "$tmp/"
sed 's/\$EUID != 0/1 == 1/' stage-backup-tool.sh >"$tmp/stage"
cat >>"$tmp/mock" <<'MOCK'
sudo() {
    case "$1" in
        blkid) case "${!#}" in device) echo /dev/sdz1 ;; *) if [[ $4 == TYPE ]]; then echo ext4; else echo GPG-VERIFY; fi ;; esac ;;
        mount) echo "$*" >> "$log" ;;
        umount) echo umount >> "$log" ;;
        dd|sha256sum) "$@" ;;
        *) exit 95 ;;
    esac
}
mountpoint() { return 1; }
mktemp() { echo "$PWD/mnt"; }
rmdir() { :; }
MOCK
mkdir "$tmp/mnt"
scenario=ok BASH_ENV="$tmp/mock" bash "$tmp/stage" 1 <<<yes
cmp prepare-backup.sh "$tmp/mnt/p54"
grep -q '/dev/sdz1 ' "$log"
printf 'preserve' > "$tmp/mnt/p54"
if scenario=ok BASH_ENV="$tmp/mock" bash "$tmp/stage" 1 <<<yes; then exit 1; fi
[[ $(cat "$tmp/mnt/p54") == preserve ]]
echo 'Public transfer fixture checks passed'
cp rehearse.sh "$tmp/"
scenario=ok BASH_ENV="$tmp/mock" bash "$tmp/stage" 2 rehearse <<<yes
cmp rehearse.sh "$tmp/mnt/p55"
[[ $(cat "$tmp/mnt/p54") == preserve ]]
