#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [ $# -ne 1 ]; then
  echo 'usage: tests/run.sh <image>' >&2
  exit 1
fi

name=hosts-test-$$-$RANDOM
container='' image='' network=''

cleanup() {
  [ -z "$container" ] || docker container rm --force "$container" >/dev/null || true
  [ -z "$image" ] || docker image rm "$image" >/dev/null || true
  [ -z "$network" ] || docker network rm "$network" >/dev/null || true
}
trap cleanup EXIT

network=$(docker network create --ipv6 "$name")
docker build --build-arg IMAGE="$1" --tag "$name" tests
image=$name
container=$(docker create --name "$name" --cap-add NET_ADMIN --network "$network" -v "$PWD:/role:ro" "$image" /role/tests/cases.sh)
docker start --attach "$container"
