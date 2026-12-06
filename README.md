# Java Base Images (apko + Wolfi)

Three minimal, headless OpenJDK JRE base images (17 / 21 / 25) built with **apko** from **public, signed Wolfi** packages. They **functionally equal** Chainguard's `adoptium-jre` reference image — same nonroot user, same entrypoint, no shell, embedded SPDX SBOMs — but use Wolfi's `openjdk-N-jre-headless` (public) instead of Chainguard's private Adoptium builds.


## Images

| Version | FIPS Tag | JAVA_HOME | Packages | Headless | Nonroot |
|---------|----------|-----------|----------|:--------:|:-------:|
| **17** | `ghcr.io/ezzops/java-jre-headless:17` | `/usr/lib/jvm/java-17-openjdk` | 21 | ✅ | 65532 |
| **17 FIPS** | `ghcr.io/ezzops/java-jre-headless-fips:17` | `/usr/lib/jvm/java-17-openjdk` | 21+ | ✅ | 65532 |
| **21** | `ghcr.io/ezzops/java-jre-headless:21` | `/usr/lib/jvm/default-jvm` | 29 | ✅ | 65532 |
| **21 FIPS** | `ghcr.io/ezzops/java-jre-headless-fips:21` | `/usr/lib/jvm/default-jvm` | 29+ | ✅ | 65532 |
| **25** | `ghcr.io/ezzops/java-jre-headless:25` | `/usr/lib/jvm/default-jvm` | 29 | ✅ | 65532 |
| **25 FIPS** | `ghcr.io/ezzops/java-jre-headless-fips:25` | `/usr/lib/jvm/default-jvm` | 29+ | ✅ | 65532 |

All images: **no `/bin/sh`, no `/bin/busybox`**, org.opencontainers.image.* labels, embedded SPDX SBOMs at `var/lib/db/sbom/`, zero X11/GUI packages.

FIPS images: FIPS 140-2 compatible crypto configuration via BouncyCastle FIPS (BouncyCastle FIPS JARs must be added manually — see `docs/migration-fips.md`).

## Usage

```bash
# Pull standard images (major tag only — NO latest)
docker pull ghcr.io/ezzops/java-jre-headless:17
docker pull ghcr.io/ezzops/java-jre-headless:21
docker pull ghcr.io/ezzops/java-jre-headless:25

# Pull FIPS images (major tag only — NO latest)
docker pull ghcr.io/ezzops/java-jre-headless-fips:17
docker pull ghcr.io/ezzops/java-jre-headless-fips:21
docker pull ghcr.io/ezzops/java-jre-headless-fips:25

# Run standard
docker run --rm ghcr.io/ezzops/java-jre-headless:21 -version

# Run FIPS
docker run --rm ghcr.io/ezzops/java-jre-headless-fips:21 -version
```

## Build Locally

```bash
# One-time: install pinned apko 1.5.7 + cst 1.22.1
make tools

# Full gate (generate YAMLs → build 3 images → CST suites → verify)
make test
```

Requires: Docker, Linux x86_64. No Go toolchain needed.

## Deviations from Reference (documented)

| ID | Description |
|----|-------------|
| **D1** | Image 17: `JAVA_HOME=/usr/lib/jvm/java-17-openjdk` (not `/default-jvm`) — Wolfi has no `default-jvm-headless` for 17 |
| **D2** | Image 17: Entrypoint is the JVM binary directly (no `/usr/bin/java` symlink) — `jre-base` doesn't provide one |

## Source

- **Packages:** Wolfi (`packages.wolfi.dev`, signed, public)
- **Build:** apko v1.5.7 (pinned binary), container-structure-test v1.22.1
- **SBOMs:** SPDX, embedded per-image via apko `--sbom`
- **CI:** GitHub Actions → `ghcr.io/ezzops/java-jre-headless:N` and `ghcr.io/ezzops/java-jre-headless-fips:N` (major tags only)
- **FIPS Migration Guide:** [`docs/migration-fips.md`](docs/migration-fips.md)

---

*Built for production workloads that need small, auditable, headless Java runtimes.*
