# Common development operations. Default target has no side effects.
.DEFAULT_GOAL := help
SHELL := /bin/bash
TESTS := tests/test-bootstrap.sh tests/test-media.sh tests/test-release.sh tests/test-crypto.sh tests/test-publish.sh
export VERSION OUT SIGNER_FPR PRIMARY_FPR KEYRING MANIFEST_SHA KEYRING_SHA CONFIRM
.PHONY: help test testduration release deployment publish
help:
	@printf '%s\n' \
	  'make test          Run all unprivileged shell test suites' \
	  'make testduration  Run all suites and report elapsed time per suite' \
	  'make release      Build signed toolkit (VERSION OUT SIGNER_FPR)' \
	  'make deployment   Prepare local ceremony deployment (also PRIMARY_FPR)' \
	  'make publish      Publish signed toolkit to GitHub (see README)'

test:
	@set -e; for suite in $(TESTS); do printf '\n== %s ==\n' "$$suite"; bash "$$suite"; done

testduration:
	@set -e; for suite in $(TESTS); do printf '\n== %s ==\n' "$$suite"; TIMEFORMAT='Elapsed: %3R s (user %3U s, system %3S s)'; time bash "$$suite"; done

release: test
	@test -n "$$VERSION" && test -n "$$OUT" && test -n "$$SIGNER_FPR" || { echo 'Required: VERSION OUT SIGNER_FPR' >&2; exit 1; }
	@dirty=$(git status --porcelain) && test -z "$dirty" || { echo 'Release requires a clean checkout' >&2; exit 1; }
	bash release-build.sh "$$VERSION" "$$OUT" "$$SIGNER_FPR"

deployment: test
	@test -n "$$VERSION" && test -n "$$OUT" && test -n "$$PRIMARY_FPR" && test -n "$$SIGNER_FPR" || { echo 'Required: VERSION OUT PRIMARY_FPR SIGNER_FPR' >&2; exit 1; }
	@dirty=$(git status --porcelain) && test -z "$dirty" || { echo 'Deployment requires a clean checkout' >&2; exit 1; }
	bash prepare-deployment.sh "$$VERSION" "$$OUT" "$$PRIMARY_FPR" "$$SIGNER_FPR"

publish: test
	bash publish-release.sh "$$VERSION" "$$OUT" "$$KEYRING" "$$MANIFEST_SHA" "$$KEYRING_SHA" "$$SIGNER_FPR" "$$CONFIRM"
