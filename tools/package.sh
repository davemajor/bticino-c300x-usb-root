#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"
sh tools/test.sh

rm -rf dist
mkdir -p dist
COPYFILE_DISABLE=1
export COPYFILE_DISABLE

for kit in c300x c300x-2.0.2 c3x2; do
    find "$kit" -type f ! -name SHA256SUMS.txt -print0 \
        | sort -z | xargs -0 shasum -a 256 > "$kit/SHA256SUMS.txt"
    shasum -a 256 -c "$kit/SHA256SUMS.txt" >/dev/null
done

zip -X -q -r dist/c300x-3.0.6-usb-root.zip c300x
zip -X -q -r dist/c300x-2.0.2-usb-root.zip c300x-2.0.2
zip -X -q -r dist/c3x2-root.zip c3x2
unzip -t dist/c300x-3.0.6-usb-root.zip >/dev/null
unzip -t dist/c300x-2.0.2-usb-root.zip >/dev/null
unzip -t dist/c3x2-root.zip >/dev/null

shasum -a 256 dist/c300x-3.0.6-usb-root.zip \
    dist/c300x-2.0.2-usb-root.zip dist/c3x2-root.zip \
    > dist/SHA256SUMS.txt
cat dist/SHA256SUMS.txt
