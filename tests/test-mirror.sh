#!/usr/bin/env bash
# Repeat the two-drive simulation with the extended generation-three inventory.
set -euo pipefail
exec bash "$(dirname "$0")/test-copy.sh" mirror
