#!/usr/bin/env bash
# Reuse the qualified p56 checks without its generation or write commands.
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
/^    if .*mode == write/d
/^run_drive() {$/,/^}$/d
/^    if .*then public /d
/^    case "\$\*" in/,$d'
cat renewal-body.sh
