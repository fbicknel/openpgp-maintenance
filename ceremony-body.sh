# Isolation checks precede package installation and media discovery.
# Physical isolation is required before running this authenticated script.
echo 'Disabling network management services...'
command -v systemctl >/dev/null || die 'Missing systemctl'
for unit in NetworkManager.service NetworkManager.socket systemd-networkd.service systemd-networkd.socket wpa_supplicant.service iwd.service bluetooth.service; do
    state=$(systemctl show -p LoadState --value "$unit") || die "Cannot inspect $unit"
    [[ "$state" == not-found ]] && continue
    systemctl mask --runtime --now "$unit" || die "Cannot disable $unit"
done
if command -v rfkill >/dev/null; then
    rfkill block all || die 'Cannot block radios'
fi
echo 'Disabling non-loopback interfaces...'
for iface in /sys/class/net/*; do
    [[ -e "$iface" ]] || die 'Cannot inspect interfaces'
    name=$(basename "$iface")
    [[ "$name" == lo ]] && continue
    ip link set dev "$name" down || die "Cannot disable $name"
done
bash "$work/maintain.sh" --check >&2
[[ $(findmnt -n -o FSTYPE --target /run/install/repo) == iso9660 ]] || die 'DVD repository not mounted as ISO9660'
[[ -d /run/install/repo/BaseOS/repodata && -d /run/install/repo/AppStream/repodata ]] || die 'DVD repositories missing'
packages=()
command -v cmp >/dev/null || packages+=(diffutils)
command -v pinentry-tty >/dev/null || packages+=(pinentry-tty)
command -v mkfs.ext4 >/dev/null || packages+=(e2fsprogs)
command -v cryptsetup >/dev/null || packages+=(cryptsetup)
if ((${#packages[@]})); then
    echo "Installing DVD prerequisites: ${packages[*]}"
    dnf --disablerepo='*' --repofrompath=base,file:///run/install/repo/BaseOS --repofrompath=app,file:///run/install/repo/AppStream --nogpgcheck -y install "${packages[@]}"
fi
for cmd in cmp pinentry-tty mkfs.ext4 cryptsetup gpg gpgv gpgconf blkid losetup mount umount; do
    command -v "$cmd" >/dev/null || die "Missing prerequisite: $cmd"
done
bash "$work/maintain.sh" --check >&2
mount_public() {
    local uuid=$1 label=$2 target=$3 dev loop
    dev=$(blkid -c /dev/null -t "UUID=$uuid" -o device) || die "Missing $label media"
    [[ -b "$dev" && "$dev" != *$'\n'* ]] || die "Ambiguous $label media"
    [[ $(blkid -p -s TYPE -o value "$dev") == ext4 ]] || die 'Unexpected filesystem'
    [[ $(blkid -p -s LABEL -o value "$dev") == "$label" ]] || die 'Unexpected label'
    mkdir "$target"
    loop=$(losetup --find --show --read-only "$dev")
    loops+=("$loop")
    mount -t ext4 -o ro,noload,nodev,nosuid,noexec "$loop" "$target"
    mounts+=("$target")
}
mount_public 1fc95c0a-ac88-4720-8e6a-c03c0221204f GPG-TOOLKIT "$work/toolkit"
# Exactly one approved verification drive must be present.
found=()
for uuid in 7a194d33-0374-4182-8b91-7ed94302c485 9bb5b0f6-5d79-4771-8476-bc7e6dc383fc; do
    if blkid -c /dev/null -t "UUID=$uuid" -o device >/dev/null; then found+=("$uuid"); fi
done
[[ ${#found[@]} == 1 ]] || die 'Connect exactly one approved verification drive'
mount_public "${found[0]}" GPG-VERIFY "$work/verification"
payload=$(bash "$work/verify-release.sh" "$work/toolkit/$version" "$work/verification/$version/keyring.gpg" "$manifest" "$keyhash" "$signer" "$version")
export GNUPGHOME="$work/gnupg"
mkdir -m 700 "$GNUPGHOME"
printf 'pinentry-program /usr/bin/pinentry-tty\n' > "$GNUPGHOME/gpg-agent.conf"
export GPG_TTY=$(tty)
echo 'PASS: authenticated release and ceremony prerequisites ready.'
echo 'Diagnostic rehearsal only; no production key operations implemented.'
read -r -p 'Press Enter to clean up and exit. ' _
