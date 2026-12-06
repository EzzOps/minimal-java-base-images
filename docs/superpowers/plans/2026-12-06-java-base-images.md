# Java Base Images (apko + Wolfi + CST) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Three general-purpose OpenJDK JRE base images (17/21/25) built with apko from Wolfi packages, gated 100% by a robust container-structure-test suite, published to `ghcr.io/EzzOps`.

**Architecture:** One apko template + Makefile generates `images/java-jre-{17,21,25}.yaml`. Each image is `wolfi-base` + `openjdk-N-jre-headless`, no entrypoint/CMD, `USER: nonroot`, `JAVA_HOME` set. A shared `cst/common.yaml` plus per-version `cst/java-jre-N.yaml` form the test gate; GitHub Actions builds locally, runs the full CST suite, and only then pushes to GHCR with major-version tags only.

**Tech Stack:** apko (Go), container-structure-test (Go), docker (local loading), Wolfi/OpenJDK packages, GitHub Actions, GHCR.

**Spec:** `docs/superpowers/specs/2026-12-06-java-base-images-design.md`

## Global Constraints

- x86_64 only for v1. No aarch64, no multi-arch manifest.
- **No `latest` tag, ever.** Tags are the major version only: `java-jre-17:17`, `java-jre-21:21`, `java-jre-25:25`.
- No `entrypoint`, no `cmd` in any image.
- `USER: nonroot` (uid 65532).
- Keep apko's default Wolfi signature verification — never add `--insecure` / disable signatures.
- An image is pushed only when **all** of its CST cases pass.
- Git identity: `EzzOps` / `73319030+user@users.noreply.github.com` (repo id 1485855703, owner id 73319030).
- Never write the GitHub token into the repo, Makefile, workflow, or git remote URL.

## Review Focus

Failure modes the spec implies but no CST case can catch on its own — each gets a step in the owning task:

1. **Guessed paths** — `JAVA_HOME`/`java` install paths assumed instead of measured → wrong env in the shipped image. Owning task: Task 2 (verify-against-running-container step before the template is committed).
2. **CST exec user mismatch** — smoke test assumes it runs as `nonroot` and `/tmp` is writable by it; if not, the case fails or vacuously passes. Owning task: Task 3 (verify `id -u` output is `65532` in a passing run).
3. **Suite that can't fail** — the negative cases (`javac` absent) only matter if they actually catch a JDK-contaminated image. Owning task: Task 3 (throwaway JDK build must FAIL the suite).
4. **Push auth gap** — the CI token may lack GHCR package write for a user account → pipeline passes tests but dies at push. Owning task: Task 6 (first live CI run is the check; fallback = fine-grained PAT with `packages: write`, documented in README).
5. **cst image-reference mechanics** — `cst run -i` against a docker-daemon image may need a specific reference form on the installed version. Owning task: Task 3 (first successful `cst run` proves the form used in the Makefile and CI).

---

### Task 1: Repo scaffold + tooling

**Files:**
- Create: `.gitignore`, `Makefile` (tooling targets only so far)
- Modify: `docs/superpowers/specs/2026-12-06-java-base-images-design.md` (already committed as-is)
- Local repo dir: `/root/code-server/java-base-images` (currently holds only the spec)

**Interfaces:**
- Consumes: nothing (first task).
- Produces: `git` initialized on branch `main` with remote `origin` (clean https URL, no token), working `apko` + `cst` binaries, `make tools` target that installs both.

- [ ] **Step 1: git init + identity + remote**

```bash
cd /root/code-server/java-base-images
git init -b main
git config user.name "EzzOps"
git config user.email "73319030+EzzOps@users.noreply.github.com"
git remote add origin https://github.com/EzzOps/java-base-images.git
```

- [ ] **Step 2: check docker daemon, install apko + cst**

Check `docker info`. Install tooling — prefer release binaries if present; otherwise `go install`:

```bash
# apko
go install github.com/chainguard-images/apko/cmd/apko@latest
# cst — confirm module path of the cst binary at install time; the repo is
# github.com/google/container-structure-test
go install github.com/google/container-structure-test/cmd/cst@latest   # if that main exists; else install from the module root
```

Verify: `apko version` (or `--version`) and `cst version` both print.

- [ ] **Step 3: .gitignore + Makefile tools target**

`.gitignore`: `*.tar`, `out/`, `tmp/`. Makefile: `tools` target that installs both binaries (idempotent) and records the Go version floor used.

- [ ] **Step 4: commit**

```bash
git add .gitignore Makefile docs
git commit -m "chore: scaffold repo, tooling, and approved design doc"
```

---

### Task 2: apko template, generated YAMLs, first build + path verification

**Files:**
- Create: `images/jre.yaml.tpl`, `Makefile` targets `generate` and `build` (loop over `VERSIONS := 17 21 25`)
- Create (generated, committed): `images/java-jre-17.yaml`, `images/java-jre-21.yaml`, `images/java-jre-25.yaml`

**Interfaces:**
- Consumes: Task 1 tooling (`apko`, `make tools`), git repo from Task 1.
- Produces: `make generate` → the three YAMLs; `make build` → docker images tagged `java-jre-N:N-dev` (local only, never pushed); **the verified facts** (exact `JAVA_HOME` dir, `java` binary path, whether `wolfi-base` already defines `nonroot`) that Task 3 hard-codes into CST.

- [ ] **Step 1: write the template**

`images/jre.yaml.tpl` (values substituted from `VERSIONS`): `repositories` = default Wolfi with default signature verification (i.e. leave apko defaults — do not add `--insecure` or `verify: false`); `base: wolfi-base`; `contents.packages: [openjdk-{{VERSION}}-jre-headless]`; `env: JAVA_HOME={{JAVA_HOME}}` (placeholder until Step 3 verifies the path); `users`: reference `nonroot` if the base provides it, else declare `{name: nonroot, uid: 65532, gid: 65532}`; `USER: nonroot`; `labels`: `org.opencontainers.image.title` (`java-jre-{{VERSION}}`), `.description`, `.url` (`https://github.com/EzzOps/java-base-images`), `.version` (`{{VERSION}}`); **no** `entrypoint`, **no** `cmd`.

- [ ] **Step 2: generate + build the 21 image locally**

`make generate`; `apko build images/java-jre-21.yaml -t java-jre-21:21-dev -l docker` (confirm the exact docker-load flags for the installed apko version; `-l docker` writes into the daemon).

- [ ] **Step 3: verify the facts against the running image (Review Focus #1, #2)**

```bash
docker run --rm java-jre-21:21-dev id                     # expect uid=65532(nonroot)
docker run --rm java-jre-21-dev --readlink -f $(which java) 2>/dev/null || \
docker run --rm java-jre-21:21-dev readlink -f $(docker run --rm java-jre-21:21-dev which java | tail -1)
docker run --rm java-jre-21:21-dev printenv JAVA_HOME
docker run --rm java-jre-21:21-dev sh -c 'test -x /usr/bin/javac && echo HAS_JAVAC || echo NO_JAVAC'   # expect NO_JAVAC
docker run --rm java-jre-21:21-dev java -version
```

Record the actual `JAVA_HOME` value and `java` real path; if the template's `JAVA_HOME` placeholder was wrong, fix the template, regenerate, rebuild. Also record whether `nonroot` already exists in `wolfi-base` (Step 1's users decision).

- [ ] **Step 4: commit template + generated YAMLs**

```bash
git add images Makefile
git commit -m "feat: apko template and generated jre-17/21/25 image definitions"
```

---

### Task 3: CST suite — shared + per-version, proven strong

**Files:**
- Create: `cst/common.yaml`, `cst/java-jre-17.yaml`, `cst/java-jre-21.yaml`, `cst/java-jre-25.yaml`
- Modify: `Makefile` — add `test` target

**Interfaces:**
- Consumes: Task 2's verified facts (exact paths for `java`, `JAVA_HOME`, jmods dir) and local images `java-jre-N:N-dev`.
- Produces: `make test` (build all three, run their suites, any failure = non-zero exit) and the proven cst invocation form used here, which Task 5 copies into CI.

- [ ] **Step 1: write `cst/common.yaml`**

Cases (using Task 2's verified paths; `exec` runs as the image's `USER`):
- `files`: `java` path exists and is executable; `JAVA_HOME` directory exists.
- `env.exists`: `JAVA_HOME` (non-empty), `PATH`.
- `users`: `nonroot` uid 65532.
- `labels`: `org.opencontainers.image.title`, `.description`, `.url`.
- `exec`: `id -u` → expected output `65532` (pins Review Focus #2).
- `exec`: `java -version` → exit 0, output regex `OpenJDK` and `LGPL`.
- `exec`: **source-launcher smoke test** — `sh -c 'printf "public class H { public static void main(String[] a){System.out.println(\"jre-ok\");} }\n" > /tmp/H.java && java /tmp/H.java'` → expected output contains `jre-ok`.
- `exec`: `java -XshowSettings:properties -version` → output contains `java.version = `.
- Negatives: `files.not_exist` for `javac`, `jmod`, and the `jmods` directory (verified in Task 2).

- [ ] **Step 2: write the per-version files**

`cst/java-jre-N.yaml`: `exec` `java -version` regex `version "N\.`; `exec` `java -XshowSettings:properties -version` regex `java\.runtime\.version.*N\.` (use `expected_output` on the property dump).

- [ ] **Step 3: run the suite for 21, fix until green (Review Focus #5)**

```bash
make build && docker images | grep java-jre
cst run -s cst/common.yaml -s cst/java-jre-21.yaml -i java-jre-21:21-dev   # adjust -i form to the installed cst version's accepted reference
```

Expected: all cases PASS. Adjust case syntax to the installed cst version as needed — the *assertions* stay as designed.

- [ ] **Step 4: prove the suite can fail (Review Focus #3)**

Throwaway: `apko build` a temp YAML with `openjdk-21` (the JDK) tagged `java-jdk-probe:dev`, then `cst run -s cst/common.yaml -s cst/java-jre-21.yaml -i java-jdk-probe:dev`. **Expected: the `javac not_exist` case FAILS.** Remove the probe image and temp YAML afterward; they are not committed.

- [ ] **Step 5: build 17 and 25, run their suites**

```bash
make build
cst run -s cst/common.yaml -s cst/java-jre-17.yaml -i java-jre-17:17-dev
cst run -s cst/common.yaml -s cst/java-jre-25.yaml -i java-jre-25:25-dev
```

Expected: all PASS. If a version's regex or path differs, fix that version's file only.

- [ ] **Step 6: wire `make test` + commit**

`make test` = generate + build all + run all three suites (any failure stops with non-zero). Run it end-to-end, then:

```bash
git add cst Makefile
git commit -m "test: CST common + per-version suites; make test gate"
```

---

### Task 4: CI workflow

**Files:**
- Create: `.github/workflows/images.yaml`
- Modify: `Makefile` if a CI-only target is cleaner (e.g. `push` not needed — CI pushes with skopeo/docker)

**Interfaces:**
- Consumes: Task 2/3 artifacts (`make generate`, `make test`, the proven cst invocation).
- Produces: a workflow that on `push: branches: [main]` + `workflow_dispatch` builds, tests, and pushes.

- [ ] **Step 1: write the workflow**

Jobs: `build-test-push` on `ubuntu-latest`:
1. `actions/checkout`.
2. Set up Go (pinned, e.g. `actions/setup-go@v5` with a recent version) then `make tools` (or fetch release binaries) — mirrors Task 1.
3. `make generate && make test` (docker service available on ubuntu-latest).
4. **Only if test passed:** push — `docker login` to `ghcr.io` with `$GITHUB_TOKEN` (job needs `permissions: packages: write`); tag each local `java-jre-N:N-dev` as `ghcr.io/EzzOps/java-jre-N:N` and `docker push` (major tag only — **no `latest`, per Global Constraints**).
   - Push step fails loudly if the token lacks package write (Review Focus #4): the run stays red with the auth error, README documents the fine-grained-PAT fallback.

- [ ] **Step 2: validate YAML**

`python3 -c "import yaml,sys; yaml.safe_load(open('.github/workflows/images.yaml'))"` → no exception.

- [ ] **Step 3: commit**

```bash
git add .github Makefile
git commit -m "ci: build, CST-gate, and push images to GHCR on main"
```

---

### Task 5: Push to GitHub, first live CI run, README

**Files:**
- Create: `README.md`

**Interfaces:**
- Consumes: everything prior; the GitHub PAT (supplied at runtime as an env var, never committed).
- Produces: repo contents live on `main`; a green CI run proving build→CST→push; README documenting usage.

- [ ] **Step 1: write README.md**

Sections: what the images are; table (image → wolfi package → tag); **Jib example** (`--base-image ghcr.io/EzzOps/java-jre-21:21`); plain `FROM` example; test instructions (`make test`); CI notes incl. the GHCR auth fallback (fine-grained PAT, `packages: write` + `contents: read`); tag policy ("major versions only, no `latest` — pin explicitly").

- [ ] **Step 2: commit + push**

```bash
git add README.md
git commit -m "docs: usage, testing, and CI notes"
```

Push without baking the token into the remote: `GH_PAT=<token> git push "https://EzzOps:${GH_PAT}@github.com/EzzOps/java-base-images.git" main` (token arrives via the user at run time; `origin` stays token-free).

- [ ] **Step 3: watch the first Actions run (Review Focus #4)**

Poll the run via the GitHub API (e.g. `curl -H "Authorization: Bearer $GH_PAT" https://api.github.com/repos/EzzOps/java-base-images/actions/runs?per_page=1`). Expected: checkout→tools→test→push all green. If the push step fails on permissions: report it, add `GHCR_PAT` secret instructions to the workflow (read from `secrets` when `GITHUB_TOKEN` fails is *not* automatic — instead document creating the secret; keep the workflow token-only for v1 and note the documented fallback in the README). **Do not** commit any token.

- [ ] **Step 4: verify the published artifact**

`docker pull ghcr.io/EzzOps/java-jre-21:21` with the user's token, then `cst run -s cst/common.yaml -s cst/java-jre-21.yaml -i ghcr.io/EzzOps/java-jre-21:21` → all PASS. This proves the *shipped* image, not just the local one.

- [ ] **Step 5: final commit if anything changed + push**

```bash
git add -A && git diff --cached   # review: no tokens, no probe artifacts
git commit -m "docs: record first CI run outcome"   # only if the README was updated
```

---

## Self-review notes (run before execution)

- Spec coverage: template/generation (Task 2), image content decisions incl. nonroot + no entrypoint (Task 2), CST gate with positives/negatives (Task 3), make test (Task 3/4), CI + major-only tags + no latest (Task 4), GHCR auth fallback (Task 5), Jib usage snippet (Task 5 README). ✓
- Proportion: this is an infra plan; tasks carry verification-heavy steps rather than code bodies, which matches the spec's "builder's latitude" items.
- Types/interfaces: tag scheme `java-jre-N:N-dev` (local) vs `ghcr.io/EzzOps/java-jre-N:N` (published) is consistent across Tasks 2–5. ✓
