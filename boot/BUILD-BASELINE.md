# Initial build VM baseline

Accepted interactive installation: 2026-12-08 UTC. VirtualBox 7.2.22r175245, OpenPGP-Build, RedHat10_64, 8 vCPU, 8192 MiB RAM, dynamic 100 GiB disk, UEFI. AlmaLinux 10.3 x86_64_v2 authenticated DVD, Minimal Install, no add-ons, automatic partitioning, no encryption, default security profile, builder administrative user, root disabled (installation selections reported; Kickstart inspection pending). Hostname openpgp-build; Etc/UCT (UTC alias); NTP synchronized. Kernel 6.12.0-264.16.1.el10_3.x86_64_v2; 419 installed RPMs. Root 60.2 GiB (58 GiB available), home 29.4 GiB (29 GiB available), swap 7.9 GiB, EFI 600 MiB, boot 2 GiB. NAT DHCP; SSH active and sudo validation successful.

Host SSH forwarding exercised: `VBoxManage modifyvm OpenPGP-Build --natpf1 "ssh,tcp,127.0.0.1,2222,,22"` while powered off; `VBoxManage startvm OpenPGP-Build --type headless`; `ssh -p 2222 builder@127.0.0.1`. Host prerequisite: OpenSSH client. Guest prerequisite: openssh-server, active sshd (observed in minimal installation). Package ownership and versions pending inventory. Incorporate forwarding into eventual provisioning automation.

Preserve initial RPM inventory and installer Kickstart privately. Never commit password hashes or machine identifiers. Proposed build workspace /var/tmp, subject to toolchain qualification. No production keys in build VM.
