# Setup and lint for this repo. See "Pre-commit and secret scanning" in
# standards/core.md.
PRE_COMMIT ?= pre-commit

.PHONY: setup check-setup lint test

setup: ## Install the git hooks, then check them
	@scripts/check-setup --tools-only $(PRE_COMMIT)
	$(PRE_COMMIT) install
	@scripts/check-setup $(PRE_COMMIT)

check-setup: ## Fail unless the tools and git hooks are installed
	@scripts/check-setup $(PRE_COMMIT)

lint: check-setup ## Check the setup, then run every lint check
	$(PRE_COMMIT) run --all-files

test: ## Show the hooks and the setup check refuse what they should
	scripts/test-hooks
