#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build/cache
export CLANG_MODULE_CACHE_PATH="$PWD/build/cache"
xcrun swiftc Sources/FileText.swift Sources/TextTools.swift Tests/main.swift -o build/file-tests
build/file-tests
