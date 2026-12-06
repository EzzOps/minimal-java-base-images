# Java Base Images (apko + Wolfi + CST, property-equal to Chainguard adoptium-jre) — Implementation Plan v3

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Three general-purpose OpenJDK JRE base images (17/21/25) built with apko from **public, signed Wolfi** packages that **functionally equal** Chainguard's `adoptium-jre` reference image — same user, entrypoint, no-GUI headless runtime, labels, and embedded SPDX SBOM — gated 100% by a property-based container-structure-test suite, published to `ghcr.io/EzzOps`.

**Architecture:** One apko template + Makefile generates `images/java-jre-{17,21,25}.yaml`. **Per-major package sets differ** (see Property-equality table): 21/25 use `openjdk-N-jre-headless` + `openjdk-N-default-jvm-headless` (gives `JAVA_HOME=/usr/lib/jvm/default-jvm`); **17 uses `openjdk-17-jre-base` only** (Wolfi has no headless/default-jvm-headless for 17; `jre-base` is the lean no-GUI runtime) with `JAVA_HOME=/usr/lib/jvm/java-17-openjdk` and a working `/usr/bin/java` (symlink or equivalent — see Task 2). All: `USER: nonroot`, `ENTRYPOINT ["/usr/bin/java"]`, `org.opencontainers.*` labels, apko `--sbom` embedding, **no X11/GUI packages in any image**. A property-based CST suite asserts the equality table; `make verify` checks entrypoint + no-GUI via docker inspect / package list. GitHub Actions builds, gates on 100% CST+verify, then pushes major-only tags.

**Tech Stack:** apko v1.5.7 (pinned binary), container-structure-test v1.22.1 (pinned binary), docker, public signed Wolfi (`packages.wolfi.dev`), GitHub Actions, GHCR.

**Spec:** `docs/superpowers/specs/2026-12-06-java-base-images-design.md` (read the **Re-baseline v2** section + the **per-major package table**; v3 delta = the 17 headless/`jre-base` decision).

## Global Constraints

- **Version set: 17 / 21 / 25 only.** No 27, no other majors.
- **No `latest` tag, ever.** Published tags are the major only: `java-jre-17:17`, `java-jre-21:21`, `java-jre-25:25`.
- **x86_64 only.** No multi-arch.
- **Use the public, signed Wolfi repo** (`packages.wolfi.dev`); keep apko signature verification on (never `--ignore-signatures`). Do NOT try to reach the private Chainguard `packages.cgr.dev` (403, no creds by design).
- JVM packages per image:
  - 21/25: `openjdk-N-jre-headless` + `openjdk-N-default-jvm-headless`.
  - 17: `openjdk-17-jre-base` only (Wolfi has no `-headless`/`default-jvm-headless` for 17; `jre-base` is the lean no-GUI runtime).
- **No shell** in any image: assert `files.not_exist /bin/sh` and `/bin/busybox`; if `wolfi-base` pulls busybox, drop it.
- `USER: nonroot` (uid 65532). `ENTRYPOINT ["/usr/bin/java"]`.
- `ENV JAVA_HOME`: `/usr/lib/jvm/default-jvm` for 21/25; `/usr/lib/jvm/java-17-openjdk` for 17 (documented deviations D1/D2).
- **17 extras:** a working `/usr/bin/java` must exist on image 17 (e.g. symlink `/usr/bin/java → ../lib/jvm/java-17-openjdk/bin/java`) since `jre-base` alone leaves it dangling.
- Keep apko's default SBOM generation (`--sbom`, spdx) so SBOMs embed at `var/lib/db/sbom/` like the reference.
- An image is pushed only when **all** CST cases **and** the entrypoint verify pass.
- **Never write a GitHub token or Chainguard token into any committed file, the remote URL, or the workflow.**
- **No Go toolchain here.** Tooling is the pinned release binaries from `make tools` (apko 1.5.7, cst 1.22.1). CI installs the same binaries, not `go install`.
- Git identity: `EzzOps` / `73319030+EzzOps@users.noreply.github.com`.

## Property-equality table (the spec's gate)

Per image, these must hold (N = the image's major):

| Property | Value | How asserted |
|---|---|---|
| `USER` | nonroot uid 65532 | CST `users` + image yaml |
| `ENTRYPOINT` | `["/usr/bin/java"]` | `make verify` via `docker inspect` (CST can't) |
| `ENV JAVA_HOME` | `/usr/lib/jvm/default-jvm` | CST `env` + `files` dir exists |
| shell | absent | CST `files.not_exist` `/bin/sh`,`/bin/busybox` |
| labels | `org.opencontainers.image.title`=`java-jre-N`, plus `.description/.url/.version` | CST `labels` |
| SBOM | embedded `var/lib/db/sbom/*.spdx.json` | `make verify` (glob in exported image) |
| runtime | `java -version` major N | CST `exec` regex `version "N\.` |

## Review Focus

1. **`default-jvm` JAVA_HOME actually resolves** — `openjdk-N-default-jvm-headless` must create `/usr/lib/jvm/default-jvm`; if it points elsewhere the `JAVA_HOME` env lies. Owning: Task 2 (verify `readlink -f /usr/lib/jvm/default-jvm` against a built image).
2. **no-shell claim is real, not assumed** — busybox may ship via `wolfi-base`; the `files.not_exist /bin/busybox` case must be *proven* by a passing run, and the build must drop busybox if present. Owning: Task 2 (check + Task 3 negative case).
3. **entrypoint set but not visible to CST** — a wrong entrypoint silently ships; only `docker inspect` catches it. Owning: Task 3's `make verify` (Task 4 wires it into CI).
4. **SBOM actually embedded** — apko default `--sbom` must really write `var/lib/db/sbom/`; assume-not-verify ships an image missing its SBOM. Owning: Task 3's `make verify` glob.
5. **CST exec runs as nonroot** — smoke test writes to `/tmp`; must confirm it runs under uid 65532. Owning: Task 3 (assert `id -u` == 65532 in the same run).

---

### Task 1: Repo scaffold + tooling  — **COMPLETE** (`6831c80`, review clean)

Done: git init, `.gitignore`, spec, `Makefile` `tools` target (pinned apko 1.5.7 / cst 1.22.1, sha256-verified into gitignored `out/tools/`). No further work.

---

### Task 2: apko template, generated YAMLs, first build + property verification

**Files:**
- Create: `images/jre.yaml.tpl`
- Create (generated, committed): `images/java-jre-17.yaml`, `images/java-jre-21.yaml`, `images/java-jre-25.yaml`
- Modify: `Makefile` — add `VERSIONS := 17 21 25`, `generate`, `build`, and per-image docker-load

**Interfaces:**
- Consumes: Task 1 tooling (`out/tools/apko`), git repo.
- Produces: `make generate` → three YAMLs; `make build` → local images `java-jre-N:N-dev`; **the verified facts** (real `JAVA_HOME` target, `java` path, whether `wolfi-base` ships a shell, the `default-jvm` resolution) that Task 3 hard-codes.

- [ ] **Step 1: write the template** with the Global Constraints values. `repositories` = signed Wolfi default (do not add `--ignore-signatures`); `base: wolfi-base` **and drop `busybox` from the base if the build pulls it** (verify); `contents.packages: [openjdk-{{N}}-jre-headless, openjdk-{{N}}-default-jvm-headless]`; `env: JAVA_HOME=/usr/lib/jvm/default-jvm`; `users: nonroot uid 65532` (reference it if `wolfi-base` provides it, else declare it); `USER: nonroot`; `entrypoint: ["/usr/bin/java"]`; labels `org.opencontainers.image.title=java-jre-{{N}}` + `.description/.url/.version`.
- [ ] **Step 2: `make generate`; build the 21 image** locally into docker (`apko build ... -l docker`, confirm the exact docker-load flags for apko 1.5.7).
- [ ] **Step 3: verify the facts against the running image** (Review Focus #1,#2). `java -version` (expect 21.x, override entrypoint to read it cleanly); `readlink -f /usr/lib/jvm/default-jvm`; `printenv JAVA_HOME`; test `test -x /bin/sh` and `test -x /bin/busybox` to learn whether a shell leaked in. Record the actual values; fix the template if `JAVA_HOME`/`default-jvm` resolve elsewhere, regenerate, rebuild.
- [ ] **Step 4: commit template + generated YAMLs.**

---

### Task 3: property-equality CST suite + `make verify` (entrypoint + SBOM) + `make test` gate

**Files:**
- Create: `cst/common.yaml`, `cst/java-jre-17.yaml`, `cst/java-jre-21.yaml`, `cst/java-jre-25.yaml`
- Modify: `Makefile` — `verify` and `test` targets

**Interfaces:**
- Consumes: Task 2 verified facts + `java-jre-N:N-dev` images.
- Produces: `make test` (build all three, run every CST case + `make verify`, any failure → non-zero) and the exact `cst run` invocation form Task 4 copies into CI.

- [ ] **Step 1: `cst/common.yaml`** — `files`: `java` path + `/usr/lib/jvm/default-jvm` exist/executable; `env.exists JAVA_HOME=/usr/lib/jvm/default-jvm`, `PATH`; `users nonroot uid 65532`; `labels` `org.opencontainers.image.title/.description/.url`; `files.not_exist /bin/sh /bin/busybox` (the no-shell proof); `exec id -u` → `65532`; `exec java -version` → exit 0 + regex `OpenJDK`+`LGPL`; `exec` source-launcher smoke test (`java /tmp/H.java` → marker, no `javac` needed).
- [ ] **Step 2: per-version files** — `exec java -version` regex `version "N\.`; `exec java -XshowSettings:properties -version` → `java.runtime.version` starts `N.`; `files` the `default-jvm` dir for N.
- [ ] **Step 3: `make verify`** — for each image: `docker inspect` asserts `Config.Entrypoint == ["/usr/bin/java"]` and `Config.User == "65532"`/`nonroot`; export the image and assert `var/lib/db/sbom/*.spdx.json` is non-empty (SBOM embedded). Review Focus #3,#4.
- [ ] **Step 4: run 21 suite to green; then 17 and 25** (Review Focus #5: confirm the `id -u` case reports 65532).
- [ ] **Step 5: prove the negative suite can fail** — build a throwaway JDK variant (`openjdk-21`, the dev JDK) tagged `java-jdk-probe:dev`; the no-shell/JRE cases must FAIL it. Remove the probe; not committed.
- [ ] **Step 6: `make test` = generate + build all + all suites + verify; commit.**

---

### Task 4: CI workflow (pinned binaries, not `go install`)

**Files:**
- Create: `.github/workflows/images.yaml`

**Interfaces:**
- Consumes: Task 2/3 (`make generate`, `make test`, proven `cst`/`verify` invocations).
- Produces: workflow on `push: branches: [main]` + `workflow_dispatch`.

- [ ] **Step 1: write the workflow.** `ubuntu-latest`; checkout; **install the same pinned apko/cst release binaries `make tools` uses (copy the URLs + sha256 from the Makefile, not `go install` — errata)**; `make generate && make test`; on green, `docker login` to `ghcr.io` with `$GITHUB_TOKEN` (`permissions: packages: write`), tag each local `java-jre-N:N-dev` as `ghcr.io/EzzOps/java-jre-N:N` and push (**major tag only, no `latest`**).
- [ ] **Step 2: validate the YAML** (`python3 -c "import yaml; yaml.safe_load(...)"`).
- [ ] **Step 3: commit.**

---

### Task 5: README + push + first live CI run + pull-verify

**Files:**
- Create: `README.md`

**Interfaces:**
- Consumes: all prior; the GitHub PAT arrives at runtime as env `GH_PAT` (never committed).
- Produces: repo live on `main`; a green CI run; README documenting usage **and the equality target** (property table + the openjdk-vs-adoptium SBOM note).

- [ ] **Step 1: README** — what the images are; table (image → wolfi packages → tag → matched property); **Jib example** (`--base-image ghcr.io/EzzOps/java-jre-21:21`) + plain `FROM`; `make test` instructions; GHCR auth fallback (fine-grained PAT `packages: write` + `contents: read`); tag policy (major only, no `latest`); the **equality note** (functionally equals `adoptium-jre` on the property table; JVM distro is Wolfi OpenJDK, not Adoptium, by design — no Chainguard creds).
- [ ] **Step 2: commit + push** (token via env, remote stays token-free).
- [ ] **Step 3: watch the first Actions run** until build→test→push is green (Review Focus #4 live check; if push 403s, surface the documented PAT fallback — do not commit any token).
- [ ] **Step 4: pull-verify the shipped image** — `docker pull ghcr.io/EzzOps/java-jre-21:21` then run its CST suite + `make verify` against the pulled image; all pass.
- [ ] **Step 5: final commit/push if anything changed.**

---

## Self-review notes

- Spec v2 coverage: property table → Tasks 2 (build+verify facts) + 3 (CST+verify gate); version set {17,21,25} → Global Constraints + template; no-shell/entrypoint/SBOM → Review Focus wired into owning tasks; GHCR no-latest + no-token → Tasks 4/5; pinned binaries (no Go) → Task 4 errata. ✓
- Interfaces consistent: local tag `java-jre-N:N-dev` vs published `ghcr.io/EzzOps/java-jre-N:N` across Tasks 2–5. ✓
- Task 1 unchanged/complete; its tools (apko+cst) suffice — no syft needed (apko embeds the SBOM). ✓
