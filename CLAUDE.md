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
(Studio)     -> ReplicatedStorage/Vehicles (DeliveryVan model, client-visible)
(Studio)     -> ServerStorage/PlayerFacilityModels (Garage, Storage Unit, Warehouse, HQ)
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
- **Payouts:** sales never add to cash directly. `ProductService.Tick` adds revenue to `data.pendingBalance` (and `stats.totalRevenue` at sale time). `PayoutService` pays pending into cash at `data.nextPayoutAt` (cycle by tier 30/25/20/15s, −2s per Packer, min 10s — `Economy.PayoutCycleSeconds`) and fires `PayoutReceived(amount, source)`. `ShipNow` pays now at 90%. Both fields persist; overdue payouts pay on load. Ad spend (and later wages) come out of pending first, then cash.
- Anything else that gives cash (wholesale payouts, creator results) goes straight to cash via `PayoutService.Award` so the client shows the money pop. The pop shows only for `PayoutReceived`.
- Delivery van is a client-only visual (`VanController`): needs `VanSpawn`/`VanDock` Attachments in the facility model and `ReplicatedStorage/Vehicles/DeliveryVan` (not ServerStorage — clients can't see it). Plots get an `OwnerUserId` attribute so the client can find its own.
- New players and rebirths start with `Constants.STARTER_SKUS` (Basic Tee only), ads off. The Garage has 2 slots, so players can launch one more product before Storage Unit.
- **Discontinue:** `DiscontinueProduct(skuId)` frees a slot; leftover stock clears at `CLEARANCE_RATE` (50%) into pending. Not allowed with a delivery on the way or for the last product. `data.launchedSKUs` tracks launches this run: only the first launch gets `startingStock`, relaunches start at 0 (stops discontinue/relaunch farming). Rebirth resets it to the starters.
- **Revenue stats:** `stats.totalRevenue` = this run (tier-ups, rebirth gate; reset on rebirth). `stats.lifetimeRevenue` = all runs, never reset (leaderboard). Both increase at sale time.
- **Facilities:** `FacilityService` generates 6 placeholder plots if `Workspace/Plots` is empty and a placeholder building if a tier model is missing from `ServerStorage/PlayerFacilityModels`. Models go on the plot's top surface (pivot at base centre, front = plot LookVector). Players spawn at their plot.
- **Rebirth:** $1M this run → two-click "Sell the Brand". Keeps cash and pending; resets products to starters, tier 1, deliveries, launchedSKUs; multiplier `1 + rebirths × 0.5`.
- Studio-only dev tools: `DevService` + `DevPanel` (AddCash, NextTier, RebirthReady, DeliverNow, ResetSave), gated by `RunService:IsStudio()`.

## Phase 2 grid building design (not built yet — replaces auto tier-up)
- Facility models (per tier) contain a `BuildArea` part and a `Dock` part. The BuildArea is split into 4-stud cells; `cellKey` identifies a cell.
- **Tiles:** `data.tiles[cellKey] = level` — 0 unbought, 1 concrete, 2 epoxy, 3 polished. Tier 1 starts with 40% of cells at level 1. `BuyTile` / `UpgradeTile` (C→S); cost scales with tier and level.
- **Stations** (`shared/StationCatalog.lua`, each with cost, footprint, tierUnlock):

| Station | Effect | Unlock |
|---|---|---|
| Shelf | +1 SKU slot | T1 |
| PackingTable | −1s payout cycle (floor 10s) | T1 |
| Desk | +1 staff seat | T1 |
| RingLight | +followers/min | T1 |
| Conveyor | (effect TBD) | T3 |
| ServerRack | (effect TBD) | T4 |

- **Placement:** `data.placed = { { itemId, cell, rotation } }`. `PlaceItem` / `MoveItem` / `SellItem` (50% refund). The server checks every cell is bought, the footprint fits the BuildArea, and nothing overlaps.
- **Bonuses** (all in `Economy.lua`): tile level under a station +2% per level to its effect; PackingTable touching the Dock +10%; Shelf touching a PackingTable +5% sell rate.
- **Slots and seats:** SKU slots = Shelf count (replaces `TIER_SLOTS`). Staff cap = Desk count.
- **Conveyor (T3):** a Shelf connected to a PackingTable through a chain of Conveyors counts as adjacent. **ServerRack (T4):** +1 max inbox messages and −15% inbox interval each, max 3. **RingLight:** +followers/min — T1 5, T2 20, T3 80, T4 300 — written to `data.followers` (used from Phase 2.5).
- **Starter kit:** new players and every rebirth get 1 free Shelf + 1 free PackingTable next to the Dock.
- **Build mode (client):** toggle button; click to place; click a placed item to Move or Sell; Esc exits; only works inside your own plot.
- **Tier move** (replaces auto tier-up): a "Move to <next>" button appears when this run's revenue ≥ threshold AND Facility Rating ≥ 80% AND cash ≥ `MOVE_COST[tier]` (~40% of threshold). Moving spends the cash, puts all stations and decor in `data.storage` (re-place free), and the new facility starts at 40% concrete. Paint and brand name carry over.
- **Customization (cosmetic, no stats):** `shared/DecorCatalog.lua` (plants, posters, couches, neon signs, rugs; `cosmetic = true`, same Place/Move/Sell remotes). `data.paint = { walls, floor }` via `SetPaint`. `data.brandName` (≤20 chars, `TextService:FilterStringAsync`, reject on filter failure) via `SetBrandName`, shown on the facility sign and van. `data.unlockedDecor[itemId]`; premium sets via gamepass/dev product (placeholder IDs).
- **Rebirth:** tiles, placed items and storage reset to the starter kit; decor unlocks, paint and brand name are kept.
- **Open questions:** Facility Rating formula; price table approval.

## Phase 2.5 design (not built yet — see TASKS.md)
**Numbers.** `shared/NumberFormat.lua`: 3 significant digits + K, M, B, T, Qa, Qi, then aa, ab … az, ba …, no cap. All client money text goes through it. Cash is a plain number; never save NaN/inf.

**Customers.** `CustomerService` (server) receives sales from `ProductService.Tick` and fires `OrderPlaced(skuId, units, revenue)` (Server→Client), batched to one message per SKU per tick. Client queues "New order · [name] · +$X" toasts and shows them one at a time (queue max 5, oldest dropped) and, if the facility model has an `EntryPoint` Attachment, a client-only NPC that walks in and despawns.

**Random events** (per player, every 60–180s, announced with `EventFired(eventId, payload)`):
| Event | Effect |
|---|---|
| BulkOrder | One random in-stock SKU sells 10x on the next tick, once (capped by stock) |
| Viral | +1 free ad level on all SKUs for 30s (no ad cost) |
| SupplierDelay | Next restock's supply delay ×2 |
Event state is kept in `data.events` so `Economy.lua` and the UI can read it.

**Staff.** `data.staff = { [role] = count }`; definitions in `shared/StaffCatalog.lua` (hireCost, wagePerTick, max, unlockTier). Hire via `HireStaff(role)` (Client→Server) → `StaffService.Hire` (tier, max, cash checks). `FireStaff(role)` removes one, no refund; wages stop from the next tick. Wages come out in `AdSpendService.Tick`. Staff resets on rebirth.
| Role | Effect | Max | Unlock |
|---|---|---|---|
| Packer | −20% supply delay and −2s payout cycle each | 3 | Tier 1 |
| Marketer | +0.15 sell-rate multiplier each | 3 | Tier 1 |
| Buyer | Auto-restock (like AutoRestock gamepass) | 1 | Tier 3 |
| Manager | +25% all revenue | 1 | Tier 4 |
The AutoRestock gamepass stays a separate always-on path; Buyer is its own check.

**Phone (followers, creator offers, wholesale).** `data.followers` starts at 100 (min 1). Sell-rate multiplier `1 + log10(followers/100) * 0.3`, clamped 0.5–4.0, computed in `Economy.lua`. `InboxService` (server) posts a message every 40–120s (max 4 pending, expires after 45s unanswered). Remotes: `InboxUpdated` (S→C), `InboxRespond(messageId, accepted)` (C→S).
- *CreatorOffer* (creators from `shared/CreatorPool.lua`; Small 1K–50K T1+, Mid 50K–1M T2+, Big 1M+ T3+): ask = FreeStock units, CashFee or None, paid on accept. Resolves 20–60s later:

| Size | Modest/Good | Viral | Dud/Bad |
|---|---|---|---|
| Small | 60%: +2–5% of creator's followers | 15%: +15–25% | 25%: 0 (scam: −5% yours) |
| Mid | 70% | 10% | 20%: 0 (scam: −8%) |
| Big | 75% | 5% | 20%: −15% followers + SKU `badRepUntil = now+300` (sell rate ×0.5) |

  Scam rate: Small 12.5%, Mid/Big 10%, rolled when the message is generated; scams always resolve as dud/bad with the follower loss. `isScam` never reaches the client. Scams show 1–2 tells as normal message text (asks cash upfront, round follower numbers, "guaranteed results", no product mentioned); non-scams never use them.
- *WholesaleDeal* (T3+): buyerName, skuId, units, pricePerUnit 1.3–2.0x, deadlineAt. Accept reserves stock (`inventory[skuId].reserved`, unsellable); new deliveries keep filling the reservation until the deadline. At deadline: reserved ≥ units → payout straight to cash (`PayoutService.Award`), followers +3%; else stock released, followers −6%.
- *Persistence:* accepted creator deals and wholesale deals are saved and resolve on return, like restocks; wholesale deadlines passed while offline resolve on load. Unanswered inbox messages are not saved.
- *Rebirth:* keep 25% of followers (min 100) — you sold the brand and its audience, you keep your founder following. The rebirth confirm modal shows "You keep X followers."
- *PhoneUI* (bottom-right): buzz + slide-in, newest first, cards with sender, followers, offer, Accept/Ignore. Outcomes arrive as follow-up messages. Dashboard shows followers via NumberFormat.

## Monetization
Gamepasses: DoubleCash, AutoRestock, PremiumAdReach, VIPHQSkin. Dev products: InstantRestock, AdBoost24h, RebirthSkip. IDs are placeholders in `Constants.lua` — replace before publish.

## Style
Clean, bright, modern startup/e-commerce dashboard. Not cartoonish. UI = revenue ticker, ad spend slider, inventory bar, leaderboard panel.

## Workflow
Work through TASKS.md phase by phase. Do not skip Phase 0 (boot + data) — everything depends on it. After each phase: `rojo build -o build.rbxl` must succeed and Studio must boot with no output errors.
