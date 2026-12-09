#!/usr/bin/env bash
# Builds dist/thumbnail.zip: app.py + Pillow wheels for Lambda (Linux x86_64, Python 3.12).
set -euo pipefail
cd "$(dirname "$0")"
rm -rf build dist && mkdir -p build dist
pip install -r requirements.txt -t build \
  --platform manylinux2014_x86_64 --implementation cp --python-version 3.12 \
  --only-binary=:all: --upgrade --quiet
cp app.py build/
(cd build && zip -qr ../dist/thumbnail.zip .)
echo "Built $(pwd)/dist/thumbnail.zip"
