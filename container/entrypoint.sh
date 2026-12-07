#!/usr/bin/env bash
set -euo pipefail

mkdir -p /home/codex/.codex /home/codex/.confighub-agent

# Copy read-only mounted Codex login into container-local home (ephemeral, chmod 600)
if [[ -f /run/demo-secrets/codex-auth.json ]]; then
  command cp -f /run/demo-secrets/codex-auth.json /home/codex/.codex/auth.json
  chmod 600 /home/codex/.codex/auth.json
fi

# Authenticate container's cub natively as codex-linux-box using its mounted Ed25519 private key
if [[ -f /run/demo-secrets/codex-linux-box.jwk ]]; then
  command cp -f /run/demo-secrets/codex-linux-box.jwk /home/codex/.confighub-agent/key.jwk
  chmod 600 /home/codex/.confighub-agent/key.jwk
  rm -f /home/codex/.confighub-agent/config.yaml
  CUB_CONFIG=/home/codex/.confighub-agent /usr/local/bin/cub-real auth login \
    --new-context \
    --server https://hub.confighub.com \
    --private-key=/home/codex/.confighub-agent/key.jwk >/dev/null
fi

# Minimal Codex config so interactive runs stay clean inside the container
if [[ ! -f /home/codex/.codex/config.toml ]]; then
  cat <<'EOF' > /home/codex/.codex/config.toml
approval_policy = "never"
sandbox_mode = "danger-full-access"
EOF
fi

# Initialize an isolated local git repo inside /workspace so Codex CLI recognizes the folder cleanly
if [[ ! -d /workspace/.git ]]; then
  git -C /workspace init -q -b main
  git -C /workspace config user.name "Codex Machine B"
  git -C /workspace config user.email "codex-box@tacodrop.local"
  git -C /workspace add AGENTS.md app.yaml
  git -C /workspace commit -q -m "Machine B isolated workspace snapshot"
fi

exec "$@"
