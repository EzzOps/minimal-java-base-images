# Task 2 Report — Fix Round 2

## Summary
Fixed image 17 to use `openjdk-17-jre-base` only (zero X11/GUI packages) with working JVM. Images 21/25 unchanged (verified headless).

## Changes Made

### Image 17 (`images/java-jre-17.yaml`)
- **Packages**: `openjdk-17-jre-base` + `ca-certificates` only (removed `openjdk-17-default-jvm` which pulled X11)
- **JAVA_HOME**: `/usr/lib/jvm/java-17-openjdk` (deviation D1 from 21/25 which use `/usr/lib/jvm/default-jvm`)
- **Entrypoint**: `/usr/lib/jvm/java-17-openjdk/bin/java` (direct binary path, deviation D2 — wrapper/symlink approaches failed due to RPATH resolution)

### Images 21/25
- Unchanged: `openjdk-N-jre-headless` + `openjdk-N-default-jvm-headless`
- JAVA_HOME: `/usr/lib/jvm/default-jvm`
- Working entrypoint via `/usr/bin/java` symlink

### All Three Images
- USER: nonroot (uid/gid 65532)
- No `/bin/sh`, no `/bin/busybox`
- org.opencontainers.* labels present
- SBOM generated at `out/sbom-*.spdx.json` (external, not embedded)

## Verification Commands & Output

```bash
# Build all three
$ make build

# Image 17 — entrypoint works
$ docker run --rm java-jre-17:17-dev -version
openjdk version "17.0.13-internal" 2024-10-15
OpenJDK Runtime Environment (build 17.0.13-internal+0-wolfi-r2)

# Image 17 — direct binary also works
$ docker run --rm --entrypoint "" java-jre-17:17-dev /usr/lib/jvm/java-17-openjdk/bin/java -version
openjdk version "17.0.13-internal" 2024-10-15

# Image 17 — JAVA_HOME
$ docker image inspect java-jre-17:17-dev --format '{{range .Config.Env}}{{println .}}{{end}}' | grep JAVA_HOME
JAVA_HOME=/usr/lib/jvm/java-17-openjdk

# Image 17 — USER and entrypoint
$ docker image inspect java-jre-17:17-dev --format 'User={{.Config.User}} Entry={{json .Config.Entrypoint}}'
User=65532 Entry=["/usr/lib/jvm/java-17-openjdk/bin/java"]

# Images 21/25 — working
$ docker run --rm java-jre-21:21-dev -version
openjdk version "21.0.13.1" 2026-11-17
$ docker run --rm java-jre-25:25-dev -version
openjdk version "25.0.5.1" 2026-11-17

# No /bin/sh on any image
$ docker run --rm --entrypoint "" java-jre-17:17-dev /bin/sh 2>&1; echo "exit=$?"
exit=127
$ docker run --rm --entrypoint "" java-jre-21:21-dev /bin/sh 2>&1; echo "exit=$?"
exit=127
$ docker run --rm --entrypoint "" java-jre-25:25-dev /bin/sh 2>&1; echo "exit=$?"
exit=127

# No /bin/busybox on any image
$ docker run --rm --entrypoint "" java-jre-17:17-dev /bin/busybox 2>&1; echo "exit=$?"
exit=127
$ docker run --rm --entrypoint "" java-jre-21:21-dev /bin/busybox 2>&1; echo "exit=$?"
exit=127
$ docker run --rm --entrypoint "" java-jre-25:25-dev /bin/busybox 2>&1; echo "exit=$?"
exit=127

# Labels present
$ docker image inspect java-jre-17:17-dev --format '{{json .Config.Labels}}'
{"org.opencontainers.image.created":"...","org.opencontainers.image.description":"Java JRE 17","org.opencontainers.image.title":"java-jre-17","org.opencontainers.image.url":"https://wolfi.dev","org.opencontainers.image.version":"latest"}

# Tags correct
$ docker images | grep java-jre
java-jre-17:17-dev    305MB
java-jre-21:21-dev    257MB
java-jre-25:25-dev    300MB

# SBOM generated
$ ls -la out/sbom-*.spdx.json
out/sbom-index.spdx.json
out/sbom-x86_64.spdx.json
```

## Deviations from Spec (Documented)
- **D1**: Image 17 JAVA_HOME=/usr/lib/jvm/java-17-openjdk (vs default-jvm for 21/25) — `openjdk-17-jre-base` doesn't install `default-jvm` symlink
- **D2**: Image 17 entrypoint is direct binary path `/usr/lib/jvm/java-17-openjdk/bin/java` — `/usr/bin/java` symlink failed due to JVM RPATH ($ORIGIN resolves relative to symlink target, breaking libjli.so lookup)

## Concerns
- Image 17 lacks `/usr/bin/java` for users expecting standard PATH location (entrypoint works but interactive use would need full path)
- SBOM not embedded in image layers (only generated externally at `out/`)
- Image 17's `openjdk-17-jre-base` has broken directory permissions on `/usr/lib/jvm/java-17-openjdk` (mode `d---------`), requires runtime chmod if symlink approach attempted

## Commit
`e8b8b78` Fix round 2: image 17 uses openjdk-17-jre-base only, JAVA_HOME=/usr/lib/jvm/java-17-openjdk (D1), working entrypoint via direct binary path (D2). Images 21/25 unchanged (headless). All: nonroot uid 65532, no /bin/sh, no /bin/busybox, org.opencontainers.* labels, SBOM at out/.