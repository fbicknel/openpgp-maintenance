# Boot builder prerequisite inventory

Living inventory: update with every newly discovered dependency. Distinguish observed, required, proposed and validated dependencies. Do not infer package availability from an existing workstation.

| Environment | Commands / capability | Candidate package | Purpose | Status |
|---|---|---|---|---|
| Ubuntu host | VBoxManage | VirtualBox (distribution/vendor package TBD) | VM provisioning | Observed; version pending |
| Ubuntu host | bash, awk | bash, awk provider | Verification scripts | Exercised |
| Ubuntu host | sha256sum, dd, cut, realpath, mktemp, basename, mkdir, rm | coreutils | ISO verification | Exercised |
| Ubuntu host | gpgv, gpg | gpgv, gpg | Vendor verification and release signing | Exercised |
| Ubuntu host | git | git | Source control | Exercised |
| Ubuntu host | sudo, lsblk, blkid, blockdev, findmnt, mount, umount, mountpoint | sudo, util-linux, mount | USB deployment | Exercised |
| Ubuntu host | diff | diffutils | Deployment read-back | Exercised |
| AlmaLinux build VM | Image construction tools | TBD | Build customized boot image | Pending selection |
| Acceptance VM | UEFI, disconnected networking | VirtualBox capabilities | Clean boot testing | Proposed |
| Offline runtime | cmp, pinentry-tty, mkfs.ext4, cryptsetup | diffutils, pinentry-tty, e2fsprogs, cryptsetup | Ceremony dependencies | Exercised with DVD installation in 0.1.4 |
| Offline runtime | gpg, gpgv, gpgconf | gnupg2 (verify package ownership) | Cryptography | Exercised |
| Offline runtime | ip, systemctl, rfkill (optional in 0.1.4) | iproute, systemd, util-linux or distro-specific provider | Network isolation | Exercised except rfkill availability unconfirmed |
| Offline runtime | bash, awk, coreutils, mount, losetup, blkid, findmnt, lsblk | Distro package mapping TBD | Bootstrap and media handling | Exercised |

## Installation acceptance requirements

- Provide separate check and install modes per environment; check mode must not mutate the system.
- Document supported OS versions, repositories, package mappings and minimum versions where justified.
- Installation must be idempotent, explicit about privileged changes, and fail closed on missing dependencies.
- Record installed package versions and repository provenance for builds.
- Test on clean Ubuntu and AlmaLinux VMs; run installer twice, verify prerequisites, then exercise actual build workflow. For nested VirtualBox testing, qualify nested virtualization or test host provisioning separately on physical hardware.
- Offline runtime dependencies must be incorporated into the authenticated image; no network package installation during ceremonies.
- Current inventory is preliminary, not a complete installation specification.

## Host qualification observations

VirtualBox 7.2.22r175245; guest type RedHat10_64 available. Host observed 30 GiB RAM, 22 logical CPUs, 511 GiB available disk. Proposed build VM: 8 CPUs, 8192 MiB RAM, dynamic 100 GiB VDI. Provisioner additionally uses sed (Ubuntu sed package). VM creation and guest installation not yet validated. No existing VMs are repurposed.

## Initial AlmaLinux build toolchain

Installed successfully on the minimal AlmaLinux 10.3 build VM using `sudo dnf install -y lorax lorax-lmc-novirt pykickstart xorriso`. Candidate versions observed in AppStream:

| Direct package | Observed available version-release | Purpose |
|---|---|---|
| lorax | 40.5.19-1.el10.alma.1 | Provides /usr/sbin/livemedia-creator |
| lorax-lmc-novirt | 40.5.19-1.el10.alma.1 | Non-virtualized Anaconda build dependencies |
| pykickstart | 3.52.13-1.el10.alma.1 | Kickstart validation |
| xorriso | 1.5.6-6.el10 | ISO manipulation |

DNF preview: 284 additional packages, 173 M download, 700 M installed size, no upgrades reported. Installation completion reported by operator. Exact installed versions and resulting RPM inventory pending verification. Toolchain functionality and sufficiency not yet qualified. Prefer --no-virt inside the dedicated build VM to avoid nested virtualization. Preserve pristine snapshot for later installer acceptance.

## Initial AlmaLinux build toolchain

Installed from AppStream: lorax and lorax-lmc-novirt 40.5.19-1.el10.alma.1.x86_64_v2; pykickstart 3.52.13-1.el10.alma.1.noarch; xorriso 1.5.6-6.el10.x86_64_v2. Lorax provides livemedia-creator; novirt enables non-virtualized construction; pykickstart validates Kickstart; xorriso manipulates ISO images.

Installation: `sudo dnf install -y lorax lorax-lmc-novirt pykickstart xorriso`. Preview: 284 packages, 173 M download, 700 M installed, no upgrades reported. Actual RPM count 704 versus baseline 419; discrepancy of one unverified. Installed versions confirmed with rpm -q. Sorted inventory saved in ~/build-baseline/rpm-toolchain.txt. Cold snapshot Pristine-10.3 taken before installation. Versions are observed baselines, not minimum constraints. Functional image construction pending. Non-virtualized build provisionally selected to avoid nested virtualization.


## Prototype 2 additions and observed dependencies

| Environment | Package / tool | Purpose | Status |
|---|---|---|---|
| Live filesystem | isomd5sum 1.2.5-3.el10.x86_64_v2 | Provides /usr/bin/checkisomd5 for initramfs media check | DVD and builder ownership confirmed; live image inclusion pending build |
| Live filesystem | dracut-live 107-11.el10.x86_64_v2 | Live boot hooks; local version-scoped backport required | DVD payload inspected; correction pending build |
| Build VM | isomd5sum / checkisomd5 | Independent embedded ISO checksum test | Exercised on Prototype 1 |
| Build VM | dracut / lsinitrd | Inspect actual generated initramfs | Exercised on Prototype 1 |
| Build VM | xorriso | Extract initramfs from ISO | Exercised on Prototype 1 |
| Build VM | e2fsprogs / debugfs | Read recovery image fstab without mounting | Required by Prototype 2 wrapper; execution pending |
| Build VM | rpm, rpm2cpio, cpio | Diagnose authenticated DVD package payloads | Exercised |
| Build VM and live filesystem | awk, grep, sed, coreutils | Guarded local patch and artifact checks | Required; new checks pending build |

The original DVD and builder RPMs remain unchanged. Version-scoped backport is a local build input, not a vendor package update. Reassess against future authenticated OS releases; do not silently carry the patch forward. Dedicated /tmp tmpfs configuration is required and must be verified at runtime.


## Development command prerequisites

GNU Make, Bash, Git, GnuPG (gpg, gpgv, gpgconf), coreutils and util-linux on the connected development workstation. Tests require temporary writable storage and use disposable keys. GitHub CLI (gh) and authenticated release-write access are required only for explicitly publishing signed toolkit releases; not for test, release construction, or deployment preparation. Make targets are not offline ceremony commands. Actual GitHub publication acceptance is pending.


## Prototype 3 acceptance checker

Existing runtime packages supply Bash, coreutils (stat), grep, awk, util-linux (findmnt, losetup, lsblk, swapon), iproute, systemd (journalctl), procps-ng (free), rpm and the seven required maintenance RPMs. Their commands were exercised manually in Prototype 2 except automated aggregation and exact checker invocation. No new network installation is intended. Verify the complete inventory in the next live build. The build wrapper uses cat, printf, chmod, cmp and ksvalidator to embed/validate the checker and debugfs to check a recovered image; recovery checker gate pending VM exercise.


Host console automation requires VBoxManage (observed VirtualBox 7.2.22), Bash, grep, and coreutils sleep/rm; keyboardputstring, keyboardputscancode and screenshotpng exercised manually. Make wrapper and exclusive screenshot creation remain pending real VM acceptance. Mock test requires no VirtualBox installation.


Verified host construction automation uses OpenSSH client (ssh/scp), Bash and GNU coreutils (sha256sum, mktemp, cp/mv, ln, stat, cmp, dirname/basename); builder uses SSH server, Bash, coreutils, sudo and the existing qualified build tools. An established verified host key and key-based builder login are prerequisites. The automation preserves interactive sudo authorization. Real deployment/build/export acceptance remains pending; mocked tests require no VM or SSH credentials.


The acceptance cold-boot wrapper requires existing VirtualBox CLI and known experimental VM configuration, Bash, GNU coreutils (realpath, sha256sum), grep and awk. The observed SATA slot key is "SATA-0-0"; remaining machine-readable keys are expected from VirtualBox and must be confirmed at actual acceptance. No changes to isolation settings are performed. Existing mock tests do not qualify actual VirtualBox behavior.


Grouped lifecycle commands require GNU Make (MAKECMDGOALS), Bash, VirtualBox CLI (showvminfo, controlvm acpipowerbutton/savestate, startvm), and coreutils sleep. ACPI shutdown depends on the guest responding to the virtual power button. The previously qualified acceptance startup wrapper remains responsible for verified ISO attachment. Actual state transitions and graceful shutdown behavior require real VM acceptance; mock tests exercise parsing and guards without requiring VirtualBox.


Legacy unprivileged SafeStart checks (blocked by current VMSEAL policy) require host Python 3, util-linux lsblk/findmnt (JSON output including mountpoints, major/minor and filesystem root) and UDisks2 udisksctl with existing local authorization. No root fallback or formatting. Device UUID/label/USB transport and actual mount options are checked; real mount behavior must be qualified on Ubuntu before enrollment. Mock fixture requires no physical USB.

## Planned chapter — Reproducing a SafeStart Linux host

The [qualification log](ROOT-VMSEAL.md) records experiments on one workstation. A checkout alone cannot reproduce its configuration. Maintain a private, reviewed installation record for each host and keep machine-specific values out of portable examples.

### Installation documentation

- Inventory packages, sources, versions and executable locations. Include virtualization, service accounts, permissions, installed components and runtime state that must be recreated after reboot.
- Document device-specific udev and Polkit configuration, rule ordering, activation, verification and rollback. Explain desktop automount behavior separately from authorization and raw device permissions. Preserve unrelated removable media behavior.
- Record local configuration changes alongside each development increment. Identify hard-coded assumptions and distinguish host requirements from build guest and offline runtime requirements.

### Distribution qualification

1. Start from a clean installation for each proposed Linux distribution and release. Map package names, desktop services, filesystem support and mandatory access controls. Document supported alternatives where needed.
2. Provide a read-only preflight. Report missing or unsafe prerequisites before enrollment or startup. Exercise missing dependencies and conflicting policy, repeat installation and reboot.
3. Use disposable hardware to verify policy after reinsertion, including denied unauthorized access, expected authorized operations and cleanup. Check unrelated media separately.
4. Run regressions and disposable end-to-end acceptance. Record results separately in a support matrix by distribution, release, desktop and package versions. Keep untested combinations pending. A successful build guest does not qualify its host distribution.

### Equipment checklist for the reference setup

Gather these items before starting. The current setup uses two laptops and four USB drives across the workflow. Count physical devices once, even when they contain several partitions. This is a packing list for the current setup, not a validated minimum for every deployment.

| Packed | Quantity | Equipment | When needed |
|---|---:|---|---|
| [ ] | 1 | Connected laptop with power supply and virtualization support | Build, test and prepare media |
| [ ] | 1 | Separate laptop with power supply, a bootable USB 3.1 or faster port matching the boot drive (recommended) and a way to isolate networking | Offline rehearsal and ceremony |
| [ ] | 1 | VMSEAL USB drive | SafeStart host integrity checks only. Keep it out of guests. |
| [ ] | 1 | AlmaLinux boot and toolkit USB drive (GPG-TOOLKIT) | Boot and supply the authenticated toolkit |
| [ ] | 2 | Individually distinguishable verification drives (GPG-VERIFY 1 and 2) | Prepare both, one at a time. Select one for a rehearsal. |
| [ ] | 1 | Independently printed trust record for the selected release | Offline verification |
| [ ] | As needed | Labels, compatible adapters and enough USB ports for simultaneous use | Check the physical layout before deployment |

**Drive recommendations.** Choose a fast USB 3.1 or better drive with enough space for the AlmaLinux image, toolkit and future growth. Use the matching high-speed port on the offline laptop. Small USB 2.0 drives are sufficient for VMSEAL and the two verification drives, provided each fits its full partition layout.

See [media deployment](../docs/MEDIA-DEPLOYMENT.md) and [offline rehearsal](../docs/CEREMONY.md) for connection order. Keep original master backups separate from disposable test media.

Before publishing the final chapter, verify minimum capacities, port counts and boot compatibility in a clean rehearsal. List additional disposable test media, backup destinations and hardware tokens by procedure, including which items can be reused and which must remain separate. Update counts when the workflow changes.
