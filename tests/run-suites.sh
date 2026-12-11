#!/usr/bin/env bash
# Run each suite in its own shell; preserve failure status without fail-fast.
set -uo pipefail
usage() { echo 'Usage: bash tests/run-suites.sh [--timed] SUITE [SUITE ...]' >&2; exit 2; }
timed=no
if [[ ${1:-} == --timed ]]; then timed=yes; shift; fi
[[ $# -gt 0 ]] || usage
run_suites() {
    local suite rc i passed=0 failed=0
    local -a names=() statuses=()
    local TIMEFORMAT='Elapsed: %3R s (user %3U s, system %3S s)'
    for suite in "$@"; do
        printf '\n== %s ==\n' "$suite"
        rc=0
        if [[ $timed == yes ]]; then
            if time bash "$suite"; then :; else rc=$?; fi
        else
            if bash "$suite"; then :; else rc=$?; fi
        fi
        names+=("$suite")
        statuses+=("$rc")
        if (( rc == 0 )); then (( passed += 1 )); else (( failed += 1 )); fi
    done
    printf '\n=== Test suite summary ===\n'
    for i in "${!names[@]}"; do
        if (( statuses[i] == 0 )); then
            printf 'PASS  %s\n' "${names[i]}"
        else
            printf 'FAIL  %s (exit %s)\n' "${names[i]}" "${statuses[i]}"
        fi
    done
    printf '\n%d passed, %d failed, %d total suites\n' "$passed" "$failed" "$#"
    (( failed == 0 ))
}
if [[ $timed == yes ]]; then
    TIMEFORMAT='Total elapsed: %3R s'
    time run_suites "$@"
else
    run_suites "$@"
fi
