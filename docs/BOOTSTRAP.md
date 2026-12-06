# Manual bootstrap

On the trusted workstation, review the checkout and run prepare-deployment.sh with the approved version, a new output directory, primary fingerprint and exact signing subkey fingerprint. Print TRUST-RECORD.txt independently; do not rely on a USB copy. Independently verify the vendor ISO and record boot partition hashes and media identity. The modified hybrid boot media cannot attest to itself.

Copy toolkit/ contents to GPG-TOOLKIT and verification/ contents to each GPG-VERIFY partition, one drive at a time, after checking hardware serial, filesystem UUID and mount destination. Do not write to any encrypted partition. Sync, unmount, remount read-only and compare every file with the trusted workstation output (including inventory). Do not deploy if any check fails.

Offline, manually isolate the host and verify the boot environment. Use trusted system commands to discover each expected UUID with blkid -c /dev/null -t UUID=... -o device; require exactly one block device. Create separate private mount directories under tmpfs /tmp. Use losetup --find --show --read-only DEVICE and mount -t ext4 -o ro,noload,nodev,nosuid,noexec LOOP DIRECTORY. Never execute from either mount.

Copy verify-release.sh and verify-payload.sh from the verification mount to a new private RAM directory. Before running either, use sha256sum on both copies and compare every digit against the printed record. Reject symlinks and nonregular files at source. Use the authenticated RAM copy of verify-release.sh with six arguments: toolkit mount directory, verification mount/keyring.gpg, printed manifest hash, printed keyring hash, printed signing fingerprint, printed version. Do not source values from USB. The wrapper must pass both cryptographic and strict offline checks. It prints the authenticated payload path; do not use it on failure.

Unmount both mounts, detach their loop devices and remove temporary directories when finished. Remove the authenticated RAM workspace after use. Never introduce production secret keys until disposable rehearsal and independent review are complete.

This procedure requires manual media identity checks and readback; it does not automate writes or boot integrity verification.
