#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
bash bundle-renewal.sh > "$tmp/p58"
bash -n "$tmp/p58"
if grep -Eq 'store_set|rw,|luksFormat|bind_drive write|run_drive' "$tmp/p58"; then exit 1; fi
grep -Fq 'flags=(--readonly)' "$tmp/p58"
grep -Fq 'opts=ro,noload,nodev,nosuid,noexec' "$tmp/p58"
sed '$d' "$tmp/p58" > "$tmp/lib"
bash bundle-rehearsal.sh | sed '$d' > "$tmp/gen"
cd "$tmp"
unset SSH_AUTH_SOCK SSH_AGENT_PID GPG_AGENT_INFO
export GNUPGHOME=$tmp/original
trap 'gpgconf --kill all || :; rm -rf -- "$tmp"' EXIT
source "$tmp/lib"
printf '%s\n' 'c 1 6' 's 1 3' 'e 1 3' 'a 1 3' > before
sed 's/s 1 3/s 1 5/' before > after
check_dates before after s
for change in 's/s 1 5/s 1 3/' 's/e 1 3/e 1 4/' 's/a 1 3/a 2 3/' '1d' 's/e 1 3/a 1 3/'; do
    sed "$change" after > bad
    if (check_dates before bad s); then exit 1; fi
done
mkdir a b
for f in "${files[@]}"; do echo "$f" > "a/$f"; done
(cd a && sha256sum "${files[@]}" > SHA256SUMS)
cp a/* b/
same_originals a b
echo changed >> b/challenge
if (same_originals a b); then exit 1; fi
(cd b && sha256sum "${files[@]}" > SHA256SUMS)
if (same_originals a b); then exit 1; fi
echo 'Date and mismatched backup refusal checks passed'
gpg() { command gpg --batch --pinentry-mode loopback --passphrase '' "$@"; }
(
    source "$tmp/gen"
    setup_agent
    generate
    pack
)
rm -rf original
work=$tmp/run
mkdir "$work"
read_set ready "$work/1"
read_set ready "$work/2"
preview "$work/1" "$work/2"
same_originals "$tmp/ready" "$work/1"
same_originals "$tmp/ready" "$work/2"
echo 'RAM renewal passed'
