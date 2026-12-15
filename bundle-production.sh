#!/usr/bin/env bash
# Build a self-contained driver without rehearsal dispatch or key generation.
set -euo pipefail
cd "$(dirname "$0")"
sed '/^unused() {/,$d' prepare-backup.sh
pick() {
    sed -n "/^$2() {$/,/^}$/p" "$1"
}
pick prepare-backup.sh same_disk
pick prepare-backup.sh check_luks
pick maintain.sh check_routes
pick maintain.sh check
pick rehearse.sh fingerprints
sed -n '/^files=(/p; /^all=(/p' recovery-body.sh
for f in setup_agent validate_set release_drive cleanup_run auth_test; do
    pick recovery-body.sh "$f"
done
pick recovery-body.sh bind_drive | sed '/^    mount -t ext4/i\    clean_ext4 "$mapped"'
pick persist-body.sh inventory
pick persist-body.sh with_certificate
pick copy-body.sh select_drive
# Supply private device identifiers locally, never commit an inventory.
[[ $# == 0 && $MASTER_SERIAL =~ ^[0-9]{16}$ && $BOOT_SERIAL =~ ^[0-9]{16}$ &&
   $MASTER_SERIAL != "$BOOT_SERIAL" && $PRACTICE_FPR =~ ^[0-9A-F]{40}$ ]] || exit 1
for id in "$MASTER_UUID" "$MASTER_FS"; do
    [[ $id =~ ^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$ ]] || exit 1
done
printf 'master=%s\nboot=%s\nsource_uuid=%s\nsource_fs=%s\npractice_fpr=%s\n' \
    "$MASTER_SERIAL" "$BOOT_SERIAL" "$MASTER_UUID" "$MASTER_FS" "$PRACTICE_FPR"
echo 'primary=BF3D477CBF25853AC9AB77FFE3776DA97E689D63'
echo 'signing=D97FA5A7BA6F8ACE01717598D96F3E5CF4AAEFD7'
cat production-body.sh
