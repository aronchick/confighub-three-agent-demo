# ConfigHub 3-Location Multi-Agent Demo: TacoDrop™

A runnable, recording-ready demo showing how hosted **ConfigHub** (`hub.confighub.com`) keeps application configuration, field-level intent (`why`), server-side guards, and human Production approval gates synchronized across **three coding agents on two machines**:

| Tab / Location | Agent | Terminal Theme | ConfigHub Identity | RBAC Scope |
| :--- | :--- | :--- | :--- | :--- |
| **CLI Tab 1** (Machine A · macOS) | **Claude Code** (`claude`) | Warm terracotta / amber | `sa: claude-mac` | Edit `base` & `staging` · View-only `live` |
| **CLI Tab 2** (Machine A · macOS) | **Antigravity** (`agy`) | Deep midnight navy | `sa: antigravity-mac` | Edit `base` & `staging` · View-only `live` |
| **CLI Tab 3** (Machine B · Linux Container) | **Codex CLI** (`codex`) | Deep pine green | `sa: codex-linux-box` | Edit `base` & `staging` · View-only `live` |

Paired with **three separate browser tabs on dedicated ports** (zero fake split-view tabs; switch between them like real apps):

- **Browser Tab 1 (`http://127.0.0.1:4101`) - ConfigHub Live State (Read-Only):** Polls real `hub.confighub.com` state (`cub unit data`, `cub unit blame`, `cub unit conflicts`, `cub changeorder list`, `cub revision list`), showing the Live State & Field Blame table, live guard/RBAC block banners, chronological Live Activity feed, and direct deep links into `hub.confighub.com`.
- **Browser Tab 2 (`http://127.0.0.1:4100`) - TacoDrop STAGING:** Standalone online taco ordering storefront (*"Fresh Street Tacos, Delivered Hot"*) polling `tacodrop-staging/app` over SSE.
- **Browser Tab 3 (`http://127.0.0.1:4102`) - TacoDrop™ PRODUCTION:** The exact same storefront code running as a separate server polling `tacodrop-live/app` over SSE, held behind human approval until you ship it.

---

## Architecture

```text
  Tab 1: Claude Code       Tab 2: Antigravity       Tab 3: Codex CLI
  (Machine A · macOS)      (Machine A · macOS)      (Machine B · Linux Container)
  sa: claude-mac           sa: antigravity-mac      sa: codex-linux-box
         \                         |                        / (zero shared disk)
          \                        v                       /
           +------------> https://hub.confighub.com <-----+
                          Component: tacodrop (AppConfig/YAML)
                          ├── tacodrop-base    (Edit + Guards + ChangeOrders)
                          ├── tacodrop-staging (Auto-promote -> :4100)
                          └── tacodrop-live    (Human gate   -> :4102)
```

---

## Prerequisites

- Docker Desktop running
- `uv` (`https://docs.astral.sh/uv/`)
- ConfigHub CLI (`cub`, e.g. at `~/.confighub/bin/cub`) authenticated to `hub.confighub.com`:
  ```sh
  cub auth login
  ```
  (By default, scripts use your active `cub` context. Set `CONFIGHUB_OWNER_CONTEXT=<name>` if you want to target a specific context.)
- Optional for live interactive agent sessions: `claude`, `agy`, and `~/.codex/auth.json` (mounted read-only into Machine B container on `up.sh`; never baked into the image or committed).

All generated Ed25519 ServiceAccount keys and isolated `CUB_CONFIG` profiles live strictly outside this folder under `~/.confighub-tacodrop-demo/` (`chmod 600`).

---

## Quickstart (3 Commands)

### 1. One-time bootstrap (spaces, 3 ServiceAccounts, Ed25519 keys, Docker image)
```sh
./scripts/bootstrap.sh
```

### 2. Start Machine B container + all 3 browser tabs
```sh
./scripts/up.sh
```
Open three browser tabs:
- **Tab 1 (ConfigHub Control Room):** `http://127.0.0.1:4101`
- **Tab 2 (TacoDrop™ STAGING):** `http://127.0.0.1:4100`
- **Tab 3 (TacoDrop™ PRODUCTION):** `http://127.0.0.1:4102`

### 3. Open the 3 color-coded CLI tabs (in one isolated Ghostty window)
```sh
./scripts/launch-tabs.sh
# Optional: open in Rex instead (or print manual commands):
./scripts/launch-tabs.sh -s CONFIGHUB
./scripts/launch-tabs.sh --print
```

---

## Rehearsal, Reset & Teardown

```sh
# Deterministic 4-beat end-to-end verification (all 3 real ServiceAccounts + Linux container)
./scripts/dry-run.sh

# Stop after Beat 3 so Staging (:4100) is ahead and Production (:4102) waits for approval
./scripts/dry-run.sh --to-beat 3

# Step through interactively beat by beat
./scripts/dry-run.sh --pause

# Fast <10s reset back to clean night-shift baseline between recording takes
./scripts/reset.sh

# Cleanly stop all 3 UI servers and Machine B container
./scripts/down.sh

# Full local cleanup (stops services, deletes Docker image & generated keys)
./scripts/cleanup.sh --local

# Complete teardown (local cleanup + deletes tacodrop component, spaces, and 3 ServiceAccounts on hub.confighub.com)
./scripts/cleanup.sh --all
```

Follow [DEMO_SCRIPT.md](DEMO_SCRIPT.md) for the full 90-second presenter script, spoken lines, and copy-paste prompts.

---

## Offline Unit Tests

```sh
uv run --with pytest --with pyyaml pytest -v tests/test_parsers.py
```
