#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
python3 tests/eval/antigravity-live.test.py
