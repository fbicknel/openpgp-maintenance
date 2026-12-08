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
livemedia-creator --make-iso --no-virt --ks "$root/live-prototype.ks" --tmp "$work" --resultdir "$work/result" --logfile "$work/build.log" --iso-only --iso-name openpgp-live-prototype.iso --project AlmaLinux --releasever 10 --volid OPENPGP_LIVE --extra-boot-args 'rd.live.ram=1'
echo "Prototype output: $work/result"
