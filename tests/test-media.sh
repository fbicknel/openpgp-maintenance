#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
bash -n mount-public.sh
reject() {
    if bash mount-public.sh "$@"; then
        echo 'Unexpected acceptance' >&2
        exit 1
    fi
}
reject
reject invalid /bin/true
reject 00000000-0000-0000-0000-000000000000 relative
reject 00000000-0000-0000-0000-000000000000 /nonexistent
echo 'Media argument tests passed'
