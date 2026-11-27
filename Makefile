.PHONY: test package clean

test:
	sh tools/test.sh

package:
	sh tools/package.sh

clean:
	rm -rf dist
