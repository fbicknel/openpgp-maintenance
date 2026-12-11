#version=RHEL10
# Experimental live image; no production secrets.
# Lorax controls installer display mode.
url --url=file:///mnt/alma-dvd/BaseOS
repo --name=AppStream --baseurl=file:///mnt/alma-dvd/AppStream
lang en_US.UTF-8
keyboard us
timezone Etc/UTC --utc
rootpw --lock
firewall --enabled
selinux --enforcing
services --disabled=NetworkManager,sshd
bootloader --location=mbr
zerombr
clearpart --all --initlabel
part / --fstype=ext4 --size=8192
shutdown
%packages
@core
kernel
dracut-live
isomd5sum
grub2-efi-x64
grub2-efi-x64-cdboot
grub2-pc-modules
grub2-tools
shim-x64
gnupg2
pinentry-tty
cryptsetup
e2fsprogs
diffutils
iproute
%end
%post --erroronfail
set -eu
for file in /usr/lib/grub/i386-pc/moddep.lst /usr/lib/grub/i386-pc/boot_hybrid.img /boot/efi/EFI/almalinux/gcdx64.efi /boot/efi/EFI/almalinux/shimx64.efi /boot/efi/EFI/almalinux/mmx64.efi /usr/share/grub/unicode.pf2; do
    test -s "$file" || { echo "Missing boot dependency: $file" >&2; exit 1; }
done
# Local, version-scoped backport of dracut-ng PR #1340.
# The DVD RPM contains a stray invocation before the library is sourced.
hook=/usr/lib/dracut/modules.d/90livenet/parse-livenet.sh
test "$(rpm -q --qf '%{VERSION}-%{RELEASE}' dracut-live)" = 107-11.el10
test "$(grep -Fxc 'get_url_handler' "$hook")" = 1
awk '/^get_url_handler$/ { if (getline > 0 && $0 == "command -v get_url_handler > /dev/null || . /lib/url-lib.sh") found=1 } END { exit !found }' "$hook"
sed -i '/^get_url_handler$/d' "$hook"
test -x /usr/bin/checkisomd5
# Dedicated tmpfs; do not rely on the RAM-backed root overlay alone.
if grep -Eq '^[[:space:]]*[^#[:space:]]+[[:space:]]+/tmp[[:space:]]' /etc/fstab; then
    echo "Unexpected existing /tmp fstab entry" >&2
    exit 1
fi
printf '\n%s\n' 'tmpfs /tmp tmpfs mode=1777,nosuid,nodev 0 0' >> /etc/fstab
systemctl set-default multi-user.target
mkdir -p /etc/systemd/system/getty@tty1.service.d
cat > /etc/systemd/system/getty@tty1.service.d/live.conf <<'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin root --noclear %I $TERM
EOF
%end
