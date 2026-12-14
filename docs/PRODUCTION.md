# Move an existing OpenPGP identity to two encrypted USB drives

**Review draft • no production release yet • stop after section 1.**

The disposable tests proved recovery on the spare laptop. Release 0.1.4
ends at diagnostics. The p54–p67 tools handle practice data. Never point
them at a production source or use their hashes as production references.
Sections 2–8 specify the procedure the release must support. They cannot
yet be followed at the keyboard. Do not improvise missing commands.

## 1. Gather the kit and check readiness

Leave the original locked and disconnected. No reboot is needed for this list.

- [ ] THIS is the trusted workstation for public software, printed records
  and reference checks. THAT is the spare laptop with AC power, USB 3.1
  or better, radios disabled and network cables removed. Only THAT may
  open secret material. Leave YubiKeys and unrelated storage disconnected.
- [ ] One fast USB 3.1 or better boot drive with authenticated stock
  AlmaLinux 10.3 x86_64_v2 DVD and toolkit. Identify the boot drive and
  source separately. They may have the same model and capacity.
- [ ] Identify the existing encrypted source and another known recovery
  path. Record where each is kept privately. If only one copy survives,
  flag that fact for a preservation plan before proceeding.
- [ ] Two individually labeled small USB drives A and B. USB 2.0 is fine.
  Each has a public GPG-VERIFY partition and an encrypted destination
  partition. Confirm capacity after inventory. A third target is needed
  only if rolling replacement requires it to preserve two verified paths.
- [ ] Locate an independent record of the expected primary and subkey
  fingerprints, a known historical ciphertext with a way to check its
  plaintext, and credentials for the source. Keep secrets off the form.
- [ ] Identify who can authorize repurposing each practice partition.
  Preserve the original and every existing production recovery path.

**STOP here today.** No production source format has been confirmed.
No production unlock, erase, copy or print job is due. The next release
must first qualify a read-only inventory on disposable examples of each
supported layout. Inventory approval alone never permits a write.

## 2. Authenticate the kit and start each offline session

Before releasing these instructions, supply the exact signed version,
verified commands, expected output and cleanup for each operation below.
Rehearse the full printed sequence with equivalent disposable inputs.
Obtain separate owner approval for inventory and for migration. Resolve
the workstation decryption failure or document how the verified offline
environment handles all private operations independently of THIS.

1. On THIS, authenticate the vendor signing key independently and verify
   the signed checksum and exact ISO. Match the physical boot device,
   sector size, layout and four measured regions to the independent kit
   record. Check the ISO and EFI partition contents against authenticated
   media. Modified GPT hashes only establish a local baseline. Unallocated
   space is outside these measurements. Never adopt a new baseline on a mismatch.
2. Verify the release signature, signer, keyring and complete payload
   against independently approved values. Verify both public partitions
   separately. Print the kit record once per accepted kit revision.
3. On THAT, boot the verified USB into rescue mode. Skip mounting the
   installed system. At the rescue shell inspect the following once per boot.

```bash
lsblk -o NAME,SIZE,SERIAL,FSTYPE,LABEL,UUID,MOUNTPOINTS
findmnt
findmnt -n -o FSTYPE --target /tmp
cat /proc/swaps
ip -brief link
```

   Require no internal mounts, tmpfs for /tmp, no persistent swap and no
   external link up. For any zram swap verify no backing device using its
   corresponding sysfs backing_dev file. Stop if uncertain.
4. Insert only the designated verification drive alongside the boot USB.
   Identify it by serial and partition UUID. Use a read-only loop and
   ro,noload,nodev,nosuid,noexec. Copy the approved ceremony into private
   tmpfs, unmount and detach. Compare all 64 hex digits against the
   independent paper record before running the RAM copy. Authenticate the
   payload before use. Install prerequisites only from the verified DVD.
   Remove the verification drive after cleanup. Keep the authenticated
   tool in RAM for this session. Repeat this section after any reboot.

## 3. Inventory the original without changing it

- [ ] With both targets absent, match the original's serial, capacity,
  partition layout and LUKS UUID. Allow a whole-device container only
  when explicitly inventoried as such. Never select by label or /dev/sdX alone.
- [ ] Require read-only access at the block mapping and filesystem,
  with journal replay disabled. Stop on an unsupported or dirty filesystem.
  Classify exports, GnuPG home, both, or unknown. Never run source
  configuration, start its agents or import into the operator's home.
- [ ] Inventory public and secret components, including expired or retired
  decryption keys, revocation material and any ownertrust data. Identify
  token stubs, missing components, ambiguous duplicates and other identities.
  Record sizes and required free space including staging and growth.
- [ ] In isolated RAM, prove actual secret-key usability against independent
  fingerprints and historical ciphertext. Reconcile every discrepancy.
  Record only sanitized findings. Unmount, close and confirm removal.
- [ ] Review the inclusion list and exclusions with the owner. Stop for
  unsupported formats, missing history, insufficient RAM or undersized targets.
  Approve the exact migration procedure before preparing A or B.

## 4. Prepare destinations individually

Keep the source disconnected. Dry-run A alone. Match the physical label,
hardware serial, public UUID and private partition UUID. Reject mounted,
ambiguous, internal, boot or unexpected devices. Preserve the verified
public partition. Require device-specific confirmation before replacing
any rehearsal container. Use fresh production LUKS credentials and a
separate container per drive. Never reuse practice credentials. Reconnect,
unlock and verify the new container, filesystem, identity and usable space.
Close A and repeat for B alone. Record the new UUIDs. Formatting flash
does not guarantee erasure. Stop if prior contents have uncertain ownership.

## 5. Create one generation and save A

1. Reopen the approved source alone read-only. Recheck inventory. Stage
   one complete generation in private tmpfs. Preserve the existing key
   passphrases, fingerprint set, expirations and certificate preferences.
   No renewal, revocation, publication or token provisioning is part of migration.
2. Validate the exact file list and hashes. Test recovery from the staged
   bundle in a fresh RAM home using section 6. Close and remove the source.
3. Record the generation ID and full manifest SHA-256 independently
   **before writing**. Bind it to the approved fingerprints. Never derive
   the reference from a destination. Keep the reference offline.
4. Insert A alone. Confirm identity again and authorize this specific
   write. Require a new directory and refuse overwrite. Flush, unmount,
   relock and reopen read-only. Compare the complete inventory and every
   byte against the staged generation. Close and remove A. Record readback
   separately. End the session as in section 8.

## 6. Prove recovery from one drive

Start from power off for each physical recovery. Follow section 2 with
only the drive under test and the boot USB. No source, other backup,
token, cached passphrase or previous RAM home may supply missing material.

- [ ] Unlock the intended drive read-only. Compare the manifest to the
  independent reference before trusting its entries. Check exact inventory
  and all hashes. Restore into a new private RAM home.
- [ ] Compare full fingerprints and roles, dates, certificate and required
  historical keys. Prove E by decrypting known old ciphertext and comparing
  the result. Prove S by signing and verifying a fresh challenge. Prove A
  by signing and verifying a local SSH challenge without a network.
- [ ] Prove C on a throwaway RAM copy only. Check the revocation certificate
  against a separate public-only RAM copy. Never export the modified test
  copy, apply revocation to the working identity or publish anything.
- [ ] Require every expected check, cleanup and exit 0. Record the drive,
  generation and result. Finish section 8. A readback alone cannot pass.

## 7. Copy to B and accept the pair

Only after A passes cold recovery, load its verified generation read-only
into private RAM and compare with the original reference. Close and
remove A. Wait for B alone without accepting typed input. Recheck B's
identity and require explicit confirmation. Repeat section 5 step 4 for B
using exactly the same bytes. Never regenerate the export. Perform a
separate cold recovery of B under section 6. Retain the original unchanged.

Accept only when both rows on the recovery record pass for the same
generation. Store the drives in separate locations. Keep a copy of the
record with each and an independent master elsewhere. Keep credentials
separate. Any passphrase change or retirement requires a new decision.

## 8. End a session or handle a failure

Close the session's agents, mounts, encrypted mappings and loop devices.
Confirm cleanup with findmnt, lsblk and losetup -a against the startup
inventory. Remove closed data drives, power off fully and then remove
the boot USB. Never suspend. If cleanup fails, power off before removal.

On mismatch, cancellation, power loss, unexpected prompt or nonzero
exit, stop. Preserve the source, known-good copies and any partial
destination. Record only the stage, device role and sanitized error.
Do not retry a write, repair, delete or replace a reference. Inspect
read-only before deciding how to recover. A failed A blocks B.

## Paper records

Use the [kit sheet](KIT-RECORD.txt) and [recovery sheet](PRODUCTION-RECORD.txt).
Keep the kit sheet with
the independently trusted boot kit records. Duplicate the recovery sheet
only after checking the offline original. Add continuation rows for
historical keys when needed. Avoid moving secret files to THIS for printing.
