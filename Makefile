# Java Base Images (x86_64 only)
#
# `make tools` downloads pinned release binaries into out/tools/ (gitignored).

APKO_VERSION ?= 1.5.7
APKO_SHA256 ?= dcc9939ed8d7385483d93b1e2170e17cc7c591a45e6594cd53c79a5b4acf1b5d

CST_VERSION ?= 1.22.1
CST_SHA256 ?= fa35e89512a8978585f76cf41397956d2e3a30c62c2ad3fb857b1597074d14ca

TOOLS_DIR ?= out/tools
APKO ?= $(TOOLS_DIR)/apko
CST ?= $(TOOLS_DIR)/cst

VERSIONS := 17 21 25
FIPS_VERSIONS := 17-fips 21-fips 25-fips
IMAGE_NAME := java-jre-headless
FIPS_IMAGE_NAME := java-jre-headless-fips

.PHONY: build
build: tools
	for v in $(VERSIONS); do \
		$(APKO) build --arch amd64 --sbom-path out/ images/java-jre-$$v.yaml $(IMAGE_NAME):$$v-dev out/$(IMAGE_NAME)-$$v.tar; \
		docker load -q < out/$(IMAGE_NAME)-$$v.tar; \
		docker tag $(IMAGE_NAME):$$v-dev-amd64 $(IMAGE_NAME):$$v-dev; \
		docker rmi $(IMAGE_NAME):$$v-dev-amd64; \
	done
	# Build FIPS images
	for v in $(FIPS_VERSIONS); do \
		$(APKO) build --arch amd64 --sbom-path out/ images/java-jre-$$v.yaml $(FIPS_IMAGE_NAME):$$v-dev out/$(FIPS_IMAGE_NAME)-$$v.tar; \
		docker load -q < out/$(FIPS_IMAGE_NAME)-$$v.tar; \
		docker tag $(FIPS_IMAGE_NAME):$$v-dev-amd64 $(FIPS_IMAGE_NAME):$$v-dev; \
		docker rmi $(FIPS_IMAGE_NAME):$$v-dev-amd64; \
	done

# verify: docker inspect entrypoint + user, embedded SBOM check
.PHONY: verify
verify:
	@echo "=== Verifying entrypoint, user, and embedded SBOM for all images ==="
	@for v in $(VERSIONS); do \
		echo "--- $(IMAGE_NAME):$$v-dev ---"; \
		if [ "$$v" = "17" ]; then \
			expected_entrypoint='["/usr/lib/jvm/java-17-openjdk/bin/java"]'; \
		else \
			expected_entrypoint='["/usr/bin/java"]'; \
		fi; \
		actual_entrypoint=$$(docker inspect $(IMAGE_NAME):$$v-dev --format '{{json .Config.Entrypoint}}'); \
		if [ "$$actual_entrypoint" != "$$expected_entrypoint" ]; then \
			echo "FAIL: entrypoint mismatch: expected $$expected_entrypoint, got $$actual_entrypoint"; \
			exit 1; \
		fi; \
		echo "  Entrypoint OK: $$actual_entrypoint"; \
		actual_user=$$(docker inspect $(IMAGE_NAME):$$v-dev --format '{{.Config.User}}'); \
		if [ "$$actual_user" != "65532" ] && [ "$$actual_user" != "nonroot" ]; then \
			echo "FAIL: user mismatch: expected 65532/nonroot, got $$actual_user"; \
			exit 1; \
		fi; \
		echo "  User OK: $$actual_user"; \
		echo "  Checking embedded SBOM..."; \
		sbom_count=$$(docker export $$(docker create $(IMAGE_NAME):$$v-dev) 2>/dev/null | tar tf - | grep -c '^var/lib/db/sbom/.*\.spdx\.json$$' || true); \
		if [ "$$sbom_count" -eq 0 ]; then \
			echo "FAIL: no embedded SBOM files found at var/lib/db/sbom/"; \
			exit 1; \
		fi; \
		echo "  Embedded SBOM OK: $$sbom_count file(s) found"; \
	done
	@for v in $(FIPS_VERSIONS); do \
		echo "--- $(FIPS_IMAGE_NAME):$$v-dev ---"; \
		if [ "$$v" = "17-fips" ]; then \
			expected_entrypoint='["/usr/lib/jvm/java-17-openjdk/bin/java"]'; \
		else \
			expected_entrypoint='["/usr/bin/java"]'; \
		fi; \
		actual_entrypoint=$$(docker inspect $(FIPS_IMAGE_NAME):$$v-dev --format '{{json .Config.Entrypoint}}'); \
		if [ "$$actual_entrypoint" != "$$expected_entrypoint" ]; then \
			echo "FAIL: entrypoint mismatch: expected $$expected_entrypoint, got $$actual_entrypoint"; \
			exit 1; \
		fi; \
		echo "  Entrypoint OK: $$actual_entrypoint"; \
		actual_user=$$(docker inspect $(FIPS_IMAGE_NAME):$$v-dev --format '{{.Config.User}}'); \
		if [ "$$actual_user" != "65532" ] && [ "$$actual_user" != "nonroot" ]; then \
			echo "FAIL: user mismatch: expected 65532/nonroot, got $$actual_user"; \
			exit 1; \
		fi; \
		echo "  User OK: $$actual_user"; \
		echo "  Checking embedded SBOM..."; \
		sbom_count=$$(docker export $$(docker create $(FIPS_IMAGE_NAME):$$v-dev) 2>/dev/null | tar tf - | grep -c '^var/lib/db/sbom/.*\.spdx\.json$$' || true); \
		if [ "$$sbom_count" -eq 0 ]; then \
			echo "FAIL: no embedded SBOM files found at var/lib/db/sbom/"; \
			exit 1; \
		fi; \
		echo "  Embedded SBOM OK: $$sbom_count file(s) found"; \
	done
	@echo "=== All verify checks passed ==="

# cst-test: run CST suites
.PHONY: cst-test
cst-test: tools
	@echo "=== Running CST tests for all images ==="
	@for v in $(VERSIONS); do \
		$(CST) test --image $(IMAGE_NAME):$$v-dev \
			--config cst/common.yaml \
			--config cst/java-jre-$$v.yaml; \
	done
	@for v in $(FIPS_VERSIONS); do \
		$(CST) test --image $(FIPS_IMAGE_NAME):$$v-dev \
			--config cst/common.yaml \
			--config cst/java-jre-$$v.yaml; \
	done
	@echo "=== All CST tests passed ==="

# test = build + cst-test + verify
.PHONY: test
test: build cst-test verify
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