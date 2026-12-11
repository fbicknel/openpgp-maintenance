#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
runner=$PWD/boot/start-acceptance-vm.sh
bash -n "$runner"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/bin"
export FIXTURE_MEDIA="$work/media" FIXTURE_LOG="$work/log" FIXTURE_STATE=poweroff FIXTURE_NIC=none FIXTURE_DISK=none FIXTURE_CONTROLLER=no FIXTURE_ATTACH=no
printf 'old.iso\n' > "$FIXTURE_MEDIA"
printf 'test ISO\n' > "$work/new.iso"
digest=$(sha256sum < "$work/new.iso")
digest=${digest%% *}
cat > "$work/bin/VBoxManage" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
[[ $2 == OpenPGP-Acceptance ]]
case $1 in
    showvminfo)
        printf 'VMState="%s"\n' "$FIXTURE_STATE"
        for n in {1..8}; do
            if [[ $n == 1 ]]; then printf 'nic1="%s"\n' "$FIXTURE_NIC"; else printf 'nic%s="none"\n' "$n"; fi
        done
        echo 'storagecontrollername0="SATA"'
        if [[ $FIXTURE_CONTROLLER == yes ]]; then echo 'storagecontrollername1="IDE"'; fi
        printf '"SATA-0-0"="%s"\n' "$(cat "$FIXTURE_MEDIA")"
        printf '"SATA-1-0"="%s"\n' "$FIXTURE_DISK";;
    storageattach)
        [[ $# == 12 && $3 == --storagectl && $4 == SATA && $5 == --port && $6 == 0 && $7 == --device && $8 == 0 && $9 == --type && ${10} == dvddrive && ${11} == --medium ]]
        echo attach >> "$FIXTURE_LOG"
        if [[ $FIXTURE_ATTACH != yes ]]; then printf '%s\n' "${12}" > "$FIXTURE_MEDIA"; fi;;
    startvm)
        [[ $3 == --type && $4 == gui ]]
        echo start >> "$FIXTURE_LOG";;
    *) exit 1;;
esac
MOCK
chmod 700 "$work/bin/VBoxManage"
export PATH="$work/bin:$PATH"
reject() { if "$@" >/dev/null 2>&1; then echo "Unexpected acceptance: $*" >&2; exit 1; fi; }
: > "$FIXTURE_LOG"
reject bash "$runner" "$work/new.iso" "$(printf '%064d' 0)"
FIXTURE_STATE=running reject bash "$runner" "$work/new.iso" "$digest"
FIXTURE_STATE=saved reject bash "$runner" "$work/new.iso" "$digest"
FIXTURE_NIC=nat reject bash "$runner" "$work/new.iso" "$digest"
FIXTURE_DISK=/tmp/disk.vdi reject bash "$runner" "$work/new.iso" "$digest"
FIXTURE_CONTROLLER=yes reject bash "$runner" "$work/new.iso" "$digest"
[[ ! -s $FIXTURE_LOG ]]
FIXTURE_ATTACH=yes reject bash "$runner" "$work/new.iso" "$digest"
[[ $(cat "$FIXTURE_LOG") == attach ]]
: > "$FIXTURE_LOG"
bash "$runner" "$work/new.iso" "$digest"
[[ $(cat "$FIXTURE_LOG") == $'attach\nstart' ]]
[[ $(cat "$FIXTURE_MEDIA") == "$work/new.iso" ]]
echo 'Acceptance cold-boot mock tests passed'
