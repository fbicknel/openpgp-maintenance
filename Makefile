# Common development operations. Default target has no side effects.
.DEFAULT_GOAL := help
SHELL := /bin/bash
TESTS := tests/test-bootstrap.sh tests/test-media.sh tests/test-release.sh tests/test-crypto.sh tests/test-publish.sh tests/test-runner.sh tests/test-acceptance.sh
export VERSION OUT SIGNER_FPR PRIMARY_FPR KEYRING MANIFEST_SHA KEYRING_SHA CONFIRM
.PHONY: help test testduration release deployment publish
help:
	@printf '%s\n' \
	  'make test          Run all shell test suites; summarize failures' \
	  'make testduration  Run all suites; summarize failures and timing' \
	  'make release      Build signed toolkit (VERSION OUT SIGNER_FPR)' \
	  'make deployment   Prepare local ceremony deployment (also PRIMARY_FPR)' \
	  'make publish      Publish signed toolkit to GitHub (see README)'

test:
	@bash tests/run-suites.sh $(TESTS)

testduration:
	@bash tests/run-suites.sh --timed $(TESTS)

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
