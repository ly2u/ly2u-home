#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
test -s public/index.html
test -s public/_headers
bash -n public/ssh
bash -n tests/test-ssh-manager.sh
bash -n tests/test-workflow.sh
bash tests/test-ssh-manager.sh
bash tests/test-workflow.sh
# Node is used only in the Cloudflare/build environment, never on the VPS.
node --check 'functions/keys/[username].js'
node tests/test-keys.mjs
