# Root-only VMSEAL qualification

## Host evidence (2026-12-11)

Owner reports both raw block nodes root:root mode 0600, no extra ACLs, UDisks HintAuto=false and HintIgnore=true, and ordinary-user and safestart UDisks mount attempts denied (NotAuthorized). Manually mounted VMSEAL at /run/safestart/vmseal with ro/rw,nosuid,nodev,noexec,uid=0,gid=0,fmask=0177,dmask=0077. Both unprivileged identities denied directory listing in both modes; root temporary write test and unmount reported successful. Direct raw-device read/write permission tests were not separately reported. Existing seals not intentionally modified.

Expected USB serial 3752941080225467299, vendor 346d, product 5678, filesystem UUID 34FF-FD62, label VMSEAL, partition UUID 6684c5f0-01. Host-specific udev and Polkit policy installed manually, not by this PR. Identity is not cryptographic authentication. Root and physical custody remain trusted. Do not attach this medium to a guest.

## Automated mount helper

Review merged source, then install it as an administrator, not execute root code from the user-writable checkout:

    sudo install -d -o root -g root -m 0755 /usr/local/libexec
    sudo install -d -o root -g root -m 0700 /run/safestart
    sudo install -o root -g root -m 0755 boot/safestart-root-usb.py /usr/local/libexec/safestart-root-usb

The existing /run/safestart directory from manual experiments may have been created with mode 0755; the explicit install command sets it to 0700. Ensure VMSEAL is unmounted before the test.

    sudo /usr/local/libexec/safestart-root-usb probe
    sudo /usr/local/libexec/safestart-root-usb check-ro
    sudo /usr/local/libexec/safestart-root-usb check-rw

The helper checks one expected partition on one USB disk, serial/vendor/product, partition UUID, current udev policy, root-only device modes and disk sequence. Uses absolute tool paths, private runtime directory and root-only lock. Rejects pre-existing mounts rather than adopting them; verifies mount identity, options and root directory permissions, unmounts without force and checks cleanup. No seal records read or written. Test fixtures mock devices and mount commands; actual root-owned helper requires host acceptance. No sudoers grant or change to old lifecycle path. Existing VMs remain inactive; old unprivileged SafeStart commands cannot access VMSEAL under the new policy.

Next: disposable privileged lifecycle gateway, root-private seal handling with unprivileged VirtualBox execution, administrative recovery and controlled migration. Never run guest-controlled file parsing or VirtualBox as root. Do not broaden sudo privileges or restore ordinary-user USB access to work around a failure.


## Owner acceptance and disposable integrity worker

PRs #43 and #44 merged at 782f994 and 93d665c; owner reports 17/17 regression suites and installed helper read-only/read-write mount and unmount success. Probe output not separately supplied. No seal writes reported.

The next staged component is safestart-test-worker.py. It runs only as the safestart account, never root; the executable and imported manifest module must be installed in a root-owned directory. It generates an inventory or candidate manifest only for the fixed SafeStart-Test UUID, powered off, VRDE off, all eight NICs disabled, no hard disks or snapshots, and the known Prototype 4 ISO at /var/lib/safestart/test-boot.iso. It reuses the existing XML dependency and hash/metadata stability checks and enforces the independently recorded Prototype 4 SHA256. All regular files in the VM directory except recognized rotating VBox logs are included, including old VRDE certificate files if present. No seal access, writes or VM lifecycle operations. Global VirtualBox configuration and other non-storage settings still require review before mandatory lifecycle integration; a candidate does not certify guest isolation or protect against a compromised service account.

After reviewing merged code and 18 suites, close the viewer after issuing poweroff at the disposable guest shell and confirm VMState="poweroff". No original VM action.

    sudo install -d -o root -g root -m 0755 /usr/local/libexec/safestart-worker
    sudo install -o root -g root -m 0644 boot/safestart-manifest.py /usr/local/libexec/safestart-worker/safestart-manifest.py
    sudo install -o root -g root -m 0755 boot/safestart-test-worker.py /usr/local/libexec/safestart-worker/safestart-test-worker
    sudo -H -u safestart /usr/local/libexec/safestart-worker/safestart-test-worker inventory
    sudo -H -u safestart /usr/local/libexec/safestart-worker/safestart-test-worker manifest

VMSEAL may remain physically removed. A root invocation must fail. Actual VirtualBox metadata and XML layout may differ from fixture; diagnose any rejection without relaxing checks blindly. Root coordinator with bounded validated worker outputs, protected seal storage, startup consumption, controlled poweroff and recovery remains to be implemented.


## Disposable root enrollment and verification

PR #45 merged at 7ec9b82; owner reports 18/18 suites and actual installed worker inventory/manifest success. Six files including NVRAM, .vbox, .vbox-prev, two residual VRDE PEM files and Prototype 4 ISO. ISO size 943695872 bytes and expected digest matched, hashed in 1.19 seconds. Disposable VM powered off. No private key content exported; only file digests.

The root-only coordinator in safestart-root-test-seal.py invokes the installed worker via absolute runuser path, bounds JSON stdout to 1 MiB and 120 seconds, rejects invalid/duplicate fields, constrains paths lexically and independently checks expected ISO digest and size. Root never opens VM files. Worker diagnostics are suppressed at the root boundary; invoke worker separately as safestart if needed. It uses the installed root USB helper and lock, and reserves only safestart-v1/test on VMSEAL, requiring the existing store directory. Enrollment is explicitly confirmed, exclusive, fsynced and read back; existing or partial enrollment is never overwritten. Verification is read-only and reports added/missing/changed file records. Existing build/acceptance records are not touched.

After reviewing merged source and 19 suites, install as root:

    sudo install -o root -g root -m 0755 boot/safestart-root-test-seal.py /usr/local/libexec/safestart-root-test-seal

With the disposable VM powered off and VMSEAL present/unmounted:

    sudo /usr/local/libexec/safestart-root-test-seal enroll --confirm TRUST-DISPOSABLE-BASELINE
    sudo /usr/local/libexec/safestart-root-test-seal verify

Enrollment explicitly trusts the current disposable VM files, not a production release or proof of isolation. Do not repeat enrollment if it fails after reserving the directory; investigate first. No sudoers changes, startup or resealing operations yet. Original VMs stay inactive. Root-only record checks are mocked for ownership in the non-root fixture; actual FAT and worker subprocess behavior need owner qualification. Global VirtualBox settings, service-account compromise, external administrative actions, recovery and lifecycle race controls remain unresolved. Worker timeout fails the operation; it is not a guarantee of terminating every descendant process.

## Disposable startup authorization

PR #46 owner evidence includes 19/19 suites, enrollment and verification with unmount, and an added-file mismatch with exit 1. Owner acknowledged the cleanup and restoration check without separate command output. PR #47 merged at c4e6445. Startup runtime qualification remains pending.

The installed root coordinator holds the existing lock, verifies the complete manifest on read-only media, unmounts and asks the installed service worker to independently hash again. The worker compares a canonical JSON digest. The check-start command ends here and grants no reusable permission. A real start always repeats all checks.

For start only, the coordinator checks device continuity across mounts, compares the entire record again on the writable mount and exclusively creates, syncs and reads back starting.json before launch. The service worker hashes once more immediately before fixed headless launch and reports the running session time. Root records active.json after validating the response. Both markers remain alongside the unchanged seal.json. Any extra entry blocks another ordinary verification or start. Do not remove markers, retry or reenroll after a failed transition. The VM may already be running. Inspect VM and mount state as administrator.

### First owner checkpoint

After source review and 20 passing suites, keep the disposable VM powered off, console closed and VMSEAL inserted and unmounted. Install both updated programs using the existing trusted directories.

    sudo install -o root -g root -m 0755 boot/safestart-test-worker.py /usr/local/libexec/safestart-worker/safestart-test-worker
    sudo install -o root -g root -m 0755 boot/safestart-root-test-seal.py /usr/local/libexec/safestart-root-test-seal
    sudo /usr/local/libexec/safestart-root-test-seal check-start
    sudo /usr/local/libexec/safestart-root-test-seal verify

Expect two successes with unmount and unchanged poweroff state. Confirm rejection with an added disposable file and successful recheck after removing only that file. Do not run start during this checkpoint. Plan a separate supervised launch with shutdown and recovery procedures before consuming the sole disposable baseline.

No new operator grants, original VM changes or console privileges. Tests simulate VirtualBox and USB operations. Actual session timestamp format, FAT durability and launch behavior need physical qualification. The lock coordinates gateway operations only. Rehashing narrows the final race but cannot prevent concurrent external changes. Global VirtualBox configuration, compromised service accounts, media rollback, console coordination, controlled shutdown, resealing and interrupted transition recovery remain open.

## Disposable shutdown and generation advancement

PR #48 merged at c735866. Owner reported 20/20 suites, successful verification, added-file rejection with exit 1, and a successful check-start after restoration with unmount and exit 0. No managed launch or active session qualified yet.

The administrator-only check-shutdown operation compares the service worker's running session with the active marker and the sealed manifest digest on a read-only mount. It gives no reusable authorization. Shutdown repeats the checks under the root lock, adds an exclusive closing marker and rechecks the running session in the service worker before requesting ACPI shutdown. Only SafeStart-Test is eligible. No forced poweroff or fallback to already inactive state. The guest must respond to the power button. The worker polls for up to 60 seconds subject to the existing subprocess timeouts.

After confirmed poweroff, two independent manifest collections must agree. For this diskless prototype only NVRAM contents and size may change. Investigate any additional changes, including VirtualBox configuration rewrites, before considering any policy adjustment. The first successful shutdown advances the original format-1 seal (implicit generation 1) to format 2, generation 2. The original enrollment time is retained. Generation numbers alone cannot detect media rollback.

The coordinator syncs and checks the pending record before replacing seal.json, then syncs the directory and checks the replacement before removing transition markers, closing last. Extra files block startup. After replacement the old seal may no longer exist. A late error may leave a completed generation even when the command fails. Preserve the medium and inspect VM, mount, marker and generation state before recovery. Never delete markers to force a retry. Real FAT interruption behavior and recovery remain unqualified.

### First owner checkpoint for shutdown

After review, merge and 21 passing suites, install both programs as in the startup checkpoint. With the VM still powered off, viewer closed and VMSEAL inserted and unmounted, run these commands individually.

    sudo /usr/local/libexec/safestart-root-test-seal check-shutdown
    echo $?
    sudo /usr/local/libexec/safestart-root-test-seal verify
    echo $?

Expect refusal (exit 1) because there is no running session, then successful unchanged verification (exit 0). Worker diagnostics are suppressed by the coordinator. Confirm poweroff and unmounted media independently. Defer real startup until a separate supervised recovery plan is ready. A future live qualification must check the session, ACPI behavior, next generation and subsequent verification. Keep the viewer closed during transitions. No changes to console authority, sudoers, original VMs or their seals.

## Recovery inspection checkpoint

PR #49 merged at 870e1eb. Owner reported 21/21 suites, check-shutdown worker refusal (exit 1), an initial missing or ambiguous device error, then successful verification and unmount (exit 0). The generic worker error alone does not establish the reason for refusal. Managed launch, ACPI response, physical resealing and interrupted media recovery remain unqualified.

See the [disposable recovery procedure](SAFESTART-RECOVERY.md). After review and 22 passing suites, update only the root coordinator. Keep SafeStart-Test powered off and VMSEAL inserted and unmounted.

    sudo install -o root -g root -m 0755 boot/safestart-root-test-seal.py /usr/local/libexec/safestart-root-test-seal
    sudo /usr/local/libexec/safestart-root-test-seal inspect
    echo $?
    sudo /usr/local/libexec/safestart-root-test-seal verify
    echo $?

Run individually. Expect seal-only, generation 1, only seal.json, zero unexpected entries, successful verification and both exits 0 with unmount. Stop on any discrepancy. Do not manufacture interruption markers on physical media. Real startup remains a separate checkpoint.

## First managed launch interruption

PR #50 merged at f979caa. Owner reported 22/22 suites, generation 1 seal-only and successful verification. Startup consumed authorization and launched SafeStart-Test but rejected the observed session 2026-12-13T02:38:13.466000000 because the validator required Z. Owner observed running state, correct UUID and unmounted media. Inspection exited 2 with only seal.json and starting.json, generation 1. No active marker or shutdown confirmed.

After review and 22 passing suites install only the updated coordinator. Do not start again. Follow the [first launch procedure](SAFESTART-RECOVERY.md#temporary-exception-for-the-witnessed-first-launch), initially through the read-only check only. Keep the worker and original seals unchanged. The coordinator accepts the observed suffixless form and the previous Z form, preserving the exact token for all comparisons.

## First managed shutdown interruption

PR #51 merged at 6129128. Owner reports 22/22 suites, successful first-session recovery, active generation 1 and successful check-shutdown. The managed shutdown reached poweroff but refused publication with unexpected changes outside NVRAM. Inspection showed generation 1 closing, four expected entries and unmounted media. The current configuration and backup differed only in Machine lastStateChange, from 2026-12-12T03:26:00Z to 2026-12-13T02:45:26Z. The latter matches the observed poweroff second. Historical hashes suggest backup rotation. Live comparison against the actual seal is pending.

After review, merge and 23 passing suites, keep the VM powered off and viewer closed. Install the updated worker and coordinator from the reviewed checkout.

    sudo install -o root -g root -m 0755 boot/safestart-test-worker.py /usr/local/libexec/safestart-worker/safestart-test-worker
    sudo install -o root -g root -m 0755 boot/safestart-root-test-seal.py /usr/local/libexec/safestart-root-test-seal

With VMSEAL inserted and unmounted, run the diagnostic once.

    sudo /usr/local/libexec/safestart-root-test-seal check-first-rotation
    echo $?

The service worker requires the current XML to equal the backup byte for byte after replacing only the single Machine timestamp with the observed poweroff time. Root compares the backup digest and size to the original sealed configuration, binds both XML digests to the current manifest, checks the first closing session and compares all other records except NVRAM. Two fresh manifests must agree. No seal writes or authorization changes. This does not authenticate the cause of the rewrite or establish guest integrity. Keep generation 1 and all markers intact for separate recovery review. Do not repeat shutdown or run first-session recovery.
