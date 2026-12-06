# Tooling for the java-base-images pipeline (x86_64 only).
#
# `make tools` downloads pinned release binaries (sha256-verified) into
# out/tools/ (gitignored). No Go toolchain is required. If you prefer to
# build from source instead: apko's module path is chainguard.dev/apko
# (GitHub repo chainguard-dev/apko, main package at the module root) and
# needs Go >= 1.27.0; container-structure-test is at
# github.com/GoogleContainerTools/container-structure-test with main in
# cmd/container-structure-test and needs Go >= 1.22.

APKO_VERSION ?= 1.5.7
APKO_SHA256 ?= dcc9939ed8d7385483d93b1e2170e17cc7c591a45e6594cd53c79a5b4acf1b5d

CST_VERSION ?= 1.22.1
CST_SHA256 ?= fa35e89512a8978585f76cf41397956d2e3a30c62c2ad3fb857b1597074d14ca

TOOLS_DIR ?= out/tools
APKO ?= $(TOOLS_DIR)/apko
CST ?= $(TOOLS_DIR)/cst

VERSIONS := 17 21 25

.PHONY: generate
generate:
	for v in $(VERSIONS); do \
		sed "s/{{N}}/$$v/g" images/jre.yaml.tpl > images/java-jre-$$v.yaml; \
		if [ "$$v" = "17" ]; then \
			sed -i 's/openjdk-17-jre-headless/openjdk-17-jre-base/; s/openjdk-17-default-jvm-headless/openjdk-17-default-jvm/' images/java-jre-17.yaml; \
		fi; \
	done

.PHONY: build
build: tools
	for v in $(VERSIONS); do \
		$(APKO) build --arch amd64 --sbom-path out/ images/java-jre-$$v.yaml java-jre-$$v:$$v-dev out/java-jre-$$v.tar; \
		docker load -q < out/java-jre-$$v.tar; \
		docker tag java-jre-$$v:$$v-dev-amd64 java-jre-$$v:$$v-dev; \
		docker rmi java-jre-$$v:$$v-dev-amd64; \
	done

APKO_URL = https://github.com/chainguard-dev/apko/releases/download/v$(APKO_VERSION)/apko_$(APKO_VERSION)_linux_amd64.tar.gz
CST_URL = https://github.com/GoogleContainerTools/container-structure-test/releases/download/v$(CST_VERSION)/container-structure-test-linux-amd64

.PHONY: tools
tools: $(APKO) $(CST)

$(APKO):
	mkdir -p $(TOOLS_DIR)
	curl -fsSL -o $@.tar.gz $(APKO_URL)
	echo "$(APKO_SHA256)  $@.tar.gz" | sha256sum -c -
	tar -xOf $@.tar.gz apko_$(APKO_VERSION)_linux_amd64/apko > $@.bin
	rm $@.tar.gz
	mv $@.bin $@ && chmod 755 $@

$(CST):
	mkdir -p $(TOOLS_DIR)
	curl -fsSL -o $@.bin $(CST_URL)
	echo "$(CST_SHA256)  $@.bin" | sha256sum -c -
	mv $@.bin $@ && chmod 755 $@
