# Garage to Empire Tycoon — Claude Code Brief

Roblox business tycoon. Player starts in a garage, launches products (SKUs), sets ad spend, manages delayed inventory, and scales to a corporate HQ. Rebirth ("Sell the Brand") for a permanent multiplier. Global leaderboard by lifetime revenue.

## Non-negotiables
- **Server-authoritative.** All cash/inventory/ad math on the server. Client only fires requests and renders `DataUpdated` snapshots.
- **RemoteEvents only** for state mutation. Never RemoteFunctions. Server confirms via `DataUpdated`.
- **All persistence goes through `DataService`.** No other module touches DataStore.
- **One `ProcessReceipt` handler** (DevProductService). Idempotent. Return `PurchaseGranted` only after the grant succeeds.
- `ProductCatalog.lua` and `Constants.lua` are static shared data — never stored per player.
- Luau strict where practical. `task.*` not `wait()`. `pcall` every DataStore/Marketplace call.

## Stack
- Rojo (`default.project.json`), Luau, no external frameworks. Swap `DataService` for ProfileService before launch (see TASKS.md).

## Layout
```
src/shared   -> ReplicatedStorage/Shared   (Constants, ProductCatalog, PlayerDataSchema, Economy)
src/server   -> ServerScriptService        (Main/InitServer, Services/*)
src/client   -> StarterPlayerScripts/UI    (dashboard controllers)
```
Remotes live in `ReplicatedStorage/Remotes` and are created by `InitServer` at boot.

## Tiers
| Tier | Facility | Slots | Unlock (lifetime revenue) |
|---|---|---|---|
| 1 | Garage | 2 | 0 |
| 2 | Storage Unit | 3 | 5,000 |
| 3 | Warehouse | 6 | 50,000 |
| 4 | HQ | unlimited | 500,000 |

## Tick loop
Every `SELL_TICK_SECONDS` (5s) per player, in this order: `InventoryService.Tick` (deliver arrived restocks) → `AdSpendService.Tick` → `ProductService.Tick` → `InventoryService.AutoRestockTick` → `FacilityService.CheckTierUp` → `DataService.Sync`.

Restocks are stored in `data.deliveries` with an `os.time()` arrival stamp (not `task.delay`), so they survive leaving. `InventoryService.Reconcile` runs once after load.

## Economy rules
- All rate math (sell rate, revenue/sec, ad cost, multipliers) lives in `src/shared/Economy.lua`. Server uses it for payouts, client for display, so shown $/sec always matches.
- Ads are only charged while a SKU has stock.
- New players and rebirths start with `Constants.STARTER_SKUS` (Basic Tee, Phone Case), ads off.
- Studio-only dev tools: `DevService` + `DevPanel` (AddCash, NextTier, DeliverNow, ResetSave), gated by `RunService:IsStudio()`.

## Phase 2.5 design (not built yet — see TASKS.md)
**Numbers.** `shared/NumberFormat.lua`: 3 significant digits + K, M, B, T, Qa, Qi, then aa, ab … az, ba …, no cap. All client money text goes through it. Cash is a plain number; never save NaN/inf.

**Customers.** `CustomerService` (server) receives sales from `ProductService.Tick` and fires `OrderPlaced(skuId, revenue)` (Server→Client) per unit sold. Client shows "New order · [name] · +$X" toasts (throttled) and, if the facility model has an `EntryPoint` Attachment, a client-only NPC that walks in and despawns.

**Random events** (per player, every 60–180s, announced with `EventFired(eventId, payload)`):
| Event | Effect |
|---|---|
| BulkOrder | One random in-stock SKU sells 10x on the next tick, once (capped by stock) |
| Viral | +1 free ad level on all SKUs for 30s (no ad cost) |
| SupplierDelay | Next restock's supply delay ×2 |
Event state is kept in `data.events` so `Economy.lua` and the UI can read it.

**Staff.** `data.staff = { [role] = count }`; definitions in `shared/StaffCatalog.lua` (hireCost, wagePerTick, max, unlockTier). Hire via `HireStaff(role)` (Client→Server) → `StaffService.Hire` (tier, max, cash checks). Wages come out in `AdSpendService.Tick`.
| Role | Effect | Max | Unlock |
|---|---|---|---|
| Packer | −20% supply delay each | 3 | Tier 1 |
| Marketer | +0.15 sell-rate multiplier each | 3 | Tier 1 |
| Buyer | Auto-restock (like AutoRestock gamepass) | 1 | Tier 3 |
| Manager | +25% all revenue | 1 | Tier 4 |
The AutoRestock gamepass stays a separate always-on path; Buyer is its own check.

## Monetization
Gamepasses: DoubleCash, AutoRestock, PremiumAdReach, VIPHQSkin. Dev products: InstantRestock, AdBoost24h, RebirthSkip. IDs are placeholders in `Constants.lua` — replace before publish.

## Style
Clean, bright, modern startup/e-commerce dashboard. Not cartoonish. UI = revenue ticker, ad spend slider, inventory bar, leaderboard panel.

## Workflow
Work through TASKS.md phase by phase. Do not skip Phase 0 (boot + data) — everything depends on it. After each phase: `rojo build -o build.rbxl` must succeed and Studio must boot with no output errors.
