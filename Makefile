# Run shell tests and manage Go linting and formatting with mise.
.DEFAULT_GOAL := help

DIFF ?= false  ## Preview Go formatting changes without writing files
FIX ?= false  ## Apply supported Go lint fixes
GO_MODULE ?= .  ## Directory containing go.mod
GO_PACKAGES ?= ./...  ## Packages to lint or format within GO_MODULE
GOLANGCI_LINT := mise exec -C "$(CURDIR)" -- golangci-lint

.PHONY: sync_ghostty
sync_ghostty:  ## Sync the ghostty terminal configuration
	cp -r $$HOME/.config/ghostty/ .config/ghostty/

.PHONY: sync_starship
sync_starship:  ## Sync the Starship prompt configuration
	cp -r $$HOME/.config/starship.toml .config/starship.toml

.PHONY: sync_zsh
sync_zsh:  ## Sync the ZSH shell configuration
	cp $$HOME/.zshrc .zshrc
	cp -r $$HOME/.config/zsh/ .config/zsh/

.PHONY: bootstrap
bootstrap:  ## Install Homebrew packages, set up dotfiles, and install pinned tools
	@sh scripts/bootstrap.sh "$(MAKE)"

.PHONY: setup
setup: setup_links setup_hunk  ## Symlink dotfiles and install Hunk extensions

.PHONY: setup_hunk
setup_hunk:  ## Install or update Hunk extensions
	hunk extension install --yes evantravers/hunk-mark-as-reviewed || hunk extension update hunk-mark-as-reviewed

.PHONY: setup_herdr
setup_herdr:  ## Switch the open Herdr window to the main-aicosts layout
	@herdr-app do layout.switch --name main-aicosts || echo "Open Herdr, then run: make setup_herdr" >&2

.PHONY: setup_links
setup_links:  ## Symlink dotfiles into HOME (backs up existing files)
	./scripts/link_dotfiles.sh $(CURDIR)

# ─── Go tooling ────────────────────────────────────────────────────────────────

.PHONY: go-errortype go-fmt go-hawk go-lint go-vuln tools-install tools-verify
go-errortype:  ## Check Go error type consistency and comparisons (opts: GO_MODULE, GO_PACKAGES, DIFF=true, FIX=true)
	@test -f "$(strip $(GO_MODULE))/go.mod" || { echo "Set GO_MODULE to a directory containing go.mod." >&2; exit 1; }
	mise exec -- sh -c 'cd "$$1" && shift && exec errortype "$$@"' sh \
		"$(strip $(GO_MODULE))" $(if $(filter true,$(DIFF)),-fix -diff,$(if $(filter true,$(FIX)),-fix)) $(GO_PACKAGES)

go-fmt:  ## Format Go packages (opts: GO_MODULE, GO_PACKAGES, DIFF=true)
	@test -f "$(strip $(GO_MODULE))/go.mod" || { echo "Set GO_MODULE to a directory containing go.mod." >&2; exit 1; }
	mise exec -- sh -c 'cd "$$1" && shift && exec golangci-lint fmt "$$@"' sh \
		"$(strip $(GO_MODULE))" -c "$(CURDIR)/.golangci.yml" $(if $(filter true,$(DIFF)),--diff-colored) $(GO_PACKAGES)

go-lint:  ## Lint Go packages (opts: GO_MODULE, GO_PACKAGES, FIX=true)
	@test -f "$(strip $(GO_MODULE))/go.mod" || { echo "Set GO_MODULE to a directory containing go.mod." >&2; exit 1; }
	mise exec -- sh -c 'cd "$$1" && shift && exec golangci-lint run "$$@"' sh \
		"$(strip $(GO_MODULE))" -c "$(CURDIR)/.golangci.yml" $(if $(filter true,$(FIX)),--fix) $(GO_PACKAGES)

go-hawk:  ## Check Go concurrency and resource lifecycles (opts: GO_MODULE, GO_PACKAGES)
	@test -f "$(strip $(GO_MODULE))/go.mod" || { echo "Set GO_MODULE to a directory containing go.mod." >&2; exit 1; }
	mise exec -- sh -c 'cd "$$1" && shift && exec gohawk "$$@"' sh \
		"$(strip $(GO_MODULE))" $(GO_PACKAGES)

go-vuln:  ## Check Go code and dependencies for known vulnerabilities (opts: GO_MODULE, GO_PACKAGES)
	@test -f "$(strip $(GO_MODULE))/go.mod" || { echo "Set GO_MODULE to a directory containing go.mod." >&2; exit 1; }
	mise exec -- sh -c 'cd "$$1" && shift && exec govulncheck "$$@"' sh \
		"$(strip $(GO_MODULE))" $(GO_PACKAGES)

tools-install:  ## Install the pinned tools with mise
	mise install

tools-verify:  ## Validate the repo's golangci-lint configuration
	$(GOLANGCI_LINT) config verify -c "$(CURDIR)/.golangci.yml"

.PHONY: test
test:  ## Run the shell tests
	@node ./test/pi_copilot_cost.test.cjs
	@zsh ./test/aicosts.zsh
	@node ./test/herdr_shell_pane_ansi.test.cjs
	@./test/au.zsh
	@./test/repos_update.zsh

help:
	@printf "Targets\n"
	@(grep -h -E '^[0-9a-zA-Z_.-]+:.*?## .*$$' $(MAKEFILE_LIST) || true) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-22s\033[0m %s\n", $$1, $$2}'
	@printf "\nDefault target\n"
	@printf "\033[36m%s\033[0m" $(.DEFAULT_GOAL)
	@printf "\n\nMake Variables\n"
	@(grep -h -E '^[0-9a-zA-Z_.-]+\s[:?]?=.*? ## .*$$' $(MAKEFILE_LIST) || true) | sort | awk 'BEGIN {FS = "[:?]?=.*?## "}; {printf "\033[36m%-25s\033[0m %s\n", $$1, $$2}'
