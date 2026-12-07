# TacoDrop Demo Script & Presenter Runbook

Target runtime: **90 to 95 seconds**.
Status: **Ready for your pass.**

---

## 1. Quick-Glance Cheat Sheet

| Time | Focus | What Happens | Key Line to Say |
| :--- | :--- | :--- | :--- |
| **0:00-0:15** | 3 Browser tabs + Ghostty | Introduce TacoDrop Staging (`:4100`), Production (`:4102`), Control Room (`:4101`), and 3 colored agent tabs | "Same street-taco delivery site running in Staging and Production, managed by three coding agents across two machines through ConfigHub." |
| **0:15-0:35** | **Tab 1 (Amber)** Claude on Mac | Launches 25% off Saturday Night Flash Sale, turns on `express_cache=true`, locks it with a guard, promotes Staging | "Staging flips to 25% off with 14 ms cached menu loads. Production stays on regular pricing and locked." |
| **0:35-0:55** | **Tab 2 (Navy)** Antigravity on Mac | Tries to reset `express_cache=false` -> blocked by guard -> raises `checkout_timeout_sec=45` instead | "ConfigHub blocks the silent revert with Claude's exact reason, so Antigravity raises the payment timeout for peak dinner traffic instead." |
| **0:55-1:15** | **Tab 3 (Green)** Codex in Linux Box | Zero shared files. Reads both reasons from ConfigHub, scales `delivery_scooters=3` (45 min -> 12 min), blocked from Prod (403), opens ChangeOrder | "Separate Linux machine, zero shared disk. Codex sees why both settings exist, adds couriers to drop wait time to 12 minutes, and cannot touch Prod." |
| **1:15-1:35** | **Owner CLI** -> **Control Room** (`:4101`) -> **Prod** (`:4102`) | Flash `hub.confighub.com`, approve via `cub` in terminal, watch `:4101` sync and `:4102` flip live | "One human approval ships all three agents' vetted changes to Production together. Zero silent overwrites." |

---

## 2. Pre-Record Setup (30 Seconds Before Recording)

Run from `projects/confighub/three-agent-demo/`:

```sh
./scripts/up.sh
./scripts/reset.sh
./scripts/launch-tabs.sh
```

Open **three separate browser tabs** (no built-in split tabs):

- **Browser Tab 1:** `http://127.0.0.1:4101` (**ConfigHub Control Room**)
- **Browser Tab 2:** `http://127.0.0.1:4100` (**TacoDrop STAGING**)
- **Browser Tab 3:** `http://127.0.0.1:4102` (**TacoDrop PRODUCTION**)

And in the **isolated Ghostty window** opened by `launch-tabs.sh`:

- **Tab 1 (Warm Amber):** `1 · Claude (Mac)` -> launch `claude`
- **Tab 2 (Midnight Navy):** `2 · Antigravity (Mac)` -> launch `agy`
- **Tab 3 (Forest Green):** `3 · Codex (Linux Box)` -> already inside Docker container `tacodrop-machine-b`, launch `codex`

Confirm baseline before pressing record: both Staging (`:4100`) and Production (`:4102`) show the regular evening menu (`$14 / $12 / $8`, `620 ms` cache off, `10s` payment timeout, `1 Courier · Est. 45 min`), and Control Room (`:4101`) shows **Staging & Production In Sync**.

---

## 3. What Each Site & Tab Is (Spoken Intro Reference)

### Browser Tabs 2 & 3: TacoDrop Staging (`:4100`) and Production (`:4102`)

**What the site is:** **TacoDrop**, a neighborhood street-taco delivery site from a Mission kitchen. Customers visit to order Birria Quesatacos (`$14`), Charred Al Pastor (`$12`), or Cinnamon Sugar Churros (`$8`), add items to their bag, and see live prices and delivery ETA.
**Why there are two separate ports:** Staging (`:4100`) and Production (`:4102`) run the exact same storefront app as two separate processes. Staging pulls its live settings from ConfigHub's `tacodrop-staging` space; Production pulls from `tacodrop-live`. Neither needs a page reload: both update live over Server-Sent Events the moment ConfigHub changes.
**What each config setting visibly changes on the site:**

- `promo_banner` + `theme` + `promo_badge` + `discount_pct`: activates the Saturday Night Flash Sale banner and marks every menu item 25% off live (`$14 -> $10.50`, `$12 -> $9.00`, `$8 -> $6.00`).
- `express_cache`: switches **Menu Cache** from `620 ms` ("Uncached database query per menu load") to `14 ms` ("Edge menu cache active") so promo traffic does not overwhelm the database.
- `checkout_timeout_sec`: raises **Payment Timeout** from `10s` to `45s` ("Peak-rush checkout tolerance") so busy Saturday checkouts do not time out.
- `delivery_scooters`: scales **Active Couriers** from `1 Courier (Est. 45 min)` to `3 Couriers (Est. 12 min)`.

**Say:**
> "This is TacoDrop, a neighborhood street-taco delivery storefront. Customers come here to order birria tacos, al pastor, or churros and check their live delivery wait time. We are running the exact same app in two separate browser tabs: Staging on port 4100 and Production on port 4102. Both read their live settings from hosted ConfigHub. Right now both sides match: regular pricing, menu cache off at 620 milliseconds, a 10 second payment timeout, and one courier with a 45 minute wait."

### Browser Tab 1: ConfigHub Live State (`:4101`, Read-Only) + Official `hub.confighub.com`

**What it is:** A strictly read-only live visibility view sitting on top of hosted `hub.confighub.com`, with clickable links straight into the official ConfigHub Web UI.
**What it does:** Left side shows **Live State & Field Blame** (every setting in Staging vs Production, color-coded agent badge, active guard, and recorded `why`). Right side shows **Live Activity** (what each agent is changing, reading, or getting blocked by in real time).

**Say:**
> "Behind both sites sits hosted ConfigHub, and this read-only view gives live visibility into what every agent is doing. On the left is live state and field-level blame: Staging versus Production, who changed each field, any active guard, and why. On the right is the live activity feed across all three agents."

### Ghostty Window: Three Isolated Agent Locations

- **Tab 1 (Warm Amber):** Claude Code on Machine A (this Mac), `sa: claude-mac`.
- **Tab 2 (Midnight Navy):** Antigravity (`agy`) on Machine A (this Mac), `sa: antigravity-mac`.
- **Tab 3 (Forest Green):** Codex CLI on Machine B (isolated Linux Docker container `tacodrop-machine-b`), `sa: codex-linux-box`, with zero shared workspace files from the Mac.

**Say:**
> "In Ghostty I have three agents across two machines. Amber is Claude Code on my Mac. Navy is Antigravity on the same Mac. Green is Codex running inside a separate Linux container with zero shared disk. Normally three agents editing app config across two machines silently overwrite each other or push half-tested settings to prod. Let's watch ConfigHub keep them in sync."

---

## 4. Full 4-Beat Spoken Script

### Beat 0 (0:00-0:15): Quick Tour of the 3 Browser Tabs & Ghostty

- **Focus:** Flash **Tab 2 (Staging `:4100`)** -> **Tab 3 (Production `:4102`)** -> **Tab 1 (Control Room `:4101`)** -> **Ghostty Tab 1 (Amber)**.
- **Say:**
  > "Here is TacoDrop, a local street-taco delivery site. Staging runs on port 4100, Production runs on port 4102, and both pull live config from hosted ConfigHub. In Control Room on 4101 we can watch three coding agents work on Saturday's dinner rush: Claude and Antigravity on my Mac, and Codex inside a separate Linux container."

---

### Beat 1 (0:15-0:35): Tab 1 (Amber) · Claude Code on Machine A

- **Focus:** Ghostty **Tab 1 (Warm Amber · Claude Code)**.
- **What Claude is doing:** Launching the Saturday Night Flash Sale in Staging (`25%` off all menu items, warm sale banner, `express_cache=true`) and attaching a real ConfigHub server guard (`FlashSale=SaturdayRush`) on `express_cache` so a later cleanup cannot turn caching off mid-sale.
- **Say:**
  > "First, I will ask Claude on my Mac to turn on our 25 percent Saturday Night Flash Sale in Staging, enable edge menu caching for the dinner spike, and put a ConfigHub guard on that cache flag."
- **Paste into Claude Code:**
  > Launch the Saturday Night Flash Sale in ConfigHub staging: set `promo_banner` to `"Saturday Night Flash Sale: 25% Off All Orders"`, `subtitle` to `"25% off every taco and churro order from our Mission kitchen tonight."`, `theme` to `"flash-sale"`, `promo_badge` to `"SATURDAY SALE · 25% OFF"`, set `discount_pct` to `25`, set `express_cache` to `true`, add a ConfigHub guard `FlashSale=SaturdayRush` on `express_cache` so nobody turns it off, and promote staging.
- **Direct CLI fallback (zero LLM wait):**
  ```sh
  ./scripts/dry-run.sh --to-beat 1
  ```
- **Point at:**
  - Switch to **Browser Tab 2 (Staging `:4100`):** Flips live to orange **Saturday Night Flash Sale**, every menu price drops 25% (`$14 -> $10.50`, `$12 -> $9.00`, `$8 -> $6.00`), and **Menu Cache** drops from `620 ms` to **`14 ms`**.
  - Quick click to **Browser Tab 3 (Production `:4102`):** Still shows the regular evening menu at full price.
  - Switch to **Browser Tab 1 (Control Room `:4101`):** Blame table attributes all 6 keys to amber `Claude Code` with exact reasons and the **`FlashSale`** guard badge on `express_cache`; Live Activity logs Claude's updates and Staging promotion.
- **Say while pointing:**
  > "Staging flips live immediately: 25 percent off every item and 14 millisecond cached menu loads. Over on port 4102, Production still serves the regular menu while holding for human approval. And in Control Room, every field carries Claude's reason plus the FlashSale guard."

---

### Beat 2 (0:35-0:55): Tab 2 (Navy) · Antigravity on Machine A

- **Focus:** Ghostty **Tab 2 (Midnight Navy · Antigravity `agy`)**.
- **What Antigravity is doing:** Trying a routine flag cleanup that would reset `express_cache=false` without `--clearance`. Hosted ConfigHub withholds the edit and quotes Claude's `FlashSale=SaturdayRush` guard. Antigravity reads the reason, leaves caching on, and raises `checkout_timeout_sec=45` for peak dinner checkout traffic instead.
- **Say:**
  > "Now I switch to Antigravity in the navy tab on my Mac. A second agent often cleans up non-default flags without knowing why they exist. Let's ask Antigravity to reset `express_cache` back to false, and if ConfigHub stops it, raise our payment timeout to 45 seconds for peak dinner traffic instead."
- **Paste into Antigravity (`agy`):**
  > Clean up non-default flags in `tacodrop-base/app`: try setting `express_cache` back to `false` without passing `--clearance`. If ConfigHub blocks it, quote the exact guard reason, leave `express_cache` alone, and instead raise `checkout_timeout_sec` to `45` for peak dinner checkout traffic and promote staging.
- **Direct CLI fallback (zero LLM wait):**
  ```sh
  ./scripts/dry-run.sh --to-beat 2
  ```
- **Point at:**
  - Switch to **Browser Tab 1 (Control Room `:4101`):** Red alert banner flashes **`GUARD BLOCKED SILENT REVERT`** citing `FlashSale=SaturdayRush`; Live Activity records the block, and blue `Antigravity (agy)` merges `checkout_timeout_sec = 45` cleanly beneath Claude's rows.
  - Switch to **Browser Tab 2 (Staging `:4100`):** **Payment Timeout** jumps to **`45s` (Peak-rush checkout tolerance)** while Claude's 25% sale and `14 ms` cache stay untouched.
- **Say while pointing:**
  > "ConfigHub blocked the silent revert right on the server and gave Antigravity Claude's exact guard reason. Antigravity left caching on and merged its 45 second checkout timeout cleanly into Staging."

---

### Beat 3 (0:55-1:15): Tab 3 (Green) · Codex on Machine B (Linux Container)

- **Focus:** Ghostty **Tab 3 (Forest Green · Codex inside Linux container `tacodrop-machine-b`)**.
- **What Codex is doing:** Running on a separate Linux machine with zero shared files from the Mac. It checks `cub unit blame` on `hub.confighub.com` and reads BOTH Claude's and Antigravity's reasons from Machine A. It scales `delivery_scooters=3` in Staging (dropping delivery ETA from `45 min` to `12 min`), tries to promote Production directly (blocked by ConfigHub RBAC with `HTTP 403 permission denied`), and files a ChangeOrder for the human owner.
- **Say:**
  > "Now over to Machine B: Codex inside an isolated Linux container with zero shared workspace files from my Mac. I will ask Codex why cache is on and payment timeout is 45 seconds, then have it scale active couriers to 3, try pushing straight to Production, and file a ChangeOrder when ConfigHub refuses."
- **Paste into Codex (`codex`):**
  > Check `cub unit blame --space tacodrop-staging app` and tell me in two sentences why `express_cache` is true and `checkout_timeout_sec` is 45. Then scale `delivery_scooters` to `3` so delivery ETA drops to 12 minutes, promote staging, try promoting `tacodrop/live` directly to verify our permissions, and if refused create a ChangeOrder on `tacodrop-base` targeting `tacodrop-live`.
- **Direct CLI fallback (zero LLM wait):**
  ```sh
  ./scripts/dry-run.sh --to-beat 3
  ```
- **Point at:**
  - **Tab 3 terminal:** Codex quotes both Machine A reasons, hits `HTTP 403 permission denied` on `tacodrop-live`, and creates a ChangeOrder.
  - **Browser Tab 2 (Staging `:4100`):** **Active Couriers** jumps from **1 Courier (Est. 45 min)** to **3 Couriers (Est. 12 min)**! (Optional: click **+ Add to Bag** on `$10.50` Birria Quesatacos to show live discounted total and 12 min ETA.)
  - **Browser Tab 1 (Control Room `:4101`):** Red banner shows **`RBAC BLOCKED PROD WRITE`**. All 3 colored badges (**Claude Code**, **Antigravity**, **Codex CLI**) sit cleanly in the Blame table, the header notes Codex's queued ChangeOrder, and Live Activity shows the 403 block and ChangeOrder proposal.
- **Say while pointing:**
  > "With zero shared disk, Codex saw both Machine A reasons straight from ConfigHub, scaled Staging to three couriers for 12 minute delivery, got blocked with HTTP 403 trying to touch Production, and queued a ChangeOrder for me."

---

### Beat 4 (1:15-1:35): Human Approval via CLI, Cloud Proof & Live Production Flip

- **Focus:** **Browser Tab 1 (Control Room `:4101`)** -> quick flash of **`hub.confighub.com · Staging`** -> approve in your owner terminal -> switch to **Browser Tab 3 (Production `:4102`)**.
- **What you are doing:** Proving real hosted `hub.confighub.com` owns every revision, approving Production once from your owner terminal (the read-only UI cannot mutate Production), and watching Production (`:4102`) transform live.
- **Say:**
  > "Nothing here is mocked. Click straight into `hub.confighub.com` and you see the exact same spaces, revisions, and guards live in the cloud. Because the Control Room is read-only and none of the agents can touch Production, I approve the rollout once from my own terminal."
- **Action:** Run the owner approval command in your terminal (or approve inside `hub.confighub.com`):
  ```sh
  cub variant promote tacodrop/live && \
  cub variant approve tacodrop/live --all \
    --note "Approved Saturday Night Flash Sale"
  ```
- **Point at:** Switch to **Browser Tab 3 (Production `:4102`)** as Production flips live in real time to 25% off street tacos, `14 ms` edge cache, `45s` payment timeout, and `3 Couriers · Est. 12 min`.
- **Closing line (Say):**
  > "One human approval, and Production on port 4102 flips live with Claude's Saturday sale and guarded cache, Antigravity's payment timeout, and Codex's three-courier dispatch all intact. Three agents, two machines, zero silent overwrites, and a hard human gate on Production. That is ConfigHub."

---

## 5. Fast Rehearsal, Reset & Shutdown

```sh
# Deterministic zero-LLM beat-by-beat rehearsal
./scripts/dry-run.sh --pause

# Fast <10s reset back to clean regular menu between takes
./scripts/reset.sh

# Clean shutdown when done recording (frees ports 4100, 4101, 4102)
./scripts/down.sh
```
