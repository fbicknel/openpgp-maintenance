#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
repo=$PWD
bash -n publish-release.sh
work=$(mktemp -d)
export GNUPGHOME="$work/gnupg"
mkdir -m 700 "$GNUPGHOME"
trap 'gpgconf --kill all; rm -rf -- "$work"' EXIT
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
gpg --batch --passphrase '' --quick-generate-key 'Disposable publish test' ed25519 cert 1d
primary=$(gpg --with-colons -K | awk -F: '$1=="fpr" {print $10; exit}')
gpg --batch --passphrase '' --quick-add-key "$primary" ed25519 sign 1d
signer=$(gpg --with-colons -K | awk -F: '$1=="fpr" {f=$10} END {print f}')
gpg --export "$primary" > "$work/keyring.gpg"
mkdir "$work/src" "$work/bin"
cp "$repo/"{publish-release.sh,verify-payload.sh,release-build.sh,maintain.sh,mount-public.sh} "$work/src/"
git init -q "$work/src"
git init -q --bare "$work/remote.git"
cd "$work/src"
git config user.name 'Disposable publish test'
git config user.email 'publish@example.invalid'
git config user.signingkey "$signer!"
git config gpg.format openpgp
git config gpg.program gpg
git config "url.file://$work/remote.git.insteadOf" https://github.com/fbicknel/openpgp-maintenance.git
git add .
git commit -qm 'Disposable fixture'
bash release-build.sh 0.0.1 "$work/toolkit" "$signer"
hash() { sha256sum "$1" | cut -d ' ' -f1; }
manifest=$(hash "$work/toolkit/SHA256SUMS")
keyhash=$(hash "$work/keyring.gpg")
export PUBLISH_MARKER="$work/published"
cat > "$work/bin/gh" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
[[ $# == 15 && $1 == release && $2 == create && $3 == v0.0.1 && $4 == --repo && $5 == fbicknel/openpgp-maintenance && $6 == --verify-tag ]]
shift 10
for f in VERSION maintain.sh mount-public.sh SHA256SUMS SHA256SUMS.asc; do
    [[ ${1##*/} == "$f" && -f $1 ]]; shift
done
[[ $# == 0 ]]
touch "$PUBLISH_MARKER"
MOCK
chmod 700 "$work/bin/gh"
export PATH="$work/bin:$PATH"
args=(0.0.1 "$work/toolkit" "$work/keyring.gpg" "$manifest" "$keyhash" "$signer")
reject() {
    local expected=$1 output
    shift
    if output=$(bash publish-release.sh "$@" 2>&1); then
        echo 'Unexpected publication acceptance' >&2; exit 1
    fi
    grep -Fq "$expected" <<< "$output" || { echo "$output" >&2; exit 1; }
    [[ ! -e $PUBLISH_MARKER ]]
}
reject 'Explicit CONFIRM=YES required' "${args[@]}" NO
reject 'Existing annotated release tag required' "${args[@]}" YES
git tag -a v0.0.1 -m unsigned
reject 'Tag signature verification failed' "${args[@]}" YES
git tag -d v0.0.1 >/dev/null
git tag -s v0.0.1 -m signed
reject 'Signed tag must already be pushed' "${args[@]}" YES
git push -q "$work/remote.git" refs/tags/v0.0.1
reject 'Unexpected tag signer' 0.0.1 "$work/toolkit" "$work/keyring.gpg" "$manifest" "$keyhash" "$primary" YES
echo tampered >> "$work/toolkit/maintain.sh"
reject 'Payload mismatch' "${args[@]}" YES
cp maintain.sh "$work/toolkit/maintain.sh"
bash publish-release.sh "${args[@]}" YES
[[ -f $PUBLISH_MARKER ]]
echo 'Publication checks passed with disposable signing key, local remote and mock GitHub CLI'
