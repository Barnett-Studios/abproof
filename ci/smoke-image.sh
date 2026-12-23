#!/usr/bin/env bash
# Runs a published image and checks the exit codes CONTRACT.md promises.
# Usage: ci/smoke-image.sh IMAGE
set -euo pipefail

image=${1:?usage: ci/smoke-image.sh IMAGE}
out=$(mktemp)
err=$(mktemp)
trap 'rm "$out" "$err"' EXIT
failed=0

# check NAME WANTED_CODE STREAM TEXT [ARGS...]: TEXT must be on STREAM (out or err).
check() {
  local name=$1 want=$2 stream=$3 text=$4 code=0 file
  shift 4
  if [ "$stream" = err ]; then file=$err; else file=$out; fi
  docker run --rm --network none "$image" "$@" >"$out" 2>"$err" || code=$?
  if [ "$code" != "$want" ]; then
    echo "FAIL $name: exit $code, want $want"
  elif ! grep -qF -- "$text" "$file"; then
    echo "FAIL $name: '$text' is not on std$stream"
  elif [ "$stream" = err ] && [ -s "$out" ]; then
    echo "FAIL $name: a refusal wrote to stdout"
  else
    echo "ok   $name: exit $code"
    return
  fi
  head -5 "$out" "$err"
  failed=1
}

docker pull --quiet "$image"
check "unknown subcommand" 64 err "unknown subcommand 'frobnicate'" frobnicate
check "run without a manifest" 64 err "missing <manifest.yaml>" run
check "no arguments" 0 out "usage: abproof"
exit "$failed"
