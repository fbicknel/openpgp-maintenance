#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
bash -n boot/vm-lifecycle.sh
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/bin" "$work/home"
export FIXTURE_DIR="$work" FIXTURE_STUCK=no
export HOME="$work/home"
unset ISO ISO_SHA256 MAKEFLAGS MFLAGS MAKEOVERRIDES
printf 'running\n' > "$work/OpenPGP-Build"
printf 'running\n' > "$work/OpenPGP-Acceptance"
printf 'old.iso\n' > "$work/media"
: > "$work/log"
cat > "$work/bin/VBoxManage" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
vm=$2
[[ $vm == OpenPGP-Build || $vm == OpenPGP-Acceptance ]]
file=$FIXTURE_DIR/$vm
case "$1" in
    showvminfo)
        [[ $3 == --machinereadable ]]
        echo "name=\"$vm\""
        printf 'VMState="%s"\n' "$(cat "$file")"
        for i in {1..8}; do printf 'nic%s="none"\n' "$i"; done
        echo 'storagecontrollername0="SATA"'
        printf '"SATA-0-0"="%s"\n' "$(cat "$FIXTURE_DIR/media")";;
    controlvm)
        printf '%s %s\n' "$vm" "$3" >> "$FIXTURE_DIR/log"
        case "$3" in
            savestate) printf 'saved\n' > "$file";;
            acpipowerbutton)
                if [[ $FIXTURE_STUCK == no ]]; then printf 'poweroff\n' > "$file"; fi;;
            *) exit 1;;
        esac;;
    startvm)
        [[ $3 == --type ]]
        if [[ $vm == OpenPGP-Build ]]; then
            [[ $4 == headless ]]
        else
            [[ $4 == gui ]]
        fi
        printf '%s startvm\n' "$vm" >> "$FIXTURE_DIR/log"
        printf 'running\n' > "$file";;
    storageattach)
        [[ $vm == OpenPGP-Acceptance && ${10} == dvddrive && ${11} == --medium ]]
        printf '%s attach\n' "$vm" >> "$FIXTURE_DIR/log"
        printf '%s\n' "${12}" > "$FIXTURE_DIR/media";;
    *) exit 1;;
esac
MOCK
printf '#!/usr/bin/env bash\nexit 0\n' > "$work/bin/sleep"
chmod 700 "$work/bin/"*
export PATH="$work/bin:$PATH"
run() { make --no-print-directory "$@"; }
reject() { if "$@" >"$work/rejected" 2>&1; then echo "Unexpected acceptance: $*" >&2; exit 1; fi; }
run build | grep -Fq 'Usage: make build'
run acceptance help | grep -Fq 'Usage: make acceptance'
run build status | grep -Fq 'OpenPGP-Build: running'
run acceptance status | grep -Fq 'OpenPGP-Acceptance: running'
reject run -j2 build suspend resume
reject run acceptance suspend
reject run test build
reject run build acceptance
reject run build nonsense
reject run suspend
reject run build startup
reject run build resume
[[ ! -s $work/log ]]
run build suspend
[[ $(cat "$work/OpenPGP-Build") == saved ]]
reject run build startup
reject run build poweroff
run build resume
[[ $(cat "$work/OpenPGP-Build") == running ]]
run build poweroff
[[ $(cat "$work/OpenPGP-Build") == poweroff ]]
reject run build resume
run build startup
[[ $(cat "$work/OpenPGP-Build") == running ]]
FIXTURE_STUCK=yes reject run build poweroff
grep -Fq 'no forced action taken' "$work/rejected"
[[ $(cat "$work/OpenPGP-Build") == running ]]
run acceptance poweroff
[[ $(cat "$work/OpenPGP-Acceptance") == poweroff ]]
: > "$work/log"
reject run acceptance startup ISO="$work/missing.iso"
reject run acceptance startup
[[ ! -s $work/log ]]
printf 'experimental test ISO\n' > "$work/test.iso"
digest=$(sha256sum < "$work/test.iso")
digest=${digest%% *}
reject run acceptance startup ISO="$work/test.iso" ISO_SHA256="$(printf '%064d' 0)"
[[ ! -s $work/log ]]
run acceptance startup ISO="$work/test.iso" ISO_SHA256="$digest"
[[ $(cat "$work/log") == $'OpenPGP-Acceptance attach\nOpenPGP-Acceptance startvm' ]]
[[ $(cat "$work/OpenPGP-Acceptance") == running ]]
[[ $(cat "$work/media") == "$work/test.iso" ]]
reject run acceptance startup ISO="$work/test.iso" ISO_SHA256="$digest"
echo 'Grouped VM lifecycle mock tests passed'
