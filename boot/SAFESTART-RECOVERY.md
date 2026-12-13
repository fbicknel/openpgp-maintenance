# SafeStart-Test recovery after an interrupted operation

Use this procedure only for the disposable VM. The aim is to return to a verified powered-off generation when the evidence supports it. If the transition cannot be established, preserve the evidence and stop. No automatic repair is available. Never delete markers, promote a pending file, rerun enrollment, force poweroff, or use an original VM to test recovery.

## Before the first supervised launch

Record the installed revision, the current generation from inspect, successful verify output and poweroff state. Keep a private incident log outside the VM tree and VMSEAL. Keep the console closed during transitions. One operator should control the host. Do not begin with a pending operation, uncertain physical custody or unavailable recovery supervision.

## 1. Stabilize the host

Stop issuing lifecycle commands. Capture the command, output, exit status, time and any last reported generation. A timeout does not prove that a child process exited. Check for an outstanding operation and inspect the host before attaching or removing media.

    date -u
    lsblk -o NAME,LABEL,UUID,MOUNTPOINTS
    findmnt --mountpoint /run/safestart/vmseal
    sudo -H -u safestart VBoxManage showvminfo SafeStart-Test --machinereadable |
        grep -E '^(name|UUID|VMState|VMStateChangeTime)='

If a command is still running, the VM identity or state is uncertain, or a mount remains, stop here for administrator review. Keep mounted media attached. Do not bypass the lock or force an unmount. A missing findmnt match alone does not exclude a mount elsewhere. If the expected medium is absent, attach it only after resolving any outstanding operation. Check for exactly one expected unmounted device. Never attach it to a guest.

## 2. Inspect the media

    sudo /usr/local/libexec/safestart-root-usb probe
    sudo /usr/local/libexec/safestart-root-test-seal inspect
    echo $?
    lsblk -o NAME,LABEL,UUID,MOUNTPOINTS

Stop if probe fails or identity or mount status is ambiguous. Run each command separately. Inspection takes the gateway lock and uses a read-only mount. It neither calls VirtualBox nor hashes VM files. Save the output and confirm unmount. Exit 0 means a recognizable seal-only or active record. Exit 2 means an interrupted or ambiguous record. Exit 1 indicates an operational error for a valid invocation. A null generation means the baseline could not be validated. The reported session comes from media only.

## 3. Choose the applicable branch

| Media evidence | Host evidence | Action |
|---|---|---|
| seal-only | Powered off | Follow the generation check below. |
| seal-only | Running, saved or uncertain | No matching managed session. Stop for review. |
| starting | Any | Startup was consumed. Launch may have occurred even without an active marker. Preserve the VM and media for review. |
| active | Running with the recorded session | Follow the managed-session check below. |
| active | Powered off or different session | An unmanaged stop or restart is possible. Do not reseal. |
| closing | Any | Shutdown may have timed out, failed before ACPI, or completed without publication. Do not send another power request. |
| review-required, .pending, unknown entries or unreadable media | Any | Publication or cleanup may be incomplete. Preserve all records, including partial files. Never choose a generation based on filename or age. |

### Generation check

    sudo /usr/local/libexec/safestart-root-test-seal verify
    echo $?

Require exit 0, unmounted media, unchanged poweroff state and known history. For a failure proven to precede startup consumption, expect the original generation. After a confirmed managed shutdown with a late reporting error, expect exactly the prior generation plus one. Record the outcome and obtain owner review before another launch. If history is incomplete, the generation is unexpected or verification fails, stop even if a later check might succeed. A generation counter cannot prove freshness after media rollback.

### Managed-session check

    sudo /usr/local/libexec/safestart-root-test-seal check-shutdown
    echo $?

Only proceed when the original supervised launch is accounted for, the same VM is running and the check succeeds with unmount. If shutdown has not already been attempted and the owner authorizes a normal graceful stop, run the following once.

    sudo /usr/local/libexec/safestart-root-test-seal shutdown
    echo $?

On success, confirm poweroff and unmount, inspect again and perform the generation check. On any failure return to step 1. Never loop or infer that an error means the VM stopped.

## 4. Escalation and evidence

For an unexpected file change, save any ADDED, MISSING or CHANGED diagnostics. If powered off, the installed service worker can produce a candidate for private comparison with previously retained evidence.

    sudo -H -u safestart /usr/local/libexec/safestart-worker/safestart-test-worker manifest

A candidate cannot establish trust. Only NVRAM differences are currently eligible during a successful managed shutdown. Investigate configuration rewrites, ISO mismatches and unexplained additions without changing the files. Keep the incident log private. For unresolved cases, quarantine the disposable environment and arrange a separately reviewed recovery or rebuild from independently verified inputs. Preserve the original seals. No in-place reconstruction, marker clearing or replacement enrollment is authorized by this procedure.

## Temporary exception for the witnessed first launch

The first managed launch returned a valid VirtualBox session without the trailing Z. The old coordinator rejected it after consuming startup and before writing active.json. Inspection confirmed generation 1 with only seal.json and starting.json. No marker contains proof of the launch time. The operator must be able to account for continuous custody, with no intervening restart, pause, restore, manual VM changes or competing operator. If uncertain, use the escalation branch above.

Only for this incident, with viewer closed, media unmounted and VM still running, compare the current VM identity and exact VMStateChangeTime against the first observation in the incident log. Then run the read-only check.

    sudo /usr/local/libexec/safestart-root-test-seal check-first-session
    echo $?

Require exit 0 and unmount. The check binds the original generation and matching startup marker to the operator's observation of the running session. It cannot independently establish launch provenance or verify a live VM against a powered-off manifest.

Only after owner review and explicit confirmation of uninterrupted custody, run once.

    sudo /usr/local/libexec/safestart-root-test-seal recover-first-session --confirm WITNESSED-FIRST-LAUNCH
    echo $?

The coordinator repeats the checks, compares the records across mounts and exclusively adds active.json. No VM transition or new baseline occurs. If any step fails, stop and inspect again, even if the write appeared to fail. A late error may leave active.json present. Never retry the write or remove markers.

On success, inspect for active generation 1 with the exact recorded session, then use the managed-session check above. Stop before shutdown for separate owner review. Remove this temporary exception after resolution. It is unsuitable for any other interrupted launch.
