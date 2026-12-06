#!/usr/bin/env bash
# Independently authenticate this script AND verify-payload.sh before use.
set -euo pipefail
[[ $# == 6 ]] || { echo 'FAIL: Expected six trust-record arguments' >&2; exit 1; }
[[ $(findmnt -n -o FSTYPE --target /tmp) == tmpfs ]] || { echo 'FAIL: /tmp is not tmpfs' >&2; exit 1; }
payload=$(bash "$(dirname "$0")/verify-payload.sh" "$@")
trap 'rm -rf -- "$(dirname "$payload")"' EXIT
bash "$payload/maintain.sh" --check >&2
trap - EXIT
printf '%s\n' "$payload"
