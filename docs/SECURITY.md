# Security model

The offline host must be physically isolated from networks, booted from independently verified media, and must not mount internal storage. Automated checks are necessary but not proof of isolation. Verify firmware, wireless and physical connections manually. Do not use production keys until the release and environment have been independently validated.

The toolkit is untrusted until its release signature is verified against a separately provisioned trusted signing fingerprint/keyring. A checksum or public key shipped alongside the release is not a trust anchor. Read-only mounting is not authentication.

Master backups are opened read-only; new backup destinations must be independently identified and explicitly confirmed before any destructive operation. Never log passphrases or secret material. Use RAM-backed keyrings with no persistent swap; verify recovery independently before retiring backups. Cleanup cannot guarantee erasure from RAM or flash.

The current diagnostic can mount public media and install prerequisites from the authenticated DVD. It cannot authorize production operations. See the [audit](AUDIT.md) for limitations. No existing backup may be updated under the rehearsal procedure.
