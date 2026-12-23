#!/usr/bin/env bash
# Self-test for ci/smoke-image.sh with a stand-in docker: no daemon, no network.
set -euo pipefail

ci="$(cd "$(dirname "$0")" && pwd)"
export PATH="$ci/fixtures/smoke-image:$PATH"

expect() { # MODE WANTED_CODE
  local code=0 log
  log=$(MODE=$1 "$ci/smoke-image.sh" example/image:tag 2>&1) || code=$?
  if [ "$code" != "$2" ]; then
    echo "FAIL $1: exit $code, want $2"
    echo "$log"
    exit 1
  fi
  echo "ok   $1: exit $code"
}

expect good 0
expect old 1
expect zero 1
expect silent 1
expect stdout 1
expect down 1
expect nopull 1
