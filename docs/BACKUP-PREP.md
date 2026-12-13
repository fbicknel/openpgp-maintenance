# Rehearsal drive preparation

## Scope

The operator reported a stock 0.1.4 rescue rehearsal with final exit 0 and cryptsetup 2.8.6. The operator spot-checked the initial ceremony digest. Full offline comparison remains outstanding for the final cold rehearsal. Both public verification directories matched the local reference. The second partitions had GPT backup labels but no recognized LUKS header. This does not establish that their contents can be discarded.

Use only the two reviewed 2 GB test drives. Never attach original master backups for this test. No release, boot sector, partition table or production key changes are needed. This standalone review script is outside the signed 0.1.4 release. The helper writes one new file on a public verification partition. It does not unlock the encrypted partition or replace any version directory.

## Transfer once per revision

1. Keep THAT laptop offline and running. Leave its boot drive inserted. On the connected workstation, attach only the unused test drive. Use its public partition only. Cancel any unlock prompt. Confirm the device is unmounted.
2. From the reviewed, clean checkout run the following for drive 2 (serial ending 3218). Substitute 1 for drive 1 (ending 0386). Check the serial and destination before answering yes.

       bash stage-backup-tool.sh 2

3. Keep the printed-on-screen SHA256 available independently on this workstation. The helper refuses an existing p54. Stop on any error. Safely eject the unmounted device. On THAT laptop, remove any other unmounted test drive first. Keep the boot stick attached. Insert the carrier.
4. Run one command at a time. Confirm the device name of GPG-VERIFY. The example assumes sdb1 and the empty /tmp/v mountpoint from the rehearsal. Use the actual public partition. Never use partition 2 as the transfer source.

       lsblk -f
       mount -o ro,noload,noexec,nodev,nosuid /dev/sdb1 /tmp/v
       cp /tmp/v/p54 /tmp/p
       umount /tmp/v
       sha256sum /tmp/p

   Use a fresh private path if /tmp/p already exists. Compare all 64 digits with the independently reviewed workstation digest. Stop on a mismatch. Do not run code from the mount. Keep this RAM copy for the unchanged session. If the environment changes or the session ends, reassess isolation and authenticate a new copy.

## First hardware checkpoint — read only

    bash /tmp/p 2

Expect the correct serial, partition 2, GPT name, partition UUID and size, followed by a no-write result. For drive 1 use 1. Inspect the drives individually. Do not initialize either at this checkpoint. A missing command or metadata field requires diagnosis. Never weaken a check to get past a refusal.

## Later, separately authorized expendable-media rehearsal

Only after positive identification, owner confirmation of expendability and review of the dry run, use the same drive number with the additional argument `init`. This irreversibly initializes the existing second partition as LUKS2 and creates ext4 inside it. Use disposable credentials at the cryptsetup prompts only. Record the new LUKS UUID privately. Do not disconnect, move devices or start other disk tools during an operation. Device checks reduce mistakes and cannot prevent concurrent hotplug or another privileged process changing devices.

If the operation fails, stop. Inspect the device and mapping state. Do not rerun initialization. An interrupted format may have already created a valid encrypted container. Never use forced removal or automatic signature erasure.

After success confirm no mapping or mount remains, reconnect the drive and use the same number with `verify`. Match the LUKS UUID against the recorded value. This opens the mapping read-only, checks the ext4 signature and label, then closes it. Confirm closure and recheck the public verification release independently. Repeat with the second drive only after the first passes. No secret-key recovery is demonstrated here. A fresh boot remains necessary for final qualification.
