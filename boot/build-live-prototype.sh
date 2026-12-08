#!/usr/bin/env bash
set -euo pipefail
[[ $(hostname -s) == openpgp-build ]] || { echo 'Run only in dedicated disposable build VM' >&2; exit 1; }
[[ $EUID == 0 ]] || { echo 'Run with sudo' >&2; exit 1; }
root=$(cd -- "$(dirname -- "$0")" && pwd)
mountpoint -q /mnt/alma-dvd
for repo in BaseOS AppStream; do test -f /mnt/alma-dvd/$repo/repodata/repomd.xml; done
ksvalidator -v RHEL10 "$root/live-prototype.ks"
work=$(mktemp -d /var/tmp/openpgp-live.XXXXXX)
echo "Build workspace: $work"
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
    reuse=(--fs-image "$work/recovery.img")
fi
livemedia-creator "${reuse[@]}" --lorax-templates "$work/templates" --keep-image --make-iso --no-virt --ks "$root/live-prototype.ks" --tmp "$work" --resultdir "$work/result" --logfile "$work/build.log" --iso-only --iso-name openpgp-live-prototype.iso --project AlmaLinux --releasever 10 --volid OPENPGP_LIVE --extra-boot-args 'rd.live.ram=1'
echo "Prototype output: $work/result"
