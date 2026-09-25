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
src/shared   -> ReplicatedStorage/Shared   (Constants, ProductCatalog, PlayerDataSchema, Economy, Grid, BuildRules, StationCatalog, DecorCatalog, StaffCatalog, NumberFormat, CreatorPool)
(Studio)     -> ReplicatedStorage/Vehicles (DeliveryVan model, client-visible)
(Studio)     -> ReplicatedStorage/Customers (optional customer models; one is picked at random, pivot at the feet)
(Studio)     -> ServerStorage/PlayerFacilityModels (Garage, Storage Unit, Warehouse, HQ — need BuildArea + Dock)
(Studio)     -> ServerStorage/StationModels (optional real models per station/decor id)
src/server   -> ServerScriptService        (Main/InitServer, Services/*)
src/client   -> StarterPlayerScripts/UI    (dashboard controllers)
```
Remotes live in `ReplicatedStorage/Remotes` and are created by `InitServer` at boot.

## Tiers
| Tier | Facility | Grid (cells) | Revenue this run | Move cost |
|---|---|---|---|---|
| 1 | Garage | 8×8 | — | — |
| 2 | Storage Unit | 12×10 | $5,000 | $2,000 |
| 3 | Warehouse | 16×14 | $50,000 | $20,000 |
| 4 | HQ | 20×18 | $500,000 | $200,000 |
Moving also needs Facility Rating ≥ 80%. Product slots come from Shelves, not the tier.

## Tick loop
Every `SELL_TICK_SECONDS` (5s) per player, in this order: `InventoryService.Tick` (deliver arrived restocks) → `InboxService.Tick` (fill wholesale reservations, resolve deals, expire/generate messages) → `AdSpendService.Tick` (ads + staff wages) → `ProductService.Tick` (returns sales → `CustomerService.OnSales`) → `InventoryService.AutoRestockTick` (gamepass, Buyer) → `BuildService.Tick` (Ring Light followers) → `CustomerService.Tick` (random events) → `DataService.Sync`.

Restocks are stored in `data.deliveries` with an `os.time()` arrival stamp (not `task.delay`), so they survive leaving. `InventoryService.Reconcile` runs once after load.

## Economy rules
- All rate math (sell rate, revenue/sec, ad cost, multipliers) lives in `src/shared/Economy.lua`. Server uses it for payouts, client for display, so shown $/sec always matches.
- Ads are only charged while a SKU has stock.
- **Payouts:** sales never add to cash directly. `ProductService.Tick` adds revenue to `data.pendingBalance` (and `stats.totalRevenue` at sale time). `PayoutService` pays pending into cash at `data.nextPayoutAt` (cycle by tier 30/25/20/15s, −2s per Packer, min 10s — `Economy.PayoutCycleSeconds`) and fires `PayoutReceived(amount, source)`. `ShipNow` pays now at 90%. Both fields persist; overdue payouts pay on load. Ad spend (and later wages) come out of pending first, then cash.
- Anything else that gives cash (wholesale payouts, creator results) goes straight to cash via `PayoutService.Award` so the client shows the money pop. The pop shows only for `PayoutReceived`.
- **Shipping visuals** (`ShippingController`, client only): a parcel pile on the facility's `Dock` part sized from `pendingBalance` (log scale, max 40 boxes); a delivery van (`ReplicatedStorage/Vehicles/DeliveryVan`, or a built-in placeholder) drives from `VanSpawn` to `VanDock` 3s before a payout. On a payout or Ship Now the parcels fly into the van (~1s), the van drives off, then `ShippingSignals.CashArrived` fires and the dashboard counts cash up (it holds the old number until then). Other `PayoutReceived` sources count up immediately. Plots get an `OwnerUserId` attribute so the client can find its own.
- **Walk-in customers are disabled** (`CUSTOMERS_ENABLED = false` in `OrdersController`; `ReplicatedStorage/Customers` support kept) — sales are online. Reserved for the Tier 4 Flagship Store idea.
- New players and rebirths start with `Constants.STARTER_SKUS` (Basic Tee only), ads off, and the starter kit (1 Shelf = 1 product slot). A second Shelf ($800) opens a second product.
- **Restocks** cost `RESTOCK_COST_SHARE` (40%) × restockUnits × sellPrice, derived in `ProductCatalog.lua`.
- **Restock reserve:** investments (tiles, stations, decor, launching products, moving) can't take cash below the cheapest restock of an owned product (`Economy.CanInvest` / `RestockReserve` / `SpendableCash`; error `restock_reserve`). Restocks, ads and wages ignore it. The Stats card shows "Spendable $X · $Y kept for restocks".
- **Emergency restock (backstop):** if ads drain cash anyway and every product is out of stock, nothing is on the way, pending < $1 and cash < the cheapest restock, that restock is free (`Economy.EmergencyRestockSku`).
- **Discontinue:** `DiscontinueProduct(skuId)` frees a slot; leftover stock clears at `CLEARANCE_RATE` (50%) into pending. Not allowed with a delivery on the way or for the last product. `data.launchedSKUs` tracks launches this run: only the first launch gets `startingStock`, relaunches start at 0 (stops discontinue/relaunch farming). Rebirth resets it to the starters.
- **Revenue stats:** `stats.totalRevenue` = this run (tier move, rebirth gate; reset on rebirth). `stats.lifetimeRevenue` = all runs, never reset (leaderboard). Both increase at sale time.
- **Facilities:** `FacilityService` generates 6 placeholder plots (100×100) if `Workspace/Plots` is empty and a placeholder building if a tier model is missing (or lacks BuildArea/Dock). Models go on the plot's top surface (pivot at base centre, front = plot LookVector). Players spawn at their plot.
- **Rebirth:** $1M this run → "Sell the Brand" button in the Facility card opens a confirm modal (what you keep/lose, new multiplier, followers kept). Cash resets to `STARTING_CASH` and pending to 0; resets products to starters, tier 1, deliveries, launchedSKUs, and the grid to the starter kit; followers keep 25% (min 100); multiplier `1 + rebirths × 0.5`.
- Studio-only dev tools: `DevService` + `DevPanel` (AddCash, NextTier = free move, BuyAllTiles, RebirthReady, DeliverNow, ResetSave), gated by `RunService:IsStudio()`.

## Build grid (Phase 2)
- Facility models (per tier) contain a `BuildArea` part (columns × 4 by rows × 4 studs, `Constants.GRID_SIZES`) and a `Dock` part centred on its front edge. Cells are 4 studs; keys are `"x,z"` (x = column, z = row, z = 0 at the Dock). Shared grid maths: `shared/Grid.lua`.
- **Tiles:** `data.tiles[key]` = 1 concrete, 2 epoxy, 3 polished (missing = unbought). Fresh facilities start with 40% concrete, filled from the front. Buy $20/$60/$250/$1,000 per cell by tier; epoxy 3×, polished 8× that. `SellTileUpgrade` refunds 50% of the top upgrade (polished → epoxy → concrete); concrete can't be sold (starting tiles are free).
- **Facility Rating** = (concrete 1 + epoxy 2 + polished 3 points) ÷ (cells × 2), capped at 100%.
- **Stations** (`shared/StationCatalog.lua`; next one costs `baseCost × costGrowth^(owned − 1)`):

| Station | Size | Unlock | Cost | Effect |
|---|---|---|---|---|
| Shelf | 1×2 | T1 | $800, ×1.9 each | +1 product slot; +5% sell rate if linked to a Packing Table |
| PackingTable | 2×2 | T1 | $300, ×1.5 each | −1s payout cycle (+10% at the Dock) |
| Desk | 2×2 | T1 | $1,000 | +1 staff seat |
| RingLight | 1×1 | T1 | $500 | followers/min: T1 5, T2 20, T3 80, T4 300 |
| Conveyor | 1×1 | T3 | $250 | Shelves touching a Conveyor chain that reaches a Packing Table count as linked |
| ServerRack | 1×2 | T4 | $50,000, max 3 | +1 inbox message, −15% inbox wait (Phase 2.5) |

- Each station's effect gets +2% per level of the **lowest** tile under it. All layout effects are computed in `Economy.Layout(data)` (cached per `data.layoutVersion`, which must be bumped on every tile/placement change).
- **Placement:** `data.placed = { { uid, itemId, cell, rotation, paid } }`, `data.storage = { { uid, itemId, paid } }`. `PlaceItem` uses a stored one first (free), else buys. `MoveItem`, `SellItem` (refund 50% of `paid`). Rules in `shared/BuildRules.lua` (bought cells, bounds, no overlap, tier, premium) — used by the server and the client ghost.
- **Product slots = placed Shelves** (only limits launching; owned products keep selling). **Staff cap = Desks.**
- **Starter kit:** new players, pre-grid saves and every rebirth get a free Packing Table at the Dock and a free Shelf beside it.
- **Tier move:** replaces auto tier-up. Requires this run's revenue ≥ threshold, Facility Rating ≥ 80%, cash ≥ `MOVE_COST` ($2K / $20K / $200K). Moving puts all stations and decor in storage and starts the new facility at 40% concrete. Paint and brand name carry over.
- **Customization (cosmetic):** `shared/DecorCatalog.lua` items (`cosmetic = true`, some `premium`) use the same Place/Move/Sell. `SetPaint(target, colorIndex)` (walls = parts named "Wall…" or with attribute `Paint = "walls"`, floor = tile colour). `SetBrandName` (≤20 chars, TextService-filtered, rejected on failure) shows on the facility `Sign` part and the van's `Sign` part. Premium decor via `PremiumDecor` gamepass or `DEVPRODUCT_PREMIUM_DECOR`.
- **Rebirth:** tiles, placed items and storage reset to the starter kit; decor unlocks, paint and brand name are kept; followers keep 25% (min 100).
- **World drawing** (`FacilityService`): placeholder building if a tier model is missing or lacks BuildArea/Dock; tiles and items are drawn server-side; item models from `ServerStorage/StationModels/<itemId>` or a placeholder block (attribute `ItemUid` on each).
- **Client:** `BuildController` (Build button; Stations/Decor/Floor/Style tabs; ghost preview; Move/Sell popup; Q/right-click/Esc cancel; own plot only). Dashboard shows Facility Rating, next-tier requirements and the Move button.

## Phase 2.5 (built — see TASKS.md for test steps)
**Numbers (built).** `shared/NumberFormat.lua`: 3 significant digits + K, M, B, T, Qa, Qi, then aa, ab … az, ba …, no cap. All client money text goes through it. Cash is a plain number; never save NaN/inf.

**Customers (built).** `CustomerService` (server) receives sales from `ProductService.Tick` and fires `OrderPlaced(skuId, units, revenue)` (Server→Client), batched to one message per SKU per tick. Client queues "New order · [name] · +$X" toasts and shows them one at a time (queue max 5, oldest dropped). Visual feedback is the Dock parcel pile (walk-ins disabled).

**Random events (built)** (per player, every 60–180s, announced with `EventFired(eventId, payload)`; `data.events = { nextEventAt, bulkOrderSku, viralUntil, supplierDelay }`):
| Event | Effect |
|---|---|
| BulkOrder | One random in-stock SKU sells 10x on the next tick, once (capped by stock) |
| Viral | +1 free ad level on all SKUs for 30s (no ad cost) |
| SupplierDelay | Next restock's supply delay ×2 |
Event state is kept in `data.events` so `Economy.lua` and the UI can read it.

**Staff (built).** `data.staff = { [role] = count }`; `shared/StaffCatalog.lua`. `HireStaff(role)` → `StaffService.Hire` (tier, max, free Desk seat, `CanInvest`); `FireStaff(role)` removes one, no refund. Wages (`wagePerTick`) are charged in `AdSpendService.Tick` from pending first. Staff resets on rebirth. Effects in `Economy`: `SellRate` (Marketer), `RevenueMultiplier` (Manager), `PayoutCycleSeconds` (Packer), `SupplyDelayMultiplier` (Packer); Buyer auto-restock in `InventoryService.AutoRestockTick`, separate from the AutoRestock gamepass.
| Role | Hire | Wage | Effect | Max | Unlock |
|---|---|---|---|---|---|
| Packer | $1,000 | $0.50/s | −20% supply delay and −2s payout cycle each | 3 | Tier 1 |
| Marketer | $1,500 | $1/s | +15% sell rate each | 3 | Tier 1 |
| Buyer | $20,000 | $10/s | Auto-restock empty products | 1 | Tier 3 |
| Manager | $150,000 | $25/s | +25% all revenue | 1 | Tier 4 |

**Phone (built).** `InboxService` + `shared/CreatorPool.lua` + `PhoneUI`. Accepted deals in `data.deals = { creator, wholesale }`; `data.badRep[skuId]`; wholesale stock is held in `inventory[skuId].reserved` (moved out of `stock`, so it can't sell). `InboxService.Tick` runs right after `InventoryService.Tick` so deliveries fill reservations before sales. All tuning in `Constants` (INBOX_*, CREATOR_*, WHOLESALE_*). `data.followers` starts at 100 (min 1). Sell-rate multiplier `1 + log10(followers/100) * 0.3`, clamped 0.5–4.0, computed in `Economy.lua`. `InboxService` (server) posts a message every 40–120s (max 4 pending, expires after 45s unanswered). Remotes: `InboxUpdated` (S→C), `InboxRespond(messageId, accepted)` (C→S).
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

## Phase 2.5 additions (designed, awaiting confirmation — not built)
**Order queue** (replaces instant sales): `ProductService.Tick` generates orders at the sell rate into `data.orderQueue = { { id, skuId, units, total, type, expiresAt } }` (max 10; excess lost). Normal orders expire after 60s. `AcceptOrder(id)` checks and deducts stock, adds `total` to pending and parcels to the Dock pile; `DeclineOrder(id)`. Special types (~10%, rising with tier): **Rush** (+50%, must ship on the next van or −2% followers), **Bundle** (2 SKUs, needs both, +25%, T2+), **Return** (accept = refund 50% of a past order's value; decline = −1% followers; T2+). New staff role **CustomerService** (Desk, max 2, T1) auto-accepts Normal orders when stock exists; never Rush/Bundle/Return.
**Phone tabs:** Orders | Inbox, badge on each; Orders shows countdown bars.
**OpsComputer** station (2×2, free in the starter kit, max 1): ProximityPrompt "Manage Business" opens full-screen OpsUI — Staff, Ads, Inventory, Products, Analytics (revenue/min over 10 min, top 3 SKUs, orders missed). Hire/fire, ad levels, restock and launching move there; the HUD keeps cash, pending/next payout, followers, rating bar, Phone and Build.

## Monetization
**Credits** (Phase 3): second currency. Earned from moves (5), rebirths (25), daily login; bought with Robux. Spent on instant restock delivery (scales by tier), premium decor, brand sign styles, and loan unlocks. Never buys cash, multipliers or revenue boosts.
**Loans** (Phase 3): unlocked once with Credits — Small 10 (5 min of income), Medium 40 (15 min, T2+), Large 120 (40 min, T3+). One open at a time, 15% fee, auto-repaid as 25% of each payout; plain cash; Sell the Brand blocked while open.
Gamepasses: DoubleCash, AutoRestock, PremiumAdReach, VIPHQSkin. Dev products: InstantRestock, AdBoost24h, RebirthSkip. IDs are placeholders in `Constants.lua` — replace before publish.

## Style
Clean, bright, modern startup/e-commerce dashboard. Not cartoonish.
- All panels use `src/client/UI/Theme.lua` (colours, fonts, `Card`, `Label`, `Button`, `Bar`, `Stack`/`Row`). Don't hard-code colours or fonts in panels.
- Screen layout: left column = Stats card (cash, pending + payout bar, Ship Now, income, followers) and Facility card (tier, rating, move requirements, Move, Sell the Brand). Right = Products panel. Bottom centre = Build button/panel. Bottom left = "Top Brands" button (opens a centred panel above everything). Bottom centre = Build + Staff buttons (one panel open at a time via `Panels.lua`). Bottom right = Phone button (panel slides up). Order cards appear under the top toast. Top centre = toasts. Studio DEV tools collapsed next to the Products panel.

## Workflow
Work through TASKS.md phase by phase. Do not skip Phase 0 (boot + data) — everything depends on it. After each phase: `rojo build -o build.rbxl` must succeed and Studio must boot with no output errors.
