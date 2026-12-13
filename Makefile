# kplan wrapper: the KPlan repositories side by side, with this organisation's settings.
# `make help` lists the targets; README.md describes the setup.

# Settings: personal, then the organisation's, then the public defaults below (first one wins).
-include kplan-local.mk kplan-settings.mk
# The sub-repositories' Makefiles read the same files, also from deeper directories.
export KPLAN_SETTINGS := $(abspath kplan-settings.mk)

# Public defaults (also the reference for the leak check: only values differing from them leak).
DEFAULT_KPLAN_GIT := https://github.com/kplan-k8s
DEFAULT_KPLAN_KCL_OCI := ghcr.io/kcl-lang

KPLAN_GIT              ?= $(DEFAULT_KPLAN_GIT)
KPLAN_KCL_OCI          ?= $(DEFAULT_KPLAN_KCL_OCI)
KPLAN_PUBLIC_REMOTE    ?= origin
KPLAN_PRIVATE_STRINGS  ?=
KPLAN_PUBLIC_NAME      ?=
KPLAN_PUBLIC_EMAIL     ?=
KPLAN_CHECK_WRAPPER    ?= no
# OCI base `make push` pushes modules to (official ones are published by their workflows): no default.
# kplan's versions check also looks up published versions there.
CUSTOM_OCI             ?=
export CUSTOM_OCI

SCHEMA_DIRS   ?= schema
ENGINE_DIRS   ?= engine
HANDLER_DIRS  ?= handlers/handler-airlock-microgateway
PACKAGE_DIRS  ?= package-template packages
CLI_DIRS      ?= cli
CMP_DIRS      ?= argocd-cmp
PLATFORM_DIRS ?= platform-template $(filter-out platform-template,$(wildcard platform*))
APP_DIRS      ?= $(wildcard apps*)
# Sub-repositories of the kinds above that are not public (e.g. a private package repository):
# not cloned, not checked for leaks, not published.
LEAK_EXEMPT   ?=

# Public sub-repositories: cloned from KPLAN_GIT, checked for leaks, pushed by `make publish`. Of the
# platforms only `platform-template`, the reference platform; your own ones are private.
PUBLIC_DIRS ?= $(filter-out $(LEAK_EXEMPT),$(SCHEMA_DIRS) $(ENGINE_DIRS) $(HANDLER_DIRS) $(PACKAGE_DIRS) $(CLI_DIRS) $(CMP_DIRS) $(filter platform-template,$(PLATFORM_DIRS)))
# All of them, in dependency order.
ALL_DIRS    := $(SCHEMA_DIRS) $(ENGINE_DIRS) $(HANDLER_DIRS) $(PACKAGE_DIRS) $(CLI_DIRS) $(CMP_DIRS) $(PLATFORM_DIRS) $(APP_DIRS)
PRESENT     := $(strip $(foreach d,$(ALL_DIRS),$(if $(wildcard $(d)/.),$(d))))
MISSING     := $(filter-out $(PRESENT),$(ALL_DIRS))
# Repositories the leak check, the hooks and publish cover: the present public ones, and the
# wrapper itself with KPLAN_CHECK_WRAPPER=yes.
CHECKED     := $(if $(filter yes,$(KPLAN_CHECK_WRAPPER)),.) $(filter $(PRESENT),$(PUBLIC_DIRS))

# Strings that must not appear in public sub-repositories.
LEAK_STRINGS = $(filter-out $(DEFAULT_KPLAN_GIT) $(DEFAULT_KPLAN_KCL_OCI),$(KPLAN_GIT) $(KPLAN_KCL_OCI)) $(CUSTOM_OCI) $(KPLAN_PRIVATE_STRINGS)

# kplan for the versions targets: the one built in cli/, else the installed one.
KPLAN_CLI ?= $(firstword $(wildcard $(addsuffix /bin/kplan,$(CLI_DIRS))) kplan)
# the oldest kplan the targets work with
KPLAN_CLI_MIN := 0.12.0

.PHONY: help clone pull status check build push install versions versions-update resolve leakcheck leak-strings checked-dirs hooks publish kplan-version

help:
	@echo "  clone      clone the missing public sub-repositories from $(KPLAN_GIT)"
	@echo "  pull       git pull --ff-only of the wrapper and every sub-repository (fast-forward only: no merges)"
	@echo "  status     branch, uncommitted and unpushed changes of every sub-repository"
	@echo "  check      run 'make check' in every sub-repository"
	@echo "  build      run 'make build' in every sub-repository"
	@echo "  push       run 'make push' in every sub-repository (to $(or $(CUSTOM_OCI),CUSTOM_OCI))"
	@echo "  install    build and install kplan from $(CLI_DIRS) (to /usr/local/bin; PREFIX=~/.local: ~/.local/bin)"
	@echo "  versions [C=COMPONENT...]  components not released or with outdated references (ALL=1: all, OFFLINE=1: local only, REV=1: schema first)"
	@echo "  versions-update [C=COMPONENT...]  set the references of the components (default: all) to the current versions"
	@echo "  resolve    kplan resolve of the application repositories (APP_DIRS): new lock files"
	@echo "  leakcheck  check the public sub-repositories for private settings"
	@echo "  hooks      install the leak check as pre-push hook and set the public git identity in the public sub-repositories"
	@echo "  publish    leak check, then git push to '$(KPLAN_PUBLIC_REMOTE)' of the public sub-repositories, after confirmation"
	@echo
	@echo "present:$(if $(PRESENT), $(PRESENT), none)"
	@echo "missing:$(if $(MISSING), $(MISSING), none)"

clone:
	@failed=; for d in $(PUBLIC_DIRS); do \
		if [ -e "$$d" ]; then echo "$$d: present"; continue; fi; \
		echo "$$d: git clone $(KPLAN_GIT)/$${d##*/}.git"; \
		mkdir -p "$$(dirname "$$d")" && git clone -q "$(KPLAN_GIT)/$${d##*/}.git" "$$d" || failed="$$failed $$d"; \
	done; \
	[ -z "$$failed" ] || { echo "clone failed:$$failed"; exit 1; }

# Colored on a terminal, unless NO_COLOR is set (as kplan): changes and unpushed commits
# yellow, a detached HEAD and a branch without upstream red.
status:
	@if [ -t 1 ] && [ -z "$${NO_COLOR+x}" ]; then \
		bold=$$(printf '\033[1m'); red=$$(printf '\033[31m'); green=$$(printf '\033[32m'); \
		yellow=$$(printf '\033[33m'); cyan=$$(printf '\033[36m'); off=$$(printf '\033[0m'); \
	else bold= red= green= yellow= cyan= off=; fi; \
	count() { case "$$1" in 0) printf '%s%3s%s' "$$green" "$$1" "$$off";; '?') printf '%s%3s%s' "$$red" "$$1" "$$off";; *) printf '%s%3s%s' "$$yellow" "$$1" "$$off";; esac; }; \
	for d in $(PRESENT); do \
		if ! git -C "$$d" rev-parse --git-dir >/dev/null 2>&1; then printf '%s%-12s%s %snot a git repository%s\n' "$$bold" "$$d" "$$off" "$$red" "$$off"; continue; fi; \
		branch=$$(git -C "$$d" symbolic-ref --short -q HEAD || echo detached); \
		case "$$branch" in detached) bc=$$red;; main|master) bc=;; *) bc=$$cyan;; esac; \
		changes=$$(git -C "$$d" status --porcelain | wc -l | tr -d ' '); \
		ahead=$$(git -C "$$d" rev-list --count '@{upstream}..HEAD' 2>/dev/null || echo "?"); \
		printf '%s%-12s%s %s%-12s%s %s uncommitted  %s unpushed\n' "$$bold" "$$d" "$$off" "$$bc" "$$branch" "$$off" "$$(count $$changes)" "$$(count $$ahead)"; \
	done

# Updates the wrapper and every present sub-repository from its upstream branch, fast-forward only:
# a repository whose branch has diverged, has no upstream or whose changes conflict is left as it is
# and listed at the end.
pull:
	@failed=; for d in . $(PRESENT); do \
		if ! git -C "$$d" rev-parse --git-dir >/dev/null 2>&1; then echo "== $$d: not a git repository, skipped"; continue; fi; \
		if ! git -C "$$d" rev-parse -q --verify '@{upstream}' >/dev/null 2>&1; then echo "== $$d: no upstream branch, skipped"; continue; fi; \
		before=$$(git -C "$$d" rev-parse HEAD); \
		if git -C "$$d" pull -q --ff-only; then \
			n=$$(git -C "$$d" rev-list --count "$$before..HEAD"); \
			if [ "$$n" = 0 ]; then echo "== $$d: up to date"; else echo "== $$d: $$n new commits"; fi; \
		else failed="$$failed $$d"; fi; \
	done; \
	[ -z "$$failed" ] || { echo "not updated (diverged or conflicting changes):$$failed"; exit 1; }

# Runs the target in every present sub-repository that has it, and reports failures at the end.
check build push:
	@failed=; for d in $(PRESENT); do \
		if [ ! -f "$$d/Makefile" ]; then echo "== $$d: no Makefile, skipped"; continue; fi; \
		if ! $(MAKE) -C "$$d" -pRrq : 2>/dev/null | grep -q '^$@:'; then echo "== $$d: no target '$@', skipped"; continue; fi; \
		echo "== $$d: make $@"; \
		$(MAKE) -C "$$d" $@ || failed="$$failed $$d"; \
	done; \
	[ -z "$$failed" ] || { echo "make $@ failed in:$$failed"; exit 1; }

# Builds and installs kplan, with the settings compiled in (see the cli's make build);
# PREFIX, BINDIR and DESTDIR reach the cli's make install.
install:
	@d='$(firstword $(filter $(PRESENT),$(CLI_DIRS)))'; \
	[ -n "$$d" ] || { echo "no cli sub-repository ($(CLI_DIRS)): make clone"; exit 1; }; \
	$(MAKE) -C "$$d" install

versions: kplan-version
	$(KPLAN_CLI) versions check $(C) $(addprefix -C ,$(PRESENT)) $(if $(OFFLINE),--offline) $(if $(REV),--rev) $(if $(ALL),-v)

versions-update: kplan-version
	$(KPLAN_CLI) versions update $(C) $(addprefix -C ,$(PRESENT)) $(if $(OFFLINE),--offline) $(if $(REV),--rev)

# Resolves the application specs of the application repositories (APP_DIRS): a lock file each,
# e.g. after a new platform, engine or schema version. The test instances in apps/ of the module
# repositories need none: their make check renders them with kplan run. Failures are listed at
# the end.
resolve: kplan-version
	@failed=; for dir in $(filter $(APP_DIRS),$(PRESENT)); do \
		[ -n "$$(find "$$dir" -name kplan.yaml 2>/dev/null | head -n 1)" ] || continue; \
		echo "== $$dir: kplan resolve"; \
		$(KPLAN_CLI) resolve "$$dir" || failed="$$failed $$dir"; \
	done; \
	[ -z "$$failed" ] || { echo "make resolve failed in:$$failed"; exit 1; }

leakcheck:
	@KPLAN_LEAK_STRINGS='$(strip $(LEAK_STRINGS))' bin/kplan-leakcheck $(CHECKED)

# For the pre-push hook: the strings the leak check looks for, one per line.
leak-strings:
	@for s in $(LEAK_STRINGS); do echo "$$s"; done

# For the pre-push hook: the repositories the leak check covers, one per line.
checked-dirs:
	@for d in $(CHECKED); do echo "$$d"; done

hooks:
	@for d in $(CHECKED); do \
		bin/kplan-install-hook "$$d" || exit 1; \
		if [ -n '$(KPLAN_PUBLIC_EMAIL)' ]; then \
			git -C "$$d" config user.name '$(KPLAN_PUBLIC_NAME)' && git -C "$$d" config user.email '$(KPLAN_PUBLIC_EMAIL)' && \
			echo "$$d: git identity $(KPLAN_PUBLIC_NAME) <$(KPLAN_PUBLIC_EMAIL)>"; \
		fi; \
	done

publish:
	@KPLAN_LEAK_STRINGS='$(strip $(LEAK_STRINGS))' bin/kplan-publish '$(KPLAN_PUBLIC_REMOTE)' $(CHECKED)

# Fails if kplan is older than KPLAN_CLI_MIN; development builds (no release number) pass.
kplan-version:
	@v=$$($(KPLAN_CLI) --version 2>/dev/null | sed -n 's/^kplan version v\{0,1\}\([0-9][0-9.]*\)$$/\1/p'); \
	[ -z "$$v" ] || printf '%s\n%s\n' '$(KPLAN_CLI_MIN)' "$$v" | sort -V -C || \
		{ echo "kplan $$v is too old: $(KPLAN_CLI_MIN) or newer is needed"; exit 1; }
