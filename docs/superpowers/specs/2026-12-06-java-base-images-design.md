# Design: General-purpose Java base images from apko + Chainguard (Wolfi)

Date: 2026-12-06
Status: v2 (re-baselined) — awaiting approval of the v2 delta

## Re-baseline v2 (2026-12-06, user requirement) — supersedes conflicting v1 details

**New target:** the three images must **functionally equal** Chainguard's own
reference image
`cgr.dev/29b6b269fb3fb31c607a588defdadf4df86ba3dc/adoptium-jre:latest-headless`
(Adoptium OpenJDK 27 headless JRE; 32 installed packages; per-package SPDX
SBOMs embedded at `var/lib/db/sbom/`).

**Chosen path (user decision):** *functional equality from the public Wolfi
package repo* — no Chainguard private-repo credentials. The JVM package is
Wolfi's `openjdk-N-jre-headless` (public, signed, reachable at
`packages.wolfi.dev`), **not** the reference's `adoptium-openjdk-*` (which
live in Chainguard's private repo, 403 without a token). The SBOMs therefore
match in *structure and all supporting packages* and differ only in the JVM
distro entry (OpenJDK-vs-Adoptium) — an accepted, documented difference.

**Chosen version set (user decision):** **17 / 21 / 25** (LTS majors only;
the reference's major 27 is excluded as non-LTS).

**Per-major package + JAVA_HOME mapping (user decision, 2026-12-06):**

| Major | JVM packages | `JAVA_HOME` | Notes |
|---|---|---|---|
| 17 | `openjdk-17-jre-base` (+ ca-certificates-bundle) | `/usr/lib/jvm/java-17-openjdk` | Wolfi has no `-headless`/`default-jvm-headless` for 17; `jre-base` is the lean no-GUI runtime (verified: 21 pkgs, zero X11). Deviation D1: 17-only `JAVA_HOME` path; D2: image adds a `/usr/bin/java → ../lib/jvm/java-17-openjdk/bin/java` symlink (the package-provided link dangles without `default-jvm`). |
| 21 | `openjdk-21-jre-headless`, `openjdk-21-default-jvm-headless` | `/usr/lib/jvm/default-jvm` | exact reference shape |
| 25 | `openjdk-25-jre-headless`, `openjdk-25-default-jvm-headless` | `/usr/lib/jvm/default-jvm` | exact reference shape |

All three images remain headless (no X11/GUI packages in any of them).

**Property-equality target** (what "equal" means, asserted per image):

| Property | Reference value | Our assertion |
|---|---|---|
| `USER` | `65532` (nonroot) | `users.exist nonroot uid 65532` + config `USER: nonroot` |
| `ENTRYPOINT` | `["/usr/bin/java"]` | image yaml `entrypoint: ["/usr/bin/java"]` (verified via docker inspect, not CST) |
| `ENV JAVA_HOME` | `/usr/lib/jvm/default-jvm` | install `openjdk-N-default-jvm-headless` + `env: JAVA_HOME=/usr/lib/jvm/default-jvm` |
| shell | absent (no `/bin/sh`, no `busybox`) | `files.not_exist` for both; drop `busybox` if the base pulls it |
| labels | `org.opencontainers.image.*` | same keys; `title` = `java-jre-N` |
| SBOM | SPDX embedded at `var/lib/db/sbom/` | apko `--sbom` (default on, spdx) → same layout |
| runtime | `java -version` major N | `exec` regex `version "N\.` |

Everything else in this document that conflicts with the above (e.g. v1's
"no entrypoint" stance, any OpenJDK-vs-Adoptium assumption, the `:latest`
discussion) is superseded. What stands: three images, apko + signed public
Wolfi, CST as the 100% gate, major-version tags only (no `latest`), x86_64,
GHCR, GitHub Actions, `make tools` pinned-binary tooling (Task 1, complete).

---

# v1 design (superseded where conflicting — kept for the parts that stand)


## Intent and why

General-purpose **JRE base images** for Java containers, built with **apko** from
**Chainguard/Wolfi OpenJDK packages** and validated per image with
**Google container-structure-test** (`cst`). They live in
`ghcr.io/EzzOps` (repo `EzzOps/java-base-images`, private) and are consumed as
plain base images — Jib `--base-image` is the motivating use case, but the
images must stay tool-neutral: anything that can `FROM` a container image
(Docker, Buildpacks, distroless-style assembly, Jib, etc.) must be able to use them.

## Goals

- Three images, one per supported LTS major: `java-jre-17`, `java-jre-21`, `java-jre-25`.
- Each image = wolfi base + `openjdk-<N>-jre-headless` (no GUI/X11 deps, no `javac`).
- **Tool-neutral**: no opinionated entrypoint, no CMD, no baked-in workdir. Consumers set their own.
- Usable out of the box: `java` on `PATH`, `JAVA_HOME` set to the actual install dir.
- Runs as `nonroot` (uid 65532) by default — safer default, still overridable.
- OCI metadata labels (`org.opencontainers.image.*`).
- Every image is exercised by CST test cases (positive *and* negative assertions) before it may be pushed.
- CI (GitHub Actions) in the repo builds, tests, and pushes on `main`.

## Non-goals / anti-goals

- **Not** a JDK image set. If in-container compilation is ever needed, that is a
  follow-up request (JDK-flavor variants), not part of this.
- **Not** Temurin/Zulu/GraalVM: the production Wolfi repos only carry OpenJDK.
  Commercial Chainguard package hosts are out of scope.
- No image signing (cosign), no automated wolfi update bot, no vulnerability
  scanning, no aarch64 (single-arch `x86_64` for v1 — see Approaches/calls).

## Constraints

- Private GHCR: consumers (Jib etc.) need a token with package **read** on
  `ghcr.io/EzzOps`; the CI `GITHUB_TOKEN` needs package **write** (default).
- Wolfi packages are rebuilt on CVE fixes; images should re-build on `main`
  pushes or periodically, picking up package updates (CI on every `main` push
  covers the human-triggered case).

## Approaches considered

1. **apko YAML per image + local CST + GH Actions push** — *chosen.* apko is the
   requested tool, Wolfi is the requested package source, CST is the requested
   validator, GHCR is the requested registry. Nothing fights the intent.
2. Thin wrappers around Chainguard's prebuilt `cgr.dev` Java images (FROM + patch)
   — rejected: the user explicitly wants images built from apko + Wolfi
   packages, and wrappers inherit opinions (entrypoints, tags) we'd have to
   undo.
3. Custom melange builds of an arbitrary distro (e.g. Temurin) — rejected:
   much heavier (upstream source builds, license work) for a distro nobody has
   asked for; Wolfi OpenJDK already satisfies "general Java base".

Within approach 1, a call worth noting: 3 handwritten `image.yaml` files vs.
one template + generator. **Call: single template + generator**
(`images/jre.yaml.tpl` + `versions` list in the Makefile/script) so a version
or package rename lives in one place; generated YAMLs are checked in (or
generated in CI) for readability.

## The design (what gets built)

Repo `EzzOps/java-base-images` layout:

```
java-base-images/
├── Makefile                  # generate, build, test, (push handled by CI)
├── images/
│   ├── jre.yaml.tpl          # apko template with {{VERSION}} / {{PKG}}
│   └── java-jre-{17,21,25}.yaml   # generated from template + versions list
├── cst/
│   ├── common.yaml           # assertions shared by all images
│   └── java-jre-{17,21,25}.yaml    # per-version assertions
├── .github/workflows/images.yaml
└── docs/superpowers/specs/2026-12-06-java-base-images-design.md
```

### apko image definition (template, per version N)

- `repositories`: default Wolfi (`apk+https://packages.wolfi.dev`) with the
  default Wolfi signature verification (apko default) — **do not** disable
  signature checks.
- `base`: `wolfi-base` explicitly.
- `contents.packages`: `openjdk-N-jre-headless`.
- `env`: `JAVA_HOME` = the OpenJDK install dir for N (exact path verified
  during implementation, e.g. `/usr/lib/jvm/openjdk-N`; `java` already on
  PATH via Wolfi alternatives).
- `users`: `nonroot` (uid/gid 65532), image `USER: nonroot`. If `wolfi-base`
  already provides `nonroot`, reference it instead of creating it — verify at
  implementation.
- `labels`: `org.opencontainers.image.title/description/url/version`.
- **No** `entrypoint`, **no** `cmd`.

### container-structure-test cases — the pass/fail gate

CST is the heart of this project: **an image is never pushed unless 100% of
its test cases pass**, locally and in CI. Two files per image:
`cst/common.yaml` (shared) plus `cst/java-jre-N.yaml` (version-specific),
run as `cst run -s common.yaml -s java-jre-N.yaml -i <image>`.

**`common.yaml` — positive:**

- `files`: `java` binary (path via Wolfi alternatives, confirmed at first
  build) exists, is executable.
- `env.exists`: `JAVA_HOME` (non-empty), `PATH`.
- `users.exist`: `nonroot` with uid 65532.
- `labels`: `org.opencontainers.image.title`, `.description`, `.url` present.
- `exec`: `id -u` → `65532` (proves the effective runtime user).
- `exec`: `java -version` → exit 0, output matches `OpenJDK` and `LGPL`.
- `exec` — **JVM actually executes code** (stronger than `--version`):
  write a single-file source program to `/tmp` and run it with the
  source launcher (`java /tmp/H.java`), which works without `javac`;
  expected output a known marker string (e.g. `jre-ok`).
- `exec`: `java -XshowSettings:properties -version` → output contains
  `java.version = <N>`, proving the runtime major matches the image.

**`common.yaml` — negative (this is a JRE, headless, not a JDK):**

- `files.not_exist`: `javac`, `jmod`, and the `jmods` directory under the
  runtime install dir (paths confirmed at first build).
- X11/GUI libraries are absent (what `jre-headless` is for) — asserted via
  file checks on the GUI lib names if their Wolfi paths confirm cleanly;
  otherwise dropped in favor of the package choice plus the `javac`/`jmod`
  negatives, which the builder settles at first build.

**`java-jre-N.yaml` — version-specific:**

- `exec`: `java -version` → regex `version "N\.` on the version string
  (17.x / 21.x / 25.x).
- `exec`: `java -XshowSettings:properties -version` → `java.runtime.version`
  starts with `N.`.
- `files`: the `JAVA_HOME` directory for N exists.

Every case is run against every image in CI before any push; a single
failure blocks that image (other images proceed independently).

### CI (GitHub Actions)

- Trigger: `push` to `main` (and manual dispatch).
- Steps: install `apko` and `cst` (Go releases / `go install`), generate
  image YAMLs, `apko build` each image (x86_64) into the local docker daemon,
  run `cst run` against each local tag, on success push to
  `ghcr.io/EzzOps/java-jre-N` tagged `N` (e.g. `java-jre-21:21`).
  **No rolling `latest` tag** — every consumer pins a major version.
- Push uses the default `GITHUB_TOKEN` (has package write on the user's
  packages; note: user-owned private repos — verify the token can push
  `ghcr.io/EzzOps/...`; if not, a fine-grained PAT with
  `packages: write` + `contents: read` is the fallback).

### Consumption (Jib example, kept for reference)

```
jib -d :9999 ... --base-image ghcr.io/EzzOps/java-jre-21:21
```

The image is deliberately general; Jib just gets a clean, small, signed-source
JRE with `JAVA_HOME` set and no entrypoint surprises.

## Builder's latitude

- Exact `JAVA_HOME`/`PATH` paths and whether `wolfi-base` already defines
  `nonroot` — verify empirically after the first local build; adjust image YAML
  and CST paths to match.
- How `apko build` outputs into the docker daemon on the CI runner vs. a
  tarball + `docker load` — implement whichever the tooling of the day
  supports; the requirement is that `cst run` executes against the built image.
- CI caching of apko/cst binaries.
- Wording of labels.
- **Tool installation in CI (settled by the builder)**: pin a recent Go with
  `actions/setup-go` and install `apko` and `cst` via `go install`
  (module paths to be confirmed at implementation time:
  `github.com/chainguard-images/apko/cmd/apko`,
  `github.com/google/container-structure-test/cmd/cst`); prefer upstream
  release binaries if they exist. GitHub Actions `ubuntu-latest` carries Go
  pre-installed but the version floats, hence the pin.

## Open calls (made by the builder, flagged here)

- **Single-arch x86_64 for v1.** Multi-arch (aarch64 manifest) is a follow-up;
  Jib's build agents are x86_64.
- **`USER: nonroot` default.** General-purpose, but a defensible base-image
  default; consumers can override.
- **No rolling `latest` tag at all** (user instruction, 2026-12-06): images
  carry only their major-version tag; consumers pin explicitly.
