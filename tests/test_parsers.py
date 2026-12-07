"""Offline unit tests for TacoDrop™ ConfigHub parsers and state normalizers."""

from __future__ import annotations

import sys
from pathlib import Path

DEMO_ROOT = Path(__file__).resolve().parent.parent
if str(DEMO_ROOT) not in sys.path:
    sys.path.insert(0, str(DEMO_ROOT))

from shared.confighub_client import (  # noqa: E402
    build_sa_map,
    clean_change_desc,
    compute_diff_keys,
    extract_guards,
    latest_blame_summary,
    normalize_blame,
    normalize_changeorders,
    normalize_conflicts,
    normalize_revisions,
    parse_app_yaml,
    resolve_actor,
)


def test_parse_app_yaml_defaults_and_types() -> None:
    raw = """
store_name: "TacoDrop™"
promo_banner: "SATURDAY TACO RUSH"
theme: "flash-sale"
discount_pct: "50"
express_cache: true
checkout_timeout_sec: "45"
delivery_scooters: "3"
"""
    cfg = parse_app_yaml(raw)
    assert cfg["promo_banner"] == "SATURDAY TACO RUSH"
    assert cfg["theme"] == "flash-sale"
    assert cfg["discount_pct"] == 50
    assert cfg["express_cache"] is True
    assert cfg["checkout_timeout_sec"] == 45
    assert cfg["delivery_scooters"] == 3
    assert cfg["promo_badge"] == "OPEN TONIGHT"


def test_compute_diff_keys() -> None:
    base = parse_app_yaml("")
    changed = dict(base, theme="flash-sale", discount_pct=50, express_cache=True, delivery_scooters=3)
    assert compute_diff_keys(changed, base) == ["theme", "discount_pct", "express_cache", "delivery_scooters"]
    assert compute_diff_keys(base, base) == []


def test_clean_change_desc() -> None:
    assert (
        clean_change_desc("Replayed revision 9 of tacodrop-base/app: Claude: Enable cache| Functions: set-bool-path")
        == "Claude: Enable cache"
    )
    assert clean_change_desc("MergeExternal; from /tmp/config/app.yaml") == "Baseline imported from config/app.yaml"


def test_sa_map_and_resolve_actor() -> None:
    sa_list = [
        {"ServiceAccount": {"Slug": "claude-mac", "UserID": "uid-claude"}},
        {"ServiceAccount": {"Slug": "antigravity-mac", "UserID": "uid-agy"}},
        {"ServiceAccount": {"Slug": "codex-linux-box", "UserID": "uid-codex"}},
    ]
    sa_map = build_sa_map(sa_list)
    assert sa_map["uid-codex"] == "codex-linux-box"

    a1 = resolve_actor("uid-claude", "uid-claude@serviceaccount.confighub.dev", sa_map)
    assert a1["id"] == "claude-mac"
    assert a1["color"] == "amber"

    a2 = resolve_actor("", "uid-codex@serviceaccount.confighub.dev", sa_map)
    assert a2["id"] == "codex-linux-box"
    assert a2["color"] == "green"

    human = resolve_actor("uid-human", "owner@example.com", sa_map)
    assert human["id"] == "human"
    assert human["color"] == "human"


def test_extract_guards_from_unit_get_json() -> None:
    unit_get = {
        "Unit": {
            "PathAnnotations": [
                {
                    "Resource": {"ResourceType": "NoSchema", "ResourceName": "NoName"},
                    "PathAnnotationMap": {
                        "express_cache": {"Guard": {"FlashSale": "SaturdayTacoRush"}}
                    },
                }
            ]
        }
    }
    guards = extract_guards(unit_get)
    assert guards == {
        "express_cache": [{"key": "FlashSale", "value": "SaturdayTacoRush", "label": "FlashSale=SaturdayTacoRush"}]
    }


def test_normalize_blame_and_latest_summary() -> None:
    sa_map = {"uid-claude": "claude-mac", "uid-agy": "antigravity-mac"}
    raw_blame = [
        {"Path": "(resource)", "Chain": []},
        {
            "Path": "express_cache",
            "Value": "true",
            "Ref": "f3d4743",
            "Flags": ["Upgraded"],
            "Chain": [
                {
                    "UserID": "uid-claude",
                    "User": "uid-claude@serviceaccount.confighub.dev",
                    "Description": "Claude: Express menu cache| Functions: set-bool-path",
                    "RevisionNum": 9,
                    "SpaceSlug": "tacodrop-base",
                    "When": "2026-12-06T21:01:03Z",
                }
            ],
        },
        {
            "Path": "checkout_timeout_sec",
            "Value": "45",
            "Ref": "ef27c63",
            "Flags": ["Upgraded"],
            "Chain": [
                {
                    "UserID": "uid-agy",
                    "User": "uid-agy@serviceaccount.confighub.dev",
                    "Description": "Antigravity: Rush-hour checkout shield| Functions: set-int-path",
                    "RevisionNum": 10,
                    "SpaceSlug": "tacodrop-base",
                    "When": "2026-12-06T21:02:00Z",
                }
            ],
        },
    ]
    blame = normalize_blame(raw_blame, sa_map)
    assert set(blame.keys()) == {"express_cache", "checkout_timeout_sec"}
    assert blame["express_cache"]["actor"]["id"] == "claude-mac"
    assert blame["checkout_timeout_sec"]["actor"]["id"] == "antigravity-mac"

    latest = latest_blame_summary(blame)
    assert latest["actor"]["id"] == "antigravity-mac"
    assert latest["reason"] == "Antigravity: Rush-hour checkout shield"


def test_normalize_conflicts_changeorders_revisions() -> None:
    sa_map = {"uid-codex": "codex-linux-box"}
    conflicts = normalize_conflicts([
        {
            "Path": "express_cache",
            "Reason": "Guarded",
            "Guard": {"Key": "FlashSale", "Value": "SaturdayTacoRush"},
            "Source": {"Value": "false\n"},
            "Details": "withheld by the guard FlashSale=SaturdayTacoRush",
        }
    ])
    assert conflicts[0]["guard_label"] == "FlashSale=SaturdayTacoRush"
    assert conflicts[0]["attempted_value"] == "false"

    cos = normalize_changeorders([
        {
            "ChangeOrder": {
                "Slug": "saturday-taco-rush",
                "Description": "Codex: Promote Taco Rush",
                "State": "New",
                "UserID": "uid-codex",
                "CreatedAt": "2026-12-06T21:04:13Z",
            }
        }
    ], sa_map)
    assert cos[0]["slug"] == "saturday-taco-rush"
    assert cos[0]["actor"]["id"] == "codex-linux-box"

    revs = normalize_revisions([
        {
            "Revision": {
                "RevisionNum": 12,
                "SpaceSlug": "tacodrop-base",
                "Source": "Invoke",
                "Description": "Codex: Scale scooters| Functions: set-int-path",
                "UserID": "uid-codex",
                "CreatedAt": "2026-12-06T21:03:00Z",
            }
        }
    ], sa_map)
    assert revs[0]["description"] == "Codex: Scale scooters"
    assert revs[0]["actor"]["id"] == "codex-linux-box"
