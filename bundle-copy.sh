#!/usr/bin/env bash
# Keep the qualified p59 bundle unchanged. Reuse its checks and append-only
# publisher, omitting its candidate builder and drive 1 update path.
set -euo pipefail
cd "$(dirname "$0")"
bash bundle-update.sh | sed '
/^build_candidate() {$/,/^}$/d
/^main() {$/,/^}$/d
/^update_one() {$/,$d'
sed -n '/^main() {$/,/^    trap .* HUP$/p' recovery-body.sh | sed '/then public /d'
cat copy-body.sh
