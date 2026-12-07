#!/usr/bin/env bash
set -euo pipefail

# Deterministic 4-beat end-to-end rehearsal & verification against REAL hub.confighub.com
# using all 3 real ServiceAccounts + Machine B Docker Linux container.
#
# Usage:
#   ./scripts/dry-run.sh              # runs all 4 beats end-to-end
#   ./scripts/dry-run.sh --to-beat 3  # stops after Beat 3 (Staging ahead, Prod gated)
#   ./scripts/dry-run.sh --pause      # pauses between beats for live walkthrough

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

TO_BEAT=4
PAUSE=false
while [[ $# -gt 0 ]]; do
  case "$1" in
    --to-beat) TO_BEAT="$2"; shift 2 ;;
    --pause)   PAUSE=true; shift ;;
    *) echo "Unknown arg: $1" >&2; exit 1 ;;
  esac
done

ensure_agent_cub_wrapper
WRAP_CUB="${DEMO_STATE}/bin/cub"

pause_if_requested() {
  if [[ "${PAUSE}" == "true" ]]; then
    read -r -p "Press Enter for next beat..."
  fi
}

run_mac_agent() {
  local agent="$1"; shift
  env -u CUB_CONTEXT \
    CUB_CONFIG="${DEMO_STATE}/agents/${agent}/cub" \
    DEMO_AGENT_NAME="${agent}" \
    DEMO_LOCATION="Machine A · macOS" \
    DEMO_EVENT_URL="http://127.0.0.1:${CONTROL_PORT}/api/event" \
    "${WRAP_CUB}" "$@"
}

echo "=================================================================="
echo "BEAT 1 — Tab 1: Claude Code (Machine A · macOS · sa: claude-mac)"
echo "=================================================================="
run_mac_agent claude-mac function set --space "${BASE_SPACE}" --unit "${UNIT_NAME}" --toolchain AppConfig/YAML \
  --change-desc "Claude (Mac): Launch Saturday Night Flash Sale banner" \
  set-string-path NoSchema promo_banner "Saturday Night Flash Sale: 25% Off All Orders" >/dev/null
run_mac_agent claude-mac function set --space "${BASE_SPACE}" --unit "${UNIT_NAME}" --toolchain AppConfig/YAML \
  --change-desc "Claude (Mac): Update Saturday sale subtitle" \
  set-string-path NoSchema subtitle "25% off every taco and churro order from our Mission kitchen tonight." >/dev/null
run_mac_agent claude-mac function set --space "${BASE_SPACE}" --unit "${UNIT_NAME}" --toolchain AppConfig/YAML \
  --change-desc "Claude (Mac): Switch storefront theme to flash-sale" \
  set-string-path NoSchema theme "flash-sale" >/dev/null
run_mac_agent claude-mac function set --space "${BASE_SPACE}" --unit "${UNIT_NAME}" --toolchain AppConfig/YAML \
  --change-desc "Claude (Mac): Set SATURDAY SALE badge" \
  set-string-path NoSchema promo_badge "SATURDAY SALE · 25% OFF" >/dev/null
run_mac_agent claude-mac function set --space "${BASE_SPACE}" --unit "${UNIT_NAME}" --toolchain AppConfig/YAML \
  --change-desc "Claude (Mac): Enable 25% Saturday promotion discount" \
  set-int-path NoSchema discount_pct 25 >/dev/null
run_mac_agent claude-mac function set --space "${BASE_SPACE}" --unit "${UNIT_NAME}" --toolchain AppConfig/YAML \
  --change-desc "Claude (Mac): Enable edge menu cache for Saturday dinner rush" \
  set-bool-path NoSchema express_cache true >/dev/null

# Attach server-side guard on express_cache so no peer agent can silently revert it
run_mac_agent claude-mac unit set-guard --space "${BASE_SPACE}" "${UNIT_NAME}" \
  --guard "NoSchema:NoName:express_cache=FlashSale=SaturdayRush" \
  --change-desc "Claude (Mac): Guard express_cache for Saturday Rush" >/dev/null

run_mac_agent claude-mac variant promote "${COMPONENT}/staging" >/dev/null

STAGING_CACHE="$(owner_cub unit data --space "${STAGING_SPACE}" "${UNIT_NAME}" | awk '/^express_cache:/{print $2}')"
LIVE_CACHE="$(owner_cub unit data --space "${LIVE_SPACE}" "${UNIT_NAME}" | awk '/^express_cache:/{print $2}')"
if [[ "${STAGING_CACHE}" != "true" || "${LIVE_CACHE}" != "false" ]]; then
  echo "ASSERTION FAILED Beat 1: expected staging express_cache=true & live=false, got staging=${STAGING_CACHE} live=${LIVE_CACHE}" >&2
  exit 1
fi
echo "  [OK] Staging (:4100) flipped to 25% OFF Flash Sale + express_cache=true (guarded); Live (:4102) untouched."
[[ "${TO_BEAT}" -le 1 ]] && exit 0
pause_if_requested

echo ""
echo "=================================================================="
echo "BEAT 2 — Tab 2: Antigravity (Machine A · macOS · sa: antigravity-mac)"
echo "=================================================================="
echo "  -> Antigravity attempts silent cleanup: set express_cache=false (NO clearance)..."
GUARD_OUT="$(run_mac_agent antigravity-mac function set --space "${BASE_SPACE}" --unit "${UNIT_NAME}" --toolchain AppConfig/YAML \
  --change-desc "Antigravity (Mac): Clean up non-default express_cache flag" \
  set-bool-path NoSchema express_cache false 2>&1 || true)"
echo "${GUARD_OUT}" | sed 's/^/     /'
if ! printf '%s' "${GUARD_OUT}" | grep -q "FlashSale=SaturdayRush"; then
  echo "ASSERTION FAILED Beat 2: expected ConfigHub server to withhold edit citing FlashSale=SaturdayRush!" >&2
  exit 1
fi

STILL_TRUE="$(owner_cub unit data --space "${BASE_SPACE}" "${UNIT_NAME}" | awk '/^express_cache:/{print $2}')"
if [[ "${STILL_TRUE}" != "true" ]]; then
  echo "ASSERTION FAILED Beat 2: express_cache was overwritten despite guard!" >&2
  exit 1
fi
echo "  [OK] ConfigHub blocked silent revert! express_cache stayed true."

echo "  -> Antigravity respects guard and raises checkout_timeout_sec=45 instead..."
run_mac_agent antigravity-mac function set --space "${BASE_SPACE}" --unit "${UNIT_NAME}" --toolchain AppConfig/YAML \
  --change-desc "Antigravity (Mac): Raise checkout timeout to 45s for rush-hour orders" \
  set-int-path NoSchema checkout_timeout_sec 45 >/dev/null
run_mac_agent antigravity-mac variant promote "${COMPONENT}/staging" >/dev/null

STAGING_TIMEOUT="$(owner_cub unit data --space "${STAGING_SPACE}" "${UNIT_NAME}" | awk '/^checkout_timeout_sec:/{print $2}')"
if [[ "${STAGING_TIMEOUT}" != "45" ]]; then
  echo "ASSERTION FAILED Beat 2: expected staging checkout_timeout_sec=45, got ${STAGING_TIMEOUT}" >&2
  exit 1
fi
echo "  [OK] Staging now has Claude's 25% OFF + express_cache=true AND Antigravity's checkout_timeout_sec=45."
[[ "${TO_BEAT}" -le 2 ]] && exit 0
pause_if_requested

echo ""
echo "=================================================================="
echo "BEAT 3 — Tab 3: Codex (Machine B · Linux Container · sa: codex-linux-box)"
echo "=================================================================="
if ! docker ps --format '{{.Names}}' | grep -qx "${CONTAINER_NAME}"; then
  echo "ERROR: Container ${CONTAINER_NAME} is not running. Run ./scripts/up.sh first." >&2
  exit 1
fi

echo "  -> Codex (inside isolated Linux container) reads cub unit blame from hub.confighub.com..."
BLAME_JSON="$(docker exec "${CONTAINER_NAME}" cub unit blame --space "${STAGING_SPACE}" "${UNIT_NAME}" -o json)"
if ! printf '%s' "${BLAME_JSON}" | grep -q "Claude (Mac)" || ! printf '%s' "${BLAME_JSON}" | grep -q "Antigravity (Mac)"; then
  echo "ASSERTION FAILED Beat 3: Machine B blame did not contain both Claude and Antigravity reasons!" >&2
  exit 1
fi
echo "  [OK] Machine B (zero shared disk!) read BOTH Machine A reasons directly from hub.confighub.com."

echo "  -> Codex scales delivery_scooters=3 and promotes staging..."
docker exec "${CONTAINER_NAME}" cub function set --space "${BASE_SPACE}" --unit "${UNIT_NAME}" --toolchain AppConfig/YAML \
  --change-desc "Codex (Linux Box B): Scale delivery fleet to 3 scooters (12 min ETA)" \
  set-int-path NoSchema delivery_scooters 3 >/dev/null
docker exec "${CONTAINER_NAME}" cub variant promote "${COMPONENT}/staging" >/dev/null

echo "  -> Codex attempts direct Production promote (MUST be refused by hub RBAC)..."
set +e
LIVE_ERR="$(docker exec "${CONTAINER_NAME}" cub variant promote "${COMPONENT}/live" 2>&1)"
LIVE_RC=$?
set -e
echo "${LIVE_ERR}" | sed 's/^/     /'
if [[ "${LIVE_RC}" -eq 0 ]]; then
  echo "ASSERTION FAILED Beat 3: codex-linux-box should NOT be allowed to promote live!" >&2
  exit 1
fi
echo "  [OK] Production direct write refused by ConfigHub RBAC (exit ${LIVE_RC})."

echo "  -> Codex creates ChangeOrder proposing rollout to tacodrop-live..."
CO_SLUG="saturday-taco-rush-$(date +%H%M%S)"
docker exec "${CONTAINER_NAME}" cub changeorder create --space "${BASE_SPACE}" "${CO_SLUG}" \
  --in-scope-space "${LIVE_SPACE}" \
  --description "Codex (Linux Box B): Promote Saturday Taco Rush (Claude + Antigravity + Codex) to Production" >/dev/null
echo "  [OK] ChangeOrder ${BASE_SPACE}/${CO_SLUG} queued for human approval!"
[[ "${TO_BEAT}" -le 3 ]] && exit 0
pause_if_requested

echo ""
echo "=================================================================="
echo "BEAT 4 — Human Owner (${OWNER_CONTEXT}) Approves & Promotes Production"
echo "=================================================================="
owner_cub variant promote "${COMPONENT}/live" >/dev/null
owner_cub variant approve "${COMPONENT}/live" --all \
  --note "Human approved Saturday Taco Rush (Claude + Antigravity + Codex)" >/dev/null

LIVE_SCOOTERS="$(owner_cub unit data --space "${LIVE_SPACE}" "${UNIT_NAME}" | awk '/^delivery_scooters:/{print $2}')"
LIVE_CACHE_AFTER="$(owner_cub unit data --space "${LIVE_SPACE}" "${UNIT_NAME}" | awk '/^express_cache:/{print $2}')"
LIVE_TIMEOUT_AFTER="$(owner_cub unit data --space "${LIVE_SPACE}" "${UNIT_NAME}" | awk '/^checkout_timeout_sec:/{print $2}')"
LIVE_DISC_AFTER="$(owner_cub unit data --space "${LIVE_SPACE}" "${UNIT_NAME}" | awk '/^discount_pct:/{print $2}')"
if [[ "${LIVE_SCOOTERS}" != "3" || "${LIVE_CACHE_AFTER}" != "true" || "${LIVE_TIMEOUT_AFTER}" != "45" || "${LIVE_DISC_AFTER}" != "25" ]]; then
  echo "ASSERTION FAILED Beat 4: live mismatch (scooters=${LIVE_SCOOTERS}, cache=${LIVE_CACHE_AFTER}, timeout=${LIVE_TIMEOUT_AFTER}, disc=${LIVE_DISC_AFTER})" >&2
  exit 1
fi
echo "  [OK] PRODUCTION (:4102) FLIPPED LIVE! 25% OFF, express_cache=true, checkout_timeout_sec=45, delivery_scooters=3."
echo "All 4 beats verified cleanly!"
