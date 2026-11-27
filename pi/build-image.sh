#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
project=$PWD
if ! docker info >/dev/null 2>&1; then
    echo 'Start a Docker Engine that supports privileged containers, then run this script again.' >&2
    exit 1
fi

pi_gen_revision=c0d2c9f2cffc08bc56850b0a3eb23178f4226e8a
mkdir -p .work
build=$(mktemp -d "$project/.work/pi-gen.XXXXXXXX")
git -C "$build" init --quiet
git -C "$build" fetch --quiet --depth=1 https://github.com/RPi-Distro/pi-gen.git "$pi_gen_revision"
git -C "$build" checkout --quiet --detach FETCH_HEAD

stage="$build/stage2/05-agentos-nano"
install -Dm644 "$project/pi/packages" "$stage/00-packages-nr"

cat > "$build/config" <<'CONFIG'
IMG_NAME=agentos-nano-pi
PI_GEN_RELEASE=AgentOS-nano
RELEASE=trixie
STAGE_LIST="stage0 stage1 stage2"
TARGET_HOSTNAME=agentos-nano
ENABLE_CLOUD_INIT=1
DEPLOY_COMPRESSION=xz
CONFIG

cd -- "$build"
CONTAINER_NAME="pigen-agentos-nano-$$" ./build-docker.sh
printf 'Finished image build. Image files are in %s/deploy/\n' "$build"
