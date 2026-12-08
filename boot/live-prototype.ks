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
shim-x64
gnupg2
pinentry-tty
cryptsetup
e2fsprogs
diffutils
iproute
%end
%post --erroronfail
systemctl set-default multi-user.target
mkdir -p /etc/systemd/system/getty@tty1.service.d
cat > /etc/systemd/system/getty@tty1.service.d/live.conf <<'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin root --noclear %I $TERM
EOF
%end
