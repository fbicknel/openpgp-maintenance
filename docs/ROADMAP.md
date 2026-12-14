# Offline OpenPGP maintenance roadmap

**Checkpoint, 2026-12-13.** The operator follows a printed procedure, runs one authenticated tool at a time and reviews the result. Script complex or error-prone work. Keep device selection, destructive actions, trust decisions and release approval with the operator.

Start with the [operations manual](OPERATIONS.md). The [repository audit](AUDIT.md) distinguishes existing diagnostics from proposed capabilities. The current kit is for rehearsal only.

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

Next, preserve both generation-one drives and the independent reference.
Design the Phase V update and interruption rehearsal before writing anything.
Provide a compact, photographable public reference to avoid hand transcription.
Production credentials and hardware tokens remain out of scope.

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

## Phase V checkpoint • signing renewal preview passed

The first increment rehearses signing expiration renewal and old ciphertext
recovery in RAM only. See the [operator card](OPERATIONS.md#phase-v--signing-renewal-preview-p58).
Generation one remains the only qualified generation. No generation-two media
writes are implemented. The Ubuntu owner repeated the Phase IV suite with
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

**p60 awaiting operator qualification.** [Drive 2 copy and cold restore](OPERATIONS.md#phase-v--drive-2-copy-and-cold-restore-p62)
must use the exact verified drive 1 export. Record drive 2 readback and cold
recovery separately. Keep both generation-one copies. Software refusal tests
include simulated interruption and failed unlock in p59 and refusal to proceed
after source failure in p60. These simulations do not establish power-loss
behavior on flash. Review remaining Phase V evidence before any production
decision. Production keys, tokens and retirement remain outside this step.

**p61 exchange correction.** In the p60 hardware attempt the source passed
and destination discovery stopped before any destination write. The replacement
copy tool stages as p61 alongside p60. Its exchange waits for drive 1 removal
and drive 2 arrival without an Enter prompt. The original identity checks and
explicit SAVE 2 remain mandatory. Drive 2 readback and cold recovery are pending.

**p62 rescue compatibility.** The stock rescue shell lacked stty, so p61
stopped before drive 2 access. Stage p62 separately. Bash handles silent
input while a read-only subprocess waits for device readiness. The terminal
regression excludes stty and checks Ctrl+C and normal echo after exit.
Restart the copy from drive 1. Both original photographs are still required.
