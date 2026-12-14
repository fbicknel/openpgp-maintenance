#!/usr/bin/env bash
# Reuse generation-three verification and publication without a key-change path.
set -euo pipefail
cd "$(dirname "$0")"
bash bundle-persist.sh | sed '
/^main() {$/,/^}$/d
/^open_one() {$/,/^}$/d
/^prepare_new() {$/,/^}$/d
/^save_new() {$/,$d'
sed -n '/^open_selected() {$/,/^}$/p; /^probe_drive_two() ($/,/^)/p; /^wait_for_drive_two() ($/,/^)/p' copy-body.sh
sed -n '/^main() {$/,/^    trap .* HUP$/p' recovery-body.sh | sed '/then public /d'
cat mirror-body.sh
