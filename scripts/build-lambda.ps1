# Builds lambda/thumbnail/dist/thumbnail.zip on Windows.
# Pillow is a compiled library, so we download the Linux build that matches
# Lambda (manylinux, x86_64, Python 3.12) instead of the Windows one.
#   .\scripts\build-lambda.ps1
$ErrorActionPreference = "Stop"
$dir   = Join-Path (Split-Path $PSScriptRoot -Parent) "lambda\thumbnail"
$build = Join-Path $dir "build"
$dist  = Join-Path $dir "dist"
Remove-Item $build, $dist -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory $build, $dist | Out-Null

python -m pip install -r (Join-Path $dir "requirements.txt") -t $build `
  --platform manylinux2014_x86_64 --implementation cp --python-version 3.12 `
  --only-binary=:all: --upgrade --quiet
Copy-Item (Join-Path $dir "app.py") $build

# tar (built into Windows 10+) writes zip paths with "/", which Linux expects
Push-Location $build
tar -a -c -f (Join-Path $dist "thumbnail.zip") *
Pop-Location
Write-Host "Built $dist\thumbnail.zip"
