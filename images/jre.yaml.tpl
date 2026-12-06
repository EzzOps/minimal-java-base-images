contents:
  repositories:
    - https://packages.wolfi.dev/os
  keyring:
    - https://packages.wolfi.dev/os/wolfi-signing.rsa.pub
  packages:
    - openjdk-{{N}}-jre-headless
    - openjdk-{{N}}-default-jvm-headless
    - ca-certificates-bundle
environment:
  JAVA_HOME: /usr/lib/jvm/default-jvm
accounts:
  users:
    - username: nonroot
      uid: 65532
      gid: 65532
  run-as: 65532
entrypoint:
  command: /usr/bin/java
annotations:
  org.opencontainers.image.title: java-jre-{{N}}
  org.opencontainers.image.description: "Java JRE {{N}}"
  org.opencontainers.image.url: https://wolfi.dev
  org.opencontainers.image.version: "latest"
