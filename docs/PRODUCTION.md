# Move the existing identity to two encrypted drives

**Operator procedure • prod3 • hardware qualification pending.** Use this
procedure in order. Keep the signed 0.1.4 diagnostics and the separately
reviewed migration driver together. Never substitute a rehearsal script.
A successful build or diagnostic alone cannot qualify the new driver.

## 1. Equipment and preparation on THIS

- Trusted workstation THIS and spare offline laptop THAT on AC power.
  Use the verified stock AlmaLinux 10.3 x86_64_v2 DVD/toolkit on the
  fast Samsung USB and a matching USB 3.1 or faster port.
- Locked original Samsung whole-device LUKS backup, plus another known
  recovery path. Preserve both throughout. Do not attach the original
  to THIS. Leave unrelated media and YubiKeys disconnected.
- Two small USB sticks. **Drive 1 = A** and **drive 2 = B** on earlier sheets.
  Each must still hold the completed three-generation practice layout.
  Replacing partition 2 destroys that stick's rehearsal data. Leave the
  GPG-VERIFY partition and partition table intact.
- Independent trust record for the boot kit, known primary and S/E/A
  fingerprints and dates, revocation certificate and original
  SHA256SUMS for the five-file export. Have the old rehearsal
  disk credentials and two fresh independent production disk credentials.
  Never record passphrases on these sheets.

**Deployment gate.** Review the exact branch and its CI results. Approve
the migration tool digest independently of the USB. Use the offline
AlmaLinux host for all private operations. Ubuntu decrypt-after-import
remains unqualified. Test the device transitions on equivalent expendable
media before approving live writes. No hardware result is implied here.

Use the trusted checkout on THIS. Compare the physical boot serial,
geometry and partition layout to the independently retained kit record.
Verify the vendor signature and ISO, then compare the four measured
regions with the accepted baseline. From the trusted local release
directory verify the pinned release manifest, keyring, signer and ceremony
against the original record. The following checks use the original
directory layout. Stop on any mismatch, missing reference or nonzero exit.

```bash
cd ~/Downloads/gpg-ceremony
gpgv --keyring "$PWD/almalinux-10-vendor.gpg" CHECKSUM
sha256sum AlmaLinux-10.3-x86_64_v2-dvd.iso
lsblk -d -o NAME,SIZE,MODEL,SERIAL
```

Require independently pinned AlmaLinux 10 key
EE6DB7B98F5BF5EDD9DA0DE5DEE5C11CC2A1E572 and the exact signed DVD
entry. Select the whole boot disk by serial, never a remembered letter.
With only the boot USB attached and all its partitions unmounted, run
the following in Bash. The sector counts apply only to this 512-byte,
250626566-sector kit. Compare every result to the original boot record.

```bash
read -rp 'Boot serial: ' BOOT_SERIAL
export BOOT_SERIAL
(
  set -eo pipefail
  d=$(lsblk -dnro NAME,TRAN,SERIAL | awk -v s="$BOOT_SERIAL" '$2=="usb" && $3==s {print "/dev/"$1}')
  [[ -b $d && $(sudo blockdev --getss "$d") == 512 &&
     $(sudo blockdev --getsz "$d") == 250626566 ]]
  for pair in "0 64" "64 21127492" "21127556 17920" "250626503 63"; do
    read -r start count <<< "$pair"
    sudo dd if="$d" bs=512 skip="$start" count="$count" status=none | sha256sum
  done
)
cd ~/Downloads/openpgp-maintenance-0.1.4
sha256sum toolkit/SHA256SUMS verification/{keyring.gpg,ceremony.sh}
(cd toolkit && gpgv --status-fd 1 --keyring "$PWD/../verification/keyring.gpg" SHA256SUMS.asc SHA256SUMS && sha256sum -c SHA256SUMS)
```

Require VALIDSIG for the pinned signer and primary. GPT hashes are local
baselines. Unallocated space is outside the checks. Remove the boot USB.
Prepare the local profile from your independent inventory. These are
identifiers, never passwords. The practice fingerprint is the original
disposable C fingerprint. Use uppercase unspaced fingerprints.

```bash
cd ~/project/openpgp-maintenance
read -rp 'Original whole-drive serial: ' MASTER_SERIAL
read -rp 'Original LUKS UUID: ' MASTER_UUID
read -rp 'Original ext4 UUID: ' MASTER_FS
read -rp 'Disposable primary fingerprint: ' PRACTICE_FPR
export MASTER_SERIAL MASTER_UUID MASTER_FS PRACTICE_FPR
set -o pipefail
bash bundle-production.sh | sha256sum
```

Keep this terminal open with the exported identifiers. Preview and print
on THIS with the trusted default Letter printer. Check the preview first.
The programs never submit a job without --print. The printout combines
the four USB serials and public C/S/E/A fingerprints with the
two RAM checks, release references and the four retained boot-region hashes.
It does not establish the provenance of your local trust record or replace
checking the disk geometry. Compare it with the independent inventory.

```bash
bash print-record.sh kit
bash print-record.sh kit --print
```

For just the four public fingerprints, use `bash print-record.sh keys --print`
without setting up the device profile. Keep the original records.
No private key export or disk unlock is needed to print either sheet.

Connect drive 1 alone
to THIS, leave both partitions unmounted and encrypted data locked.
Run the first command. Check readback and all 64 digits. Remove drive 1 and
repeat with drive 2 alone using the second command.

```bash
bash stage-backup-tool.sh 1 production
bash stage-backup-tool.sh 2 production
```

The public copy contains identifiers. No private files belong there.
Leave prod1 and prod2 untouched. An existing prod3 blocks staging. Investigate instead of overwriting.

## 2. Start each cold session on THAT

Disconnect cables and disable radios. Boot the authenticated USB into
rescue mode, skip mounting the installed system and enter the shell.
**First boot for inventory (section 3) — insert drive 1 now.**
Leave drive 2 and both original backups disconnected.

For a cold recovery (section 6), insert only the drive being recovered
alongside the boot USB. Use drive 1 for the first recovery and drive 2
for the second. Both have the same GPG-VERIFY label. Check the UTC clock
and mounts. Compare full serials with USB SERIALS on the printed kit sheet.

```bash
date -u
lsblk -o NAME,SIZE,SERIAL,LABEL,UUID,MOUNTPOINTS
findmnt
findmnt -n -o FSTYPE --target /tmp
cat /proc/swaps
ip -br link
```

Require tmpfs, no internal mounts, no external interface up and no
persistent swap. For zram require backing_dev to be none. Verify exactly
one GPG-VERIFY partition belongs to the intended serial. Run once per boot.

```bash
umask 077
mkdir /tmp/v
mount -o loop,ro,noload,nodev,nosuid,noexec LABEL=GPG-VERIFY /tmp/v
cp /tmp/v/0.1.4/ceremony.sh /tmp/c
cp /tmp/v/prod3 /tmp/p
umount /tmp/v
sha256sum /tmp/{c,p}
```

Check both full digests against the independent kit sheet. Stop before
execution if either differs. Leave the verification drive connected.

```bash
bash /tmp/c
echo $?
```

Require authenticated release readiness, diagnostic notice, Enter for
cleanup and exit 0. Inspect findmnt and losetup -a for leftovers. The
diagnostic installs prerequisites from the verified DVD only. Define
this shortcut once per boot.

```bash
p() { bash /tmp/p "$@"; }
```

Run each following command separately. Wait for final PASS and exit 0
before continuing. In prod3, confirmation words are visible as you type. Passwords and
passphrases remain hidden. Older prod2 copies hide confirmation words. Enter disk credentials
only at cryptsetup, key credentials only at OpenPGP or SSH prompts.

**Fresh boot with prod3:** Skip the upgrade instructions below. Go to
section 3 and start at step 1. Your verified driver is /tmp/p.

### Same session only — upgrading from prod1 to prod3

Keep the same isolated session only if section 2 passed and isolation
has been maintained. Confirm the original relocked and unmounted, then
remove it. On THIS, use the same exported identifiers from section 1,
print the updated kit sheet and stage prod3 on each small drive in turn.
Compare both staging digests with the new sheet. No change to the 0.1.4
ceremony or either private partition is required.

On THAT insert drive 1 alone alongside the boot drive, check its serial,
and use the existing empty /tmp/v mount point. Stop on any error.

```bash
mount -o loop,ro,noload,nodev,nosuid,noexec LABEL=GPG-VERIFY /tmp/v
cp /tmp/v/prod3 /tmp/p2
umount /tmp/v
sha256sum /tmp/p2
```

Compare all 64 digits with the new prod3 digest before switching commands.

```bash
p() { bash /tmp/p2 "$@"; }
```

Remove drive 1 and reconnect original backup 1 alongside the boot drive.

```bash
lsblk -d -o NAME,SIZE,SERIAL
```

Match both full serials to Boot drive and Original backup 1 on the printed
kit sheet. Stop on a mismatch. Device letters may change.
Go directly to the numbered list in section 3. The source is already
connected. Start at step 1 unless the earlier successful inventory is
still available for comparison. Only then may you skip to step 2.

## 3. Identify and test the source backup

After section 2, remove drive 1. Leave the AlmaLinux boot drive connected.
Insert **original backup 1**, the 128 GB Samsung encrypted production
backup selected by MASTER_SERIAL in section 1. Keep original backup 2
and both small drives disconnected. On THAT run `lsblk -d -o NAME,SIZE,SERIAL`
and match both full serials to Boot drive and Original backup 1 on the kit sheet. Stop on
a mismatch. Keep both original backups off online hosts.

You decide whether to run each command. There is no separate approval
command. Neither step authorizes erasing a drive or writing a backup.

1. Run the following command exactly as shown, with lowercase letters.

   ```bash
   p inventory
   ```

   If you see `STOP: Invalid operation`, the argument check failed before
   disk access. Run `type p` to check the shortcut. It must forward
   `"$@"` in double quotes. With the verified RAM copy, use
   `bash /tmp/p inventory` after a fresh boot or `bash /tmp/p2 inventory`
   only after the same-session upgrade. If the direct command fails,
   stop. Correct the shortcut before running any later command.

   At the disk unlock prompt enter original backup 1's
   LUKS credential. Keep filenames private. PASS confirms the scan and
   cleanup only. Leave the relocked source connected.
2. For the original five-file backup, expect one .rev, SHA256SUMS,
   public-key.asc, secret-key.asc (or secret-key.ac) and secret-subkeys.asc.
   No test message or file numbers are needed. Keep original backup 2 offline.
3. Run `p inspect`. Unlock original backup 1. After closing the drive,
   prod3 checks that SHA256SUMS covers each of the four files exactly
   once and that the contents match. This detects inconsistency. The
   checksum list travels with the files and cannot authenticate their origin.
   If asked for file numbers on this layout, stop and check the driver.

   Enter the existing OpenPGP credential when prompted. Compare all
   C/S/E/A fingerprints and expirations with independent records.
   Type MATCH only on full agreement. The driver checks the fingerprint
   sets in the separate public and subkey exports, then encrypts a fresh
   challenge for E and checks decryption automatically. This inspection
   challenge is discarded with the RAM session. Check the remaining key
   tests in section 6. This is not a cold restore.

   **Other layouts only.** For a previously reviewed source without these
   export markers, the manual selection path requires a full secret export
   or pubring.kbx with adjacent private-keys-v1.d, an armored revocation
   certificate and a known ciphertext. Enter their displayed numbers in
   that order. In addition to fingerprint checks, compare the decrypted
   plaintext SHA-256 to its independent reference before typing MATCH.
   If any required item is missing or ambiguous, stop.
4. Require PASS. Disconnect relocked original backup 1. Both new backups will include all regular
   files, including hidden files, historical material and ownertrust data.
   No ownertrust or source configuration is activated automatically.

Supported scope is the locally identified whole-device LUKS/ext4 source
labeled GPG-BACKUP1. The tool accepts up to 2048 entries and 64 MiB of
regular data, with ordinary ASCII names, spaces and a limited punctuation
set. Links, sockets and special files stop the scan. Provide ample free
tmpfs and at least 128 MiB free target space. Contents and paths are
preserved. This is not a filesystem image or metadata backup.

Only the selected single Ed25519 C/S/A and cv25519 E identity is
functionally qualified. The tool pins the primary and signer included
in the original release record. Additional required identities, old
decryption keys, missing revocation material, token-only keys, a keyboxd
database or divergent exports require separate review before any erase.
Never infer usability of a historical key from a successful file copy.

## 4. Repurpose drive 1 and drive 2 individually

Have the [recovery sheet](PRODUCTION-RECORD.txt) ready. On THIS, print a blank
with `lp docs/PRODUCTION-RECORD.txt` from the repository root.

Keep both original backups disconnected. Complete all rows for drive 1, then repeat for drive 2 alone.
Read each row separately. **Only init may destroy a practice partition.**
Require explicit owner approval for each. If you cannot positively identify
the practice data and disk, stop. Do not use these commands on a replacement
kit or on a partially prepared destination.

| Operation | drive 1 | drive 2 |
|---|---|---|
| Verify three practice sets read-only using the old disk password | `p check 1` | `p check 2` |
| Repeat verification and replace partition 2 | `p init 1` | `p init 2` |
| After PASS, unplug, reconnect and check the fresh disk | `p empty 1` | `p empty 2` |

Match the serial to the kit sheet. Check the old LUKS UUID and partition
identity. Type `ERASE` at the visible prod3 prompt. If you are finishing
an existing prod2 session, follow its hidden prompt for `ERASE GPG-BACKUP1`
or `ERASE GPG-BACKUP2`. At cryptsetup's confirmation type `YES`.

Enter a fresh LUKS passphrase for this drive twice to set and verify it.
The third prompt unlocks the new container so the tool can create the
ext4 filesystem. Enter the same new passphrase again. After init reports PASS, check exit 0.

1. On the recovery sheet, enter the full new UUID in the LUKS UUID
   blank under 1 (A) or 2 (B). Keep the private partition UUID in its
   own field. You can retain a cropped photo of the drive number and
   new UUID with the sheet to avoid transcription.
2. Confirm the encrypted mapping is closed and the small drive is
   unmounted with `lsblk`. Leave the boot drive connected. Physically
   unplug the small drive and plug the same one back in. No reboot.
3. Run `p empty 1` for drive 1 or `p empty 2` for drive 2. Compare
   the displayed serial and LUKS UUID with your records. Only prod2 asks for DEVICE
   during this empty check. Unlock with the new disk passphrase. Require empty verification
   PASS and exit 0. Do not run init again if this check fails.

Check the profile below against lsblk on first use.

| Drive | Public UUID | Partition 2 PARTUUID |
|---|---|---|
| drive 1 | 7a194d33-0374-4182-8b91-7ed94302c485 | 2a317382-fcd3-4743-b72a-aac379005ad4 |
| drive 2 | 9bb5b0f6-5d79-4771-8476-bc7e6dc383fc | e0a398ab-757f-4297-851b-6abaf12d514d |

## 5. Migrate to drive 1

Remove drive 2. Connect original backup 1 alone alongside the boot USB. Run
`p migrate`. Repeat the comparisons in section 3.
For the five-file layout prod3 creates one new challenge for this migration.
It saves its ciphertext and expected digest in the generation alongside
the unchanged original files. Neither original backup is modified.
After the tests, capture the complete GENERATION 1 line before typing
RECORDED. This value exists only on THAT. Frame just the label and 64
hex digits, excluding all prompts and other screen contents. Keep the
original offline reference. If using a trusted camera with sync disabled,
print the cropped image on THIS with the following command, substituting
its local filename. Check legibility and all digits against THAT. Attach
it to the [recovery sheet](PRODUCTION-RECORD.txt). Do not use OCR as
the reference or attach a network printer to THAT.

```bash
lp -o fit-to-page generation-1.jpg
```

The generation digest covers sorted names, directories and all file
hashes, including the selections and any saved challenge. It is computed from the RAM bundle. Never replace it with one
obtained from a backup.

At the reverse-video exchange prompt remove relocked original backup 1 and insert
drive 1. No typing during the wait. Ctrl+C cancels. Verify DEVICE. Unlock drive 1
read-only to check it is empty. Check the displayed identity before
typing SAVE 1. Unlock for write, then again for read-only comparison.
Require readback PASS and exit 0. Record readback only. Follow section 8.

## 6. Cold recovery

Start from power off with the boot USB alone. Follow section 2 and
insert the drive being tested at the rescue shell. Use `p restore 1` for drive 1 or `p restore 2` for drive 2.
Verify DEVICE, unlock read-only, compare the entire generation digest
against the original reference and type MATCH. The tool closes the
disk and tests a new RAM copy. Require all of the following.

- [ ] Complete inventory and expected fingerprints and dates. Type MATCH.
- [ ] E decrypts the saved migration challenge with the correct subkey.
  Both drives must pass the automatic digest comparison without creating
  another challenge. This does not prove decryption of older messages.
  Only for the manual selection path, check the historical plaintext
  SHA-256 and type MATCH.
- [ ] S signs and verifies a fresh random challenge.
- [ ] A passes local SSH signing and verification. Use its OpenPGP credential.
- [ ] C certifies a temporary UID in RAM. The revocation certificate
  revokes only a separate public RAM copy.
- [ ] Final functional recovery PASS, cleanup and exit 0. Record separately.

## 7. Copy the verified generation to drive 2

Only after drive 1 passes section 6, leave drive 1 connected in the same isolated
session. Run `p copy`. Type PASS to attest that independent recovery.
The tool reopens drive 1, checks the reference and repeats the functional
proof. Exchange drive 1 for drive 2 only at the wait banner. Follow the same DEVICE,
empty check and readback sequence with SAVE 2. Power off per section 8.
Cold recover drive 2 under section 6, then power off.

Accept only after two independent cold recoveries of the same generation.
Preserve both original backups. Store drive 1 and drive 2 separately, each with a checked
recovery sheet. Keep an independent master and the kit record elsewhere.
Keep all passwords separate. No credential change or retirement is implied.

## 8. Cleanup and failures

Immediately after each operation, `echo $?` must show 0. Check
`lsblk`, `findmnt` and `losetup -a` against the initial inventory.
Require closed mappings and no leftover data mounts. Remove the closed
data drive. Run `poweroff` before removing boot media. Never suspend.

On error, missing PASS, uncertain write, power loss or mismatch, stop.
Preserve any .pending directory and the source. Leave devices attached
until cleanly closed or fully powered off. Record only the stage and
sanitized error. Inspect read-only before any retry. Never reinitialize
a failed write or proceed to drive 2 after failure of drive 1.
