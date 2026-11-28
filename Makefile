PACKAGES := Capture Recognize FormatEngine Output
DERIVED := build/DerivedData
APP := $(DERIVED)/Build/Products/Debug/Copyshape Community.app

# Signs with the first "Apple Development" certificate in your keychain, if you have one.
# A stable signature keeps the Screen Recording grant across rebuilds; without one the
# build is signed ad hoc ("-"), and macOS asks for Screen Recording again after every rebuild.
TEAM_ID ?= $(shell security find-certificate -c "Apple Development" -p 2>/dev/null | openssl x509 -noout -subject 2>/dev/null | sed -nE 's/.*OU ?= ?([A-Z0-9]{10}).*/\1/p')
SIGN_ID ?= $(shell security find-identity -v -p codesigning 2>/dev/null | grep -m1 '"Apple Development' | awk '{print $$2}')
SIGN_FLAGS := $(if $(SIGN_ID),CODE_SIGN_IDENTITY=$(SIGN_ID) DEVELOPMENT_TEAM=$(TEAM_ID),)

.PHONY: project build run test clean version release

project:
	xcodegen generate

build: project
	xcodebuild -project Copyshape.xcodeproj -scheme Copyshape -configuration Debug \
		-derivedDataPath $(DERIVED) $(SIGN_FLAGS) build -quiet

run: build
	open "$(APP)"

# --no-parallel: many Vision requests at once can stall the test run.
test:
	@for p in $(PACKAGES); do swift test --no-parallel --package-path Packages/$$p || exit 1; done

# Signed, notarized DMG for GitHub Releases (maintainers; needs a Developer ID certificate).
release: test
	./scripts/release.sh

version:
	@grep -E 'MARKETING_VERSION|CURRENT_PROJECT_VERSION' project.yml | sed 's/^ *//'

clean:
	rm -rf build Copyshape.xcodeproj
	@for p in $(PACKAGES); do rm -rf Packages/$$p/.build; done
