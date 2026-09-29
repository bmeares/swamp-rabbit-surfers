#!/bin/bash
# dev loop: build to build/_b4, deploy to rog, shoot spots (optional filter) into build/web-compare/v3/iter
cd "$(dirname "$0")/.." && npx vite build --outDir ../build/_b4 --emptyOutDir 2>&1 | grep -iE "error|warn" ; cd ..
rm -f build/web-compare/v3/iter/*
SRC=build/_b4 web3/tools/rog_shots.sh build/web-compare/v3/iter "$1" 2>&1 | tail -3
grep -h -iE "error|exception|EXC" build/web-compare/v3/iter/*.log 2>/dev/null | head -8
