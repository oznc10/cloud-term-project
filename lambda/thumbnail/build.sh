#!/usr/bin/env bash
# Builds dist/thumbnail.zip: app.py + Pillow wheels for Lambda (Linux x86_64, Python 3.12).
set -euo pipefail
cd "$(dirname "$0")"
rm -rf build dist && mkdir -p build dist
pip install -r requirements.txt -t build \
  --platform manylinux2014_x86_64 --implementation cp --python-version 3.12 \
  --only-binary=:all: --upgrade --quiet --no-compile
cp app.py build/
# Same input -> same zip (fixed timestamps, sorted, no extra attributes), so
# Terraform only updates the Lambda when the code really changed.
find build -exec touch -h -t 202001010000 {} +
(cd build && find . -type f | LC_ALL=C sort | zip -qX ../dist/thumbnail.zip -@)
echo "Built $(pwd)/dist/thumbnail.zip"
