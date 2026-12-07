
# Java Base Images (apko + Wolfi)

*Built for production workloads that need small, auditable, headless Java runtimes.*

Three minimal, headless OpenJDK JRE base images (17 / 21 / 25) 
built with **apko** from **public, signed Wolfi** packages. 

They **functionally equal** Chainguard's `adoptium-jre` reference image — same nonroot user, same entrypoint, no shell, embedded SPDX SBOMs

but use Wolfi's `openjdk-N-jre-headless` (public) instead of Chainguard's private Adoptium builds.

I use https://github.com/GoogleContainerTools/container-structure-test to build testing layer to make sure that images are fully functional and not broken

## Images

| Version | Compressed | Uncompressed | Entrypoint | JAVA_HOME | Packages | Headless | Nonroot |
|---------|------------|--------------|------------|-----------|----------|:--------:|:-------:|
| **17** | **85 MB** | 322 MB | `/usr/lib/jvm/java-17-openjdk/bin/java` | `/usr/lib/jvm/java-17-openjdk` | 21 | ✅ | 65532 |
| **21** | **69 MB** | 276 MB | `/usr/bin/java` → `default-jvm/bin/java` | `/usr/lib/jvm/default-jvm` | 29 | ✅ | 65532 |
| **25** | **78 MB** | 317 MB | `/usr/bin/java` → `default-jvm/bin/java` | `/usr/lib/jvm/default-jvm` | 29 | ✅ | 65532 |

### EzzOps vs Chainguard `adoptium-jre`

| | EzzOps (this repo) | Chainguard `adoptium-jre` |
|---|---|---|
| **Base** | Wolfi (public, signed) | Wolfi (public, signed) |
| **JVM** | Wolfi `openjdk-N-jre-headless` | Adoptium (private builds) |
| **Size range** | **69 – 85 MB (compressed)** | ~50 – 70 MB (compressed) |
| **Locales** | `glibc-locales` (incl. Arabic) | Minimal |
| **Timezone** | `tzdata` (TZ=Africa/Cairo default) | Minimal |
| **SBOM** | Embedded SPDX | Embedded SPDX |
| **Shell** | None | None |

*Sizes shown are uncompressed (local `docker image inspect`). Pushed images are smaller due to layer compression.*

All images: **no `/bin/sh`, no `/bin/busybox`**, org.opencontainers.image.* labels, 
embedded SPDX SBOMs at `var/lib/db/sbom/`
zero X11/GUI packages.

## Usage

### GitHub Container Registry (GHCR)

```bash
# Pull (major tag only — NO latest)
docker pull ghcr.io/ezzops/java-jre-headless:17
docker pull ghcr.io/ezzops/java-jre-headless:21
docker pull ghcr.io/ezzops/java-jre-headless:25

# Run
docker run --rm ghcr.io/ezzops/java-jre-headless:21 -version
```

### Docker Hub

```bash
# Pull (major tag only — NO latest)
docker pull ezzops/java-jre-headless:17
docker pull ezzops/java-jre-headless:21
docker pull ezzops/java-jre-headless:25

# Run
docker run --rm ezzops/java-jre-headless:21 -version
```

## Build Locally

```bash
# One-time: install pinned apko 1.5.7 + cst 1.22.1
make tools

# Full gate (generate YAMLs → build 3 images → CST suites → verify)
make test
```


## Deviations from Reference (documented)

| ID | Description |
|----|-------------|
| **D1** | Image 17: `JAVA_HOME=/usr/lib/jvm/java-17-openjdk` (not `/default-jvm`) — Wolfi has no `default-jvm-headless` for 17 |
| **D2** | Image 17: Entrypoint is the JVM binary directly (no `/usr/bin/java` symlink) — `jre-base` doesn't provide one |

## Source

- **Packages:** Wolfi (`packages.wolfi.dev`, signed, public)
- **Build:** apko v1.5.7 (pinned binary), container-structure-test v1.22.1
- **SBOMs:** SPDX, embedded per-image via apko `--sbom`
- **CI:** GitHub Actions → `ghcr.io/ezzops/java-jre-headless:N` and Docker Hub `ezzops/java-jre-headless:N` (major tags only)
