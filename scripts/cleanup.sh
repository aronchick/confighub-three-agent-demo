#!/usr/bin/env bash
set -euo pipefail

# Complete cleanup for the TacoDrop™ 3-location ConfigHub demo.
#
# Usage:
#   ./scripts/cleanup.sh --local        # stop services + delete Docker image, runtime logs & local keys
#   ./scripts/cleanup.sh --all          # --local + delete tacodrop component/spaces & 3 ServiceAccounts on hub.confighub.com
#   ./scripts/cleanup.sh --all --yes    # non-interactive full teardown

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

MODE=""
ASSUME_YES=false

usage() {
  cat <<EOF
Usage:
  ./scripts/cleanup.sh --local        Stop services and delete local image, logs, and keys (~/.confighub-tacodrop-demo)
  ./scripts/cleanup.sh --all          Also delete tacodrop component, spaces, and 3 demo ServiceAccounts on hub.confighub.com
  ./scripts/cleanup.sh --all --yes    Run --all without interactive confirmation
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --local) MODE="local"; shift ;;
    --all)   MODE="all"; shift ;;
    -y|--yes) ASSUME_YES=true; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown arg: $1" >&2; usage >&2; exit 1 ;;
  esac
done

if [[ -z "${MODE}" ]]; then
  usage >&2
  exit 1
fi

if [[ "${MODE}" == "all" && "${ASSUME_YES}" != "true" ]]; then
  echo "This will permanently delete:"
  echo "  - Local runtime logs (${RUNTIME_DIR}), generated keys (${DEMO_STATE}), and Docker image (${IMAGE_NAME})"
  echo "  - Hosted ConfigHub component '${COMPONENT}' and spaces (${BASE_SPACE}, ${STAGING_SPACE}, ${LIVE_SPACE})"
  echo "  - Hosted ConfigHub ServiceAccounts: ${AGENTS[*]}"
  read -r -p "Continue? [y/N] " reply
  case "${reply}" in
    y|Y|yes|YES) ;;
    *) echo "Aborted."; exit 0 ;;
  esac
fi

echo "==> 1) Stopping running services and Machine B container..."
"${DEMO_ROOT}/scripts/down.sh"

echo "==> 2) Removing local runtime logs and generated ServiceAccount keys..."
rm -rf "${RUNTIME_DIR}" "${DEMO_STATE}"
echo "  Removed ${RUNTIME_DIR} and ${DEMO_STATE}"

if docker image inspect "${IMAGE_NAME}" >/dev/null 2>&1; then
  docker rmi -f "${IMAGE_NAME}" >/dev/null
  echo "  Removed Docker image ${IMAGE_NAME}"
else
  echo "  Docker image ${IMAGE_NAME} already absent"
fi

if [[ "${MODE}" == "all" ]]; then
  echo "==> 3) Removing hosted ConfigHub resources (${COMPONENT}, spaces, and 3 ServiceAccounts)..."
  if owner_cub component get "${COMPONENT}" >/dev/null 2>&1; then
    owner_cub component delete --recursive "${COMPONENT}" >/dev/null 2>&1 || true
    echo "  Deleted component ${COMPONENT} (and its variant spaces)"
  fi

  for sp in "${LIVE_SPACE}" "${STAGING_SPACE}" "${BASE_SPACE}"; do
    if owner_cub space get "${sp}" >/dev/null 2>&1; then
      owner_cub space delete --recursive --detach "${sp}" >/dev/null 2>&1 || true
      echo "  Deleted remaining space ${sp}"
    fi
  done

  for sa in "${AGENTS[@]}"; do
    if owner_cub serviceaccount get "${sa}" >/dev/null 2>&1; then
      owner_cub serviceaccount delete "${sa}" >/dev/null 2>&1 || true
      echo "  Deleted ServiceAccount ${sa}"
    fi
  done
fi

echo ""
echo "Cleanup (${MODE}) complete."
