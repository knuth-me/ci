SCRIPTS := $(wildcard */*.sh)
REPO ?=
PLATFORMS ?= linux-x64
VERSION ?=
DRY_RUN ?=

.PHONY: lint test pick-live release

lint: ## shellcheck, actionlint and yamllint
	shellcheck --norc $(SCRIPTS)
	actionlint
	yamllint --strict .

test: ## the picker against saved runner lists, and the version rules
	sh tests/run.sh

pick-live: ## where would REPO=owner/name's jobs run now (your gh sign-in, read-only)
	@test -n "$(REPO)" || { echo "usage: make pick-live REPO=owner/name [PLATFORMS='linux-x64 macos-arm64']"; exit 2; }
	@GH_TOKEN="$$(gh auth token)" GITHUB_REPOSITORY="$(REPO)" GITHUB_OUTPUT=/dev/stdout PLATFORMS="$(PLATFORMS)" sh pick/pick.sh

release: ## owner only: release VERSION=1.x.y of main and move the major tag; DRY_RUN=1 prints
	DRY_RUN="$(DRY_RUN)" sh release/release.sh "$(VERSION)"
