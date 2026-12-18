#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
node --test tests/lib/antigravity-wave-runner.test.mjs
