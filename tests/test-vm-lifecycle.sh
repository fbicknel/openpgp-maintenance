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
raw() { bash boot/vm-lifecycle.sh "$@"; }
rawiso() { local iso=$1 digest=$2; ISO="$iso" ISO_SHA256="$digest" raw acceptance startup; }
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
reject raw build startup
reject raw build resume
[[ ! -s $work/log ]]
# Check routing without invoking the real USB layer.
run -n build startup | grep -Fq 'python3 boot/safestart-lifecycle.py build startup'
run -n acceptance poweroff | grep -Fq 'python3 boot/safestart-lifecycle.py acceptance poweroff'
run -n boot-acceptance ISO=x ISO_SHA256=y | grep -Fq 'python3 boot/safestart-lifecycle.py acceptance startup'
raw build suspend
[[ $(cat "$work/OpenPGP-Build") == saved ]]
reject raw build startup
reject raw build poweroff
raw build resume
[[ $(cat "$work/OpenPGP-Build") == running ]]
raw build poweroff
[[ $(cat "$work/OpenPGP-Build") == poweroff ]]
reject raw build resume
raw build startup
[[ $(cat "$work/OpenPGP-Build") == running ]]
FIXTURE_STUCK=yes reject raw build poweroff
grep -Fq 'no forced action taken' "$work/rejected"
[[ $(cat "$work/OpenPGP-Build") == running ]]
raw acceptance poweroff
[[ $(cat "$work/OpenPGP-Acceptance") == poweroff ]]
: > "$work/log"
reject rawiso "$work/missing.iso" ""
reject raw acceptance startup
[[ ! -s $work/log ]]
printf 'experimental test ISO\n' > "$work/test.iso"
digest=$(sha256sum < "$work/test.iso")
digest=${digest%% *}
reject rawiso "$work/test.iso" "$(printf '%064d' 0)"
[[ ! -s $work/log ]]
rawiso "$work/test.iso" "$digest"
[[ $(cat "$work/log") == $'OpenPGP-Acceptance attach\nOpenPGP-Acceptance startvm' ]]
[[ $(cat "$work/OpenPGP-Acceptance") == running ]]
[[ $(cat "$work/media") == "$work/test.iso" ]]
reject rawiso "$work/test.iso" "$digest"
echo 'Grouped VM lifecycle mock tests passed'
