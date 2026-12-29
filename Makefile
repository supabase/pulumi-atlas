TFGEN    = pulumi-tfgen-ripe-atlas
PROVIDER = pulumi-resource-ripe-atlas
BINDIR   = bin
VERSION  := $(shell git describe --tags --always --dirty 2>/dev/null || echo "0.0.1")
LDFLAGS  := -X github.com/supabase/pulumi-atlas/provider/version.Version=$(VERSION)

.PHONY: build tfgen generate install clean sync-sdk

build:
	go build -ldflags "$(LDFLAGS)" -o $(BINDIR)/$(TFGEN)    ./provider/cmd/$(TFGEN)
	go build -ldflags "$(LDFLAGS)" -o $(BINDIR)/$(PROVIDER) ./provider/cmd/$(PROVIDER)

generate: tfgen
	GOWORK=off ./$(BINDIR)/$(TFGEN) schema   --out provider/cmd/$(PROVIDER)
	GOWORK=off ./$(BINDIR)/$(TFGEN) go       --out sdk/go
	GOWORK=off ./$(BINDIR)/$(TFGEN) nodejs   --out sdk/nodejs
	GOWORK=off ./$(BINDIR)/$(TFGEN) python   --out sdk/python
	GOWORK=off ./$(BINDIR)/$(TFGEN) dotnet   --out sdk/dotnet

# Phony so tfgen is always rebuilt against current sources. go build's cache makes
# this a no-op when nothing changed; a file target would reuse a stale binary.
tfgen:
	go build -ldflags "$(LDFLAGS)" -o $(BINDIR)/$(TFGEN) ./provider/cmd/$(TFGEN)

# Optional local overrides (SDK_DEST, SDK_KEEP, SDK_FORMAT_CMD). Not committed.
-include local.mk

# Delivery settings for sync-sdk. See "Delivering the Node.js SDK" in the README.
SDK_DEST       ?=
SDK_KEEP       ?= package.json tsconfig.json
SDK_FORMAT_CMD ?=

# Copies the generated Node.js SDK into SDK_DEST, a directory that holds a consumer's
# copy of the SDK. The copy is not a plain mirror of sdk/nodejs:
#   - files listed in SDK_KEEP are owned by the consumer and are never overwritten
#     or deleted. Only the "version" field of package.json is rewritten.
#   - if SDK_FORMAT_CMD is set, it runs inside SDK_DEST after the copy, so the diff
#     holds real changes and not formatting churn.
sync-sdk: generate
	@test -n "$(SDK_DEST)" || { echo "SDK_DEST is not set (see README)"; exit 1; }
	rsync -a --delete \
		--exclude=node_modules \
		--exclude=package-lock.json \
		$(addprefix --exclude=,$(SDK_KEEP)) \
		sdk/nodejs/ $(SDK_DEST)/
	@if [ -f $(SDK_DEST)/package.json ]; then \
		sed -i.bak 's/"version": *"[^"]*"/"version": "$(VERSION)"/' $(SDK_DEST)/package.json && \
		rm -f $(SDK_DEST)/package.json.bak; \
	fi
ifneq ($(strip $(SDK_FORMAT_CMD)),)
	cd $(SDK_DEST) && $(SDK_FORMAT_CMD)
endif

install: build
	mkdir -p "$(HOME)/.pulumi/plugins/resource-ripe-atlas-v0.0.1"
	cp $(BINDIR)/$(PROVIDER) "$(HOME)/.pulumi/plugins/resource-ripe-atlas-v0.0.1/$(PROVIDER)"

clean:
	rm -rf $(BINDIR) sdk/go sdk/nodejs sdk/python
