#!/usr/bin/env bash
# Connected Ubuntu host only. The acceptance VM remains disconnected.
set -euo pipefail
export LC_ALL=C
umask 077
die() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
root=$(cd "$(dirname "$0")" && pwd)
files=(build-live-prototype.sh live-prototype.ks acceptance-check.sh)
host=openpgp-build
ssh_opts=(-o BatchMode=yes -o StrictHostKeyChecking=yes -o ForwardAgent=no)
# The established builder login shell is Bash. Quote each remote argument.
remote() {
    local tty=$1 script=$2 command
    shift 2
    printf -v command '%q ' bash -c 'set -euo pipefail; [[ $(hostname -s) == openpgp-build && $(id -un) == builder ]] || exit 1; cd "$HOME"; '"$script" bash "$@"
    if [[ $tty == yes ]]; then
        ssh "${ssh_opts[@]}" -t "$host" "$command"
    else
        ssh "${ssh_opts[@]}" "$host" "$command"
    fi
}
verify='dir=$1; manifest=$2
[[ -d $dir && ! -L $dir ]]
cd "$dir"
for f in build-live-prototype.sh live-prototype.ks acceptance-check.sh; do
    [[ -f $f && ! -L $f ]]
done
printf "%s\n" "$manifest" | sha256sum -c -'
inputs() {
    manifest=$(cd "$root" && sha256sum -- "${files[@]}") || die 'Cannot hash build inputs'
    bundle=$(printf '%s\n' "$manifest" | sha256sum)
    bundle=${bundle%% *}
    [[ $bundle =~ ^[0-9a-f]{64}$ ]] || die 'Invalid bundle digest'
    target=openpgp-build-inputs/$bundle
}
deploy() {
    local stage f
    local -a sources=()
    inputs
    stage=$(remote no 'mkdir -p openpgp-build-inputs
        [[ -d openpgp-build-inputs && ! -L openpgp-build-inputs ]]
        if [[ -e $1 || -L $1 ]]; then
            printf "present\n"
        else
            mktemp -d openpgp-build-inputs/.stage.XXXXXX
        fi' "$target")
    if [[ $stage != present ]]; then
        [[ $stage =~ ^openpgp-build-inputs/\.stage\.[A-Za-z0-9]{6}$ ]] || die 'Invalid remote staging path'
        for f in "${files[@]}"; do sources+=("$root/$f"); done
        scp "${ssh_opts[@]}" "${sources[@]}" "$host:$stage/"
        remote no "$verify" "$stage" "$manifest"
        remote no 'mv -T -n -- "$1" "$2"; [[ ! -e $1 ]]' "$stage" "$target"
    fi
    remote no "$verify" "$target" "$manifest"
    printf 'Verified deployed bundle: %s\n' "$target"
}
build() {
    inputs
    # Fresh build only; verify current local bytes against deployed inputs again.
    remote yes "$verify
        bash -n build-live-prototype.sh
        bash -n acceptance-check.sh
        ksvalidator -v RHEL10 live-prototype.ks
        sudo bash build-live-prototype.sh" "$target" "$manifest"
}
export_iso() {
    local workspace=$1 out=$2 stage tmp parent digest size actual cleanup
    [[ $workspace != /var/tmp/openpgp-live.XXXXXX ]] || die 'Replace the example workspace with the actual path printed by boot-build'
    [[ $workspace =~ ^/var/tmp/openpgp-live\.[A-Za-z0-9]{6}$ ]] || die 'Specify the exact workspace printed by boot-build'
    [[ -n $out && $out == *.iso && ! -e $out && ! -L $out ]] || die 'Specify a new ISO output pathname'
    parent=$(dirname -- "$out")
    [[ -d $parent ]] || die 'Output parent directory must exist'
    parent=$(cd -- "$parent" && pwd)
    out="$parent/$(basename -- "$out")"
    tmp=$(mktemp -d -- "$parent/.openpgp-export.XXXXXX")
    printf -v cleanup 'rm -rf -- %q' "$tmp"
    trap "$cleanup" EXIT
    # Keep the original ISO root-owned. The export copy is written as builder.
    stage=$(remote no 'mktemp -d openpgp-export.XXXXXX')
    [[ $stage =~ ^openpgp-export\.[A-Za-z0-9]{6}$ ]] || die 'Invalid remote export path'
    remote yes 'src=$1/result/openpgp-live-prototype.iso; stage=$2
        sudo cat -- "$src" > "$stage/prototype.iso"
        sudo cmp -- "$src" "$stage/prototype.iso"
        sudo sha256sum -- "$src" > "$stage/original.sha256"
        sudo stat -c "%s" -- "$src" > "$stage/original.size"' "$workspace" "$stage"
    scp "${ssh_opts[@]}" "$host:$stage/prototype.iso" "$host:$stage/original.sha256" "$host:$stage/original.size" "$tmp/"
    read -r digest actual < "$tmp/original.sha256" || die 'Cannot read original digest'
    [[ $digest =~ ^[0-9a-f]{64}$ && $actual == "$workspace/result/openpgp-live-prototype.iso" ]] || die 'Invalid original digest record'
    read -r size < "$tmp/original.size" || die 'Cannot read original size'
    [[ $size =~ ^[1-9][0-9]*$ ]] || die 'Invalid original size record'
    [[ $(stat -c '%s' -- "$tmp/prototype.iso") == "$size" ]] || die 'Transferred ISO size mismatch'
    (cd "$tmp" && printf '%s  prototype.iso\n' "$digest" | sha256sum -c -)
    # Atomic no-clobber publication within the destination filesystem.
    ln -T -- "$tmp/prototype.iso" "$out"
    printf 'Verified ISO: %s\nSHA256: %s\nSize: %s bytes\n' "$out" "$digest" "$size"
    if ! remote no 'rm -rf -- "$1"' "$stage"; then
        printf 'Warning: verified export retained; remote staging cleanup failed: %s\n' "$stage" >&2
    fi
    rm -rf -- "$tmp"
    trap - EXIT
}
case "${1:-}" in
    deploy) [[ $# == 1 ]] || die 'Usage: host-build.sh deploy'; deploy;;
    build) [[ $# == 1 ]] || die 'Usage: host-build.sh build'; build;;
    export) [[ $# == 3 ]] || die 'Usage: host-build.sh export WORKSPACE NEW_ISO'; export_iso "$2" "$3";;
    *) die 'Usage: host-build.sh deploy|build|export WORKSPACE NEW_ISO';;
esac
