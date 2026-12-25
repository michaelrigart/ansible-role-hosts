#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [ $# -ne 1 ]; then
  echo 'usage: tests/run.sh <image>' >&2
  exit 1
fi

name=hosts-test-$$-$RANDOM

cleanup() {
  docker container rm --force "$name" >/dev/null 2>&1 || true
  docker image rm "$name" >/dev/null 2>&1 || true
  docker network rm "$name" >/dev/null 2>&1 || true
}

docker network create --ipv6 "$name"
trap cleanup EXIT
docker build --build-arg IMAGE="$1" --tag "$name" tests
docker run --rm --name "$name" --cap-add NET_ADMIN --network "$name" -v "$PWD:/role:ro" "$name" /role/tests/cases.sh
