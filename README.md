# kplan

**KPlan** is a package manager for Kubernetes, built around the different roles involved.
Application developers package their application once, without piling up options to adapt it
to every environment. Platform operators describe their platform separately. An engine combines
the two into Kubernetes manifests at deploy time, ready for a GitOps tool such as Argo CD.

This repository is the **wrapper** for working on KPlan and application packages in your
organisation: it puts the KPlan repositories side by side and keeps your settings
(registry, git server, ...) in one file, outside of them.

Use it as a template: copy it into your organisation, adjust `kplan-settings.mk` and push it to
your own git server. If you work on the public `kplan-k8s/kplan` itself, keep your settings in
`kplan-local.mk` instead and set `KPLAN_CHECK_WRAPPER ?= yes` there.

## Roles

Deploying applications to a Kubernetes cluster involves many different roles. One person may
have several roles. In fact, on a development cluster, all of them may be assigned to one single person.

Usually the roles belong to different people, also outside your organisation. KPlan lets each
role work on its own part without affecting the others: a package installs with a few settings,
whatever storage or ingress API (Gateway API, Ingress) the cluster provides.

| Role | Wants to | Works on |
|------|----------|----------|
| **service owner** (application instance owner) | deploy a packaged application: choose package, version and platform, set the instance's configuration | instance configuration (KCL module) in a (usually private) app repository |
| **application package author** | package an application once, for every platform | a package module |
| **platform operator** | define the common services and settings applications get on a platform, and provide KPlan in GitOps (e.g. Argo CD config management plugin `argocd-cmp`) | a platform module, GitOps integration |
| **custom resource handler developer** | extend the engine with support for custom resources ("kinds" not directly handled, e.g. a MariaDB) | a handler module |
| **librarian** | provide a targeted, opinionated engine, e.g. for a kind of workload or an organisation's policies | an engine module and its tests |
| **kplan** | maintain the schema, the reference engine, kplan, and the Argo CD plugin (cmp) | the public repositories |
| **service operator** | run an instance of a packaged application: monitor it, keep it running | the cluster, the GitOps tool; no KPlan module |

## Getting started

Most people have one role and work in one repository of their own, without this wrapper:
service owners, application package authors and platform operators. The layers they don't work
on are fetched from the registries when they render for testing, just as in a GitOps render.

Librarians and kplan maintainers work with the wrapper; so do custom resource handler developers,
usually. With several roles, the wrapper is easier, but not required.

Everybody needs [kplan](https://github.com/kplan-k8s/cli#install) and [KCL](https://www.kcl-lang.io/docs/user_docs/getting-started/install)
0.13 (or later). Access to private registries and git servers is configured as for `docker` and `git` (see
kplan's [environment](https://github.com/kplan-k8s/cli#environment)).

### Service Owner

Works in one repository: the application instances.

1. Create a `kplan.yaml` at the top, naming the platform for the target Kubernetes cluster (see
   [application spec](https://github.com/kplan-k8s/cli#application-spec-kplanyaml)).
2. For each application instance, a directory with a `kplan.yaml` naming its package and
   version (`{ type: oci, url: <registry>/<category>/<name>, version: ... }`), and the instance's
   configuration in `main.k` (see `engine/examples/apps/`).
3. `kplan run <instance directory>` renders an instance from its `kplan.yaml` while you edit
   it; afterwards plain `kcl run` and your editor's KCL support work on it too (`run` writes the
   instance's `kcl.mod`, not to be committed). `--package DIR` or `--packages LIB` tests a
   package version not published yet. `kplan resolve .` writes a lock file next to each
   instance's `kplan.yaml`, pinning every module, as GitOps renders them
   (`kplan render . <instance directory>`).
4. Commit specs, locks and instance configurations. The GitOps tool renders the instances from
   them.
5. Renovate proposes new package and platform versions in pull requests, a workflow adds the lock
   files (see [the application specs
   repository](https://github.com/kplan-k8s/engine/blob/main/docs/guides/application-repository.md)). By hand: `kplan versions check` shows newer versions,
   `kplan versions update` takes them, followed by `kplan resolve .`.

| Settings | Artefacts | Tutorial | Guides |
|----------|-----------|----------|--------|
| none || [tutorial: running an MQTT broker](https://github.com/kplan-k8s/engine/blob/main/docs/tutorials/service-owner.md) | [getting started](https://github.com/kplan-k8s/engine/blob/main/docs/getting-started.md) (rendering an instance) |
|||| [configuration model](https://github.com/kplan-k8s/engine/blob/main/docs/concepts/configuration-model.md) |

### Application Package Author

Works in one repository: a library of packages, each in a directory of its own and published on
its own, as `<registry>/<category>/<name>:<version>` (the category is optional).

1. Start from a copy of the [package library template](https://github.com/kplan-k8s/package-template),
   with its Makefile, workflows and a test instance. A package is a directory with
   `kplan.yaml` of kind `KPlanPackage` (name, version, schema version) and `<name>.k`, without a
   `kcl.mod`; replace the template's `hello/` with yours.
2. Test instances go into `apps/`, like a service owner's repository: `apps/kplan.yaml` names a
   platform from its registry, each instance a directory with its `kplan.yaml` (the package from
   the checkout, `{ type: path, url: ../../<name> }`) and `main.k`. `kplan run apps/<instance>`
   renders it, without a lock file; afterwards `kcl run` works on it too and sees changes to the
   package at once. `apps/` is not published.

   ```text
   <name>/kplan.yaml  <name>.k             a package
   apps/kplan.yaml                         the platform, from a registry
   apps/<instance>/kplan.yaml              the package: { type: path, url: ../../<name> }
   apps/<instance>/main.k                  the test instance
   ```

3. `make check`. A package's version is its image's version: `make version P=<name>`. Publish it
   with `make release P=<name>` (a tag `[<category>/]<name>/<version>`) or the label `release` on a pull
   request; the template's workflows (GitHub or Gitea, see its [setup
   guide](https://github.com/kplan-k8s/package-template/blob/main/docs/setup.md)) publish it to `PACKAGE_REGISTRY`. `kplan versions check`
   reports a package that changed since its tag.
4. A public package repository can be listed below in
   [Application Package Repositories](#application-package-repositories).

| Settings | Artefacts | Tutorial | Guides |
|----------|-----------|----------|--------|
| `PACKAGE_REGISTRY` in the repository's settings; `CUSTOM_OCI` for test pushes | [package library template](https://github.com/kplan-k8s/package-template) | [Creating a KPlan application package](https://github.com/kplan-k8s/package-template/blob/main/docs/package-author.md) | [package authoring](https://github.com/kplan-k8s/engine/blob/main/docs/guides/package-authoring.md) |
|||| [troubleshooting](https://github.com/kplan-k8s/engine/blob/main/docs/guides/troubleshooting.md) |
|||| [Makefile for module repositories](https://github.com/kplan-k8s/engine/blob/main/docs/guides/module-makefile.md) |


### Platform Operator

Works in one repository: the platform (one module per cluster or environment, or one for all).

1. The platform is a KCL module: `schema.PlatformSettings` values, and a `kplan.yaml` of kind
   `KPlanPlatform` choosing schema version, engine implementation and custom resource handlers.
   Start from a copy of the [reference platform](https://github.com/kplan-k8s/platform-template), a
   template with the module Makefile and test instances: keep it as `platform-template/` and list it in
   `LEAK_EXEMPT`, or name it `platform-<name>/`.
2. Set your values, test with the instances in `apps/` (the spec takes packages from their
   registries and the platform from the checkout, `platform: { type: path, url: .. }`):
   `kplan run apps/<instance>`, `make check`; packages of your own for tests go into
   `apps/testpackages/`. Then publish it: `make build push`.
3. Run KPlan in GitOps with [argocd-cmp](https://github.com/kplan-k8s/argocd-cmp), the Argo CD
   config management plugin. If you mirror the official modules, name the schema and the engine
   with their mirror URLs in the platform's `kplan.yaml`, and point kplan at the mirror of the
   KCL modules (`KPLAN_KCL_OCI`; `KPLAN_SCHEMA_OCI`, `KPLAN_SCHEMA_GIT` for a schema named by
   version only, see its [environment](https://github.com/kplan-k8s/cli#environment)). Private
   registries and Gitea: see [below](#private-registries-and-gitea).

| Settings | Artefacts | Tutorial | Guides |
|----------|-----------|----------|--------|
| `CUSTOM_OCI`, `LEAK_EXEMPT`; kplan's environment for mirrors |  | the platform repository's [README](https://github.com/kplan-k8s/platform-template#your-own-platform) | [settings](https://github.com/kplan-k8s/platform-template/blob/main/docs/settings.md) |
|||| [handlers](https://github.com/kplan-k8s/platform-template/blob/main/docs/handlers.md) |

### With the wrapper

Your organisation keeps its own copy of this repository, with its settings in
`kplan-settings.mk`. Someone creates it once, from the public repository, on your git server
(an empty repository, here `git.example.com/acme/kplan`):

```sh
git clone https://github.com/kplan-k8s/kplan kplan && cd kplan
git remote rename origin upstream          # the public repository, for updates
git remote add origin https://git.example.com/acme/kplan
# fill in kplan-settings.mk (see Settings), then
git commit -am "Settings of acme" && git push -u origin main
```

Updates of the public repository are merged later with `git pull upstream main`. The copy is
private: it contains your settings.

Developers then clone the organisation's copy and the repositories it lists:

```sh
git clone https://git.example.com/acme/kplan kplan && cd kplan
make clone    # the public repositories, from KPLAN_GIT
make hooks    # leak check before every git push to a public repository
make status
```

Working alone, e.g. for a home lab, you can skip the copy: clone the public repository and put
your settings into `kplan-local.mk` instead, which git ignores.

Leave out the public repositories you don't need by setting their `*_DIRS` to empty in
`kplan-local.mk` (e.g. `CLI_DIRS ?=`). Clone your custom repositories next to them by hand:
platforms as `platform-*` (or `platform-template`, then listed in `LEAK_EXEMPT`), instances as `apps*`, others in the `*_DIRS` of their kind and, unless
they are public, in `LEAK_EXEMPT`. `make check`, `make build`, `make push` (custom modules to
`CUSTOM_OCI`) and `make versions` then cover all of them, e.g. a package together with the
instances using it. kplan built from `cli/` (`make -C cli build`, or `make install`)
has the settings' registries as its defaults.

To try changes of the checkouts without publishing them, let kplan take
every module it finds here instead of the registry:

```sh
export KPLAN_LOCAL=auto:~/projects/kplan     # the wrapper's directory; e.g. in your shell profile
kplan run apps/hello                     # notes on stderr name each module taken from a checkout
```

It applies to `kplan run`, `describe` and `package-test`; `resolve`, `render` and `versions`
(so also `make resolve` and `make versions`) ignore it with a warning. Single modules:
`engine:<dir>`, `schema:<dir>`, `platform:<dir>`, `packages:<dir>`, `handlers:<dir>`, see
kplan's [README](https://github.com/kplan-k8s/cli#usage).

### Custom Resource Handler Developer

1. Clone your handler repository into `handlers/`, list it in `HANDLER_DIRS` and, unless it is
   public, in `LEAK_EXEMPT`; you also need `schema/`, `engine/` and a platform to test it with.
   `engine/examples/handlers/monitoring/` is a complete handler.
2. List the handler in the test platform's `kplan.yaml`; `kplan run` and `resolve` check it
   against platform and engine; rendering generates the `crs` module the packages import the
   handler's schemas from.
3. Publish it with the [module Makefile](https://github.com/kplan-k8s/engine/blob/main/docs/guides/module-makefile.md); platforms then refer to it.

| Settings | Artefacts | Tutorial | Guides |
|----------|-----------|----------|--------|
| `HANDLER_DIRS`, `LEAK_EXEMPT`, `CUSTOM_OCI` |  | [custom resource handlers](https://github.com/kplan-k8s/engine/blob/main/docs/guides/custom-resource-handlers.md) |  |

### Librarian

1. Clone `schema/` and `engine/`, and your engine repository next to them in `ENGINE_DIRS` (e.g.
   `ENGINE_DIRS ?= engine my-engine`) and, unless it is public, in `LEAK_EXEMPT`.
2. Start from a copy of the reference engine and its tests, as described in
   [building an engine](https://github.com/kplan-k8s/engine/blob/main/docs/guides/building-an-engine.md); render the examples with it.
3. Publish it to `CUSTOM_OCI`; platforms choose it in their `kplan.yaml`.

| Settings | Artefacts | Tutorial | Guides |
|----------|-----------|----------|--------|
| `ENGINE_DIRS`, `LEAK_EXEMPT`, `CUSTOM_OCI`, `KPLAN_KCL_OCI` |  | [building an engine](https://github.com/kplan-k8s/engine/blob/main/docs/guides/building-an-engine.md) | [architecture](https://github.com/kplan-k8s/engine/blob/main/docs/concepts/architecture.md) |
|||| [engine reference](https://github.com/kplan-k8s/engine/blob/main/docs/reference/engine.md) |

### kplan

1. Clone the public `kplan-k8s/kplan` itself, keep your settings in `kplan-local.mk` with
   `KPLAN_CHECK_WRAPPER ?= yes`, then `make clone hooks`.
2. `make check` before every push; `make versions` until every reference is current and every
   module released (`make versions-update`, then `make check`, and `make resolve` for the lock
   files of the application repositories); `make publish` to push to the public repositories. Releases are published
   by the repositories' workflows; `make push` pushes test builds to `CUSTOM_OCI`.

| Settings | Artefacts | Tutorial | Guides |
|----------|-----------|----------|--------|
| (in `kplan-local.mk`): `CUSTOM_OCI` |  |  | [development guide](https://github.com/kplan-k8s/engine/blob/main/docs/contributing/development.md) |
| `KPLAN_PRIVATE_STRINGS`, `KPLAN_PUBLIC_NAME` ||| [compatibility](https://github.com/kplan-k8s/engine/blob/main/docs/compatibility.md) |
| `KPLAN_PUBLIC_EMAIL`, `KPLAN_CHECK_WRAPPER` ||| kplan's [development](https://github.com/kplan-k8s/cli#development) section |
|||| [leak check](#leak-check) |

## Layout

| Directory | Repository | Custom |
|-----------|------------|--------|
| `schema/` | [kplan-k8s/schema](https://github.com/kplan-k8s/schema) | avoid: a pull request is preferred, with the reasoning |
| `engine/` | [kplan-k8s/engine](https://github.com/kplan-k8s/engine): engine, examples, tests, documentation | yes: private engines for specific environments or other opinions |
| `cli/` | [kplan-k8s/cli](https://github.com/kplan-k8s/cli): kplan | avoid: a pull request is preferred, with the reasoning |
| `argocd-cmp/` | [kplan-k8s/argocd-cmp](https://github.com/kplan-k8s/argocd-cmp): the Argo CD config management plugin (container image with kplan and kcl) | yes: your own image, e.g. with further tools for preprocessors |
| `package-template/` | [kplan-k8s/package-template](https://github.com/kplan-k8s/package-template): the package library template | your copy of it goes into `PACKAGE_DIRS` under its own name and, unless it is public, `LEAK_EXEMPT` |
| `packages/` | [kplan-k8s/packages](https://github.com/kplan-k8s/packages): packages of open-source applications | of course, very welcome: a pull request gets yours listed in [Application Package Repositories](#application-package-repositories) |
| `platform-template/` | [kplan-k8s/platform-template](https://github.com/kplan-k8s/platform-template): the reference platform, a template for yours | your copy of it is private: list it in `LEAK_EXEMPT`, or name it `platform-<name>/` |
| `platform-*/`, `apps*/` | your platforms and application instances | only |

Each directory is a git repository of its own. Not every directory has to be there. Directories
of a kind can be added, renamed or removed with the variables `SCHEMA_DIRS`, `ENGINE_DIRS`,
`HANDLER_DIRS`, `PACKAGE_DIRS`, `CLI_DIRS`, `CMP_DIRS`, `PLATFORM_DIRS` and `APP_DIRS` in
`kplan-settings.mk`, e.g. `PLATFORM_DIRS ?= platform-prod platform-lab`; `LEAK_EXEMPT` lists
those of the public kinds (and `platform-template`) that are not public.

## Application Package Repositories

The following is a list of KPlan application package repositories you can use or reference.
Listed as reported to us; we don't monitor them, and they may be out of date.

- KPlan packages: https://github.com/kplan-k8s/packages

## Private registries and Gitea

KPlan runs on a private Git server and registry as on GitHub: e.g. Gitea with Gitea Actions, and
Harbor or Gitea's package registry. The CI jobs run in the [argocd-cmp](https://github.com/kplan-k8s/argocd-cmp#in-ci)
image, without container options and without root, so a Gitea runner on Kubernetes runs them
too.

| Who | What | Where |
|-----|------|-------|
| Service Owner | the lock workflow for Renovate's pull requests: registry login, mirrors | [the application specs repository](https://github.com/kplan-k8s/engine/blob/main/docs/guides/application-repository.md) |
| Application Package Author | check, release label and publish workflows in `.gitea/workflows/`, their settings | [package library setup](https://github.com/kplan-k8s/package-template/blob/main/docs/setup.md) |
| Platform Operator | the schema's and engine's location in `kplan.yaml`, credentials for `make push` and `make check` | [platform README](https://github.com/kplan-k8s/platform-template#private-registries-and-gitea) |
| Platform Operator | Argo CD's plugin with a pull secret as its Docker config | [argocd-cmp README](https://github.com/kplan-k8s/argocd-cmp#usage) |

Merge a pull request only after its workflow has pushed its commit (lock files, versions): a
merge at the same moment fails ("the head was updated").

## Settings

`kplan-settings.mk` holds the organisation's settings and is committed in your copy;
`kplan-local.mk` (same format, ignored by git) holds your personal ones. Every line has the form
`NAME ?= value`; a line commented out shows the public default.

| Setting | Public default | Meaning |
|---------|----------------|---------|
| `KPLAN_GIT` | `https://github.com/kplan-k8s` | git base `make clone` clones the public repositories from |
| `KPLAN_KCL_OCI` | `ghcr.io/kcl-lang` | OCI base of the KCL modules engines and handlers depend on, e.g. a mirror |
| `CUSTOM_OCI` | none | OCI base `make push` pushes custom modules to (`<base>/<module>`; packages to `<base>/packages/<category>/<name>`), e.g. a private test registry; official modules and package libraries are released by their workflows. kplan also uses it: `versions` looks for releases there, `run` and `resolve` take a module from there if it has the version |
| `LEAK_EXEMPT` | none | directories of the public kinds (schema to argocd-cmp, and `platform-template`) that are not public, e.g. a private package repository: not cloned, not checked for leaks, not published |
| `KPLAN_PUBLIC_REMOTE` | `origin` | git remote of the public repositories that `make publish` pushes to |
| `KPLAN_PRIVATE_STRINGS` | none | further strings that must not appear in public repositories: internal domains, server names, e-mail domains, ...; separated by spaces, literal (not patterns), found anywhere, also inside longer words, case-insensitively |
| `KPLAN_PUBLIC_NAME`, `KPLAN_PUBLIC_EMAIL` | none | git identity `make hooks` sets in the public repositories |
| `KPLAN_CHECK_WRAPPER` | `no` | `yes`: the leak check, hooks and `make publish` also cover the wrapper itself |

The first assignment wins: the command line and the environment
(`make push CUSTOM_OCI=...`), then `kplan-local.mk`, then `kplan-settings.mk`, then the public
default. The sub-repositories' Makefiles read the same files (from `../` or `../../`, or the path
in `KPLAN_SETTINGS`), so `make push` inside `schema/` uses them too; without the wrapper they use
the public defaults. Platform and handler repositories get the same behaviour from the engine's
Makefile template (`engine/docs/guides/module-makefile.md`), package libraries from the
[package library template](https://github.com/kplan-k8s/package-template). kplan's `make build`
compiles `KPLAN_GIT` (for the schema) and `KPLAN_KCL_OCI` in as its default module sources (release
builds keep the public ones), as does `make install`; the versions
targets use `cli/bin/kplan` if built, else the installed `kplan` (`KPLAN_CLI`).

## Targets

| Target | What it does |
|--------|--------------|
| `make help` | targets, and which sub-repositories are present |
| `make clone` | clones the missing public repositories from `$(KPLAN_GIT)/<name>.git`, the last element of their directory |
| `make pull` | `git pull --ff-only` of the wrapper and every present sub-repository; one that has diverged, has no upstream branch or whose changes conflict is left as it is and listed |
| `make status` | branch, uncommitted and unpushed changes of every sub-repository |
| `make check`, `make build`, `make push` | the same target in every present sub-repository that has it, in dependency order (schema, engine, handlers, packages, cli, cmp, platforms, apps); failures are listed at the end |
| `make install` | builds kplan in `cli/` with the settings compiled in and installs it to `/usr/local/bin` (`PREFIX=~/.local`: `~/.local/bin`; also `BINDIR`, `DESTDIR`) |
| `make versions [C=COMPONENT...]` | `kplan versions check` over all sub-repositories: a row per component (application spec, package, platform, handler, engine, schema) that is not released (tagged, unchanged since, tag pushed) or has references that are not the current version (the local checkout's, else the latest published, also in `CUSTOM_OCI`; `ALL=1`: every component; `OFFLINE=1`: local only; `REV=1`: schema first) |
| `make versions-update [C=COMPONENT...]` | `kplan versions update`: sets the references of the components (default: all, e.g. `C=platform`) to the current versions |
| `make resolve` | `kplan resolve` of the application repositories (`APP_DIRS`): a lock file per instance, e.g. after a new platform version; failures are listed at the end. The test instances in `apps/` of the module repositories need none (their `make check` renders them with `kplan run`) |
| `make leakcheck` | fails if a private setting appears in the files of a public repository |
| `make hooks` | installs a pre-push hook in every public repository (the leak check on the commits being pushed) and sets the public git identity there, if configured |
| `make publish` | leak check of files and outgoing commits, shows what would be pushed, then, after you type `yes`, pushes the current branch and its tags of every public repository to `$(KPLAN_PUBLIC_REMOTE)` |

Publishing a release to the official OCI registry is left to the public repositories' workflows;
`make publish` only pushes git.

## Leak check

Internal identities are kept out by configuration: `make hooks` sets the
public identity in each public repository, and the leak check refuses commits whose author or
committer matches a private pattern, e.g. your e-mail domain.

The strings checked are `KPLAN_GIT` and `KPLAN_KCL_OCI` when they differ from the public
defaults, `CUSTOM_OCI` and `KPLAN_PRIVATE_STRINGS`, compared case-insensitively. `make leakcheck` searches the tracked and
new (not ignored) files of the public repositories; the pre-push hook and `make publish` also
search the outgoing commits (changes, messages, authors and committers). A private value that was committed and
removed again is still in the history: the push is refused until the commits are rewritten.

The pre-push hook skips the check for pushes to a private destination, i.e. a remote whose URL
contains one of these strings: list your git server in `KPLAN_PRIVATE_STRINGS`, so that the
organisation's copy of the wrapper and mirrors of the public repositories can be pushed there.
It also skips repositories the settings no longer cover.

## License

Apache-2.0, see [LICENSE](LICENSE). Copyright The KPlan authors.
