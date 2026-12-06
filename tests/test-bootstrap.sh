#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
bash -n maintain.sh
bash maintain.sh --help | grep -q Usage
if bash maintain.sh; then echo 'Missing argument accepted' >&2; exit 1; fi
if bash maintain.sh --unknown; then echo 'Unknown argument accepted' >&2; exit 1; fi
if bash maintain.sh --check extra; then echo 'Extra argument accepted' >&2; exit 1; fi
echo 'Bootstrap argument tests passed'
