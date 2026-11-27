#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"
sh tools/test.sh

rm -rf dist
mkdir -p dist
COPYFILE_DISABLE=1
export COPYFILE_DISABLE

zip -X -q -r dist/c300x-3.0.6-usb-root.zip c300x
zip -X -q -r dist/c3x2-root.zip c3x2
unzip -t dist/c300x-3.0.6-usb-root.zip >/dev/null
unzip -t dist/c3x2-root.zip >/dev/null

shasum -a 256 dist/c300x-3.0.6-usb-root.zip dist/c3x2-root.zip \
    > dist/SHA256SUMS.txt
cat dist/SHA256SUMS.txt
