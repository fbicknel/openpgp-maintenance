#!/usr/bin/env bash
# Reuse the read-only p58 environment and the qualified generation checks.
set -euo pipefail
cd "$(dirname "$0")"
bash bundle-renewal.sh | sed '/^main() {$/,$d; /^    echo .*Checking original signature/i\
    check_identity
'
sed -n '/^select_drive() {$/,/^}$/p; /^only_selected() {$/,/^}$/p' copy-body.sh
sed -n '/^layout() {$/,/^}$/p; /^confirm_reference() {$/,/^}$/p; /^check_pair() {$/,/^}$/p' update-body.sh
sed -n '/^show_reference() {$/,/^}$/p; /^check_dates() {$/,/^}$/p' renewal-body.sh
sed -n '/^main() {$/,/^    trap .* HUP$/p' recovery-body.sh | sed '/then public /d'
cat passphrase-body.sh
