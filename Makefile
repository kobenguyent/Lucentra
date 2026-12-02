VERSION ?= 1.0.0
BUILD ?= 1
GITHUB_REPO ?= kobenguyent/Lucentra
XCODE_DEV_DIR := $(shell [ -d /Applications/Xcode.app/Contents/Developer ] && echo /Applications/Xcode.app/Contents/Developer)

.PHONY: test run build app package package-universal install install-user cert release release-dry-run clean

test:
	$(if $(XCODE_DEV_DIR),DEVELOPER_DIR=$(XCODE_DEV_DIR)) swift test --parallel

run:
	swift run Lucentra

build:
	swift build -c release

package:
	./scripts/package-app.sh --arch native --version $(VERSION) --build-number $(BUILD) --github-repo $(GITHUB_REPO)

package-universal:
	./scripts/package-app.sh --arch universal --version $(VERSION) --build-number $(BUILD) --github-repo $(GITHUB_REPO)

install:
	./scripts/install-local.sh --github-repo $(GITHUB_REPO)

install-user:
	./scripts/install-local.sh --user --github-repo $(GITHUB_REPO)

cert:
	./scripts/create-local-cert.sh

release:
	./scripts/release.sh auto

release-dry-run:
	./scripts/release.sh auto --dry-run

clean:
	rm -rf .build build
