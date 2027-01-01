# Setup and lint for this repo. See "Setup, lint and secret scanning" in
# standards/core.md.
.PHONY: setup check-setup lint test

setup: ## Install the pinned tools into .bin/, turn on the git hooks, check for packages
	@scripts/install-tools
	git config core.hooksPath githooks
	@scripts/check-setup

check-setup: ## Fail unless `make setup` has been run in this clone
	@scripts/check-setup

lint: check-setup ## Check the setup, then run every lint check
	@scripts/lint

test: check-setup ## Show the hooks and the setup check refuse what they should
	scripts/test-hooks
