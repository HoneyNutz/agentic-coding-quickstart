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

## Security notes

- The workspace is an operator console with your user's full access to this
  Mac. Only accounts you create on this loopback-only Coder can reach it.
- Inside it, `ACQ_NETWORK_TIER=strict` and no opt-in kits are the defaults.
  The agent starts without `SSH_AUTH_SOCK`, so the host ssh-agent never reaches
  workspace shells or the microVMs started from them. `ACQ_EXTRA_KITS=""` does
  not override `extra_kits:` in `~/.config/acq/config.yaml`; keep that empty. Set `ACQ_EGRESS_PIN=<model host>` per run, as
  `infra/host/sandbox-run` does on Azure.
