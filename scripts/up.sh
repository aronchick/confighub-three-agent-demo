#!/usr/bin/env bash
set -euo pipefail

# Starts:
#   1. Isolated Machine B Linux container (`tacodrop-machine-b`)
#   2. Browser Tab 1: ConfigHub Live Control Room (http://127.0.0.1:4101)
#   3. Browser Tab 2: TacoDrop™ STAGING storefront (http://127.0.0.1:4100)
#   4. Browser Tab 3: TacoDrop™ PRODUCTION storefront (http://127.0.0.1:4102)

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

mkdir -p "${RUNTIME_DIR}"
ensure_agent_cub_wrapper

CODEX_KEY="${DEMO_STATE}/agents/codex-linux-box/key.jwk"
if [[ ! -f "${CODEX_KEY}" ]]; then
  echo "ERROR: ${CODEX_KEY} not found. Run ./scripts/bootstrap.sh first." >&2
  exit 1
fi

echo "==> 1) Starting Machine B Linux container (${CONTAINER_NAME})..."
docker rm -f "${CONTAINER_NAME}" >/dev/null 2>&1 || true

DOCKER_ARGS=(
  -d
  --name "${CONTAINER_NAME}"
  --hostname "linux-box-b"
  --add-host="host.docker.internal:host-gateway"
  -v "${CODEX_KEY}:/run/demo-secrets/codex-linux-box.jwk:ro"
)

if [[ -f "${HOME}/.codex/auth.json" ]]; then
  DOCKER_ARGS+=(-v "${HOME}/.codex/auth.json:/run/demo-secrets/codex-auth.json:ro")
fi

docker run "${DOCKER_ARGS[@]}" "${IMAGE_NAME}" >/dev/null

for _ in $(seq 1 25); do
  if docker exec "${CONTAINER_NAME}" /usr/local/bin/cub-real auth status >/dev/null 2>&1; then
    break
  fi
  sleep 0.4
done
docker exec "${CONTAINER_NAME}" /usr/local/bin/cub-real auth status | grep -E '^(Status|User|Server URL)'

start_bg() {
  local pidfile="$1" logfile="$2"; shift 2
  if [[ -f "${pidfile}" ]] && kill -0 "$(cat "${pidfile}")" 2>/dev/null; then
    kill "$(cat "${pidfile}")" 2>/dev/null || true
    sleep 0.3
  fi
  nohup "$@" >"${logfile}" 2>&1 &
  echo $! >| "${pidfile}"
}

# Clean up any prior pids (including legacy app.pid) before launching fresh servers
for old_pf in "${RUNTIME_DIR}/app.pid" "${RUNTIME_DIR}/staging.pid" "${RUNTIME_DIR}/live.pid" "${RUNTIME_DIR}/control.pid"; do
  if [[ -f "${old_pf}" ]] && kill -0 "$(cat "${old_pf}")" 2>/dev/null; then
    kill "$(cat "${old_pf}")" 2>/dev/null || true
    sleep 0.2
  fi
  rm -f "${old_pf}"
done

echo ""
echo "==> 2) Starting TacoDrop™ STAGING (http://127.0.0.1:${STAGING_PORT})..."
start_bg "${RUNTIME_DIR}/staging.pid" "${RUNTIME_DIR}/staging.log" \
  env CUB_BIN="${CUB_BIN}" CONFIGHUB_OWNER_CONTEXT="${OWNER_CONTEXT}" \
  uv run "${DEMO_ROOT}/app/server.py" --env staging --port "${STAGING_PORT}"

echo "==> 3) Starting TacoDrop™ PRODUCTION (http://127.0.0.1:${LIVE_PORT})..."
start_bg "${RUNTIME_DIR}/live.pid" "${RUNTIME_DIR}/live.log" \
  env CUB_BIN="${CUB_BIN}" CONFIGHUB_OWNER_CONTEXT="${OWNER_CONTEXT}" \
  uv run "${DEMO_ROOT}/app/server.py" --env live --port "${LIVE_PORT}"

echo "==> 4) Starting ConfigHub Control Room (http://127.0.0.1:${CONTROL_PORT})..."
start_bg "${RUNTIME_DIR}/control.pid" "${RUNTIME_DIR}/control.log" \
  env CUB_BIN="${CUB_BIN}" CONFIGHUB_OWNER_CONTEXT="${OWNER_CONTEXT}" TACODROP_CONTROL_PORT="${CONTROL_PORT}" \
  uv run "${DEMO_ROOT}/control-room/server.py"

wait_health() {
  local name="$1" url="$2"
  for _ in $(seq 1 40); do
    if curl -fsS --max-time 1 "${url}" >/dev/null 2>&1; then
      echo "    ${name}: READY (${url})"
      return 0
    fi
    sleep 0.3
  done
  echo "ERROR: ${name} did not become ready at ${url}" >&2
  return 1
}

wait_health "ConfigHub Control Room" "http://127.0.0.1:${CONTROL_PORT}/healthz"
wait_health "TacoDrop™ STAGING"      "http://127.0.0.1:${STAGING_PORT}/healthz"
wait_health "TacoDrop™ PRODUCTION"   "http://127.0.0.1:${LIVE_PORT}/healthz"

HUB_STAGING_URL="$(owner_cub unit open --space "${STAGING_SPACE}" "${UNIT_NAME}" --print-url 2>/dev/null || echo "https://hub.confighub.com")"

echo ""
echo "=================================================================="
echo "TacoDrop™ 3-Location Demo is LIVE (3 Separate Browser Tabs)"
echo "=================================================================="
echo "  Browser Tab 1 (Control Room):        http://127.0.0.1:${CONTROL_PORT}"
echo "  Browser Tab 2 (TacoDrop STAGING):    http://127.0.0.1:${STAGING_PORT}"
echo "  Browser Tab 3 (TacoDrop PRODUCTION): http://127.0.0.1:${LIVE_PORT}"
echo "  Official ConfigHub Web UI:           ${HUB_STAGING_URL}"
echo "  Machine B Container:                 ${CONTAINER_NAME} (running)"
echo ""
echo "  Open the isolated 3-tab Ghostty window:"
echo "    ./scripts/launch-tabs.sh"
echo "  Run automated 4-beat rehearsal:"
echo "    ./scripts/dry-run.sh"
echo "  Reset between takes:"
echo "    ./scripts/reset.sh"
echo "=================================================================="
