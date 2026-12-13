# Phase IIf boot builder

> Suspended experiment. See the [current roadmap](../docs/ROADMAP.md). Retain the standalone vendor verification utility.

Baseline: release 0.1.4 passed offline diagnostic rehearsal and returned exit status 0 on 2026-12-07. Preserve the accepted Samsung media. No production key operations have been tested.

First gate: `bash boot/verify-upstream.sh ISO SIGNED_CHECKSUM KEYRING KEYRING_SHA256`. The vendor keyring must be independently authenticated and its digest retained outside the build inputs. Supports clear-signed SHA256 checksum documents with BSD or GNU checksum lines. No downloads or media writes occur.

Next gates: qualify an isolated build environment, pin package inputs, build a bootable image with acquisition utility and offline defaults, test in a VM, then test on separate physical media. Keep OS, builder and toolkit versions separate. Record build provenance and compare independent rebuilds before claiming bit reproducibility. Never overwrite the accepted boot drive during development.
