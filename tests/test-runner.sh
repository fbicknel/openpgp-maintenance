#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
runner=$PWD/tests/run-suites.sh
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
printf 'exit 7\n' > "$work/first-fail.sh"
printf 'exit 0\n' > "$work/pass.sh"
printf 'exit 3\n' > "$work/last-fail.sh"
printf 'echo FINAL-SUITE-RAN\nexit 0\n' > "$work/final.sh"
for mode in plain timed; do
    opts=()
    if [[ $mode == timed ]]; then opts=(--timed); fi
    rc=0
    bash "$runner" "${opts[@]}" "$work/first-fail.sh" "$work/pass.sh" "$work/last-fail.sh" "$work/final.sh" > "$work/result" 2>&1 || rc=$?
    [[ $rc == 1 ]]
    grep -Fx 'FINAL-SUITE-RAN' "$work/result"
    grep -Fx "FAIL  $work/first-fail.sh (exit 7)" "$work/result"
    grep -Fx "PASS  $work/pass.sh" "$work/result"
    grep -Fx "FAIL  $work/last-fail.sh (exit 3)" "$work/result"
    grep -Fx "PASS  $work/final.sh" "$work/result"
    grep -Fx '2 passed, 2 failed, 4 total suites' "$work/result"
    if [[ $mode == timed ]]; then
        [[ $(grep -c '^Elapsed:' "$work/result") == 4 ]]
        grep -q '^Total elapsed:' "$work/result"
    else
        if grep -Eq '^(Elapsed:|Total elapsed:)' "$work/result"; then exit 1; fi
    fi
    bash "$runner" "${opts[@]}" "$work/pass.sh" "$work/final.sh" > "$work/result" 2>&1
    grep -Fx '2 passed, 0 failed, 2 total suites' "$work/result"
done
rc=0
bash "$runner" > "$work/result" 2>&1 || rc=$?
[[ $rc == 2 ]]
echo 'Suite runner regression tests passed'
