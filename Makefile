PRODUCT := FileFinder
APP := build/$(PRODUCT).app
BIN := $(APP)/Contents/MacOS/$(PRODUCT)
FLAGS := -swift-version 5 -parse-as-library -target $(shell uname -m)-apple-macosx14.0
SOURCES := $(wildcard Sources/*.swift)
TESTS := $(wildcard Tests/*.swift)

.DELETE_ON_ERROR:
.PHONY: app test run demo clean preview package
app: $(BIN)
	codesign --verify "$(APP)"

$(BIN): $(SOURCES) Scripts/Info.plist Scripts/Icon.swift Scripts/Bundle.sh Makefile
	@mkdir -p build
	xcrun swiftc $(FLAGS) -O $(SOURCES) -o build/$(PRODUCT)
	xcrun swift Scripts/Icon.swift
	sh Scripts/Bundle.sh "$(PRODUCT)"

package: app
	@test -f "build/$(PRODUCT).zip" || sh Scripts/Bundle.sh "$(PRODUCT)"
	unzip -tq "build/$(PRODUCT).zip"
	@echo "Local package: build/$(PRODUCT).zip"

build/tests: $(SOURCES) $(TESTS) Makefile
	@mkdir -p build
	xcrun swiftc $(FLAGS) -D TESTING $(SOURCES) $(TESTS) -o "$@"

test: build/tests
	./build/tests

preview: build/tests
	./build/tests --preview

run: app
	open "$(APP)"

demo: app
	open -n "$(APP)" --args --demo

clean:
	rm -rf build
