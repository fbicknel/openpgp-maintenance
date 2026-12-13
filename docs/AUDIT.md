# Repository audit for the stock rescue environment

Reviewed upstream main at `6129128` (PR #51). PR #52 is a separate VM diagnostic proposal. Neither VM workflow is a prerequisite for this plan.

## Last documented physical baseline

[The boot project record](../boot/README.md) records a successful offline diagnostic rehearsal of **0.1.4** with exit 0 on 2026-12-07. Preserve the accepted Samsung boot medium. The audit found no corresponding remote Git tag. This is evidence of an observed rehearsal, not a reproducible source-to-binary identification. The printed trust record and deployed artifacts must agree before reuse. Do not rebuild a different artifact under that version.

The acceptance note was introduced at `50c7b0e`. Of the top-level shell scripts, only publication tooling changed between that note and the reviewed main revision. No production secret-key handling or encrypted backup restoration was established by that rehearsal.

## What to keep

| Existing material | Role and limitations |
|---|---|
| [Vendor verification](../boot/verify-upstream.sh) | Checks the signed checksum document and ISO using an independently pinned keyring. Keep this standalone utility even though it lives under boot. It does not verify a written USB by itself |
| [Release packaging](../release-build.sh) and [deployment preparation](../prepare-deployment.sh) | Sign the diagnostic toolkit and generate verification materials, including ceremony.sh and the printable record. The generated entry point is a separate trust decision |
| [Release verification](../verify-release.sh) and [payload verification](../verify-payload.sh) | Authenticate the toolkit and check its contents before use. Retain rejection tests |
| [Media deployment](../deploy-media.sh) and [public mount helper](../mount-public.sh) | Public partitions only. Deployment has fixed device mappings. A fresh spare is not automatically eligible |
| [Ceremony header](../ceremony-header.sh), [body](../ceremony-body.sh) and [diagnostics](../maintain.sh) | The generated root script changes runtime service state, may install packages, mounts public media read-only and creates a temporary GnuPG home. It exits after the diagnostic. It is not an interactive production shell |
| [Publication](../publish-release.sh) | Separate owner-controlled activity. Unnecessary for a local rehearsal |
| [Regression suites](../tests/) | Retain existing coverage, including suspended experiments. A green CI run cannot qualify physical media or an offline laptop |

## Gaps to resolve in order

1. **Boot and script trust.** The hybrid boot USB includes a toolkit partition. Preserve the current trusted boot-region references and check the deployed layout independently. The rescue session cannot establish the authenticity of its own boot. Never use a checksum supplied only on the device being checked.
2. **Environment checks.** The diagnostic checks routes, link state, swap backing and tmpfs. It permits verified memory-only zram. It does not establish physical isolation or independently rule out every internal mount. The operator checks these separately. Record any missing utilities, including optional rfkill.
3. **Package trust.** The ceremony uses local DVD repositories with RPM signature checking disabled. Review that reliance on authenticated media before production use. Do not enable network repositories to get past a failure.
4. **Device enrollment.** The generated ceremony expects one of two fixed public verification partitions. Phase III needs a reviewed way to identify expendable media without changing the accepted kit or cloning identifiers. If an old backup must stay attached for its public partition, resolve bootstrap independence before claiming one-drive recovery.
5. **Key operations.** No approved production backup format, restore tool, drive initializer or rotation procedure exists here yet. Specify the recovery inventory and test it before any irreversible action.
6. **Historical documentation.** The [manual bootstrap](BOOTSTRAP.md) and [short bootstrap](SHORT-BOOTSTRAP.md) describe alternate entry points. The [ceremony rehearsal](CEREMONY.md) is the selected path. Do not combine the three procedures.

## Parked work

Keep the VM and image-builder history available. The last reported disposable VM was powered off, generation 1 in closing after configuration rotation. This is an unresolved historical test, not a request to resume it. Do not clear markers, repurpose the seal device, remove the service account or change host policy as part of this reset.
