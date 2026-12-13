# Settings of this organisation for the KPlan repositories (kplan wrapper).
#
# Every line has the form `NAME ?= value`. Lines that are commented out show the public default,
# which applies as long as they stay commented. Personal overrides go into kplan-local.mk (ignored
# by git, same format), which takes precedence; the command line and the environment override
# both: `make push CUSTOM_OCI=...`.
#
# The sub-repositories read this file (see their Makefiles); they never contain these values.
# `make leakcheck` and the pre-push hooks (`make hooks`) make sure it stays that way.

# OCI base of the KCL modules (k8s, ...) engines and handlers depend on, e.g. a mirror; compiled
# into kplan by its `make build`
# KPLAN_KCL_OCI ?= ghcr.io/kcl-lang

# git base the public sub-repositories are cloned from: <base>/schema, <base>/engine, ...
# KPLAN_GIT ?= https://github.com/kplan-k8s

# OCI base `make push` pushes modules to: <base>/<module name>. Custom modules (packages,
# platforms, ...) are published this way; official ones by their repositories' workflows, so for
# them it is e.g. a private registry for tests.
# CUSTOM_OCI ?=

# git remote of the public sub-repositories that `make publish` pushes to
# KPLAN_PUBLIC_REMOTE ?= origin

# Further strings that must never appear in the public sub-repositories, separated by spaces:
# internal domains, registry and git server names, ... (CUSTOM_OCI, and KPLAN_GIT and KPLAN_KCL_OCI
# when they differ from the public default, are checked anyway). Literal strings, not
# patterns: found anywhere, also inside longer words or URLs, compared case-insensitively.
# KPLAN_PRIVATE_STRINGS ?=

# git identity `make hooks` configures in the public sub-repositories, so that no internal name or
# e-mail address ends up in public commits (the leak check also checks authors and committers).
# re-run 'make hooks' after changes to these variables.
# KPLAN_PUBLIC_NAME  ?=
# KPLAN_PUBLIC_EMAIL ?=

# Also check the wrapper itself for leaks (`yes` in the public kplan-k8s/kplan; an organisation's
# copy is private and keeps its settings here).
# KPLAN_CHECK_WRAPPER ?= no

# Sub-repositories by kind, as directories of the wrapper; there may be several of a kind, and
# missing ones are skipped. Public ones are checked for leaks; platforms and apps are your own,
# except `platform-template`, the reference platform (a template: your copy goes into LEAK_EXEMPT, or name
# it platform-<name>).
# SCHEMA_DIRS   ?= schema
# ENGINE_DIRS   ?= engine
# HANDLER_DIRS  ?= handlers/handler-airlock-microgateway
# PACKAGE_DIRS  ?= package-template packages
# CLI_DIRS      ?= cli
# CMP_DIRS      ?= argocd-cmp
# PLATFORM_DIRS ?= platform-template $(filter-out platform-template,$(wildcard platform*))
# APP_DIRS      ?= $(wildcard apps*)
# Those of the public kinds (schema to argocd-cmp, and `platform-template`) that are not public, e.g. a
# private package repository or your platform kept as `platform-template`: not cloned, not checked for leaks, not
# published.
# LEAK_EXEMPT   ?=
