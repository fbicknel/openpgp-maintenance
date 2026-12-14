#!/usr/bin/env bash
# Assemble a standalone rescue tool without changing the earlier bundles.
set -euo pipefail
cd "$(dirname "$0")"
bash bundle-passphrase.sh | sed '
/^main() {$/,/^}$/d
/^bind_drive() {$/,/^}$/d
/^rehearse_change() {$/,$d
/^    echo .E: decrypting/c\    banner "NEW | E | Decrypting original ciphertext"
/^    echo .S: signing/c\    banner "NEW | S | Signing a fresh challenge"
/^    echo .A: testing/c\    banner "NEW | A | Local SSH signature with the authentication key"
/^    echo .C: certifying/c\    banner "NEW | C | Certifying a test UID on a temporary copy"
/^    cat fingerprints.txt$/d'
sed -n '/^bind_drive() {$/,/^}$/p' recovery-body.sh
sed -n '/^same_set() {$/,/^}$/p' update-body.sh
sed -n '/^main() {$/,/^    trap .* HUP$/p' recovery-body.sh | sed '/then public /d'
cat persist-body.sh
