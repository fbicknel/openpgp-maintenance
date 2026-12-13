#!/usr/bin/env bash
# Assemble the standalone tool without changing the qualified p56 or p58 bytes.
set -euo pipefail
cd "$(dirname "$0")"
bash bundle-rehearsal.sh | sed '
/^check_release() {$/,/^}$/d
/^cleanup_media() {$/,/^}$/d
/^public() {$/,/^}$/d
/^generate() {$/,/^}$/d
/^new_keys() {$/,/^}$/d
/^pack() {$/,/^}$/d
/^store_set() {$/,/^}$/d
/^run_drive() {$/,/^}$/d
/^main() {$/,$d'
sed -n '/^show_reference() {$/,/^}$/p; /^check_dates() {$/,/^}$/p' renewal-body.sh
# Only the import, renewal and export portion of preview. Exercise a separate
# copy because exercise creates evidence files and adds a temporary UID.
echo 'build_candidate() {'
echo '    local a=$1 f'
sed -n '/^    export GNUPGHOME=\$work\/source$/,/^    gpgconf --kill all$/p' renewal-body.sh
echo '}'
sed -n '/^main() {$/,/^    trap .* HUP$/p' recovery-body.sh | sed '/then public /d'
cat update-body.sh
