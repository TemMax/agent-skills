#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
node --test tests/lib/antigravity-models.test.mjs
