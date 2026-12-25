#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [ $# -ne 1 ]; then
  echo 'usage: tests/run.sh <image>' >&2
  exit 1
fi
image=$1

run() {
  docker run --rm -v "$PWD:/role:ro" "$@"
}

run "$image" /role/tests/cases.sh
if [ "$image" = debian:13 ]; then
  run -e EXPECTED_ORIGIN=deb1.rabbitmq.com "$image" \
    /role/tests/cases.sh -e @tests/vars/extra-repository.yml
fi
