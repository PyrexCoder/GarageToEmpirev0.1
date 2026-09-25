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

## Monetization
Gamepasses: DoubleCash, AutoRestock, PremiumAdReach, VIPHQSkin. Dev products: InstantRestock, AdBoost24h, RebirthSkip. IDs are placeholders in `Constants.lua` — replace before publish.

## Style
Clean, bright, modern startup/e-commerce dashboard. Not cartoonish. UI = revenue ticker, ad spend slider, inventory bar, leaderboard panel.

## Workflow
Work through TASKS.md phase by phase. Do not skip Phase 0 (boot + data) — everything depends on it. After each phase: `rojo build -o build.rbxl` must succeed and Studio must boot with no output errors.
