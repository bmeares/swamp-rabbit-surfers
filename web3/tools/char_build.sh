#!/bin/bash
# build the character stage into a scratch dir: char_build.sh <outdir>
cd "$(dirname "$0")/.." && npx vite build tools/char_stage --base ./ --outDir "$1" --emptyOutDir --minify false 2>&1 | tail -6
