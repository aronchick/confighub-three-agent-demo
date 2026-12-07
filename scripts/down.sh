#!/usr/bin/env bash
set -euo pipefail

# Cleanly stops all 3 local UI servers and the Machine B Docker container.

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

stop_pid() {
  local label="$1" pidfile="$2"
  if [[ -f "${pidfile}" ]]; then
    local pid
    pid="$(cat "${pidfile}")"
    if kill -0 "${pid}" 2>/dev/null; then
      kill "${pid}" 2>/dev/null || true
      for _ in $(seq 1 15); do
        kill -0 "${pid}" 2>/dev/null || break
        sleep 0.2
      done
      kill -9 "${pid}" 2>/dev/null || true
      echo "  Stopped ${label} (pid ${pid})"
    fi
    rm -f "${pidfile}"
  fi
}

echo "==> Stopping TacoDrop™ demo services..."
stop_pid "TacoDrop™ STAGING"      "${RUNTIME_DIR}/staging.pid"
stop_pid "TacoDrop™ PRODUCTION"   "${RUNTIME_DIR}/live.pid"
stop_pid "ConfigHub Control Room" "${RUNTIME_DIR}/control.pid"

if docker ps -a --format '{{.Names}}' 2>/dev/null | grep -qx "${CONTAINER_NAME}"; then
  docker rm -f "${CONTAINER_NAME}" >/dev/null
  echo "  Removed container ${CONTAINER_NAME}"
fi

for port in "${STAGING_PORT}" "${CONTROL_PORT}" "${LIVE_PORT}"; do
  if lsof -nP -iTCP:"${port}" -sTCP:LISTEN >/dev/null 2>&1; then
    echo "WARNING: port ${port} is still bound:" >&2
    lsof -nP -iTCP:"${port}" -sTCP:LISTEN >&2
  else
    echo "  Verified port ${port} is free"
  fi
done
