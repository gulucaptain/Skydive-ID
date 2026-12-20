.PHONY: all build test package verify clean
all: package
build:
	bash Scripts/build.sh
test: build
	bash Scripts/test.sh
package: test
	bash Scripts/package.sh
verify:
	shasum -a 256 -c Vendor/SHA256SUMS
clean:
	rm -rf -- .build
