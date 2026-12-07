#!/usr/bin/env bash
set -euo pipefail

# Opens 3 color-coded CLI tabs (Claude on Mac, Antigravity on Mac, Codex in Linux Container).
#
# Usage:
#   ./scripts/launch-tabs.sh                     # opens ONE isolated Ghostty window with all 3 tabs (default on macOS)
#   ./scripts/launch-tabs.sh --ghostty           # explicitly launch in a dedicated Ghostty window
#   ./scripts/launch-tabs.sh --rex               # open in Rex ($REX_BLOCK or dedicated 'tacodrop-demo' session)
#   ./scripts/launch-tabs.sh -s CONFIGHUB        # open all 3 tabs inside a specific existing Rex session
#   ./scripts/launch-tabs.sh --new-session [NAME]# create a dedicated Rex session (default: tacodrop-demo)
#   ./scripts/launch-tabs.sh --print             # print standalone commands for any terminal emulator
#   ./scripts/launch-tabs.sh --resolve-only      # show resolved launcher/target without opening windows

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

MODE="auto"
PRINT_ONLY=false
RESOLVE_ONLY=false
TARGET_SESSION=""
FORCE_NEW_SESSION=false
NEW_SESSION_NAME="tacodrop-demo"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --ghostty)
      MODE="ghostty"
      shift
      ;;
    --rex)
      MODE="rex"
      shift
      ;;
    --print)
      PRINT_ONLY=true
      shift
      ;;
    --resolve-only)
      RESOLVE_ONLY=true
      shift
      ;;
    -s|--session)
      MODE="rex"
      TARGET_SESSION="${2:-}"
      if [[ -z "${TARGET_SESSION}" ]]; then
        echo "ERROR: $1 requires a session name or ID (e.g. -s CONFIGHUB)." >&2
        exit 1
      fi
      shift 2
      ;;
    --new-session)
      MODE="rex"
      FORCE_NEW_SESSION=true
      if [[ $# -gt 1 && "${2}" != -* ]]; then
        NEW_SESSION_NAME="$2"
        shift 2
      else
        shift
      fi
      ;;
    -h|--help)
      sed -n '4,13p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "Unknown option: $1 (try --help)" >&2
      exit 1
      ;;
  esac
done

print_manual_commands() {
  cat <<EOF
Open 3 terminal tabs and run one command in each:

  Tab 1 (Warm Amber — Claude Code · Machine A):
    ${DEMO_ROOT}/scripts/tab-shell.sh claude

  Tab 2 (Midnight Navy — Antigravity · Machine A):
    ${DEMO_ROOT}/scripts/tab-shell.sh antigravity

  Tab 3 (Forest Green — Codex · Machine B Linux Container):
    ${DEMO_ROOT}/scripts/tab-shell.sh codex

Browser tabs:
  Tab 1 (ConfigHub Control Room): http://127.0.0.1:${CONTROL_PORT}
  Tab 2 (TacoDrop™ STAGING):      http://127.0.0.1:${STAGING_PORT}
  Tab 3 (TacoDrop™ PRODUCTION):   http://127.0.0.1:${LIVE_PORT}
EOF
}

if [[ "${PRINT_ONLY}" == "true" ]]; then
  print_manual_commands
  exit 0
fi

# Auto-select Ghostty on macOS when installed (cleanest isolated 1-window recording setup)
if [[ "${MODE}" == "auto" ]]; then
  if [[ -d "/Applications/Ghostty.app" ]]; then
    MODE="ghostty"
  elif command -v rex >/dev/null 2>&1 && rex ls --json >/dev/null 2>&1; then
    MODE="rex"
  else
    print_manual_commands
    exit 0
  fi
fi

# ---------------------------------------------------------------------------
# Mode 1: Dedicated isolated Ghostty window (3 color-coded tabs via Ghostty.sdef)
# ---------------------------------------------------------------------------
if [[ "${MODE}" == "ghostty" ]]; then
  if [[ ! -d "/Applications/Ghostty.app" ]]; then
    echo "ERROR: /Applications/Ghostty.app not found. Use --rex or --print." >&2
    exit 1
  fi

  if [[ "${RESOLVE_ONLY}" == "true" ]]; then
    echo "mode=ghostty action=new_window tabs=3"
    exit 0
  fi

  if ! docker ps --format '{{.Names}}' 2>/dev/null | grep -qx "${CONTAINER_NAME}"; then
    echo "WARNING: Container '${CONTAINER_NAME}' is not running yet." >&2
    echo "         Run ./scripts/up.sh first so Tab 3 (Codex Linux Box) connects immediately." >&2
  fi

  echo "==> Opening one isolated Ghostty window with 3 color-coded tabs..."
  osascript - "${DEMO_ROOT}" "${DEMO_ROOT}/scripts/tab-shell.sh" <<'APPLESCRIPT'
on run argv
  set demoRoot to item 1 of argv
  set tabShell to item 2 of argv

  tell application "Ghostty"
    activate

    set cfg1 to new surface configuration
    set initial working directory of cfg1 to demoRoot
    set command of cfg1 to quoted form of tabShell & " claude"
    set win to new window with configuration cfg1
    set name override of (selected tab of win) to "1 · Claude (Mac)"

    set cfg2 to new surface configuration
    set initial working directory of cfg2 to demoRoot
    set command of cfg2 to quoted form of tabShell & " antigravity"
    set tab2 to new tab in win with configuration cfg2
    set name override of tab2 to "2 · Antigravity (Mac)"

    set cfg3 to new surface configuration
    set initial working directory of cfg3 to demoRoot
    set command of cfg3 to quoted form of tabShell & " codex"
    set tab3 to new tab in win with configuration cfg3
    set name override of tab3 to "3 · Codex (Linux Box)"

    select tab (tab 1 of win)
    activate window win
  end tell
end run
APPLESCRIPT

  echo "    Opened isolated 3-tab Ghostty window!"
  echo "    Browser Tab 1 (Control Room):        http://127.0.0.1:${CONTROL_PORT}"
  echo "    Browser Tab 2 (TacoDrop STAGING):    http://127.0.0.1:${STAGING_PORT}"
  echo "    Browser Tab 3 (TacoDrop PRODUCTION): http://127.0.0.1:${LIVE_PORT}"
  exit 0
fi

# ---------------------------------------------------------------------------
# Mode 2: Rex session launcher
# ---------------------------------------------------------------------------
if ! command -v rex >/dev/null 2>&1 || ! rex ls --json >/dev/null 2>&1; then
  print_manual_commands
  exit 0
fi

ACTION="use"
RESOLVED_TARGET=""
RESOLVED_LABEL=""

if [[ "${FORCE_NEW_SESSION}" == "true" ]]; then
  ACTION="create"
  RESOLVED_LABEL="${NEW_SESSION_NAME}"
elif [[ -n "${TARGET_SESSION}" ]]; then
  ACTION="use"
  RESOLVED_TARGET="${TARGET_SESSION}"
  RESOLVED_LABEL="${TARGET_SESSION}"
elif [[ -n "${REX_BLOCK:-}" ]]; then
  ACTION="use"
  RESOLVED_TARGET="${REX_BLOCK}"
  RESOLVED_LABEL="current session (${REX_BLOCK})"
else
  SESSIONS_JSON="$(rex ls --json)"
  PICKED="$(SESSIONS_JSON="${SESSIONS_JSON}" DEMO_LABEL="${NEW_SESSION_NAME}" /usr/bin/python3 - <<'PY'
import json, os
data = json.loads(os.environ.get("SESSIONS_JSON") or "{}")
sessions = data.get("sessions") or []
demo_label = os.environ["DEMO_LABEL"]
if len(sessions) == 1:
    s = sessions[0]
    print(f"use|{s['session_id']}|{s.get('label') or s['session_id']}")
else:
    for s in sessions:
        if s.get("label") == demo_label:
            print(f"use|{s['session_id']}|{demo_label}")
            break
    else:
        print(f"create||{demo_label}")
PY
)"
  IFS='|' read -r ACTION RESOLVED_TARGET RESOLVED_LABEL <<< "${PICKED}"
fi

if [[ "${RESOLVE_ONLY}" == "true" ]]; then
  echo "mode=rex action=${ACTION} target=${RESOLVED_TARGET:-<new>} label=${RESOLVED_LABEL}"
  exit 0
fi

if [[ "${ACTION}" == "create" ]]; then
  echo "==> Creating dedicated Rex session '${RESOLVED_LABEL}' with 3 color-coded tabs..."
  CREATED_JSON="$(rex new "${RESOLVED_LABEL}" \
    --cwd "${DEMO_ROOT}" \
    --window "1 · Claude (Mac)" \
    --shell=none \
    --json \
    -- "${DEMO_ROOT}/scripts/tab-shell.sh" claude)"
  SID="$(CREATED_JSON="${CREATED_JSON}" /usr/bin/python3 - <<'PY'
import json, os
d = json.loads(os.environ.get("CREATED_JSON") or "{}")
print(d.get("session_id") or (d.get("session") or {}).get("session_id") or "")
PY
)"
  if [[ -z "${SID}" ]]; then
    SID="${RESOLVED_LABEL}"
  fi
  rex window new -s "${SID}" -c "${DEMO_ROOT}" --shell=none "2 · Antigravity (Mac)" -- "${DEMO_ROOT}/scripts/tab-shell.sh" antigravity >/dev/null
  rex window new -s "${SID}" -c "${DEMO_ROOT}" --shell=none "3 · Codex (Linux Box)" -- "${DEMO_ROOT}/scripts/tab-shell.sh" codex >/dev/null

  APP_CLIENT="$(rex client ls --json 2>/dev/null | /usr/bin/python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
except Exception:
    d = {}
for c in d.get("clients") or []:
    if (c.get("info") or {}).get("kind") == "app" and c.get("client_id"):
        print(c["client_id"])
        break
' 2>/dev/null || true)"
  if [[ -n "${APP_CLIENT}" && "${SID}" == session:* ]]; then
    rex -C "${APP_CLIENT}" do session.select "session_id=${SID}" >/dev/null 2>&1 || true
  fi
  echo "    Opened 3 tabs in new Rex session '${RESOLVED_LABEL}' (tip: pass -s CONFIGHUB to open in an existing session)."
else
  echo "==> Opening 3 color-coded tabs in Rex session '${RESOLVED_LABEL}'..."
  rex window new -s "${RESOLVED_TARGET}" -c "${DEMO_ROOT}" --shell=none "1 · Claude (Mac)" -- "${DEMO_ROOT}/scripts/tab-shell.sh" claude >/dev/null
  rex window new -s "${RESOLVED_TARGET}" -c "${DEMO_ROOT}" --shell=none "2 · Antigravity (Mac)" -- "${DEMO_ROOT}/scripts/tab-shell.sh" antigravity >/dev/null
  rex window new -s "${RESOLVED_TARGET}" -c "${DEMO_ROOT}" --shell=none "3 · Codex (Linux Box)" -- "${DEMO_ROOT}/scripts/tab-shell.sh" codex >/dev/null
  echo "    Opened all 3 tabs in Rex session '${RESOLVED_LABEL}'!"
fi

echo "    Browser Tab 1 (Control Room):        http://127.0.0.1:${CONTROL_PORT}"
echo "    Browser Tab 2 (TacoDrop STAGING):    http://127.0.0.1:${STAGING_PORT}"
echo "    Browser Tab 3 (TacoDrop PRODUCTION): http://127.0.0.1:${LIVE_PORT}"
