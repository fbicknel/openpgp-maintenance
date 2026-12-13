#!/usr/bin/env bash
# Assemble an operator-reviewed, standalone RAM tool. No runtime sourcing from USB.
set -euo pipefail
cd "$(dirname "$0")"
sed '/^\[\[ \$# == 1 /,$d' rehearse.sh | sed "2d; /PASS: disposable identity/d"
for fn in profile field identity same_disk check_luks; do
    sed -n "/^$fn() {$/,/^}$/p" prepare-backup.sh
done
sed -n '/^check_routes() {$/,/^}$/p; /^check() {$/,/^}$/p' maintain.sh
cat recovery-body.sh
