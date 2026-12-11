#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
runner=$PWD/boot/host-build.sh
bash -n "$runner"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/bin" "$work/guest" "$work/output"
export FIXTURE_HOME="$work/guest" FIXTURE_ISO="$work/source.iso" FIXTURE_BUILD="$work/build-ran" FIXTURE_CORRUPT=no FIXTURE_HOST=openpgp-build
printf 'disposable ISO fixture\n' > "$FIXTURE_ISO"
cat > "$work/bin/ssh" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
[[ $* == *'BatchMode=yes'* && $* == *'StrictHostKeyChecking=yes'* && $* == *'ForwardAgent=no'* ]]
while [[ $1 == -o || $1 == -t ]]; do
    if [[ $1 == -o ]]; then shift 2; else shift; fi
done
[[ $# == 2 && $1 == openpgp-build ]]
export HOME="$FIXTURE_HOME"
bash -c "$2"
MOCK
cat > "$work/bin/scp" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
while [[ $1 == -o ]]; do shift 2; done
dest=${!#}
if [[ $dest == openpgp-build:* ]]; then
    dir=$FIXTURE_HOME/${dest#openpgp-build:}
    for ((i=1;i<$#;i++)); do cp -- "${!i}" "$dir"; done
else
    for ((i=1;i<$#;i++)); do
        src=${!i}
        [[ $src == openpgp-build:* ]]
        cp -- "$FIXTURE_HOME/${src#openpgp-build:}" "$dest"
    done
    if [[ $FIXTURE_CORRUPT == yes ]]; then
        printf X | dd of="$dest/prototype.iso" bs=1 count=1 conv=notrunc status=none
    fi
fi
MOCK
cat > "$work/bin/hostname" <<'MOCK'
#!/usr/bin/env bash
echo "$FIXTURE_HOST"
MOCK
cat > "$work/bin/id" <<'MOCK'
#!/usr/bin/env bash
[[ $* == '-un' ]]
echo builder
MOCK
cat > "$work/bin/ksvalidator" <<'MOCK'
#!/usr/bin/env bash
[[ $* == '-v RHEL10 live-prototype.ks' ]]
MOCK
cat > "$work/bin/sudo" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
source_path=/var/tmp/openpgp-live.Abc123/result/openpgp-live-prototype.iso
case "$1" in
    bash) [[ $2 == build-live-prototype.sh ]]; touch "$FIXTURE_BUILD";;
    cat) [[ $3 == "$source_path" ]]; cat "$FIXTURE_ISO";;
    cmp) [[ $3 == "$source_path" ]]; cmp "$FIXTURE_ISO" "$4";;
    sha256sum)
        [[ $3 == "$source_path" ]]
        hash=$(sha256sum "$FIXTURE_ISO"); printf '%s  %s\n' "${hash%% *}" "$source_path";;
    stat) [[ $5 == "$source_path" ]]; stat -c '%s' "$FIXTURE_ISO";;
    *) exit 1;;
esac
MOCK
chmod 700 "$work/bin/"*
export PATH="$work/bin:$PATH"
reject() { if "$@" >"$work/rejected" 2>&1; then echo "Unexpected acceptance: $*" >&2; exit 1; fi; }
reject bash "$runner" build
[[ ! -e $FIXTURE_BUILD ]]
FIXTURE_HOST=wrong-host reject bash "$runner" deploy
bash "$runner" deploy
bash "$runner" deploy
bash "$runner" build
[[ -f $FIXTURE_BUILD ]]
rm "$FIXTURE_BUILD"
bundle=("$FIXTURE_HOME"/openpgp-build-inputs/*)
[[ ${#bundle[@]} == 1 ]]
printf '\n# tampered\n' >> "${bundle[0]}/acceptance-check.sh"
reject bash "$runner" deploy
reject bash "$runner" build
[[ ! -e $FIXTURE_BUILD ]]
workspace=/var/tmp/openpgp-live.Abc123
out="$work/output/prototype.iso"
bash "$runner" export "$workspace" "$out"
cmp "$FIXTURE_ISO" "$out"
reject bash "$runner" export "$workspace" "$out"
cmp "$FIXTURE_ISO" "$out"
reject bash "$runner" export '/var/tmp/other' "$work/output/bad.iso"
reject bash "$runner" export '/var/tmp/openpgp-live.XXXXXX' "$work/output/placeholder.iso"
grep -Fq 'Replace the example workspace' "$work/rejected"
[[ ! -e $work/output/placeholder.iso ]]
FIXTURE_CORRUPT=yes reject bash "$runner" export "$workspace" "$work/output/corrupt.iso"
[[ ! -e $work/output/corrupt.iso ]]
grep -Fq 'checksum did NOT match' "$work/rejected" || grep -Fq 'FAILED' "$work/rejected"
[[ -z $(find "$work/output" -name '.openpgp-export.*' -print) ]]
echo 'Verified boot workflow mock tests passed'
