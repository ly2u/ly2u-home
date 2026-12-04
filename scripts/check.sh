#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
test -s public/index.html
test -s public/_headers
bash -n public/ssh
python3 tests/test-ssh-manager.py
