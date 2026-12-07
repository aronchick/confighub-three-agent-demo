#!/usr/bin/env bash
set -euo pipefail

# One-time idempotent bootstrap for the TacoDrop™ 3-location ConfigHub demo:
#   1. Verifies Docker + hosted ConfigHub owner auth (active cub context or CONFIGHUB_OWNER_CONTEXT)
#   2. Creates component `tacodrop`, spaces `base`/`staging`/`live`, unit `app`
#   3. Configures 3 scoped ServiceAccounts (`claude-mac`, `antigravity-mac`, `codex-linux-box`)
#      with Edit+ManageChildren on base, Edit on staging, and View+Use+UseChildren ONLY on live
#   4. Generates Ed25519 keys outside the repo (~/.confighub-tacodrop-demo/) and verifies auth
#   5. Builds the isolated Machine B Linux container image (`tacodrop-codex-box:local`)

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

echo "==> 1) Checking Docker and hosted ConfigHub owner authentication (${OWNER_CONTEXT:-active context})..."
if ! docker info >/dev/null 2>&1; then
  echo "ERROR: Docker daemon is not running. Start Docker Desktop and retry." >&2
  exit 1
fi
if [[ ! -x "${CUB_BIN}" ]]; then
  echo "ERROR: cub CLI not found at ${CUB_BIN}." >&2
  exit 1
fi
owner_cub auth status

echo ""
echo "==> 2) Provisioning component '${COMPONENT}', spaces, and baseline unit '${UNIT_NAME}'..."
owner_cub component create "${COMPONENT}" --allow-exists >/dev/null
owner_cub space create "${BASE_SPACE}" --component "${COMPONENT}" --variant base --allow-exists >/dev/null

if ! owner_cub unit get --space "${BASE_SPACE}" "${UNIT_NAME}" >/dev/null 2>&1; then
  owner_cub unit create --space "${BASE_SPACE}" --toolchain AppConfig/YAML "${UNIT_NAME}" "${DEMO_ROOT}/config/app.yaml" >/dev/null
  echo "    Created ${BASE_SPACE}/${UNIT_NAME} (AppConfig/YAML)."
else
  echo "    Unit ${BASE_SPACE}/${UNIT_NAME} already exists."
fi

if ! owner_cub space get "${STAGING_SPACE}" >/dev/null 2>&1; then
  owner_cub variant create staging "${BASE_SPACE}" --environment Staging --stage Staging >/dev/null
  echo "    Created variant ${STAGING_SPACE}."
else
  echo "    Variant ${STAGING_SPACE} already exists."
fi

if ! owner_cub space get "${LIVE_SPACE}" >/dev/null 2>&1; then
  owner_cub variant create live "${BASE_SPACE}" --environment Prod --stage Prod >/dev/null
  echo "    Created variant ${LIVE_SPACE}."
else
  echo "    Variant ${LIVE_SPACE} already exists."
fi

echo ""
echo "==> 3) Provisioning 3 scoped ServiceAccounts and Ed25519 keys in ${DEMO_STATE}..."
mkdir -p "${DEMO_STATE}/agents"
chmod 700 "${DEMO_STATE}" "${DEMO_STATE}/agents"
ensure_agent_cub_wrapper

for sa in "${AGENTS[@]}"; do
  echo "    -> ServiceAccount: ${sa}"
  owner_cub serviceaccount create "${sa}" --allow-exists >/dev/null

  owner_cub component update --patch "${COMPONENT}" --permission "View:serviceaccount:${sa}" >/dev/null 2>&1 || true
  owner_cub space update --patch "${BASE_SPACE}" \
    --permission "Edit:serviceaccount:${sa}" \
    --permission "ManageChildren:serviceaccount:${sa}" >/dev/null
  owner_cub unit update --patch --space "${BASE_SPACE}" "${UNIT_NAME}" \
    --permission "Edit:serviceaccount:${sa}" >/dev/null

  owner_cub space update --patch "${STAGING_SPACE}" \
    --permission "Edit:serviceaccount:${sa}" >/dev/null
  owner_cub unit update --patch --space "${STAGING_SPACE}" "${UNIT_NAME}" \
    --permission "Edit:serviceaccount:${sa}" >/dev/null

  owner_cub space update --patch "${LIVE_SPACE}" \
    --permission "View:serviceaccount:${sa}" \
    --permission "Use:serviceaccount:${sa}" \
    --permission "UseChildren:serviceaccount:${sa}" >/dev/null
  owner_cub unit update --patch --space "${LIVE_SPACE}" "${UNIT_NAME}" \
    --permission "View:serviceaccount:${sa}" >/dev/null

  SA_DIR="${DEMO_STATE}/agents/${sa}"
  SA_KEY="${SA_DIR}/key.jwk"
  SA_CUB="${SA_DIR}/cub"
  mkdir -p "${SA_CUB}"
  chmod 700 "${SA_DIR}" "${SA_CUB}"

  if [[ ! -f "${SA_KEY}" ]]; then
    owner_cub serviceaccount key add "${sa}" \
      --generate "${SA_KEY}" \
      --description "TacoDrop 3-agent demo (${sa})" >/dev/null
    chmod 600 "${SA_KEY}"
  fi

  if ! CUB_CONFIG="${SA_CUB}" "${CUB_BIN}" auth status >/dev/null 2>&1; then
    rm -f "${SA_CUB}/config.yaml"
    if ! CUB_CONFIG="${SA_CUB}" "${CUB_BIN}" auth login --new-context --server "${HUB_SERVER}" --private-key="${SA_KEY}" >/dev/null 2>&1; then
      rm -f "${SA_KEY}"
      owner_cub serviceaccount key add "${sa}" \
        --generate "${SA_KEY}" \
        --description "TacoDrop 3-agent demo (${sa})" >/dev/null
      chmod 600 "${SA_KEY}"
      CUB_CONFIG="${SA_CUB}" "${CUB_BIN}" auth login --new-context --server "${HUB_SERVER}" --private-key="${SA_KEY}" >/dev/null
    fi
  fi
  SA_USER="$(CUB_CONFIG="${SA_CUB}" "${CUB_BIN}" auth status | awk '/^User/{print $2}')"
  echo "       Authenticated (${SA_USER})"
done

echo ""
echo "==> 4) Resetting spaces to clean baseline..."
"${DEMO_ROOT}/scripts/reset.sh"

echo ""
echo "==> 5) Building isolated Machine B Linux container image (${IMAGE_NAME})..."
docker build \
  -t "${IMAGE_NAME}" \
  -f "${DEMO_ROOT}/container/Dockerfile.codex" \
  "${DEMO_ROOT}"

echo ""
echo "Bootstrap complete! Next:"
echo "  ./scripts/up.sh           # start container + Control Room (:4101) + Staging (:4100) + Production (:4102)"
echo "  ./scripts/launch-tabs.sh  # open 1 isolated Ghostty window with 3 color-coded tabs"
echo "  ./scripts/dry-run.sh      # run deterministic 4-beat end-to-end verification"
