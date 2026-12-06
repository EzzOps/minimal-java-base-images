# GitHub Actions CI Workflow Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Create a CI pipeline to build, test, and push Java base images for Java 17, 21, and 25 on x86_64.

**Architecture:** A GitHub Actions workflow running on `ubuntu-latest` that uses `make` targets to build and test images using pinned binaries (apko 1.5.7, cst 1.22.1).

**Tech Stack:** GitHub Actions, Docker, Make, Wolfi.

**Spec:** Task 4 of the "java-base-images" plan (v3).

## Global Constraints

- x86_64 only; versions 17/21/25
- Tags: major only (`:17`, `:21`, `:25`); NO `latest` tag ever
- Public signed Wolfi repo only (`packages.wolfi.dev`)
- NEVER write a GitHub token or any secret into any committed file
- Use env var `GH_PAT` for auth (runtime only)
- No Go toolchain — use pinned release binaries from `make tools`
- Git identity: `EzzOps` / `73319030+EzzOps@users.noreply.github.com`

## Review Focus

- **Workflow Trigger:** Push to `main`, PRs to `main`, manual dispatch (ensure `on` matches).
- **Tool Installation:** `make tools` installs apko 1.5.7 and cst 1.22.1 with SHA256 verification (check `Makefile`).
- **Build Tagging:** `make build` uses `-dev` tags, push job uses major version tags (`:17`, `:21`, `:25`) — ensure `-dev` is stripped, `latest` is not added.
- **Push Authentication:** `docker login` uses `GH_PAT` via `echo "$GH_PAT" | docker login...` (runtime, not in file).
- **Git Identity:** Workflow must configure `user.name` and `user.email` before any commits if needed, or if tagging/pushing requires it (though here we push Docker images, not Git commits). The spec requires git identity for commits or PR descriptions.

---

### Task 1: Create `.github/workflows/build-images.yml`

**Files:**
- Create: `.github/workflows/build-images.yml`

**Interfaces:**
- Consumes: Makefile targets (`tools`, `generate`, `build`, `cst-test`, `verify`)
- Produces: `.github/workflows/build-images.yml`

- [ ] **Step 1: Create directory `.github/workflows/`**

```bash
mkdir -p .github/workflows/
```

- [ ] **Step 2: Create `.github/workflows/build-images.yml`**

(Content based on design analysis)

- [ ] **Step 3: Commit the new workflow file**

```bash
git add .github/workflows/build-images.yml
git commit -m "feat: add CI workflow for building and testing java-base-images"
```

### Task 2: Verify and Finalize

**Files:**
- Modify: None.

- [ ] **Step 1: Run `make test` to ensure no regressions**

Run: `make test`
Expected: Success

- [ ] **Step 2: Final Report Generation**

Generate the report as specified in the plan.
