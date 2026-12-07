#!/usr/bin/env bash
set -euo pipefail

# Fast reset (<10s) back to clean night-shift TacoDrop™ baseline between recording takes.

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

echo "==> Resetting TacoDrop™ spaces (${BASE_SPACE}, ${STAGING_SPACE}, ${LIVE_SPACE}) to baseline..."

for sp in "${BASE_SPACE}" "${STAGING_SPACE}" "${LIVE_SPACE}"; do
  owner_cub unit conflicts --space "${sp}" "${UNIT_NAME}" --dismiss >/dev/null 2>&1 || true
done

for sp in "${BASE_SPACE}" "${STAGING_SPACE}" "${LIVE_SPACE}"; do
  UNIT_JSON="$(owner_cub unit get --space "${sp}" "${UNIT_NAME}" -o json 2>/dev/null || echo '{}')"
  GUARD_LINES="$(UNIT_JSON="${UNIT_JSON}" /usr/bin/python3 - <<'PY'
import json, os
data = json.loads(os.environ.get("UNIT_JSON") or "{}")
annos = (data.get("Unit") or {}).get("PathAnnotations") or []
for item in annos:
    res = item.get("Resource") or {}
    rtype = res.get("ResourceType") or "NoSchema"
    rname = res.get("ResourceName") or "NoName"
    pmap = item.get("PathAnnotationMap") or {}
    for path, meta in pmap.items():
        guards = (meta or {}).get("Guard") or {}
        for k, v in guards.items():
            print(f"{rtype}:{rname}:{path}={k}|{k}={v}")
PY
)"
  if [[ -n "${GUARD_LINES}" ]]; then
    while IFS='|' read -r spec clearance; do
      [[ -z "${spec}" ]] && continue
      owner_cub unit set-guard --space "${sp}" "${UNIT_NAME}" \
        --remove-guard "${spec}" \
        --clearance "${clearance}" \
        --change-desc "Reset: clear demo guard ${clearance}" >/dev/null 2>&1 || true
    done <<< "${GUARD_LINES}"
  fi
done

owner_cub unit update --space "${BASE_SPACE}" "${UNIT_NAME}" "${DEMO_ROOT}/config/app.yaml" \
  --change-desc "Reset: restore baseline TacoDrop™ night-shift menu" >/dev/null

owner_cub variant promote "${COMPONENT}/staging" >/dev/null
owner_cub variant promote "${COMPONENT}/live" >/dev/null
owner_cub variant approve "${COMPONENT}/live" --all \
  --note "Reset: baseline TacoDrop™ night-shift menu approved" >/dev/null 2>&1 || true

CO_JSON="$(owner_cub changeorder list --space "${BASE_SPACE}" -o json 2>/dev/null || echo '[]')"
CO_SLUGS="$(CO_JSON="${CO_JSON}" /usr/bin/python3 - <<'PY'
import json, os
try:
    items = json.loads(os.environ.get("CO_JSON") or "[]")
except Exception:
    items = []
for it in items or []:
    slug = (it.get("ChangeOrder") or {}).get("Slug")
    if slug:
        print(slug)
PY
)"
if [[ -n "${CO_SLUGS}" ]]; then
  while read -r slug; do
    [[ -z "${slug}" ]] && continue
    owner_cub changeorder delete --space "${BASE_SPACE}" "${slug}" >/dev/null 2>&1 || true
  done <<< "${CO_SLUGS}"
fi

curl -sS --max-time 0.5 -X POST "http://127.0.0.1:${CONTROL_PORT}/api/events/clear" >/dev/null 2>&1 || true

echo "    Baseline restored: staging == live == config/app.yaml (regular menu, 0% off, 620 ms, 10s, 1 scooter)."
