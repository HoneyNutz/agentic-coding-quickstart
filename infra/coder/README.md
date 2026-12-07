# Coder operator workspace (local Mac)

A local [Coder](https://coder.com) deployment that gives you a browser
dashboard, web terminal, SSH and VS Code into an **operator workspace** on this
Mac. From that workspace you run `acq` / `msb` against agents under test; the
msb microVM stays the security boundary.

The workspace runs directly on the Mac (template
[`operator-mac`](operator-mac/main.tf)), because msb needs Apple's Hypervisor
framework and OrbStack does not pass `/dev/kvm` into containers.

## Pieces

| Piece | Where | Notes |
|---|---|---|
| Coder server (full build, `coder/coder` tap) | `127.0.0.1:7080` | Loopback only; telemetry off |
| PostgreSQL 17 (Homebrew, native arm64) | Unix socket in `~/Library/Application Support/coderv2/pg17/sock` | No TCP listener. Coder's built-in Postgres is an x86_64 build and fails without Rosetta |
| Operator workspace | this Mac, as your macOS user | Starts/stops a `coder agent` process |

## Start

```bash
LC_ALL=en_US.UTF-8 "$(brew --prefix postgresql@17)/bin/pg_ctl" -D "$HOME/Library/Application Support/coderv2/pg17/data" -l "$HOME/Library/Application Support/coderv2/pg17/postgres.log" -o "-c listen_addresses='' -c unix_socket_directories='$HOME/Library/Application Support/coderv2/pg17/sock'" -w start
```

```bash
CODER_PG_CONNECTION_URL='postgres://coder@/coder?host=/Users/alex/Library/Application%20Support/coderv2/pg17/sock&sslmode=disable' CODER_ACCESS_URL=http://127.0.0.1:7080 CODER_HTTP_ADDRESS=127.0.0.1:7080 CODER_TELEMETRY_ENABLE=false coder server
```

## Template

```bash
coder templates push operator-mac -d infra/coder/operator-mac --yes
```

```bash
coder create operator --template operator-mac --parameter "project_dir=$PWD" --yes
```

After changing the template, push it again and move the workspace to the new
version without prompts:

```bash
coder update operator --use-parameter-defaults --yes
```

## OpenChamber (agentic coding web UI)

The workspace page has an **OpenChamber** button: a browser UI for opencode
that runs **inside an egress-pinned msb sandbox**, not on the Mac.

The openchamber kit normally installs OpenChamber from GitHub and npm on first
boot, which a pinned sandbox cannot reach, so build an image with it
preinstalled once (pinned base digest, OpenChamber 1.20.0 as the kit pins):

```bash
infra/coder/openchamber-image/build.sh
```

Then, from the workspace terminal, create a sandbox for a project. The kit
reference comes from acq's catalog, egress stays pinned to the model host, and
the UI is published on host loopback `:13000`, where the button points:

```bash
ACQ_EXTRA_KITS="$(ACQ_SCRIPT_DIR="$PWD" bash -c '. acq.backends/common.sh >/dev/null 2>&1; _acq_optin_kit_ref openchamber')" ACQ_EGRESS_PIN=openrouter.ai ACQ_MSB_PULL=never acq create opencode /path/to/project --clone --image localhost/acq/opencode-openchamber:1.20.0 --publish 13000:3000
```

In OpenChamber, add the project by its full path (inside the sandbox the clone
is mounted at the same path as on the Mac). The button is a direct link rather
than a Coder-proxied app because OpenChamber must be served from `/`.

## JupyterLab

The workspace page has a **JupyterLab** button. On first start the template
installs JupyterLab 4 into its own venv (Python 3.12 via `uv`, else `python3`)
under `~/Library/Application Support/coderv2/jupyter/`, then serves it on
`127.0.0.1:18888` through Coder's path-based app proxy. Notebooks live in
`~/notebooks` (the `notebook_dir` parameter). Stopping the workspace stops
JupyterLab and its kernels.

Jupyter's own token is off because Coder authenticates the app (`share =
"owner"`); Jupyter still refuses non-local `Host` headers and cross-origin API
requests, and it listens on loopback only.

**Notebooks run on the host as your macOS user, not inside an msb microVM.**
Use them to drive and analyse sandbox runs (they can call `acq`), never to
execute untrusted model output.

## Security notes

- The workspace is an operator console with your user's full access to this
  Mac. Only accounts you create on this loopback-only Coder can reach it.
- Inside it, `ACQ_NETWORK_TIER=strict` and no opt-in kits are the defaults.
  The agent starts without `SSH_AUTH_SOCK`, so the host ssh-agent never reaches
  workspace shells or the microVMs started from them. `ACQ_EXTRA_KITS=""` does
  not override `extra_kits:` in `~/.config/acq/config.yaml`; keep that empty. Set `ACQ_EGRESS_PIN=<model host>` per run, as
  `infra/host/sandbox-run` does on Azure.
