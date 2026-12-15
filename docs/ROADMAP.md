# Offline OpenPGP maintenance roadmap

**Checkpoint, 2026-12-13.** The operator follows a printed procedure, runs one authenticated tool at a time and reviews the result. Script complex or error-prone work. Keep device selection, destructive actions, trust decisions and release approval with the operator.

Start with the [operations manual](OPERATIONS.md). The [repository audit](AUDIT.md) distinguishes existing diagnostics from proposed capabilities. The current kit is for rehearsal only.

The [prod2 operator procedure](PRODUCTION.md) covers inventory, source proof, preparation, migration and two independent restores. Software tests use disposable fixtures. Hardware qualification, source layout review and owner authorization remain open. Preserve the master.

## Phase IV hardware checkpoint • 2026-12-13

The owner reported PASS for both p56 saves with readback and both independent
cold restores of one disposable identity. Each restore used only its own test
drive and the stock AlmaLinux 10.3 boot kit. The original reference was kept
as a photograph. The restore checks covered original ciphertext, signing,
local SSH authentication-key signing, certification and isolated revocation.
Observed rescue versions were GnuPG 2.4.5 and libgcrypt 1.11.0-unknown.

PR #56 CI passed 26/26. Owner workstation acceptance remains open at 25/26.
On Ubuntu with libgcrypt20 1.12.0-2ubuntu1.1, test-recovery.sh failed at
original ciphertext decryption after import with “Bad secret key”. Suspected
[Ubuntu bug 2174038](https://bugs.launchpad.net/ubuntu/+source/libgcrypt20/+bug/2174038).
Keep the decryption test intact and recheck on a corrected package.

**Current checkpoint, 2026-12-14 UTC.** Both drives passed independent
generation-three cold recovery. The disposable passphrase rehearsal is complete.
Next, inventory existing copies and historical keys without recording secrets,
then review compatibility and retirement before any production decision.

## What happens next

| Phase | Deliverable | Evidence required before moving on |
|---|---|---|
| I. Reset scope | This documentation and the audit | Owner reviews the scope, baseline and safety boundaries |
| II. Requalify the stock boot | Repeat the 0.1.4 diagnostic on the offline laptop | Independent media and script checks, observed isolation, successful boot, exit 0 and cleanup. Record gaps before changing code |
| III. Prepare test media | A supervised procedure for one expendable LUKS destination | Dry run identifies the target. Wrong, ambiguous, in-use and protected targets are refused. Explicit authorization precedes writing. Close, disconnect and unlock again |
| IV. Prove recovery | Back up one disposable identity to two independently encrypted drives | Restore each alone in a separate fresh boot and pass the recovery checks in the manual |
| V. Rehearse an update | Add a second generation on A, then B | Test interruption, incorrect credentials, a damaged copy and refusal to continue to B after A fails. Recover old ciphertext and verify both new copies |
| VI. Maintain the existing identity | Reviewed procedure for permanent passphrases, certificate preferences, compatibility and renewals | Rehearse the exact operation first. Require separate owner approval, verified recovery and a credential retirement plan. Preserve the primary fingerprint and needed historical secrets |
| VII. Provision hardware tokens | Separate procedure for the two YubiKeys | Prove recovery without a token first. Verify intended subkeys on each token, functional tests and preservation of unrelated token functions |
| VIII. Maintain the kit | Annual subkey and five-year primary renewal checklists, disaster recovery and sanitized inventory | Rehearse recovery from the printed instructions alone. Review software support, media condition and actual expiration dates before each use |

**First useful milestone:** restore the same disposable identity from either encrypted drive without the other drive, the original keyring or a hardware token. A successful write alone earns no acceptance.

## Development boundaries

- Pair each small tool with a printable procedure, expected results, refusal tests and a recovery path. Review the change and run regressions before physical rehearsal.
- Keep software tests, owner hardware observations and permission to handle production keys separate. Record the version, outcome and unresolved limits at each checkpoint.
- Suspend custom ISO construction, disposable VM experiments, Ansible, SafeStart and VMSEAL. No VM or lifecycle seal is required for this path. Preserve the existing work, machines, host policies and media pending a separate retirement decision.
- Reopen an infrastructure project only for an observed failure that prevents the next milestone. Document the simpler alternatives considered and the test that would settle the question.

## Phase V checkpoint • two-drive update rehearsal passed

The first increment rehearses signing expiration renewal and old ciphertext
recovery in RAM only. See the [operator card](OPERATIONS.md#phase-v--signing-renewal-preview-p58).
The Ubuntu owner repeated the Phase IV suite with
another disposable identity and again saw Bad secret key at first restored
decryption (25/26). Keep this failure open independently of rescue results.

**2026-12-13, p58.** Owner reported PASS on the offline rescue laptop for
the read-only two-drive preview, including renewed signing expiration and
old ciphertext recovery. CI passed 27/27. Ubuntu passed 25/27. Renewal also
failed decrypting the original after import, before renewal. Keep both
workstation failures open. No checks have been relaxed.

**p59 hardware qualified, 2026-12-13.** CI passed 28/28. The owner confirmed
[drive 1 generation-two write, readback and cold restore](OPERATIONS.md#phase-v--drive-1-update-and-cold-restore-p59)
were completed separately. Both reference photographs were retained.
Generation one was preserved. The workstation decryption issue remains open.

**p60 and p61 exchange attempts.** The source passed. The first attempt
stopped during destination discovery. The next attempt stopped because the
stock rescue environment lacked stty. Neither attempt wrote drive 2.

**p62 hardware results, 2026-12-14 UTC.** CI passed 30/30. The owner reported
two separate results for the [drive 2 procedure](OPERATIONS.md#phase-v--drive-2-copy-and-cold-restore-p62).

| Check | Result | Evidence |
|---|---|---|
| Automatic exchange, copy and readback | PASS | Drive 2 retained generation one. Both generations matched drive 1 after read-only reopen. The renewed export was copied without another renewal. |
| Independent cold restore | PASS | After power-off, drive 2 alone recovered generation two, decrypted the original ciphertext and passed signing, authentication, certification and isolated revocation checks. |

**Evidence limits.** Regression fixtures cover interrupted publication, failed
unlock, damaged data and refusal to proceed after a source failure. Physical
power loss and incorrect credentials on real media were not demonstrated.
The Ubuntu decryption issue remains open. Keep the checks intact.

**Next review.** Decide whether additional disposable failure tests are
needed. Plan the exact passphrase-change rehearsal and how to retire older
exports that remain usable with temporary credentials. Exclude rehearsal
credentials from production. Require separate owner approval before handling
the existing identity. Keep YubiKey provisioning deferred.

## Phase VI preparation • disposable only

**p64 hardware PASS, 2026-12-14 UTC.** [Operator card](OPERATIONS.md#phase-vi-preparation--disposable-passphrase-change-p64).
Test an OpenPGP passphrase change on a private RAM copy only. The test
does not grant production approval or retire any credential.

### Failure review and retirement plan

- The two-drive rehearsal proved independent recovery on the stock rescue
  laptop. Failed unlock and interrupted publication were simulated. Preserve
  both known-good drives. Use a separate expendable fixture for any physical
  interruption test. Treat ambiguous writes as incomplete until read-only
  inspection and independent recovery succeed.
- Before production, inventory every older export, keyring, snapshot and
  backup location without recording secrets. Identify which old credentials
  still unlock each copy and what historical encryption keys must survive.
  Treat any credential entered at a visible prompt as exposed. Never reuse it.
- Rehearse persistence and separate cold restores with disposable credentials
  first. Require two independently verified updated copies, original ciphertext
  recovery, unchanged certificate and an explicit owner decision before
  retiring old material. Use the temporary third drive for rolling replacement
  if needed. Keep at least two verified recovery paths throughout.
- An older export remains usable under its old passphrase. Changing LUKS
  access, deleting a file or changing the active keyring cannot invalidate
  other copies. Document retained exceptions and residual exposure. Select
  and approve a media-specific retirement method separately. Do not assume
  removal of a flash file erases its contents.
- Resolve or isolate the workstation compatibility failure before depending
  on that host for recovery. Review certificate preferences, target application
  compatibility and the exact intended procedure with the owner. Production
  credentials, hardware tokens, publication and destruction remain deferred.

**p65 drive 1 readback PASS, 2026-12-14 UTC.** The owner reported successful
generation-three save and verification of all three generations. Independent
cold restore also passed on the offline laptop with drive 2 disconnected.
Both older generations, credentials and references were needed through p67.

**p66 operator display change.** The [updated tool](OPERATIONS.md#phase-vi-preparation--save-and-cold-restore-generation-three-p66)
removes the keyboard reminder and indicator probe. The backup format and
recovery checks are unchanged. Existing verified p65 media can complete
the restore with its original script digest. Do not repeat the save.

**p67 hardware PASS, 2026-12-14 UTC.** The owner reported two separate
results for [drive 2](OPERATIONS.md#phase-vi-preparation--copy-generation-three-to-drive-2-p67).
The exact copy passed readback, then drive 2 alone passed cold recovery
with NEW. Together with the p65 drive 1 recovery, this completes the
two-drive disposable exercise. No repeat save or restore is due at this
checkpoint. The rehearsal photos may now be discarded. Keep rehearsal
credentials only if the practice backups will be reused. Retain independent
production references separately. Older exports remain accessible with OLD.
Workstation compatibility remains open. No production change, token
provisioning or retirement is authorized.
