#!/usr/bin/env bash
set -euo pipefail

# Launches a visually distinct, color-coded interactive shell for one of the 3 demo tabs:
#   ./scripts/tab-shell.sh claude
#   ./scripts/tab-shell.sh antigravity
#   ./scripts/tab-shell.sh codex

# Ensure standard macOS developer paths exist even when invoked from Ghostty's launchd env
export PATH="/opt/homebrew/bin:/usr/local/bin:${HOME}/.local/bin:${HOME}/.confighub/bin:${PATH}"

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

ROLE="${1:-}"
if [[ -z "${ROLE}" ]]; then
  echo "Usage: $0 <claude|antigravity|codex>" >&2
  exit 1
fi

ensure_agent_cub_wrapper
mkdir -p "${RUNTIME_DIR}"

case "${ROLE}" in
  claude)
    BG_HEX="#24150e"
    FG_HEX="#fdf4eb"
    TITLE="1 · Claude Code (Machine A · macOS)"
    BANNER_BG="48;2;180;83;9"
    PROMPT_COLOR="38;2;251;146;60"
    AGENT_NAME="claude-mac"
    LOCATION="Machine A · macOS"
    TAG="MAC-A · CLAUDE"
    HINT="Run: claude   (or cub unit blame --space tacodrop-staging app)"
    ;;
  antigravity)
    BG_HEX="#0d1729"
    FG_HEX="#eef4ff"
    TITLE="2 · Antigravity (Machine A · macOS)"
    BANNER_BG="48;2;29;78;216"
    PROMPT_COLOR="38;2;96;165;250"
    AGENT_NAME="antigravity-mac"
    LOCATION="Machine A · macOS"
    TAG="MAC-A · ANTIGRAVITY"
    HINT="Run: agy      (or cub unit blame --space tacodrop-staging app)"
    ;;
  codex)
    BG_HEX="#0c2017"
    FG_HEX="#ecfdf5"
    TITLE="3 · Codex (Machine B · Linux Container)"
    BANNER_BG="48;2;21;128;61"
    PROMPT_COLOR="38;2;74;222;128"
    AGENT_NAME="codex-linux-box"
    LOCATION="Machine B · Linux Container"
    TAG="LINUX-BOX-B · CODEX"
    HINT="Run: codex    (inside isolated Linux container · zero shared disk)"
    ;;
  *)
    echo "Unknown role '${ROLE}'. Choose: claude | antigravity | codex" >&2
    exit 1
    ;;
esac

paint_terminal() {
  # Distinct tab background (OSC 11), foreground (OSC 10), and window/tab title (OSC 0)
  printf '\033]11;%s\007\033]10;%s\007\033]0;%s\007' "${BG_HEX}" "${FG_HEX}" "${TITLE}"
}

print_banner() {
  printf '\033[%s;97;1m  %-76s\033[0m\n' "${BANNER_BG}" "${TITLE}  |  sa: ${AGENT_NAME}"
  printf '\033[%sm  ConfigHub: hub.confighub.com  ·  RBAC: Edit base & staging | View-only live\033[0m\n' "${PROMPT_COLOR}"
  printf '\033[2m  %s\033[0m\n\n' "${HINT}"
}

paint_terminal
clear

if [[ "${ROLE}" == "codex" ]]; then
  if ! docker ps --format '{{.Names}}' 2>/dev/null | grep -qx "${CONTAINER_NAME}"; then
    print_banner
    echo "ERROR: Container '${CONTAINER_NAME}' is not running." >&2
    echo "Start it first with:  ./scripts/up.sh" >&2
    echo ""
    read -r -p "Press Enter to close this tab..." || true
    exit 1
  fi
  print_banner
  CONTAINER_INIT="printf '\\033]11;${BG_HEX}\\007\\033]10;${FG_HEX}\\007\\033]0;${TITLE}\\007'; exec bash --norc -i"
  exec docker exec -it \
    -e TERM=xterm-256color \
    -e DEMO_AGENT_NAME="${AGENT_NAME}" \
    -e DEMO_LOCATION="${LOCATION}" \
    -e PS1="\[\033[${PROMPT_COLOR};1m\][${TAG}]\[\033[0m\] \w \$ " \
    "${CONTAINER_NAME}" \
    bash -c "${CONTAINER_INIT}"
fi

RC_FILE="${RUNTIME_DIR}/rc-${ROLE}.bash"
cat <<EOF >| "${RC_FILE}"
export PATH="${DEMO_STATE}/bin:${HOME}/.local/bin:/opt/homebrew/bin:/usr/local/bin:${HOME}/.confighub/bin:\$PATH"
export CUB_CONFIG="${DEMO_STATE}/agents/${AGENT_NAME}/cub"
unset CUB_CONTEXT
export DEMO_AGENT_NAME="${AGENT_NAME}"
export DEMO_LOCATION="${LOCATION}"
export DEMO_EVENT_URL="http://127.0.0.1:${CONTROL_PORT}/api/event"
export PS1="\[\033[${PROMPT_COLOR};1m\][${TAG}]\[\033[0m\] \W \$ "
printf '\033]11;${BG_HEX}\007\033]10;${FG_HEX}\007\033]0;${TITLE}\007'
cd "${DEMO_ROOT}"
EOF

print_banner
exec bash --rcfile "${RC_FILE}" -i
