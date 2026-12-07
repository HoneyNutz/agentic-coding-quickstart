# Coder template: an operator workspace on the Mac that runs the Coder server.
#
# There is no infrastructure to create. Starting the workspace runs a Coder
# agent directly on this Mac (the built-in provisioner runs here too), so the
# workspace's terminal, SSH and VS Code land in a normal shell where msb can
# use Apple's Hypervisor framework. Docker workspaces cannot do that: OrbStack
# does not pass /dev/kvm into containers.
#
# The workspace is an operator console, not a sandbox: it runs as your macOS
# user. Agents under test still run inside msb microVMs started from here.

terraform {
  required_providers {
    coder = {
      source  = "coder/coder"
      version = "~> 2.0"
    }
  }
}

data "coder_provisioner" "me" {}
data "coder_workspace" "me" {}
data "coder_workspace_owner" "me" {}

data "coder_parameter" "project_dir" {
  name         = "project_dir"
  display_name = "acq checkout"
  description  = "Absolute path of the agentic-coding-quickstart checkout to open."
  type         = "string"
  default      = "/Users/alex/Development/Sandbox/Quickstart/agentic-coding-quickstart"
  mutable      = true
}

locals {
  state_dir = pathexpand("~/Library/Application Support/coderv2/operator-agents")
  pid_file  = "${local.state_dir}/${data.coder_workspace.me.id}.pid"
  log_file  = "${local.state_dir}/${data.coder_workspace.me.id}.log"
}

resource "coder_agent" "main" {
  arch = data.coder_provisioner.me.arch
  os   = "darwin"
  dir  = data.coder_parameter.project_dir.value

  # Same posture sandbox-run uses on the Azure host. Pin egress per run with
  # ACQ_EGRESS_PIN=<model host>; it is not set here because it differs per agent.
  env = {
    ACQ_BACKEND      = "msb"
    ACQ_NETWORK_TIER = "strict"
    ACQ_EXTRA_KITS   = ""
    PATH             = "${data.coder_parameter.project_dir.value}:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"
  }

  startup_script = <<-EOT
    set -e
    msb doctor >/dev/null && echo "msb: host ready" || echo "msb: host NOT ready (run msb doctor)"
    acq version | sed -n '1,4p'
  EOT

  metadata {
    display_name = "msb sandboxes"
    key          = "msb_sandboxes"
    script       = "msb ls -q 2>/dev/null | wc -l | tr -d ' '"
    interval     = 30
    timeout      = 10
  }

  metadata {
    display_name = "acq checkout"
    key          = "acq_ref"
    script       = "git -C '${data.coder_parameter.project_dir.value}' rev-parse --abbrev-ref HEAD 2>/dev/null; git -C '${data.coder_parameter.project_dir.value}' rev-parse --short HEAD 2>/dev/null"
    interval     = 60
    timeout      = 10
  }

  display_apps {
    vscode          = true
    vscode_insiders = false
    web_terminal    = true
    ssh_helper      = true
  }
}

# Runs `coder agent` on this Mac while the workspace is started and stops it
# when the workspace stops. The agent token reaches the process through its
# environment, never its arguments, so it does not show up in `ps`.
resource "terraform_data" "agent_process" {
  count            = data.coder_workspace.me.start_count
  triggers_replace = [coder_agent.main.id]

  input = {
    pid_file = local.pid_file
  }

  provisioner "local-exec" {
    interpreter = ["/bin/bash", "-c"]
    environment = {
      CODER_AGENT_TOKEN = coder_agent.main.token
      CODER_AGENT_URL   = data.coder_workspace.me.access_url
      STATE_DIR         = local.state_dir
      PID_FILE          = local.pid_file
      LOG_FILE          = local.log_file
    }
    command = <<-EOT
      set -euo pipefail
      mkdir -p "$STATE_DIR" && chmod 700 "$STATE_DIR"
      if [ -f "$PID_FILE" ] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
        kill "$(cat "$PID_FILE")" || true
      fi
      # Drop SSH_AUTH_SOCK so workspace shells (and the microVMs acq starts
      # from them) never get the host ssh-agent. Dev-container discovery is
      # off: workspaces here are the Mac itself, not Docker.
      nohup env -u SSH_AUTH_SOCK CODER_AGENT_DEVCONTAINERS_ENABLE=false \
        coder agent >"$LOG_FILE" 2>&1 </dev/null &
      echo $! > "$PID_FILE"
    EOT
  }

  provisioner "local-exec" {
    when        = destroy
    interpreter = ["/bin/bash", "-c"]
    command     = <<-EOT
      pid_file='${self.input.pid_file}'
      if [ -f "$pid_file" ]; then
        kill "$(cat "$pid_file")" 2>/dev/null || true
        rm -f "$pid_file"
      fi
    EOT
  }
}
