#!/usr/bin/env bash
set -euo pipefail
[[ $(hostname -s) == openpgp-build ]] || { echo 'Run only in dedicated disposable build VM' >&2; exit 1; }
[[ $EUID == 0 ]] || { echo 'Run with sudo' >&2; exit 1; }
root=$(cd -- "$(dirname -- "$0")" && pwd)
mountpoint -q /mnt/alma-dvd
for repo in BaseOS AppStream; do test -f /mnt/alma-dvd/$repo/repodata/repomd.xml; done
for tool in xorriso lsinitrd checkisomd5 debugfs; do
    command -v "$tool" >/dev/null || { echo "Missing build verification tool: $tool" >&2; exit 1; }
done
ksvalidator -v RHEL10 "$root/live-prototype.ks"
work=$(mktemp -d /var/tmp/openpgp-live.XXXXXX)
echo "Build workspace: $work"
# Embed a reviewed copy in the generated Kickstart without network or shared media.
checker="$root/acceptance-check.sh"
bash -n "$checker"
cp -- "$root/live-prototype.ks" "$work/live-prototype.ks"
{
    printf '\n%%post --erroronfail\nset -eu\n'
    printf 'mkdir -p /usr/local/bin\n'
    printf "cat > /usr/local/bin/acceptance-check <<'ACCEPTANCE_CHECK_EOF'\n"
    cat "$checker"
    printf '\nACCEPTANCE_CHECK_EOF\n'
    printf 'chmod 0755 /usr/local/bin/acceptance-check\n'
    printf 'bash -n /usr/local/bin/acceptance-check\n'
    printf '%%end\n'
} >> "$work/live-prototype.ks"
ksvalidator -v RHEL10 "$work/live-prototype.ks"
[[ $# -le 1 ]] || { echo "Usage: $0 [existing-ext4-image]" >&2; exit 1; }
source_templates=/usr/share/lorax/templates.d/80-rhel
cp -a -- "$source_templates" "$work/templates"
if [[ ! -f "$work/templates/live/x86_v2.tmpl" ]]; then
    cp -- "$work/templates/live/x86.tmpl" "$work/templates/live/x86_v2.tmpl"
    echo "Applied x86_64_v2 live template compatibility alias"
fi
reuse=()
if [[ $# == 1 ]]; then
    [[ -f "$1" ]] && [[ $(blkid -p -s TYPE -o value -- "$1") == ext4 ]] || { echo "Expected an ext4 filesystem image" >&2; exit 1; }
    cp --sparse=always --reflink=auto -- "$1" "$work/recovery.img"
    # Recovery skips Kickstart %post. Never reuse a pre-correction image.
    debugfs -R 'cat /etc/fstab' "$work/recovery.img" > "$work/recovery-fstab.txt"
    grep -Fx 'tmpfs /tmp tmpfs mode=1777,nosuid,nodev 0 0' "$work/recovery-fstab.txt" >/dev/null || {
        echo 'Recovery image lacks Prototype 2 tmpfs configuration; perform a fresh build' >&2
        exit 1
    }
    debugfs -R "dump /usr/local/bin/acceptance-check $work/recovery-checker" "$work/recovery.img"
    # Generated script includes one additional newline after the source.
    { cat "$checker"; printf '\n'; } > "$work/expected-checker"
    cmp -s "$work/expected-checker" "$work/recovery-checker" || {
        echo 'Recovery image lacks current acceptance checker; fresh build required' >&2
        exit 1
    }
    reuse=(--fs-image "$work/recovery.img")
fi
livemedia-creator "${reuse[@]}" --lorax-templates "$work/templates" --keep-image --make-iso --no-virt --ks "$work/live-prototype.ks" --tmp "$work" --resultdir "$work/result" --logfile "$work/build.log" --iso-only --iso-name openpgp-live-prototype.iso --project AlmaLinux --releasever 10 --volid OPENPGP_LIVE --extra-boot-args 'rd.live.ram=1'
# Inspect the actual ISO, not the builder's installed dracut modules.
iso="$work/result/openpgp-live-prototype.iso"
initrd="$work/verification-initrd.img"
xorriso -osirrox on -indev "$iso" -extract /images/pxeboot/initrd.img "$initrd"
lsinitrd "$initrd" > "$work/initrd-inventory.txt"
awk '$1 ~ /^-..[xs]/ && $NF == "usr/bin/checkisomd5" { found=1 } END { exit !found }' "$work/initrd-inventory.txt" || {
    echo 'Generated initramfs lacks executable checkisomd5' >&2
    exit 1
}
lsinitrd -f etc/systemd/system/checkisomd5@.service "$initrd" > "$work/media-check.service"
grep -Fx 'ExecStart=/usr/bin/checkisomd5 --verbose %f' "$work/media-check.service" >/dev/null
lsinitrd -f var/lib/dracut/hooks/cmdline/29-parse-livenet.sh "$initrd" > "$work/parse-livenet.sh"
grep -Fx 'command -v get_url_handler > /dev/null || . /lib/url-lib.sh' "$work/parse-livenet.sh" >/dev/null
if grep -Fx 'get_url_handler' "$work/parse-livenet.sh" >/dev/null; then
    echo 'Generated initramfs still contains the defective dracut invocation' >&2
    exit 1
fi
grep -E '[[:space:]]usr/lib/url-lib\.sh$' "$work/initrd-inventory.txt" >/dev/null
checkisomd5 --verbose "$iso"
echo "Prototype output: $work/result"
echo 'Static artifact checks passed; runtime acceptance and authentication remain required.'
# This is a host command, printed only after static verification succeeds.
printf '\nOn the Ubuntu host, from the repository directory:\n'
printf 'make boot-export WORKSPACE=%s OUT="$HOME/Downloads/gpg-ceremony/openpgp-live-%s.iso"\n' "$work" "${work##*.}"
