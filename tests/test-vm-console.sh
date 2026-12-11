#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
runner=$PWD/boot/vm-console.sh
bash -n "$runner"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/bin"
export VM_LOG="$work/log" VM_STATE=running VM_FAIL_CHAR='' VM_FAIL_SCREENSHOT=no
cat > "$work/bin/VBoxManage" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
[[ $2 == OpenPGP-Acceptance ]]
case "$1:$3" in
    showvminfo:--machinereadable) printf 'VMState="%s"\n' "$VM_STATE";;
    controlvm:keyboardputstring)
        [[ $# == 4 && ${#4} == 1 ]]
        [[ $4 != "$VM_FAIL_CHAR" ]] || exit 1
        printf '%s' "$4" >> "$VM_LOG";;
    controlvm:keyboardputscancode)
        [[ $# == 5 && $4 == 1c && $5 == 9c ]]
        printf '\nENTER\n' >> "$VM_LOG";;
    controlvm:screenshotpng)
        [[ $VM_FAIL_SCREENSHOT == no ]] || exit 1
        printf 'mock screenshot' > "$4";;
    *) exit 1;;
esac
MOCK
chmod 700 "$work/bin/VBoxManage"
export PATH="$work/bin:$PATH"
reject() { if "$@" >/dev/null 2>&1; then echo "Unexpected acceptance: $*" >&2; exit 1; fi; }
: > "$VM_LOG"
bash "$runner" type 'echo "a b"'
[[ $(cat "$VM_LOG") == 'echo "a b"' ]]
: > "$VM_LOG"
bash "$runner" run 'echo "a b"' 0
[[ $(cat "$VM_LOG") == $'echo "a b"\nENTER' ]]
: > "$VM_LOG"
reject bash "$runner" run $'echo one\necho two'
reject bash "$runner" type abc -1
reject bash "$runner" type ''
VM_STATE=poweroff reject bash "$runner" run abc
[[ ! -s $VM_LOG ]]
VM_FAIL_CHAR=b reject bash "$runner" run abc
[[ $(cat "$VM_LOG") == a ]]
bash "$runner" screenshot "$work/console.png"
[[ $(cat "$work/console.png") == 'mock screenshot' ]]
reject bash "$runner" screenshot "$work/console.png"
[[ $(cat "$work/console.png") == 'mock screenshot' ]]
VM_FAIL_SCREENSHOT=yes reject bash "$runner" screenshot "$work/failure.png"
[[ ! -e $work/failure.png ]]
echo 'VM console mock tests passed'
