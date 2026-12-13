# Authenticated deployment

Never execute a script from the toolkit USB before authentication. Boot media must be independently verified; the running OS cannot attest to itself.

On a trusted workstation, review the release and prepare a manifest of every regular payload file, including VERSION. Sign the manifest using the operational signing key. Record the manifest SHA-256 and approved release version on paper, along with the trusted signing fingerprint and digest of the dedicated public verification keyring. Do not put private material on either public verification partition.

Offline, manually mount public media read-only using a read-only loop device and ext4 ro,noload,nodev,nosuid,noexec. Identify the partition by independently recorded UUID; reject duplicate matches. Use trusted system commands, not scripts on the media. Compare the manifest and keyring hashes against the paper record before using gpgv with the dedicated keyring. Verify the detached signature, then verify all payload hashes. Reject symlinks, special files, unexpected files, duplicate entries and unsafe paths. Copy only verified files into a private RAM directory and recheck hashes before executing with bash. Never source configuration from unverified media.

The post-authentication mount helper is separate from release packaging and manifest verification. See the [audit](AUDIT.md) for the current entry points. Do not use production keys yet. The helper requires a trusted absolute executable as callback and supplies the temporary mount path as its sole argument. It does not authenticate mounted contents. UUIDs identify media but are not cryptographic authentication. Keep original backups intact.

Strict route policy remains unchanged: any IPv4 or IPv6 route fails diagnostics, including loopback routes.
