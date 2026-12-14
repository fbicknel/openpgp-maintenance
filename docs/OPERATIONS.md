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

## 2. Prepare a new encrypted destination

See [the standalone test procedure](BACKUP-PREP.md). Hardware qualification starts with the read-only check.

- [ ] Disconnect original backups. Identify one expendable destination by physical label, capacity, model and available hardware identifiers. Never rely on a device letter alone.
- [ ] Review the proposed layout and a dry run. Reject internal, boot, mounted, ambiguous or protected media. Require explicit confirmation for this specific device before erasure.
- [ ] Initialize independently, enter credentials privately, close, physically reconnect and reopen. Record the device role and result separately from credentials.

## 3. Create and restore two disposable backups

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

Retain the four public fingerprints independently. Keep /tmp/gpg-rehearsal private in RAM for the next supervised step. An existing workspace is never replaced. A reboot loses this identity. No backup has yet been created. Do not import real keys or upload the workspace. See the subsequent p56 cold restores below.

## Phase IV • Disposable recovery card (p56)

Checkpoint, 13 December 2026. Owner reported 25 suites passing and successful
p55 public checks on both drives and disposable generation after reboot.
The laptop was powered off. That RAM identity is gone. The subsequent p56 rehearsal passed both saves and both
independent cold restores. See the [roadmap](ROADMAP.md) for the separate
workstation failure. Keep the original whole-device backups, tokens and
production material disconnected throughout. Never run prepare again here.

On the trusted workstation after review and regression, insert one locked,
unmounted test drive at a time. Run the matching command and wait for PASS.

    bash stage-backup-tool.sh 1 recovery
    bash stage-backup-tool.sh 2 recovery

Keep the identical p56 SHA256 independently. Only the public partition receives
the script. Each cold boot uses the authenticated stock rescue procedure above,
physical isolation, no host disks mounted, verified RAM and swap, and the
authenticated 0.1.4 diagnostic and DVD prerequisites once. Exit the diagnostic.
Check for ssh-keygen (openssh-clients) before generating. If missing, stop for
review of offline DVD availability. Never enable networking.

On each boot copy p56 from that drive's read-only GPG-VERIFY mount to /tmp/r,
unmount and release any loop, and compare all 64 digits of sha256sum /tmp/r
with the workstation record before execution. Reuse the RAM script that boot.
Automatic environment checks repeat without operator input.

### Boot one • create and save twice

Remove the test drive after unmount. Leave the boot USB attached.

    bash /tmp/r new

Use a unique nonempty rehearsal passphrase. Retain it privately. Independently
record all four fingerprints in C S E A order and the manifest SHA256.
Attach drive 1 alone. Check the displayed identity and manifest against the
record before confirming SAVE 1. Unlock twice for write and read-only readback.

    bash /tmp/r save 1

Only after PASS, exchange drives and repeat with SAVE 2.

    bash /tmp/r save 2

Wait for PASS and closed mapping before removal. Power off fully. Each drive
contains the same export, revocation certificate and challenge evidence under
rehearsal-1 inside its existing encrypted filesystem. No automatic replacement.
On failure stop, keep the generation session available, inspect mounts and
mappings before removal and preserve pending or completed directories. Do not
retry a write, erase media or proceed to the other drive after an error.

### Boots two and three • independent recovery

Use drive 1 alone on a fresh boot. Repeat the per-boot steps, then run

    bash /tmp/r restore 1

After read-only copy and relock, compare the full manifest digest with the
original independent record before typing MATCH. A self-consistent drive alone
cannot authenticate a backup. Check all four fingerprints against your record.
Require original signature verification, original ciphertext recovery, fresh
signing, local SSH signing and verification with the authentication subkey,
certification of a test UID in RAM, and revocation on a separate public copy.
No SSH connection is made. Record the final PASS and power off fully.

Repeat on another fresh boot with drive 2 alone and its own p56 copy.

    bash /tmp/r restore 2

Stop on any mismatch, unexpected prompt, cleanup error or missing PASS.
Record each outcome separately. The script cannot prove a cold boot or a
human comparison. CI uses unprotected test keys and directories. Physical
media, pinentry, protected-key behavior and rescue dependencies require owner
qualification. No production key operations are approved.

## Phase V • Signing renewal preview (p58)

First increment only. Keep both generation-one backups and the original
photograph. No production media, tokens or network. This exercise reads
both encrypted copies, extends the disposable signing subkey in RAM and
discards the result. No need to stage a script on drive 2.

1. After review on the trusted workstation, attach only locked, unmounted
   test drive 1. Run `bash stage-backup-tool.sh 1 preview`. This adds p58
   exclusively to its public partition. Retain the verified SHA256.
2. On a fresh isolated rescue boot repeat the per-boot checks from Phase IV.
   With drive 1 alone copy p58 to /tmp/r from the read-only public mount,
   unmount, and compare all 64 digits to the workstation digest. Run the
   authenticated 0.1.4 diagnostic once and require clean exit 0.
3. Run `bash /tmp/r preview`. Unlock drive 1. Compare all four fingerprints
   and the manifest digest with the original photo before typing MATCH.
   After the relock and exchange prompt, remove 1 and insert 2 alone.
   Press Enter and unlock 2. Both copies must validate and match before import.
4. Use the disposable OpenPGP passphrase when prompted. Expect original
   signature and ciphertext checks. Only the signing expiration should move
   later, to two years from the rescue clock. The candidate must recover
   in a separate empty keyring and pass the Phase IV functional checks.
   The compact final reference is for generation one. Keep the original photo.
5. Require PASS and exit 0. Remove the relocked drive and power off. On any
   error stop, inspect mounts and mappings before removal, and preserve both
   originals. No write, retry or repair is needed to complete cleanup.

Future write qualification requires separate review. Add a dated directory
on A exclusively, preserve the previous generation, and reject incomplete or
damaged copies. Test interruption and incorrect credentials on expendable
fixtures. Require an independent cold restore of A before allowing B to be
updated with the same verified candidate. Any failure leaves B untouched.
Then cold-restore B alone. A RAM preview cannot satisfy those requirements.

## Phase V • Drive 1 update and cold restore (p59)

For the disposable kit after both p56 cold restores and a successful p58
preview. Preserve the original photograph. Leave drive 2, production media
and tokens disconnected throughout. There is no command for updating drive 2.

**Stage once.** On the reviewed workstation checkout, attach only locked,
unmounted test drive 1. Run `bash stage-backup-tool.sh 1 update`. Verify
the serial, approve adding p59 to GPG-VERIFY and retain its independent
SHA256. Require verified unmount before moving the drive.

**Each boot.** Use the verified offline rescue and isolation procedure above,
skip mounting installed systems, confirm /tmp is tmpfs and identify drive 1.
Copy from the public partition on a read-only loop. Stop at any error.

    mkdir -m 700 /tmp/v
    mount -o loop,ro,noload,nodev,nosuid,noexec LABEL=GPG-VERIFY /tmp/v
    cp /tmp/v/{0.1.4/ceremony.sh,p59} /tmp/
    umount /tmp/v
    sha256sum /tmp/{ceremony.sh,p59}

Check both full digests against the independent 0.1.4 trust record and staging
reference. Run `bash /tmp/ceremony.sh` once. Require diagnostic success, exit
0 and clean unmount and loop release. Check the rescue date before renewal.

**First boot.** Run `bash /tmp/p59 update`. Unlock drive 1 for reading.
Compare the four fingerprints and digest to the original photo before MATCH.
The tool verifies the old ciphertext, renews only signing expiration in RAM
and exercises a separate copy of the export. Use the rehearsal passphrase.
Check the UTC date and photograph the entire NEW reference including the
dated directory, fingerprints and digest. Keep both photographs independently.
Only then type SAVE 1. Expect two more LUKS unlocks for writing and readback.

The tool rechecks the disk, original manifest and directory layout. It adds
a pending directory, verifies its contents, syncs and renames without replacement
to rehearsal-2-YYYYMMDD. It relocks, reopens read-only and compares both sets.
Require final PASS and exit 0. Record readback separately. Remove drive 1
after relock and power off fully. Readback alone does not qualify recovery.

**Second boot.** Repeat the per-boot procedure with drive 1 alone. Run
`bash /tmp/p59 restore`. The drive is read-only and relocked before import.
Compare ORIGINAL to the first photograph and the dated reference to the new
photograph before each MATCH. Require original ciphertext recovery, signing,
authentication, certification, revocation test, final PASS and exit 0.
Record results, remove the closed drive and power off. Stop here.

**Failure or interruption.** Stop on any mismatch, failed unlock, unexpected
prompt, missing PASS or cleanup error. Check mappings and mounts before removal.
Preserve both photos and all on-disk entries. Never retry an uncertain write,
remove pending data, reinitialize media or change drive 2. A completed rename
with uncertain readback needs read-only inspection. If a partial directory
remains the tool refuses further operations. Preserve drive 2 as the separate
recovery copy. Two directories on one filesystem share the risk of media loss.
CI simulates interruption and failed unlock. It cannot establish physical
power-loss behavior, hardware identity, passphrase prompts or cold boot.

## Phase V • Drive 2 copy and cold restore (p62)

Use only after drive 1 generation-two readback and independent cold restore
both passed. Use the two original reference photographs. Keep production
media and tokens disconnected. Attach only one test drive at any time.

**Stage once on the workstation.** With only locked, unmounted drive 2
attached, run `bash stage-backup-tool.sh 2 copy` from the reviewed checkout.
Check the serial and approve adding p62 to GPG-VERIFY. Keep the independent
digest. Require PASS and unmount. Drive 1 needs no new script.

**Both boots.** Follow the isolated stock rescue and RAM checks above. Skip
installed systems. Start with drive 2 alone alongside the boot medium.
Stop on any error.

    mkdir -m 700 /tmp/v
    mount -o loop,ro,noload,nodev,nosuid,noexec LABEL=GPG-VERIFY /tmp/v
    cp /tmp/v/{0.1.4/ceremony.sh,p62} /tmp/
    umount /tmp/v
    sha256sum /tmp/{ceremony.sh,p62}

Verify both full digests against independent references. Run the authenticated
`bash /tmp/ceremony.sh` once and require exit 0 and clean mount and loop cleanup.

**Copy boot.** Remove drive 2 after cleanup. Insert drive 1 alone.

    bash /tmp/p62 copy

1. Type PASS only to attest the prior p59 cold restore. Unlock drive 1
   read-only. Compare ORIGINAL and the dated generation with the corresponding
   photographs before each MATCH. Check all fingerprints, date and full digests.
2. Enter the disposable key passphrase as needed. The tool tests an isolated
   RAM copy, including old ciphertext, all four roles and revocation. Wait for
   reverse-video banner. Remove drive 1 and insert drive 2 alone. Do not type.
   The tool waits without a timeout while the first drive remains, the second
   is absent or its partitions are appearing. Ctrl+C cancels. Keystrokes during
   this wait are discarded. Wait for the actual LUKS prompt before typing.
3. Unlock drive 2 for read-only comparison of its original. Check the dated
   reference again against the drive 1 photograph before SAVE 2. Expect two
   more LUKS unlocks for writing and read-only verification. The original date
   and files are copied exactly. Neither renewal nor re-export is performed.
4. Require readback PASS and exit 0. Record separately. After relock remove
   drive 2 and power off fully. Leave drive 1 disconnected.

**Cold boot.** Repeat the per-boot procedure using drive 2 alone.

    bash /tmp/p62 restore

Compare both references to the same photographs before each MATCH. Require
functional checks, final PASS and exit 0. Record recovery separately, remove
the relocked drive and power off. Preserve both generations on each drive.

**Stop on failure.** Never continue to drive 2 after a source error. If a
write may have started, do not retry or remove partial data. Inspect mappings
and mounts before removal. Keep drive 1 safe. A failed or interrupted copy
requires review before any further writes. The tool cannot independently prove
a fresh boot, prior PASS or the operator's comparison to the photographs.

## Phase VI preparation • disposable passphrase change (p64)

One fresh boot. Use only disposable drive 2 with the stock rescue medium.
Keep drive 1, the original master backups and tokens disconnected. Have
both independent photographs available. Use a distinct nonempty NEW rehearsal
passphrase unrelated to production, LUKS and the OLD test passphrase.

**Stage once.** On the trusted workstation with drive 2 locked and unmounted,
run `bash stage-backup-tool.sh 2 passphrase`. Check the serial before approving
the public file addition. Require PASS and retain the digest independently.

**Offline.** Apply the isolated boot checks in section 1. Skip installed systems.
With drive 2 alone, copy both scripts to private RAM and unmount. Stop on error.

    mkdir -m 700 /tmp/v
    mount -o loop,ro,noload,nodev,nosuid,noexec LABEL=GPG-VERIFY /tmp/v
    cp /tmp/v/0.1.4/ceremony.sh /tmp/c
    cp /tmp/v/p64 /tmp/r
    umount /tmp/v
    sha256sum /tmp/{c,r}

Compare both full digests to the independent 0.1.4 trust record and staging
digest. Run `bash /tmp/c`. Require diagnostic success, exit 0 and cleanup.
Then run **once**.

    bash /tmp/r rehearse

Unlock with the drive 2 LUKS credential. After relock compare both complete
references with the photos before each MATCH. Never type credentials at
MATCH or a shell prompt. Do not photograph passphrase entry.

1. OLD opens the disposable OpenPGP material and original ciphertext.
2. At the change banner, follow Pinentry's requests for the existing and
   new passphrases. Use the same NEW test value for every new credential.
3. Use only NEW during export and recovery, including the local SSH signing
   prompt. Cancel on rejection or ambiguity. Never fall back to OLD here.

The script checks four protected keys, certificate bytes, fingerprints,
dates, historical decryption, all four roles and isolated revocation.
The operator must ensure OLD and NEW differ. A PASS alone cannot establish
what the operator typed. The independent keyring is in this same boot.
After PASS and exit 0, remove the locked drive and power off. On failure
inspect mounts and mappings before removal, preserve both copies and
power off to discard the partial RAM change. Report only stage and result.

**No updated backup is saved.** Both generations on both drives still
require OLD. LUKS unlock credentials are unchanged. Never discard the old
credential or attempt a production change on the strength of this preview.

## Phase VI preparation • save and cold-restore generation three (p66)

Use disposable drive 1 only. Leave drive 2, production media and tokens
disconnected. Have the first two photographs and OLD available. The p64
change existed only in RAM. Choose a distinct nonempty NEW rehearsal value
and keep it available privately for the cold restore. Never reuse a credential
that appeared on screen or any real credential.

**Stage once.** Run `bash stage-backup-tool.sh 1 persist` on the reviewed
workstation with drive 1 locked and unmounted. Confirm its serial before
adding p66 to the public partition. Retain its SHA256 independently and
require PASS and unmount.

**Each boot.** Use section 1 isolation checks, authenticated stock rescue,
no installed systems mounted and verified tmpfs. Check the UTC date. Attach
only drive 1 alongside the boot USB. Stop on errors.

    mkdir -m 700 /tmp/v
    mount -o loop,ro,noload,nodev,nosuid,noexec LABEL=GPG-VERIFY /tmp/v
    cp /tmp/v/0.1.4/ceremony.sh /tmp/c
    cp /tmp/v/p66 /tmp/r
    umount /tmp/v
    sha256sum /tmp/{c,r}

Check both full digests independently. Run `bash /tmp/c` and require
diagnostic success, exit 0 and clean unmount and loop release.

| Banner | What to enter |
|---|---|
| LUKS | Drive 1 disk credential only at the unlock prompt |
| LOCKED | Compare each complete reference to its photo before MATCH |
| OLD | Existing disposable OpenPGP credential |
| CHANGE | OLD to unlock, NEW for new and repeated entries in Pinentry |
| NEW | Only NEW, including the local SSH prompt |
| PHOTO | Photograph the date, four fingerprints and manifest digest. Type SAVE 1 only if ready |

Pinentry may repeat for multiple keys. C certifies, S signs, E decrypts
and A authenticates. Stop if NEW fails. Never type secrets at the shell,
MATCH or SAVE prompt. Keep passphrases out of photos.

**First boot.** Run `bash /tmp/r save`. After the first unlock, the script
relocks drive 1 before importing generation two. Compare both older photos.
Follow OLD, CHANGE and NEW. A separate keyring exercises the proposed export
before the PHOTO step. Confirm only if the UTC date is right and you used
a different NEW successfully. Unlock twice more for writing and readback.
Require PASS and exit 0. Preserve all three photos. Remove the relocked
drive and power off fully.

**Cold boot.** Repeat the per-boot procedure, then run `bash /tmp/r restore`.
Unlock LUKS once. Compare all three original references. Only generation
three is imported and only NEW should be needed for OpenPGP. Require original
ciphertext recovery, all four roles, certificate and revocation checks,
final PASS and exit 0. Remove the relocked drive and power off. Stop here.

**On failure** cancel, inspect mounts and mappings and preserve all entries.
Do not retry an uncertain write or delete pending data. Keep drive 2 untouched.
Both earlier generations still use OLD. A different export digest does not
prove the operator chose a different passphrase. No retirement is authorized.

## Phase VI preparation • copy generation three to drive 2 (p67)

Use only after the drive 1 generation-three cold restore passed. Have all
three independent photos and NEW available. Keep production media and tokens
disconnected. Use one disposable test drive at a time.

**Stage once.** On the workstation attach locked, unmounted drive 2 alone.
Run `bash stage-backup-tool.sh 2 mirror`. Confirm the serial, approve adding
p67 to GPG-VERIFY, require verified unmount and retain its digest.

**Both boots.** Use the section 1 offline checks and stock rescue boot.
Skip installed systems, verify RAM and attach drive 2 alongside the boot USB.

    mkdir -m 700 /tmp/v
    mount -o loop,ro,noload,nodev,nosuid,noexec LABEL=GPG-VERIFY /tmp/v
    cp /tmp/v/0.1.4/ceremony.sh /tmp/c
    cp /tmp/v/p67 /tmp/r
    umount /tmp/v
    sha256sum /tmp/{c,r}

Verify both full digests independently. Run `bash /tmp/c` once per boot.
Require successful diagnostics, exit 0 and clean unmount and loop release.

**Copy boot.** Remove drive 2 after cleanup. Insert drive 1 alone.
Run `bash /tmp/r copy`. Only enter PASS to attest the previous cold recovery.
Use LUKS for each disk and NEW for all OpenPGP prompts, including SSH.

1. Unlock drive 1 read-only. After relock compare each full reference to
   its own photo before MATCH. The script tests a separate RAM copy of the
   third export and checks the certificate and historical ciphertext.
2. At the reverse-video banner remove drive 1 and insert drive 2 alone.
   No typing is required during the wait. Ctrl+C cancels.
3. Unlock drive 2 read-only. Both prior generations must match. Compare the
   third photo again before SAVE 2. Unlock twice more for writing and
   read-only verification of all three generations. No new photo is needed.
4. Require final readback PASS and exit 0. Remove the relocked drive,
   power off fully and keep drive 1 disconnected.

**Cold boot.** Repeat the per-boot steps with drive 2 alone. Run
`bash /tmp/r restore`. Unlock, compare the same three photos and use NEW.
Require functional recovery, PASS and exit 0. Remove the relocked drive
and power off. Preserve OLD for the older exports and retain NEW separately.

Stop on any error. Inspect mappings and mounts before removal. Never modify
the source, retry an uncertain write or remove pending files. Preserve both
drives for review. A simulated transfer cannot establish physical recovery.
