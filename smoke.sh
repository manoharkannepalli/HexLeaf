#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build/cache
export CLANG_MODULE_CACHE_PATH="$PWD/build/cache"
xcrun swiftc -swift-version 5 -D SMOKE Sources/*.swift -o build/smoke
export TEST_SESSION="$(mktemp -d)"
build/smoke
export TEST_SESSION="$(mktemp -d)"
build/smoke prepare
printf external > "$TEST_SESSION/test.txt"
build/smoke recover
build/smoke reopen
TEST_SESSION="$(mktemp -d)" build/smoke search
TEST_SESSION="$(mktemp -d)" build/smoke protection
TEST_SESSION="$(mktemp -d)" build/smoke features
TEST_SESSION="$(mktemp -d)" build/smoke seven
TEST_SESSION="$(mktemp -d)" build/smoke eight
