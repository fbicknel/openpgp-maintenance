# Offline OpenPGP operations manual

**Rehearsal edition.** Print this sheet with the [ceremony procedure](CEREMONY.md) and the independently retained trust record. Section 1 is the current diagnostic. Sections 2–5 describe future acceptance criteria. They do not authorize writing to a drive or handling production keys.

Date __________  Operator __________  Kit version __________  Result __________

## Equipment and custody

| Ready | Quantity | Item |
|---|---:|---|
| [ ] | 1 | Trusted connected workstation for obtaining and verifying materials |
| [ ] | 1 | Separate offline laptop with power supply, physical network isolation and a matching high-speed USB boot port |
| [ ] | 1 | Fast USB 3.1 or better boot/toolkit drive with room for the authenticated AlmaLinux DVD and toolkit |
| [ ] | 2 | Separately labeled encrypted backup drives A and B. Small USB 2.0 drives suffice if the full layout and retained generations fit |
| [ ] | Occasionally 1 | Spare C for media replacement, container changes or a credential transition needing new media |
| [ ] | 1 set | Printed instructions, independent trust record, device inventory and labels |

For the first diagnostic use the existing approved public verification partition on **one** drive only. Leave encrypted partitions locked. For write rehearsals use expendable test media in place of production A and B. Never use a sole recovery copy as test media. YubiKeys are unnecessary until token qualification.

## 1. Requalify the stock AlmaLinux rescue boot

- [ ] Locate the original trust record, authenticated AlmaLinux 10.3 x86_64_v2 boot kit and expected verification device. If identity or provenance is uncertain, stop. Do not redeploy over the accepted kit.
- [ ] Independently check vendor signature, ISO digest and the accepted boot regions before booting. Check the public partition identities against the private inventory.
- [ ] Disconnect networking and disable radios before boot. Boot rescue mode on the spare laptop and skip the installed system. Do not unlock internal disks.
- [ ] Inspect the following locally using trusted rescue commands. Identify the physical disks and their mount relationships, including mapped devices. Stop on an internal mount, persistent swap, uncertain zram backing or a non-tmpfs /tmp.

```bash
lsblk -o NAME,TYPE,SIZE,TRAN,FSTYPE,LABEL,MOUNTPOINTS
findmnt -o SOURCE,TARGET,FSTYPE
findmnt -n -o FSTYPE --target /tmp
cat /proc/swaps
ip -brief link
```

- [ ] Follow [the ceremony procedure](CEREMONY.md) for exactly one approved GPG-VERIFY partition. Use a read-only loop, copy the regular ceremony file to private tmpfs, unmount and detach the loop. Compare the entire copied file digest to the printed Ceremony SHA256 before executing the copy.
- [ ] Observe the isolation checks and any local DVD package installation. Stop on an unexpected source, device or prompt. Never connect the network to complete this step.
- [ ] Confirm the authenticated release readiness message and the diagnostic-only notice. Press Enter for cleanup. Immediately run `echo $?` and record the result.
- [ ] Require exit 0, no cleanup errors and no leftover ceremony mounts or loops. Check with `findmnt` and `losetup -a`. Record the result, then power off before removing the boot medium.

If any check fails, stop. Keep secret partitions locked. Record the failed stage and sanitized error. On incomplete cleanup, power off before removing media. A readiness message by itself is insufficient.

Boot verified ______  Isolation ______  Ceremony digest ______  Exit ______  Cleanup ______

Notes ___________________________________________________________________

## 2. Prepare a new encrypted destination (planned)

See [the standalone test procedure](BACKUP-PREP.md). Hardware qualification starts with the read-only check.

- [ ] Disconnect original backups. Identify one expendable destination by physical label, capacity, model and available hardware identifiers. Never rely on a device letter alone.
- [ ] Review the proposed layout and a dry run. Reject internal, boot, mounted, ambiguous or protected media. Require explicit confirmation for this specific device before erasure.
- [ ] Initialize independently, enter credentials privately, close, physically reconnect and reopen. Record the device role and result separately from credentials.

## 3. Create and restore two disposable backups (planned)

- [ ] Create one disposable certification identity and signing, encryption and authentication subkeys. Retain independent expected fingerprints, capabilities, expiration dates and test ciphertext.
- [ ] Write a complete backup to A. Close and disconnect it. Repeat separately for B using the same identity. Keep backup files inside encryption. Public verification partitions contain no secrets.
- [ ] For each drive, start a fresh offline boot with only that drive and the trusted boot kit. Use an empty private RAM-backed GnuPG home, with no original keyring, other backup or token available.
- [ ] Match fingerprints, roles and dates. Demonstrate certification on a disposable identity, signing and verification, decryption of previously prepared ciphertext and an authentication challenge. Verify recovery and revocation materials without revoking the identity.
- [ ] Confirm cleanup, power off and repeat from scratch for the other drive. Record separate results. A missing secret, cached credential dependency or inaccessible historical ciphertext is a failure.

A restore ______  B restore ______  Historical decryption ______  Cleanup ______

## 4. Roll forward one drive at a time (planned)

Verify both existing copies independently first. Add a complete dated generation to A without overwriting the old one. Disconnect, cold-restore and test A before authorizing any change to B. If A fails, leave B untouched. Once A passes, repeat for B. Keep both verified copies in separate locations. Multiple directories on a single device share its failure risk.

For physical replacement, prepare and independently verify C first. Keep the original pair until C passes. Replace one original and verify it before retiring the other. A change to an OpenPGP passphrase does not change an older export or a LUKS unlock credential. Review retention and retirement separately when temporary credentials remain usable. Deletion on flash is not proof of erasure.

## 5. Later chapters

- Existing identity maintenance, permanent credentials, public certificate updates and compatibility checks.
- Operational exports, YubiKey provisioning and independent verification of each token.
- Annual subkey renewal, five-year primary renewal, loss and disaster recovery.
- Sanitized inventory, release approval and media retirement. Never record passphrases, PINs, private keys or revocation material in the report.

## Current checkpoint — verification media and disposable identity

PR #54 owner reported 24 passing suites and successful initialization and read-only reopening of both test drives. No production keys or backups are required. The public-directory check and the disposable identity are separate operator steps. The script announces each operation. Stop on failure and preserve the error, never the passphrase.

On the trusted workstation use the idle test drive, with both partitions unmounted and its container locked. For drive 1 run `bash stage-backup-tool.sh 1 rehearse` from the clean reviewed checkout. Use 2 instead if appropriate. Confirm the serial before accepting the public write. Keep the displayed digest for independent comparison. This adds p55 alongside the release and leaves p54 unchanged.

On the still isolated laptop use the [transfer procedure](BACKUP-PREP.md) with p55 and a fresh /tmp/r. Confirm the public partition with lsblk first. For sdb1 and an existing empty /tmp/v, run individually:

    mount -o ro,noload,noexec,nodev,nosuid /dev/sdb1 /tmp/v
    cp /tmp/v/p55 /tmp/r
    umount /tmp/v
    sha256sum /tmp/r

Compare all digits with the reviewed workstation copy before running. Use this one RAM copy for the unchanged session. The following checks compare the five files inside the 0.1.4 directory against the retained record. They do not check historical versions or unlock either container.

    bash /tmp/r 1

After PASS and unmount, exchange the test drives, leaving the Samsung boot drive attached.

    bash /tmp/r 2

After both passes and successful unmount, remove the test drive. With only the boot medium attached, run once:

    bash /tmp/r new

Choose a nonempty disposable passphrase distinct from the LUKS passphrases and all real credentials. Keep it available privately for later recovery. GnuPG may prompt repeatedly. The fixed test identity has a five-year Ed25519 certification key and one-year signing, encryption and authentication subkeys. The script checks secret key roles and curves, signs and verifies a challenge, and verifies encryption and decryption. Authentication and certification challenge tests remain for recovery qualification.

Retain the four public fingerprints independently. Keep /tmp/gpg-rehearsal private in RAM for the next supervised step. An existing workspace is never replaced. A reboot loses this identity. No backup has yet been created. Do not import real keys or upload the workspace. The initial cold-boot qualification remains outstanding.
