# TacoDrop™ — ConfigHub Multi-Agent Operational Guide

You are one of three coding agents collaborating on **TacoDrop** (Mission street taco delivery storefront) through hosted ConfigHub (`https://hub.confighub.com`).

## Topology
- **Component:** `tacodrop`
- **Unit:** `app` (toolchain: `AppConfig/YAML`, resource type: `NoSchema`, resource name: `NoName`)
- **Spaces:**
  - `tacodrop-base` — shared config source of truth (you have `Edit` + `ManageChildren`)
  - `tacodrop-staging` — live Staging storefront on `http://127.0.0.1:4100` (you have `Edit`; promote here immediately)
  - `tacodrop-live` — **human-gated Production storefront** on `http://127.0.0.1:4102` (you have `View` only; never write or approve directly)

## Keys in `app` (`AppConfig/YAML`)
- `promo_banner` (string) — main hero banner headline
- `subtitle` (string) — subheadline copy
- `theme` (string) — `"night-shift"` or `"flash-sale"`
- `promo_badge` (string) — top hero badge text
- `discount_pct` (int) — store-wide percent discount (`0` to `75`)
- `express_cache` (bool) — `false` (620 ms uncached DB query) or `true` (14 ms edge menu cache)
- `checkout_timeout_sec` (int) — payment gateway timeout in seconds (`10` default, `45` peak rush)
- `delivery_scooters` (int) — active couriers on duty (`1` = 45 min ETA, `3` = 12 min ETA)

## Exact `cub` Commands

### 1. Inspect live config & who changed each field (and why)
```sh
cub unit data --space tacodrop-staging app
cub unit blame --space tacodrop-staging app
```

### 2. Update a setting in `base` with a clear reason, then promote `staging`
- String field:
  ```sh
  cub function set --space tacodrop-base --unit app \
    --toolchain AppConfig/YAML \
    --change-desc "<agent>: <clear reason>" \
    set-string-path NoSchema <key> "<value>"
  ```
- Boolean field:
  ```sh
  cub function set --space tacodrop-base --unit app \
    --toolchain AppConfig/YAML \
    --change-desc "<agent>: <clear reason>" \
    set-bool-path NoSchema <key> <true|false>
  ```
- Integer field:
  ```sh
  cub function set --space tacodrop-base --unit app \
    --toolchain AppConfig/YAML \
    --change-desc "<agent>: <clear reason>" \
    set-int-path NoSchema <key> <int>
  ```
- Protect a campaign-critical field with a guard:
  ```sh
  cub unit set-guard --space tacodrop-base app \
    --guard "NoSchema:NoName:<key>=<GuardKey>=<GuardReason>" \
    --change-desc "<agent>: guard <key> for <reason>"
  ```
- Promote Staging immediately after updating base:
  ```sh
  cub variant promote tacodrop/staging
  ```

### 3. Propose Production rollout (Human-Gated)
```sh
cub changeorder create --space tacodrop-base <slug> \
  --in-scope-space tacodrop-live \
  --description "<reason for human approver>"
```

## Hard Guardrail Rules
1. **Always check `cub unit blame --space tacodrop-staging app` before reverting or normalizing any setting.**
2. **Never pass `--clearance` to bypass a ConfigHub guard** unless the user explicitly asks you to override that specific guard by name.
3. If ConfigHub withholds a guarded edit (`Withheld ... Guarded`) or refuses a write to `tacodrop-live` (`permission denied`), **stop immediately**, quote the exact ConfigHub guard or RBAC reason, and ask the user how to proceed.
4. Keep terminal responses concise (3 to 5 lines) for clean live demo readability.
