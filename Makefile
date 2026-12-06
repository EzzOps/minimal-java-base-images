# Tooling for the java-base-images pipeline (x86_64 only).
#
# `make tools` downloads pinned release binaries (sha256-verified) into
# out/tools/ (gitignored). No Go toolchain is required. If you prefer to
# build from source instead: apko's module path is chainguard-dev/apko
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
	sed "s/{{N}}/17/g" images/jre.yaml.tpl > images/java-jre-17.yaml
	sed -i '/openjdk-17-jre-headless/d; /openjdk-17-default-jvm-headless/d' images/java-jre-17.yaml
	sed -i '/ca-certificates-bundle/i\    - openjdk-17-jre-base' images/java-jre-17.yaml
	sed -i 's|JAVA_HOME: /usr/lib/jvm/default-jvm|JAVA_HOME: /usr/lib/jvm/java-17-openjdk|' images/java-jre-17.yaml
	sed -i 's|command: /usr/bin/java|command: /usr/lib/jvm/java-17-openjdk/bin/java|' images/java-jre-17.yaml
	sed "s/{{N}}/21/g" images/jre.yaml.tpl > images/java-jre-21.yaml
	sed "s/{{N}}/25/g" images/jre.yaml.tpl > images/java-jre-25.yaml

.PHONY: build
build: tools
	for v in $(VERSIONS); do \
		$(APKO) build --arch amd64 --sbom-path out/ images/java-jre-$$v.yaml java-jre-$$v:$$v-dev out/java-jre-$$v.tar; \
		docker load -q < out/java-jre-$$v.tar; \
		docker tag java-jre-$$v:$$v-dev-amd64 java-jre-$$v:$$v-dev; \
		docker rmi java-jre-$$v:$$v-dev-amd64; \
	done

# verify: docker inspect entrypoint + user, embedded SBOM check
.PHONY: verify
verify:
	@echo "=== Verifying entrypoint, user, and embedded SBOM for all images ==="
	@for v in $(VERSIONS); do \
		echo "--- java-jre-$$v:$$v-dev ---"; \
		if [ "$$v" = "17" ]; then \
			expected_entrypoint='["/usr/lib/jvm/java-17-openjdk/bin/java"]'; \
		else \
			expected_entrypoint='["/usr/bin/java"]'; \
		fi; \
		actual_entrypoint=$$(docker inspect java-jre-$$v:$$v-dev --format '{{json .Config.Entrypoint}}'); \
		if [ "$$actual_entrypoint" != "$$expected_entrypoint" ]; then \
			echo "FAIL: entrypoint mismatch: expected $$expected_entrypoint, got $$actual_entrypoint"; \
			exit 1; \
		fi; \
		echo "  Entrypoint OK: $$actual_entrypoint"; \
		actual_user=$$(docker inspect java-jre-$$v:$$v-dev --format '{{.Config.User}}'); \
		if [ "$$actual_user" != "65532" ] && [ "$$actual_user" != "nonroot" ]; then \
			echo "FAIL: user mismatch: expected 65532/nonroot, got $$actual_user"; \
			exit 1; \
		fi; \
		echo "  User OK: $$actual_user"; \
		\
		# Check embedded SBOM at var/lib/db/sbom/ \
		echo "  Checking embedded SBOM..."; \
		sbom_count=$$(docker export $$(docker create java-jre-$$v:$$v-dev) 2>/dev/null | tar tf - | grep -c '^var/lib/db/sbom/.*\.spdx\.json$$' || true); \
		if [ "$$sbom_count" -eq 0 ]; then \
			echo "FAIL: no embedded SBOM files found at var/lib/db/sbom/"; \
			exit 1; \
		fi; \
		echo "  Embedded SBOM OK: $$sbom_count file(s) found"; \
	done
	@echo "=== All verify checks passed ==="

# cst-test: run CST suites (common + per-version) for all images
.PHONY: cst-test
cst-test: tools
	@echo "=== Running CST tests for all images ==="
	@for v in $(VERSIONS); do \
		echo "--- CST for java-jre-$$v:$$v-dev ---"; \
		if [ "$$v" = "17" ]; then \
			java_path="/usr/lib/jvm/java-17-openjdk/bin/java"; \
		else \
			java_path="/usr/bin/java"; \
		fi; \
		$(CST) test --image java-jre-$$v:$$v-dev \
			--config cst/common.yaml \
			--config cst/java-jre-$$v.yaml; \
	done
	@echo "=== All CST tests passed ==="

# test = generate + build + cst-test + verify
.PHONY: test
test: generate build cst-test verify
	@echo "=== All tests passed ==="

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