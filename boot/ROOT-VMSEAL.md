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
