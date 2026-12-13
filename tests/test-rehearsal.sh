#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
bash -n rehearse.sh
home=$(mktemp -d)
export GNUPGHOME="$home/keys"
mkdir -m 700 "$GNUPGHOME"
trap 'gpgconf --kill all || :; rm -rf -- "$home"' EXIT
# Exercise real inventory checks against synthetic digests in a temporary fixture.
mkdir "$home/0.1.4"
for f in bootstrap.sh ceremony.sh keyring.gpg verify-payload.sh verify-release.sh; do
    printf '%s\n' "$f" > "$home/0.1.4/$f"
done
sed '/^\[\[ \$# == 1 /,$d' rehearse.sh > "$home/functions"
for f in "$home"/0.1.4/*; do
    hash=$(sha256sum < "$f" | cut -d' ' -f1)
    sed -i -E "s/^[0-9a-f]{64}  ${f##*/}$/${hash}  ${f##*/}/" "$home/functions"
done
source "$home/functions"
check_release "$home"
touch "$home/0.1.4/.hidden"
if (check_release "$home"); then exit 1; fi
rm "$home/0.1.4/.hidden"
mv "$home/0.1.4/ceremony.sh" "$home/file"
ln -s ../file "$home/0.1.4/ceremony.sh"
if (check_release "$home"); then exit 1; fi
rm "$home/0.1.4/ceremony.sh"
echo changed > "$home/0.1.4/ceremony.sh"
if (check_release "$home"); then exit 1; fi
echo 'Public directory rejection checks passed'
cd "$home"
# Use isolated disposable unprotected CI keys. Real operator uses tty pinentry.
gpg() { command gpg --batch --pinentry-mode loopback --passphrase '' "$@"; }
generate
[[ $(wc -l < fingerprints.txt) == 4 ]]
command gpg --batch --verify challenge.sig challenge
command gpg --batch --decrypt challenge.gpg | cmp - challenge
echo altered >> challenge
if command gpg --batch --verify challenge.sig challenge; then exit 1; fi
echo 'Disposable rehearsal passed'
