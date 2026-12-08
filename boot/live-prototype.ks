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
systemctl set-default multi-user.target
mkdir -p /etc/systemd/system/getty@tty1.service.d
cat > /etc/systemd/system/getty@tty1.service.d/live.conf <<'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin root --noclear %I $TERM
EOF
%end
