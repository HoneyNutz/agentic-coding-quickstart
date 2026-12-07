# opencode sandbox image with OpenChamber preinstalled.
#
# The openchamber kit installs OpenChamber from GitHub + npm on first boot,
# which an egress-pinned sandbox (ACQ_EGRESS_PIN) cannot reach. With the CLI
# already on PATH the kit's start script skips its install and only supervises
# the server, so the sandbox can stay pinned to its model endpoint.
#
# Base: Docker's opencode sandbox template (ships opencode), pinned by digest.
# OpenChamber: the same version the pinned kit installs (v1.20.0).
FROM docker.io/docker/sandbox-templates:opencode-docker@sha256:f36f91fef60ee2035fe07a5467cf00409d6301071ed790aa0c80c91f5c958d68

USER agent
RUN npm install -g --no-fund --no-audit @openchamber/web@1.20.0 \
 && openchamber --version
