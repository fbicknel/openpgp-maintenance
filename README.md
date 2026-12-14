# openpgp-maintenance
Operator-led offline OpenPGP maintenance using authenticated stock rescue media and reviewed scripts.

**Production migration is pending.** Start with the [production manual](docs/PRODUCTION.md) for scope and readiness. Keep production backups locked. The [rehearsal manual](docs/OPERATIONS.md) covers disposable media only. See the [roadmap](docs/ROADMAP.md) and [repository audit](docs/AUDIT.md).

Custom images, VM provisioning, SafeStart and VMSEAL are suspended. Their commands remain for historical reference only.


## Development commands

Run from the reviewed repository checkout on the trusted connected workstation, as an ordinary user. GNU Make, Bash, Git, GnuPG and the existing coreutils/util-linux prerequisites are required. The default target is help.

| Command | Operation |
|---|---|
| make test | Run all shell test suites and summarize every result |
| make testduration | Same tests, with elapsed/user/system time per suite and total elapsed time |
| make release | Test, require clean checkout, create a new signed toolkit directory |
| make deployment | Test, require clean checkout, generate the local toolkit, verification scripts and printable trust record |
| make publish | Test, verify a previously signed toolkit and tag, then explicitly publish to GitHub |

Both test targets execute every listed suite even after a failure, print PASS/FAIL and failing exit codes, and return nonzero if any suite fails. Each individual shell suite still controls its own assertions and may stop at its first internal failure. CI, release, deployment and publication retain their failure gates. An empty suite list is an error.

Tests use disposable GnuPG homes and keys, a temporary Git repository, local remote and mock GitHub CLI for publication. They do not require root, a production key, a physical device, or GitHub credentials. Boot image and ceremony acceptance remain separate manual/VM gates.

### Release and deployment (not publication)

Choose an approved version and exact operational signing subkey fingerprint; no default signing identity, version or destination is supplied. Example shell variables below must be set to independently reviewed values. Use a fresh directory beneath the ignored local/ directory (create its parent first) or outside the checkout.

```bash
mkdir -p local
make release VERSION="$version" OUT="local/toolkit-$version" SIGNER_FPR="$signer"
make deployment VERSION="$version" OUT="local/deployment-$version" \
    PRIMARY_FPR="$primary" SIGNER_FPR="$signer"
```

These are alternative ways to produce a toolkit; deployment also creates verification materials and its own signed toolkit. Do not publish the deployment directory. Print and independently retain the trust record as described in docs/BOOTSTRAP.md. Review the source, run acceptance gates and approve the release before publication.

### Publish an approved toolkit to GitHub

Publication is separate from signing and deployment. It requires an existing annotated OpenPGP-signed tag vVERSION pointing at HEAD, signed by the same exact signing subkey as the toolkit, and pushed to GitHub. Review the commit and tag before creating/pushing them; neither operation is automatic. The GitHub CLI (gh) must be installed and authenticated with appropriate repository release permissions. The remote tag object must match the locally verified tag.

```bash
make publish VERSION="$version" OUT="$toolkit_dir" KEYRING="$keyring" \
    MANIFEST_SHA="$manifest_sha" KEYRING_SHA="$keyring_sha" \
    SIGNER_FPR="$signer" CONFIRM=YES
```

Supply the two SHA256 digests and signer from an independently retained trusted record, not from downloaded release files. KEYRING identifies the independently authenticated public verification keyring. The command authenticates the manifest and payload, compares payload scripts with tagged source, and publishes only VERSION, maintain.sh, mount-public.sh, SHA256SUMS and SHA256SUMS.asc. It does not publish ceremony scripts, keyrings, trust records, USB images or backups; does not create or push tags; and does not replace an existing GitHub release. Never treat GitHub publication as physical boot qualification or independent authentication of a downloaded trust record. A real GitHub publication is an owner-controlled action; local tests mock it.


## Suspended VM experiments

Do not run these commands as part of the offline procedure.

### Acceptance VM console (connected Ubuntu host)

These targets operate exclusively on the running experimental OpenPGP-Acceptance VM. Keep the VM isolated and at an empty shell prompt. Do not use for production keys, passphrases or destructive commands. Keyboard delivery can lose characters even when VBoxManage succeeds.

```bash
make vmtype TEXT='acceptance-check'
make vmrun TEXT='acceptance-check'
make vmtype TEXT='acceptance-check' VM_DELAY=0.10
make vmscreenshot SCREENSHOT=/tmp/acceptance-03.png
```

vmtype does not send Enter; inspect the guest input before pressing Enter manually. Prefer it when accuracy matters. vmrun submits Enter automatically and is suitable only for short, harmless diagnostics; inspect the result and never assume successful injection means successful execution. The delay defaults to zero (per-character VBoxManage calls already add latency). Text must be printable ASCII; Make interprets dollar signs, so double literal dollars in TEXT assignments if needed. Screenshots require a new PNG pathname in an existing directory and do not overwrite existing captures. Do not share screenshots containing secrets. No isolation configuration changes are made. Real VM execution remains an owner acceptance gate.


### Verified boot construction (connected Ubuntu host)

Prerequisites: working SSH alias openpgp-build, pointing to the dedicated builder account and VM, a previously verified host key, and an available SSH agent key. The build VM must already be running with the authenticated DVD mounted read-only. Run from the reviewed repository checkout:

```bash
make boot-deploy
make boot-build
make boot-export WORKSPACE=/var/tmp/openpgp-live.XXXXXX OUT="$HOME/Downloads/gpg-ceremony/openpgp-live-prototype3.iso"
```

Replace the workspace placeholder with the exact new path printed by the successful build. Deployment creates a directory identified by the SHA256 of the three-file manifest; an existing matching bundle is reused without overwriting it. A mismatched bundle is refused. The build command rechecks the current local manifest against that deployed directory, validates syntax and starts a fresh build under sudo. SSH is noninteractive for authentication; sudo still prompts in the remote terminal. If local files change, deploy again before building. Do not run concurrent deployments/builds against the same builder. Export copies the specified original ISO to a private temporary staging directory, verifies the copy against the original, compares original size and SHA256 after SCP, and creates a new output file without overwriting prior artifacts. Failed remote stages may be retained for diagnosis. The output parent must exist. These are integrity checks against the trusted builder, not release authentication. No physical media is written and no acceptance VM settings change. Real SSH, build and export execution remain owner acceptance gates.


### Cold-start a verified acceptance ISO

Before startup, review the experimental VM's full isolation configuration with VBoxManage showvminfo OpenPGP-Acceptance --machinereadable. Confirm no USB, shared folders, clipboard, drag-and-drop, remote access, or other unapproved interfaces. Shut down the guest completely; saved state is not sufficient. Use make boot-acceptance ISO=... ISO_SHA256=... with the exact ISO path and independently recorded digest from verified export. The target verifies the digest, requires poweroff, checks eight disabled network adapters and the expected SATA-only media layout, attaches the requested ISO to SATA 0:0, verifies the attached path, then starts the GUI. It does not alter isolation settings or claim a complete isolation audit. Select the media-test GRUB entry manually and observe actual PASS before running acceptance-check. The original ISO is not modified.

A successful boot-build now prints a ready-to-paste boot-export command using the actual workspace and a unique workspace-suffixed output filename. You may change the output filename to the desired prototype number; do not change the workspace or overwrite earlier artifacts. Literal XXXXXX is rejected before SSH or sudo.


### VM lifecycle command groups

From the connected Ubuntu host:

| Build VM | Acceptance VM |
|---|---|
| make build startup | make acceptance startup |
| make build poweroff | make acceptance poweroff |
| make build suspend | |
| make build resume | |
| make build status | make acceptance status |
| make build help | make acceptance help |

Omitting the operation displays group help without accessing VirtualBox. Specify only one group and one operation per invocation; invalid combinations are rejected before any Make recipe runs. Standalone operation names are not targets. Existing boot-* and other development targets are unchanged.

Build startup and resume use headless VirtualBox mode for SSH access; acceptance startup retains the GUI for GRUB and console interaction. Startup requires poweroff; build resume requires saved; poweroff and build suspend require running. Poweroff requests graceful ACPI shutdown and waits up to approximately 120 seconds; it never falls back to a forced power cut. Save/restore preserves build VM execution state and is not appropriate for the diskless acceptance guest. Do not shut down or suspend a builder during an active construction unless intentionally interrupting work.

Acceptance startup delegates to the existing verified ISO startup wrapper. The version-controlled boot/acceptance-image.conf contains the designated filename and independently recorded SHA256, currently Prototype 4, relative to the host user's ~/Downloads/gpg-ceremony. To explicitly select another image, supply both ISO and ISO_SHA256; never calculate the expected checksum from the candidate immediately before verification. Review and update the designated pair when accepting a new baseline. Full isolation inspection and media-test GRUB selection remain manual. No SafeStart offline integrity sealing is performed by these convenience commands.


### SafeStart guarded VM lifecycle

All state-changing build/acceptance Make operations, including boot-acceptance, now require enrolled VMSEAL (UUID 34FF-FD62), inserted. A verified conventional desktop automount is released before controlled mounting; unexpected or busy mounts are refused. Help/status do not require USB. On startup/resume the current sealed generation is verified read-only, then consumed on a read-write mount before startup; the successful running session is recorded. Shutdown/suspend requires that session and commits a freshly hashed sealed generation after confirmed inactivity. Remove VMSEAL after successful unmount. Previously enrolled version-1 records migrate automatically at first managed startup/resume. No need to enroll again. Independent verification remains available through python3 boot/safestart-seal.py verify build (or acceptance), for sealed inactive machines only.

The above lifecycle command table remains valid, but supersedes its earlier description of convenience-only commands. Do not bypass the guarded Make targets with internal raw scripts or VirtualBox Manager. Incomplete transitions fail closed and require administrative investigation; no automatic recovery. Never delete a seal to bypass a failure. Verification relies on a trustworthy host and physical control of VMSEAL; it does not prevent a malicious host or rollback of a copied USB record. Runtime acceptance still required.


### SafeStart automount and enforcement boundary

A single verified whole-filesystem VMSEAL mount at the current user's conventional /run/media or /media location, named VMSEAL or its UUID, is released by normal UDisks unmount before controlled mounting. Unexpected, ambiguous or busy mounts are refused; no forced or lazy unmount. Actual desktop automount handling remains to be qualified.

SafeStart protects the supported Make command path, not VirtualBox itself. Direct VirtualBox Manager or VBoxManage startup is not blocked; subsequent managed resealing requires an authorized matching running session. Unmanaged use that leaves all protected bytes unchanged is not necessarily detectable. Hypervisor access-control enforcement is not implemented.
