#!/usr/bin/env bash
# Build the OpenChamber sandbox image with Docker and load it into msb's image
# cache, so `acq create --image "$TAG"` with ACQ_MSB_PULL=never uses it without
# a registry.
#
#   infra/coder/openchamber-image/build.sh
set -euo pipefail

TAG="${TAG:-localhost/acq/opencode-openchamber:1.20.0}"
dir="$(cd "$(dirname "$0")" && pwd)"
tar_dir="$(mktemp -d)"
trap 'rm -rf "$tar_dir"' EXIT

docker build --platform linux/arm64 -t "$TAG" "$dir"
docker save "$TAG" -o "$tar_dir/image.tar"
msb image load -i "$tar_dir/image.tar" -t "$TAG"
echo "loaded $TAG into msb"
