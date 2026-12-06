#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
bash -n release-build.sh verify-release.sh
if bash release-build.sh; then exit 1; fi
if bash verify-release.sh; then exit 1; fi
if bash verify-release.sh a b c d e f; then exit 1; fi
echo 'Release argument tests passed'
