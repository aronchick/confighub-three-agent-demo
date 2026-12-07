#!/usr/bin/env bash
# Shared constants and helpers for the TacoDrop™ 3-location ConfigHub demo.

DEMO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CUB_BIN="${CUB_BIN:-${HOME}/.confighub/bin/cub}"
if [[ ! -x "${CUB_BIN}" ]]; then
  CUB_BIN="$(command -v cub 2>/dev/null || echo "${HOME}/.confighub/bin/cub")"
fi

OWNER_CONTEXT="${CONFIGHUB_OWNER_CONTEXT:-}"
HUB_SERVER="${CONFIGHUB_SERVER:-https://hub.confighub.com}"
DEMO_STATE="${CONFIGHUB_DEMO_STATE:-${HOME}/.confighub-tacodrop-demo}"
RUNTIME_DIR="${DEMO_ROOT}/.demo-runtime"

COMPONENT="tacodrop"
BASE_SPACE="tacodrop-base"
STAGING_SPACE="tacodrop-staging"
LIVE_SPACE="tacodrop-live"
UNIT_NAME="app"

STAGING_PORT="${TACODROP_STAGING_PORT:-4100}"
CONTROL_PORT="${TACODROP_CONTROL_PORT:-4101}"
LIVE_PORT="${TACODROP_LIVE_PORT:-4102}"
CONTAINER_NAME="tacodrop-machine-b"
IMAGE_NAME="tacodrop-codex-box:local"

AGENTS=("claude-mac" "antigravity-mac" "codex-linux-box")

owner_cub() {
  if [[ -n "${OWNER_CONTEXT}" ]]; then
    env -u CUB_CONFIG -u CUB_CONTEXT "${CUB_BIN}" --context "${OWNER_CONTEXT}" "$@"
  else
    env -u CUB_CONFIG -u CUB_CONTEXT "${CUB_BIN}" "$@"
  fi
}

ensure_agent_cub_wrapper() {
  mkdir -p "${DEMO_STATE}/bin"
  cat <<EOF >| "${DEMO_STATE}/bin/cub"
#!/usr/bin/env bash
set -uo pipefail
REAL_CUB="${CUB_BIN}"
EVENT_URL="\${DEMO_EVENT_URL:-http://127.0.0.1:${CONTROL_PORT}/api/event}"
AGENT="\${DEMO_AGENT_NAME:-unknown}"
LOCATION="\${DEMO_LOCATION:-Machine A · macOS}"
TMP_OUT="\$(mktemp /tmp/cub-demo-wrap-XXXXXX.out)"
trap 'rm -f "\$TMP_OUT"' EXIT

"\$REAL_CUB" "\$@" > >(tee "\$TMP_OUT") 2> >(tee -a "\$TMP_OUT" >&2)
RC=\$?
wait || true

CMD_STR="cub \$*"
OUT_SNIP="\$(head -c 1000 "\$TMP_OUT" 2>/dev/null || true)"
KIND=""
if printf '%s' "\$OUT_SNIP" | grep -qiE 'Withheld [0-9]+ change|Guarded|guard '; then
  KIND="guard_blocked"
elif [ "\$RC" -ne 0 ] && printf '%s' "\$OUT_SNIP" | grep -qiE 'permission denied|HTTP 403|not authorized'; then
  KIND="rbac_blocked"
elif printf '%s' "\$CMD_STR" | grep -qE 'unit blame|unit data'; then
  KIND="inspect"
elif printf '%s' "\$CMD_STR" | grep -qE 'function set|set-guard|variant promote|changeorder create'; then
  KIND="mutate"
fi

if [ -n "\$KIND" ]; then
  AGENT="\$AGENT" LOCATION="\$LOCATION" KIND="\$KIND" CMD_STR="\$CMD_STR" OUT_SNIP="\$OUT_SNIP" RC="\$RC" EVENT_URL="\$EVENT_URL" \
    /usr/bin/python3 - <<'PY' >/dev/null 2>&1 &
import json, os, urllib.request
payload = json.dumps({
    "agent": os.environ["AGENT"],
    "location": os.environ["LOCATION"],
    "kind": os.environ["KIND"],
    "command": os.environ["CMD_STR"],
    "output": os.environ["OUT_SNIP"],
    "exit_code": int(os.environ["RC"]),
}).encode("utf-8")
req = urllib.request.Request(
    os.environ["EVENT_URL"],
    data=payload,
    headers={"Content-Type": "application/json"},
    method="POST",
)
try:
    urllib.request.urlopen(req, timeout=0.4).read()
except Exception:
    pass
PY
fi
exit "\$RC"
EOF
  chmod 0755 "${DEMO_STATE}/bin/cub"
}
