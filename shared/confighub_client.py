"""Shared ConfigHub (`cub`) live client and pure parsers for TacoDrop™ demo.

All state comes directly from hosted ConfigHub (`hub.confighub.com`) via `cub`.
Pure parsing functions are unit-tested offline in `tests/test_parsers.py`.
"""

from __future__ import annotations

import concurrent.futures
import json
import os
import re
import subprocess
from datetime import datetime, timezone
from typing import Any

import yaml

COMPONENT = "tacodrop"
BASE_SPACE = "tacodrop-base"
STAGING_SPACE = "tacodrop-staging"
LIVE_SPACE = "tacodrop-live"
UNIT_NAME = "app"

CANONICAL_KEYS = [
    "promo_banner",
    "subtitle",
    "theme",
    "promo_badge",
    "discount_pct",
    "express_cache",
    "checkout_timeout_sec",
    "delivery_scooters",
]

DEFAULT_CONFIG: dict[str, Any] = {
    "store_name": "TacoDrop",
    "promo_banner": "Fresh Street Tacos, Delivered Hot",
    "subtitle": "Hand-pressed corn tortillas and slow-braised fillings from our Mission kitchen.",
    "theme": "night-shift",
    "promo_badge": "OPEN TONIGHT",
    "discount_pct": 0,
    "express_cache": False,
    "checkout_timeout_sec": 10,
    "delivery_scooters": 1,
}

AGENT_META: dict[str, dict[str, str]] = {
    "claude-mac": {
        "id": "claude-mac",
        "label": "Claude Code",
        "machine": "Machine A · macOS",
        "color": "amber",
        "scope": "Edit: base, staging · View: live",
    },
    "antigravity-mac": {
        "id": "antigravity-mac",
        "label": "Antigravity (agy)",
        "machine": "Machine A · macOS",
        "color": "blue",
        "scope": "Edit: base, staging · View: live",
    },
    "codex-linux-box": {
        "id": "codex-linux-box",
        "label": "Codex CLI",
        "machine": "Machine B · Linux Container",
        "color": "green",
        "scope": "Edit: base, staging · View: live",
    },
}


def clean_change_desc(raw: str | None) -> str:
    """Strip internal ConfigHub replay/function suffixes for clean human display."""
    if not raw:
        return ""
    text = raw.strip()
    text = re.sub(r"\s*\|\s*Functions:.*$", "", text)
    text = re.sub(r"^Replayed revision \d+ of [^:]+:\s*", "", text)
    if text.startswith("MergeExternal; from "):
        return "Baseline imported from config/app.yaml"
    return text.strip()


def parse_app_yaml(raw_yaml: str | None) -> dict[str, Any]:
    """Parse TacoDrop™ YAML text into a normalized config dictionary."""
    merged = dict(DEFAULT_CONFIG)
    if not raw_yaml or not raw_yaml.strip():
        return merged
    loaded = yaml.safe_load(raw_yaml)
    if not isinstance(loaded, dict):
        return merged
    for k, v in loaded.items():
        merged[k] = v
    if isinstance(merged.get("express_cache"), str):
        merged["express_cache"] = merged["express_cache"].strip().lower() in ("true", "1", "yes", "on")
    else:
        merged["express_cache"] = bool(merged.get("express_cache", False))
    try:
        merged["discount_pct"] = max(0, min(90, int(merged.get("discount_pct", 0))))
    except (TypeError, ValueError):
        merged["discount_pct"] = 0
    try:
        merged["checkout_timeout_sec"] = max(1, int(merged.get("checkout_timeout_sec", 10)))
    except (TypeError, ValueError):
        merged["checkout_timeout_sec"] = 10
    try:
        merged["delivery_scooters"] = max(1, min(6, int(merged.get("delivery_scooters", 1))))
    except (TypeError, ValueError):
        merged["delivery_scooters"] = 1
    return merged


def compute_diff_keys(staging: dict[str, Any], live: dict[str, Any]) -> list[str]:
    """Return canonical config keys whose values differ between staging and live."""
    return [k for k in CANONICAL_KEYS if staging.get(k) != live.get(k)]


def build_sa_map(sa_list: Any) -> dict[str, str]:
    """Build {UserID -> ServiceAccount Slug} map from `cub serviceaccount list -o json`."""
    mapping: dict[str, str] = {}
    if not isinstance(sa_list, list):
        return mapping
    for item in sa_list:
        sa = item.get("ServiceAccount") if isinstance(item, dict) else None
        if not isinstance(sa, dict):
            continue
        uid = sa.get("UserID")
        slug = sa.get("Slug")
        if uid and slug:
            mapping[str(uid)] = str(slug)
    return mapping


def resolve_actor(user_id: str | None, user_str: str | None, sa_map: dict[str, str]) -> dict[str, str]:
    """Resolve a ConfigHub UserID / User email into a clean agent or human badge."""
    uid = (user_id or "").strip()
    ustr = (user_str or "").strip()

    slug = sa_map.get(uid)
    if not slug and "@serviceaccount.confighub.dev" in ustr:
        prefix = ustr.split("@", 1)[0]
        slug = sa_map.get(prefix)

    if slug and slug in AGENT_META:
        meta = AGENT_META[slug]
        return {
            "id": slug,
            "label": meta["label"],
            "machine": meta["machine"],
            "color": meta["color"],
            "kind": "agent",
        }
    if slug:
        return {
            "id": slug,
            "label": slug,
            "machine": "ServiceAccount",
            "color": "slate",
            "kind": "agent",
        }
    if ustr:
        short_human = ustr.split("@", 1)[0] if "@" in ustr else ustr
        return {
            "id": "human",
            "label": f"Human ({short_human})",
            "machine": "Owner Terminal",
            "color": "human",
            "kind": "human",
        }
    return {
        "id": "baseline",
        "label": "Baseline",
        "machine": "config/app.yaml",
        "color": "slate",
        "kind": "baseline",
    }


def extract_guards(unit_get_json: Any) -> dict[str, list[dict[str, str]]]:
    """Extract {path -> [{key, value, label}]} from `cub unit get -o json`."""
    out: dict[str, list[dict[str, str]]] = {}
    if not isinstance(unit_get_json, dict):
        return out
    unit = unit_get_json.get("Unit") or unit_get_json
    annos = unit.get("PathAnnotations") or []
    if not isinstance(annos, list):
        return out
    for entry in annos:
        pmap = (entry or {}).get("PathAnnotationMap") or {}
        if not isinstance(pmap, dict):
            continue
        for path, meta in pmap.items():
            guards = (meta or {}).get("Guard") or {}
            if not isinstance(guards, dict):
                continue
            for gk, gv in guards.items():
                out.setdefault(path, []).append({
                    "key": str(gk),
                    "value": str(gv),
                    "label": f"{gk}={gv}",
                })
    return out


def normalize_blame(blame_json: Any, sa_map: dict[str, str]) -> dict[str, dict[str, Any]]:
    """Map each YAML field path to its originating actor, reason, rev, and timestamp."""
    fields: dict[str, dict[str, Any]] = {}
    if not isinstance(blame_json, list):
        return fields
    for entry in blame_json:
        if not isinstance(entry, dict):
            continue
        path = str(entry.get("Path") or "")
        if not path or path == "(resource)":
            continue
        chain = entry.get("Chain") or []
        origin = chain[-1] if isinstance(chain, list) and chain else {}
        actor = resolve_actor(origin.get("UserID"), origin.get("User"), sa_map)
        fields[path] = {
            "path": path,
            "value": entry.get("Value"),
            "ref": entry.get("Ref") or "",
            "flags": entry.get("Flags") or [],
            "actor": actor,
            "reason": clean_change_desc(origin.get("Description")),
            "rev": origin.get("RevisionNum"),
            "space": origin.get("SpaceSlug") or entry.get("SpaceSlug") or "",
            "when": origin.get("When") or "",
            "function": origin.get("Function") or origin.get("SetBy") or "",
        }
    return fields


def normalize_conflicts(conflicts_json: Any) -> list[dict[str, Any]]:
    """Parse `cub unit conflicts -o json` into clean UI guard-block items."""
    out: list[dict[str, Any]] = []
    if not isinstance(conflicts_json, list):
        return out
    for item in conflicts_json:
        if not isinstance(item, dict):
            continue
        guard = item.get("Guard") or {}
        src = item.get("Source") or {}
        out.append({
            "path": item.get("Path") or "",
            "reason": item.get("Reason") or "Guarded",
            "guard_key": guard.get("Key") or "",
            "guard_value": guard.get("Value") or "",
            "guard_label": f"{guard.get('Key', '')}={guard.get('Value', '')}".strip("="),
            "attempted_value": str(src.get("Value") or "").strip(),
            "details": item.get("Details") or "",
        })
    return out


def normalize_changeorders(cos_json: Any, sa_map: dict[str, str]) -> list[dict[str, Any]]:
    """Parse `cub changeorder list -o json` into concise pending approval records."""
    out: list[dict[str, Any]] = []
    if not isinstance(cos_json, list):
        return out
    for item in cos_json:
        co = item.get("ChangeOrder") if isinstance(item, dict) else None
        if not isinstance(co, dict):
            continue
        actor = resolve_actor(co.get("UserID"), None, sa_map)
        out.append({
            "slug": co.get("Slug") or "",
            "description": clean_change_desc(co.get("Description")),
            "state": co.get("State") or "New",
            "actor": actor,
            "created_at": co.get("CreatedAt") or "",
        })
    out.sort(key=lambda x: x.get("created_at") or "", reverse=True)
    return out


def normalize_revisions(revs_json: Any, sa_map: dict[str, str], limit: int = 12) -> list[dict[str, Any]]:
    """Parse `cub revision list -o json` into chronological audit entries."""
    out: list[dict[str, Any]] = []
    if not isinstance(revs_json, list):
        return out
    for item in revs_json:
        rev = item.get("Revision") if isinstance(item, dict) else None
        if not isinstance(rev, dict):
            continue
        user_id = rev.get("UserID") or (item.get("User") or {}).get("UserID")
        user_email = (item.get("User") or {}).get("Username") or rev.get("Username")
        actor = resolve_actor(user_id, user_email, sa_map)
        out.append({
            "rev": rev.get("RevisionNum"),
            "space": rev.get("SpaceSlug") or "",
            "source": rev.get("Source") or "",
            "description": clean_change_desc(rev.get("Description")),
            "actor": actor,
            "created_at": rev.get("CreatedAt") or "",
        })
    out.sort(key=lambda x: (x.get("created_at") or "", x.get("rev") or 0), reverse=True)
    return out[:limit]


def _clean_env() -> dict[str, str]:
    env = dict(os.environ)
    env.pop("CUB_CONFIG", None)
    env.pop("CUB_CONTEXT", None)
    return env


def run_cub_text(cub_bin: str, owner_ctx: str, args: list[str], timeout: float = 6.0) -> tuple[bool, str]:
    try:
        cmd = [cub_bin, "--context", owner_ctx, *args] if owner_ctx else [cub_bin, *args]
        p = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            timeout=timeout,
            env=_clean_env(),
        )
        if p.returncode != 0:
            return False, (p.stderr or p.stdout).strip()
        return True, p.stdout
    except Exception as exc:
        return False, str(exc)


def run_cub_json(cub_bin: str, owner_ctx: str, args: list[str], timeout: float = 6.0) -> tuple[bool, Any]:
    ok, out = run_cub_text(cub_bin, owner_ctx, [*args, "-o", "json"], timeout=timeout)
    if not ok or not out.strip():
        return False, None
    try:
        return True, json.loads(out)
    except json.JSONDecodeError:
        return False, None


def latest_blame_summary(blame_map: dict[str, dict[str, Any]]) -> dict[str, Any]:
    """Pick the most recent field edit from a blame map for storefront provenance footer."""
    entries = [v for v in blame_map.values() if v.get("when")]
    if not entries:
        return {
            "actor": resolve_actor(None, None, {}),
            "reason": "Baseline TacoDrop™ menu config",
            "when": "",
        }
    newest = max(entries, key=lambda x: (x.get("when") or "", x.get("rev") or 0))
    return {
        "actor": newest["actor"],
        "reason": newest.get("reason") or "Updated via ConfigHub",
        "when": newest.get("when") or "",
    }


def fetch_single_env_state(cub_bin: str, owner_ctx: str, env_name: str, port: int) -> dict[str, Any]:
    """Fetch state for ONE dedicated TacoDrop™ storefront instance (`staging` or `live`)."""
    is_live = env_name == "live"
    my_space = LIVE_SPACE if is_live else STAGING_SPACE
    peer_space = STAGING_SPACE if is_live else LIVE_SPACE

    with concurrent.futures.ThreadPoolExecutor(max_workers=5) as pool:
        f_my_data = pool.submit(run_cub_text, cub_bin, owner_ctx, ["unit", "data", "--space", my_space, UNIT_NAME])
        f_peer_data = pool.submit(run_cub_text, cub_bin, owner_ctx, ["unit", "data", "--space", peer_space, UNIT_NAME])
        f_my_get = pool.submit(run_cub_json, cub_bin, owner_ctx, ["unit", "get", "--space", my_space, UNIT_NAME])
        f_my_blame = pool.submit(run_cub_json, cub_bin, owner_ctx, ["unit", "blame", "--space", my_space, UNIT_NAME])
        f_sa = pool.submit(run_cub_json, cub_bin, owner_ctx, ["serviceaccount", "list"])

        ok_md, my_yaml = f_my_data.result()
        ok_pd, peer_yaml = f_peer_data.result()
        ok_mg, my_get = f_my_get.result()
        ok_mb, my_blame_raw = f_my_blame.result()
        _, sa_raw = f_sa.result()

    sa_map = build_sa_map(sa_raw)
    my_cfg = parse_app_yaml(my_yaml if ok_md else None)
    peer_cfg = parse_app_yaml(peer_yaml if ok_pd else None)
    diff_keys = compute_diff_keys(peer_cfg, my_cfg) if is_live else compute_diff_keys(my_cfg, peer_cfg)
    blame_map = normalize_blame(my_blame_raw if ok_mb else [], sa_map)
    latest = latest_blame_summary(blame_map)
    unit_obj = (my_get or {}).get("Unit") if ok_mg and isinstance(my_get, dict) else {}

    return {
        "connected": ok_md,
        "hub": "hub.confighub.com",
        "component": COMPONENT,
        "env": "live" if is_live else "staging",
        "env_label": "PRODUCTION" if is_live else "STAGING",
        "port": port,
        "space": my_space,
        "updated_at": datetime.now(timezone.utc).isoformat(),
        "config": my_cfg,
        "rev": unit_obj.get("HeadRevisionNum") or 1,
        "last_desc": clean_change_desc(unit_obj.get("LastChangeDescription")) or latest["reason"],
        "actor": latest["actor"],
        "reason": latest["reason"],
        "diff_keys": diff_keys,
        "pending_count": len(diff_keys),
        "in_sync": len(diff_keys) == 0,
    }


def fetch_open_urls(cub_bin: str, owner_ctx: str) -> dict[str, str]:
    """Fetch clickable official hub.confighub.com Web UI deep links."""
    urls: dict[str, str] = {}
    for label, sp in (("base", BASE_SPACE), ("staging", STAGING_SPACE), ("live", LIVE_SPACE)):
        ok, out = run_cub_text(cub_bin, owner_ctx, ["unit", "open", "--space", sp, UNIT_NAME, "--print-url"])
        if ok and out.strip().startswith("http"):
            urls[label] = out.strip().splitlines()[0].strip()
    return urls


def fetch_control_room_state(
    cub_bin: str,
    owner_ctx: str,
    live_events: list[dict[str, Any]],
    hub_urls: dict[str, str],
) -> dict[str, Any]:
    """Fetch complete Control Room telemetry directly from hub.confighub.com."""
    with concurrent.futures.ThreadPoolExecutor(max_workers=9) as pool:
        f_stg_data = pool.submit(run_cub_text, cub_bin, owner_ctx, ["unit", "data", "--space", STAGING_SPACE, UNIT_NAME])
        f_live_data = pool.submit(run_cub_text, cub_bin, owner_ctx, ["unit", "data", "--space", LIVE_SPACE, UNIT_NAME])
        f_base_get = pool.submit(run_cub_json, cub_bin, owner_ctx, ["unit", "get", "--space", BASE_SPACE, UNIT_NAME])
        f_stg_blame = pool.submit(run_cub_json, cub_bin, owner_ctx, ["unit", "blame", "--space", STAGING_SPACE, UNIT_NAME])
        f_base_revs = pool.submit(run_cub_json, cub_bin, owner_ctx, ["revision", "list", "--space", BASE_SPACE])
        f_base_conflicts = pool.submit(run_cub_json, cub_bin, owner_ctx, ["unit", "conflicts", "--space", BASE_SPACE, UNIT_NAME])
        f_cos = pool.submit(run_cub_json, cub_bin, owner_ctx, ["changeorder", "list", "--space", BASE_SPACE])
        f_sa = pool.submit(run_cub_json, cub_bin, owner_ctx, ["serviceaccount", "list"])

        ok_sd, stg_yaml = f_stg_data.result()
        ok_ld, live_yaml = f_live_data.result()
        ok_bg, base_get = f_base_get.result()
        ok_sb, stg_blame_raw = f_stg_blame.result()
        ok_br, base_revs_raw = f_base_revs.result()
        ok_bc, base_conflicts_raw = f_base_conflicts.result()
        ok_co, cos_raw = f_cos.result()
        _, sa_raw = f_sa.result()

    connected = ok_sd and ok_ld
    sa_map = build_sa_map(sa_raw)
    stg_cfg = parse_app_yaml(stg_yaml if ok_sd else None)
    live_cfg = parse_app_yaml(live_yaml if ok_ld else None)
    diff_keys = compute_diff_keys(stg_cfg, live_cfg)
    guards = extract_guards(base_get if ok_bg else {})
    blame_map = normalize_blame(stg_blame_raw if ok_sb else [], sa_map)
    conflicts = normalize_conflicts(base_conflicts_raw if ok_bc else [])
    changeorders = normalize_changeorders(cos_raw if ok_co else [], sa_map)
    revisions = normalize_revisions(base_revs_raw if ok_br else [], sa_map, limit=10)

    fields_out: list[dict[str, Any]] = []
    for key in CANONICAL_KEYS:
        b = blame_map.get(key) or {}
        fields_out.append({
            "key": key,
            "staging_value": stg_cfg.get(key),
            "live_value": live_cfg.get(key),
            "diff": key in diff_keys,
            "actor": b.get("actor") or resolve_actor(None, None, sa_map),
            "reason": b.get("reason") or "Baseline config/app.yaml",
            "rev": b.get("rev"),
            "when": b.get("when") or "",
            "guards": guards.get(key) or [],
        })

    agent_cards: list[dict[str, Any]] = []
    for agent_id in ("claude-mac", "antigravity-mac", "codex-linux-box"):
        meta = dict(AGENT_META[agent_id])
        owned_fields = [f for f in fields_out if f["actor"]["id"] == agent_id]
        agent_events = [e for e in live_events if e.get("agent") == agent_id]
        blocks = [e for e in agent_events if e.get("kind") in ("guard_blocked", "rbac_blocked")]
        latest_edit = max(owned_fields, key=lambda f: f.get("when") or "", default=None)
        latest_event = agent_events[0] if agent_events else None

        status = "standby"
        headline = "Connected · ready for edits"
        if latest_edit:
            status = "synced"
            headline = f"Updated {', '.join(f['key'] for f in owned_fields)}"
        if blocks:
            status = "blocked" if not latest_edit else "guarded_and_synced"

        agent_cards.append({
            **meta,
            "status": status,
            "headline": headline,
            "owned_keys": [f["key"] for f in owned_fields],
            "last_reason": latest_edit["reason"] if latest_edit else (latest_event.get("summary") if latest_event else "No edits yet in this run"),
            "last_when": latest_edit["when"] if latest_edit else (latest_event.get("ts") if latest_event else ""),
            "block_count": len(blocks),
            "last_block": blocks[0] if blocks else None,
        })

    active_alert = None
    block_events = [e for e in live_events if e.get("kind") in ("guard_blocked", "rbac_blocked")]
    if block_events:
        active_alert = block_events[0]
    elif conflicts:
        c0 = conflicts[0]
        active_alert = {
            "kind": "guard_blocked",
            "agent": "antigravity-mac",
            "location": "Machine A · macOS",
            "summary": f"Blocked silent edit to {c0['path']} ({c0['guard_label']})",
            "output": c0["details"],
            "ts": datetime.now(timezone.utc).isoformat(),
        }

    return {
        "connected": connected,
        "hub": "hub.confighub.com",
        "component": COMPONENT,
        "updated_at": datetime.now(timezone.utc).isoformat(),
        "hub_urls": hub_urls,
        "diff_keys": diff_keys,
        "pending_prod_count": len(diff_keys),
        "in_sync": len(diff_keys) == 0,
        "agents": agent_cards,
        "fields": fields_out,
        "guards": guards,
        "conflicts": conflicts,
        "changeorders": changeorders,
        "revisions": revisions,
        "events": live_events[:12],
        "active_alert": active_alert,
        "approve_cli": f"cub variant promote {COMPONENT}/live && cub variant approve {COMPONENT}/live --all",
    }
