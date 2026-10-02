# Garage to Empire Tycoon — Claude Code Brief

Roblox business tycoon. Player starts in a garage, launches products (SKUs), sets ad spend, manages delayed inventory, and scales to a corporate HQ. Rebirth ("Sell the Brand") for a permanent multiplier. Global leaderboard by lifetime revenue.

## Non-negotiables
- **Server-authoritative.** All cash/inventory/ad math on the server. Client only fires requests and renders `DataUpdated` snapshots.
- **RemoteEvents only** for state mutation. Never RemoteFunctions. Server confirms via `DataUpdated`.
- **All persistence goes through `DataService`.** No other module touches DataStore or ProfileStore.
- **One `ProcessReceipt` handler** (DevProductService). Idempotent. Return `PurchaseGranted` only after the grant succeeds.
- `ProductCatalog.lua` and `Constants.lua` are static shared data — never stored per player.
- Luau strict where practical. `task.*` not `wait()`. `pcall` every DataStore/Marketplace call.

## Stack
- Rojo (`default.project.json`), Luau. One vendored package: **ProfileStore** 1.0.3 (loleris, Apache 2.0) at `src/server/Packages/ProfileStore.luau` → `ServerScriptService.Packages.ProfileStore`; license in `third_party/ProfileStore/`. Don't edit it (its type warnings are ignored).

## Layout
```
src/shared   -> ReplicatedStorage/Shared   (Constants, ProductCatalog, PlayerDataSchema, Economy, Grid, BuildRules, StationCatalog, DecorCatalog, StaffCatalog, NumberFormat, CreatorPool, Tutorial, Sounds)
(Studio)     -> ReplicatedStorage/Vehicles (DeliveryVan model, client-visible)
(Studio)     -> ReplicatedStorage/Customers (optional customer models; walk-ins disabled for now)
(Studio)     -> ReplicatedStorage/ProductModels (optional per-SKU models named by skuId; shown on Shelves)
(Studio)     -> ServerStorage/PlayerFacilityModels (Garage, Storage Unit, Warehouse, HQ — need BuildArea + Dock)
(Studio)     -> ServerStorage/StationModels (optional real models per station/decor id)
src/server   -> ServerScriptService        (Main/InitServer, Services/*, Art/* (code-built models), Packages/ProfileStore)
tools/artpreview                           (renders the Art builders to PNGs without Studio; see ART.md)
src/client   -> StarterPlayerScripts/UI    (dashboard controllers)
```
Remotes live in `ReplicatedStorage/Remotes` and are created by `InitServer` at boot.

## Save system (Phase 5)
- `DataService` (same functions: Get, Load, Reset, Sync, Save, Release, StartAutosave) runs on ProfileStore: store `PlayerProfiles_v1`, key `Player_<userId>`, session-locked, autosave every `AUTOSAVE_SECONDS` (120s), saved on leave and shutdown by ProfileStore. The profile's `Data` table is the player data; it's merged with `PlayerDataSchema` on every load (new fields reach old saves) and sanitized (NaN/inf → 0) before each save.
- **Migration:** a profile without `migratedV1` reads the old `PlayerData_v1` save once (3 retries), copies it in and sets `migratedV1 = true`. If that read fails the player is kicked and nothing is marked, so the next join retries. `PlayerData_v1` is never written.
- If another server takes the session, the player is kicked ("opened on another server").
- `DataService.Save` saves and yields until ProfileStore confirms (up to 20s); `DevProductService` only returns PurchaseGranted after that.
- Without DataStore access (unpublished place / Studio API access off) ProfileStore runs in memory: the game works, nothing is saved (`saving=false` in the load log).

## Tiers
| Tier | Facility | Grid (cells) | Revenue this run | Move cost |
|---|---|---|---|---|
| 1 | Garage | 8×8 | — | — |
| 2 | Storage Unit | 12×10 | $4,000 | $1,000 |
| 3 | Warehouse | 16×14 | $40,000 | $12,000 |
| 4 | HQ | 20×18 | $400,000 | $120,000 |
Moving also needs Facility Rating ≥ 80%. Product slots come from Shelves, not the tier. Sell the Brand needs $2.5M this run.

**Balance target (Phase 5 pass):** a typical player (3/5/7/9 Shelves, ads level 1, staff by tier) spends ~30 / 34 / 35 / 35 min per tier, ~2¼ h to the first Sell the Brand. Model: gross income/min per tier $312 / $1.6K / $12K / $60K.

## Tick loop
Every `SELL_TICK_SECONDS` (5s) per player, in this order: `InboxService.Tick` (retail contract sales, resolve creator deals, expire/generate messages) → `AdSpendService.Tick` (ads + staff wages + ad reach/followers) → `OrderService.Tick` (expire orders, generate this tick's orders, Customer Service auto-accept) → `InventoryService.AutoRestockTick` (gamepass, Buyer) → `BuildService.Tick` (Ring Light followers) → `CustomerService.Tick` (random events) → `DataService.Sync`.

Restocks are stored in `data.deliveries` with an `os.time()` ready stamp (not `task.delay`), so they survive leaving. They go on the shelves when the delivery van next visits (`InventoryService.DeliverReady`, called by `PayoutService`; `Economy.DeliveryEta`). `InventoryService.Reconcile` runs once after load.

## Economy rules
- All rate math (sell rate, revenue/sec, ad cost, multipliers) lives in `src/shared/Economy.lua`. Server uses it for payouts, client for display, so shown $/sec always matches.
- Ads are only charged while a SKU has stock.
- **Payouts:** sales never add to cash directly. Accepting an order (`OrderService.Accept`) adds its total to `data.pendingBalance` (and `stats.totalRevenue` at that moment). `PayoutService` runs the delivery van's visit at `data.nextPayoutAt`: drops off ready restocks, picks up `data.parcels`, pays pending into cash, fires `VanVisit({ amount, parcels, delivered, source })` (cycle by tier 30/25/20/15s, −2s per Packer, min 10s — `Economy.PayoutCycleSeconds`) and fires `PayoutReceived(amount, source)`. `ShipNow` pays now at 90%. Both fields persist; overdue payouts pay on load. Ad spend (and later wages) come out of pending first, then cash.
- Anything else that gives cash goes straight to cash via `PayoutService.Award` so the client shows the money pop. The pop shows only for `PayoutReceived`.
- **Shipping visuals** (`ShippingController`, client only; pile and van reset when the Dock moves after a tier move): a parcel pile on the facility's `Dock` part, one box per packed unit (`data.parcels`, max 60 drawn, label with the real count). One delivery van (`ReplicatedStorage/Vehicles/DeliveryVan`, or a built-in placeholder) drives from `VanSpawn` to `VanDock` 3s before a visit when there are parcels or a restock ready. On `VanVisit` restock crates fly from the van to their Shelves, the parcels fly into the van (~1s), the van drives off, then `ShippingSignals.CashArrived` fires and the dashboard counts cash up (it holds the old number until then). Other `PayoutReceived` sources count up immediately. Plots get an `OwnerUserId` attribute so the client can find its own.
- **Walk-in customers are disabled** (`CUSTOMERS_ENABLED = false` in `OrdersController`; `ReplicatedStorage/Customers` support kept) — sales are online. Reserved for the Tier 4 Flagship Store idea.
- New players and rebirths start with `STARTING_CASH` ($1,000 — enough for every tutorial purchase), `Constants.STARTER_SKUS` (Basic Tee only), ads off, and the starter kit (Packing Table, Shelf set to Basic Tee, Ops Computer). A second Shelf ($400) opens a second product.
- **Restocks** cost `restockShare` (per product, default `RESTOCK_COST_SHARE` 30%; Jacket 20%) × restockUnits × sellPrice (derived in `ProductCatalog.lua`) × quality × Supplier Friend perk (`Economy.RestockCost`). A partial restock costs units ÷ restockUnits of that, same supply delay.
- **Products (15)** — `orderUnits` overrides the per-order unit range (default 1..`ORDER_UNITS_MAX[tier]` = 4/5/6/8):

| Tier | Product | Price | Base rate | unitSize | Restock | Delay | Unlock |
|---|---|---|---|---|---|---|---|
| 1 | Basic Tee / Phone Case | $12 / $18 | 0.4 / 0.5 | 1 / 0.5 | 25 / 30 | 30s / 45s | free / $250 |
| 1 | Stickers (orders 3–12) / Snapback Hat | $4 / $15 | 1.2 / 0.35 | 0.1 / 1 | 100 / 25 | 20s / 35s | $150 / $400 |
| 2 | Hoodie / Scented Candle | $45 / $28 | 0.3 / 0.6 | 2 / 1 | 25 / 40 | 60s / 50s | $1.2K / $900 |
| 2 | Water Bottle / Tote Bag | $22 / $32 | 0.55 / 0.4 | 1 / 0.5 | 40 / 30 | 45s / 55s | $700 / $1.5K |
| 3 | Sneakers / Signature Fragrance | $120 / $200 | 0.25 / 0.2 | 2 / 0.5 | 20 / 20 | 90s / 120s | $8K / $15K |
| 3 | Headphones / Jacket (20% restock) | $180 / $150 | 0.18 / 0.22 | 0.5 / 3 | 20 / 15 | 100s / 110s | $12K / $10K |
| 4 | Smartwatch | $450 | 0.15 | 0.25 | 25 | 180s | $60K |
| 4 | Gaming Chair (1 per order) / Luxury Watch Collection (1 per order) | $600 / $2,500 | 0.08 / 0.03 | 10 / 0.1 | 10 / 10 | 90s / 300s | $40K / $150K |
- **Stock only leaves through the Dock and van:** accepted orders, creator shipments and retail sales all add to `data.parcels` (`data.parcelTags.creator / retail` count the tinted boxes: pink with a ribbon / violet). Exceptions (not shipped): Discontinue (leftover stock sold at clearance), Sell the Brand and DEV Reset save (inventory wiped).
- **Restock reserve:** investments (tiles, stations, decor, launching products, moving) can't take cash below the cheapest restock of an owned product (`Economy.CanInvest` / `RestockReserve` / `SpendableCash`; error `restock_reserve`). Restocks, ads and wages ignore it. The Stats card shows "Spendable $X · $Y kept for restocks".
- **Emergency restock (backstop):** if ads drain cash anyway and every product is out of stock, nothing is on the way, pending < $1 and cash < the cheapest restock, that restock is free (`Economy.EmergencyRestockSku`).
- **Discontinue:** `DiscontinueProduct(skuId)` frees a slot; leftover stock clears at `CLEARANCE_RATE` (50%) into pending. Not allowed with a delivery on the way or for the last product. `data.launchedSKUs` tracks launches this run: only the first launch gets `startingStock`, relaunches start at 0 (stops discontinue/relaunch farming). Rebirth resets it to the starters.
- **Revenue stats:** `stats.totalRevenue` = this run (tier move, rebirth gate; reset on rebirth). `stats.lifetimeRevenue` = all runs, never reset (leaderboard). Both increase at sale time.
- **Facilities:** `FacilityService` generates 6 placeholder plots (100×100) if `Workspace/Plots` is empty and a placeholder building if a tier model is missing (or lacks BuildArea/Dock). Models go on the plot's top surface (pivot at base centre, front = plot LookVector). Players spawn at their plot.
- **Rebirth:** $2.5M this run → "Sell the Brand" button in the Facility card opens a confirm modal (what you keep/lose, new multiplier, followers kept). Cash resets to `STARTING_CASH` and pending to 0; resets products to starters, tier 1, deliveries, launchedSKUs, and the grid to the starter kit; followers keep 25% (min 100); multiplier `1 + rebirths × 0.5`. Blocked while a loan is open. Then the Founder Perk picker and "Rebuild saved layout" (Phase 3.5).
- Studio-only dev tools: `DevService` + `DevPanel` (AddCash, AddCredits, TogglePasses, NextDay (claims the next streak day now), NextTier = free move, BuyAllTiles, RebirthReady, DealPerks (Founder Perk rolodex without selling), DeliverNow, MessageNow, EventNow, Rush/Bundle/Return order, ResetSave (also restarts the tutorial like a new save)), gated by `RunService:IsStudio()`.

## Build grid (Phase 2)
- Facility models (per tier) contain a `BuildArea` part (columns × 4 by rows × 4 studs, `Constants.GRID_SIZES`) and a `Dock` part centred on its front edge. Cells are 4 studs; keys are `"x,z"` (x = column, z = row, z = 0 at the Dock). Shared grid maths: `shared/Grid.lua`.
- **Tiles:** `data.tiles[key]` = 1 concrete, 2 epoxy, 3 polished (missing = unbought). Fresh facilities (new player, rebirth) start with 40% concrete, filled row by row from the front (a partial row fills from the centre). Buy $10/$50/$200/$800 per cell by tier; epoxy 3×, polished 8× that. `SellTileUpgrade` refunds 50% of the top upgrade (polished → epoxy → concrete); concrete can't be sold (starting tiles are free).
- **Facility Rating** (`Economy.RatingBreakdown`) = Floors 50% + Decor 25% + Operations 25% (`RATING_WEIGHTS`). Floors = (concrete 1 + epoxy 2 + polished 3 points) ÷ (cells × 2), capped at 1. Decor = total `appeal` of placed decor ÷ `DECOR_APPEAL_TARGET[tier]` (10/20/35/55), capped at 1 (Poster 1, Potted Plant 2, Rug 3, Palm 4, Couch 5, Neon Sign/Strip 5, Gold Plant 8). Operations = ½ × Shelves holding stock ÷ Shelves + ½ × Shelves linked to a Packing Table ÷ Shelves. Floors alone max out at 50%, so the 80% move needs decor too. It also scales customer demand (0.8–1.2×). The Facility card shows the three parts.
- **Stations** (`shared/StationCatalog.lua`; next one costs `baseCost × costGrowth^(owned − 1)`):

| Station | Size | Unlock | Cost | Effect |
|---|---|---|---|---|
| Shelf | 1×2 | T1 | $400, ×1.6 each | Holds one product (20/45/100 space by level); +5% sell rate if linked to a Packing Table |
| OpsComputer | 2×2 | T1 | free, max 1 | Manage Business (OpsUI); always placed, can't be sold or stored |
| PackingTable | 2×2 | T1 | $300, ×1.5 each | −1s payout cycle (+10% at the Dock) |
| Desk | 2×2 | T1 | $1,000 | One staff member works here ("Post Job" prompt) |
| RingLight | 1×1 | T1 | $500 | followers/min: T1 5, T2 20, T3 80, T4 300 |
| Conveyor | 1×1 | T3 | $250 | Shelves touching a Conveyor chain that reaches a Packing Table count as linked |
| ServerRack | 1×2 | T4 | $50,000, max 3 | +1 inbox message, −15% inbox wait (Phase 2.5) |

- Each station's effect gets +2% per level of the **lowest** tile under it. All layout effects are computed in `Economy.Layout(data)` (cached per `data.layoutVersion`, which must be bumped on every tile/placement change).
- **Placement:** `data.placed = { { uid, itemId, cell, rotation, paid } }`, `data.storage = { { uid, itemId, paid } }`. `PlaceItem` uses a stored one first (free), else buys. `MoveItem`, `SellItem` (refund 50% of `paid`). Rules in `shared/BuildRules.lua` (bought cells, bounds, no overlap, tier, premium) — used by the server and the client ghost.
- **Product slots = Shelves** (each holds one product; see Physical stock). **Staff = one per Desk.**
- **Starter kit:** new players, pre-grid saves and every rebirth get a free Packing Table at the Dock and a free Shelf beside it.
- **Tier move:** replaces auto tier-up. Requires this run's revenue ≥ threshold, Facility Rating ≥ 80%, cash ≥ `MOVE_COST` ($1K / $12K / $120K). Moving **expands the base**: tiles and placed items keep their spots, shifted by the Dock offset so they stay lined up with the (centred) Dock; new cells start unbought; anything that wouldn't fit goes to storage. The Ops Computer moves to the middle of the back wall, or as far back as bought floor allows (`BuildService.opsSpot`: back row first, then centre outward). Paint and brand name carry over.
- **Customization (cosmetic):** `shared/DecorCatalog.lua` items (`cosmetic = true`, some `premium`) use the same Place/Move/Sell. `SetPaint(target, colorIndex)` (walls = parts named "Wall…" or with attribute `Paint = "walls"`, floor = tile colour). `SetBrandName` (≤20 chars, TextService-filtered, rejected on failure) shows on the facility `Sign` part and the van's `Sign` part. Premium decor via `PremiumDecor` gamepass, `DEVPRODUCT_PREMIUM_DECOR`, or per item with Credits.
- **Rebirth:** the layout is saved (`BuildService.SaveLayout`), then tiles, placed items and storage reset to the starter kit (+1 free Shelf per Head Start perk); decor unlocks, paint, brand name, Credits and perks are kept; followers keep 25% (+10% per Loyal Fans perk, min 100).
- **World drawing** (`FacilityService`): placeholder building if a tier model is missing or lacks BuildArea/Dock; tiles and items are drawn server-side; each item also gets a solid invisible box in `Items/Colliders` (CanQuery off) so nobody walks into a Shelf's gaps, and anyone inside an item when the layout redraws is moved to the front of the plot; item models from `ServerStorage/StationModels/<itemId>` or a placeholder block (attribute `ItemUid` on each).
- **Client:** `BuildController` (Build button; Stations/Decor/Floor/Style tabs; ghost preview; Move/Sell popup; Q/right-click/Esc cancel; own plot only). Dashboard shows Facility Rating, next-tier requirements and the Move button.

## Phase 2.5 (built — see TASKS.md for test steps)
**Numbers (built).** `shared/NumberFormat.lua`: 3 significant digits + K, M, B, T, Qa, Qi, then aa, ab … az, ba …, no cap. All client money text goes through it. Cash is a plain number; never save NaN/inf.

**Order feedback (built).** `OrderService.Accept` fires `OrderPlaced(skuId, units, revenue)` (Server→Client) for each accepted order. Client queues "Order packed · [name] · +$X" toasts and shows them one at a time (queue max 5, oldest dropped). Visual feedback is the Dock parcel pile (walk-ins disabled).

**Random events (built)** (per player, every 60–180s, announced with `EventFired(eventId, payload)`; `data.events = { nextEventAt, bulkOrderSku, viralUntil, supplierDelay }`):
| Event | Effect |
|---|---|
| BulkOrder | One random in-stock SKU's next order is a big Normal order, 10× units (capped by stock), gold border |
| Viral | +1 free ad level on all SKUs for 30s (no ad cost) |
| SupplierDelay | Next restock's supply delay ×2 |
Event state is kept in `data.events` so `Economy.lua` and the UI can read it.

**Staff (built; hired at Desks since Phase 3.5).** `data.hires = { { deskUid, role, name, speed, wage } }`; `shared/StaffCatalog.lua`. Wages are charged in `AdSpendService.Tick` from pending first. Staff resets on rebirth. Effects scale with the sum of speeds (`Economy.StaffPower`): `SellRate` (Marketer), `RevenueMultiplier` (Manager), `PayoutCycleSeconds` (Packer), `SupplyDelayMultiplier` (Packer), CustomerService budget; Buyer auto-restock in `InventoryService.AutoRestockTick`, separate from the AutoRestock gamepass. Base numbers (wage × speed):
| Role | Hire | Wage | Effect | Max | Unlock |
|---|---|---|---|---|---|
| Packer | $1,000 | $0.50/s | −20% supply delay and −2s payout cycle each | 3 | Tier 1 |
| Marketer | $1,500 | $1/s | +15% sell rate each | 3 | Tier 1 |
| Buyer | $20,000 | $10/s | Auto-restock empty products | 1 | Tier 3 |
| Manager | $150,000 | $25/s | +25% all revenue | 1 | Tier 4 |

**Ad reach.** Ads reach `REACH_PER_AD_DOLLAR` (40) people per $1 spent (`data.adReach`, reset on rebirth); `AD_FOLLOW_SHARE` (0.5%) of them follow you. Ad cost is scaled by `DEMAND_SCALE` and is pay-per-customer (× the same ceiling factor); reach uses the full price. Near the ceiling ads roughly break even on sales and mainly build reach/followers, which raise the ceiling. The Ops Computer Ads tab shows reach and orders/min per product.

**Phone inbox (built).** DMs stay empty until ads reach `CREATOR_REACH.Small` (10K) people; Mid creators also need 150K reach, Big 1.5M (plus their tier). Creator deals that name a product ship 1–3 samples (or the FreeStock ask): Accept needs that much free stock (`Economy.FreeStock`: stock not promised to queued orders; the button says "Need X in stock"), the units leave stock at once as creator parcels on the Dock, ship on the next van for $0, and the 20–60s outcome timer starts when the van leaves (`InboxService.OnVanLeft`, deal `resolveAt = 0` until then; Feed note "Shipped N× … to @creator"). Deals with nothing to ship start their timer on accept. `InboxService` + `shared/CreatorPool.lua` + `PhoneUI`. Accepted deals in `data.deals = { creator, retail }`; `data.badRep[skuId]`. All tuning in `Constants` (INBOX_*, CREATOR_*, RETAIL_*). `data.followers` starts at 100 (min 1). Sell-rate multiplier `1 + log10(followers/100) * 0.3`, clamped 0.5–4.0, computed in `Economy.lua`. `InboxService` (server) posts a message every 40–120s (max 4 pending, expires after 45s unanswered). Remotes: `InboxUpdated` (S→C), `InboxRespond(messageId, accepted)` (C→S).
- *CreatorOffer* (creators from `shared/CreatorPool.lua`; Small 1K–50K T1+, Mid 50K–1M T2+, Big 1M+ T3+): ask = FreeStock units, CashFee or None, paid on accept. Resolves 20–60s later:

| Size | Modest/Good | Viral | Dud/Bad |
|---|---|---|---|
| Small | 60%: +2–5% of creator's followers | 15%: +15–25% | 25%: 0 (scam: −5% yours) |
| Mid | 70% | 10% | 20%: 0 (scam: −8%) |
| Big | 75% | 5% | 20%: −15% followers + SKU `badRepUntil = now+300` (sell rate ×0.5) |

  Scam rate: Small 12.5%, Mid/Big 10%, rolled when the message is generated; scams always resolve as dud/bad with the follower loss. `isScam` never reaches the client. Scams show 1–2 tells as normal message text (asks cash upfront, round follower numbers, "guaranteed results", no product mentioned); non-scams never use them.
- *Persistence:* accepted creator deals and retail contracts are saved and resolve on return, like restocks. Unanswered inbox messages are not saved.
- *Rebirth:* keep 25% of followers (min 100) — you sold the brand and its audience, you keep your founder following. The rebirth confirm modal shows "You keep X followers."
- *PhoneUI*: see Phase 3.5 (Brand Feed + apps).

## Phase 2.5 — orders, Ops Computer, physical stock (built)
**Order queue** (`OrderService`, replaces instant sales). Customers arrive per product at `Economy.OrderRate` = units/s ÷ average order size (`sellCarry` keeps fractions, ×0.5–1.5 jitter). Demand (`Economy.SellRate`) = baseSellRate × `DEMAND_SCALE` (0.5) × ads × followers × Facility Rating (0.8–1.2) × linked Shelves × Marketers × bad reputation, then the **customer ceiling**: total raw orders/min across stocked products levels off toward `MARKET_ORDERS_PER_MIN[tier]` (8/16/32/64) × follower multiplier via `cap × (1 − e^(−raw/cap))` (`Economy.MarketOrdersPerMinute`). Each order is 1..`ORDER_UNITS_MAX[tier]` (4/5/6/8) units (or the product's `orderUnits`) of stock **not already promised to a queued order**; if none is free the customer is missed. New Basic Tee business: ~4 orders/min; two products with max ads ~8/min at Tier 1. Orders go into `data.orderQueue = { { id, skuId, units, total, type, expiresAt, big?, skuId2?, units2?, refund? } }` (max `ORDER_QUEUE_MAX` 10; overflow counts in `analytics.ordersMissed`). Stock is only taken on accept.
- `AcceptOrder(id)`: checks + deducts stock, total → pending, units → `data.parcels`, `analytics` (per-minute revenue, per-SKU revenue, `recentTotals`), fires `OrderPlaced`. `DeclineOrder(id)`.
- Normal: expires after 60s (missed). Special roll per order `SPECIAL_ORDER_CHANCE` 8/10/12/15% by tier:
  **Rush** +50%, `expiresAt` = the next van (`nextPayoutAt`, or the one after if it leaves within 3s); decline or expiry −2% followers (`EventFired "RushMissed"`) — the only order with a decline penalty.
  **Bundle** (T2+, 2 stocked SKUs) second SKU ×half units, +25%, needs both in stock.
  **Return** (T2+) accept refunds 50% of a recent order (pending first, then cash); declining or ignoring is free.
- BulkOrder event → one extra Normal order of 10 average orders' units (capped by free stock), `big = true` (gold border).
- **CustomerService** staff ($2,000, ~$1/s, max 2, T1, at a Desk): auto-accepts up to 3 × speed Normal 3★+ orders per tick, oldest first; never specials.
- Order cards (Phone → Storefront): type, customer, star chip ("4/5"), your product names, total, 60s countdown bar or "Ships on next van" (Rush), Accept/Decline (Refund/Decline for Returns; "Not enough stock" when stock ran out).

**Ops Computer.** `StationCatalog.OpsComputer` (2×2, free, max 1, `locked` = can't sell/store, `hidden` from the Build shop). `BuildService.ensureOpsComputer` places one in every facility: starter kit and tier moves put it at the back-centre (`opsSpot`); it's never stored. The model's screen has ProximityPrompt `ManageBusiness` with attribute `OwnerUserId`; `OpsUI` opens the full-screen panel with **Ads** (levels, reach, customer ceiling) and **Analytics** (revenue/min last 10 min, top 3 products, orders missed, Top Brands). Staff, stock and products moved to Desks and Shelves (Phase 3.5); the Store is a Phone app.
**HUD:** left Stats card (cash, pending + van bar, Ship Now, income, followers, Credits, loan) and Facility card (tier, rating bar + parts, move requirements, Move, Sell the Brand, Rebuild saved layout); bottom centre Build; bottom right Phone; top centre toasts + order cards; top-right Settings pill (Studio DEV pill left of it); tutorial tip card under them (hidden while a Modal window is open). The Phone panel top stays below the pills (`Theme.TOP_PILLS`).
**Top Brands board:** `LeaderboardService` builds a Part `TopBrandsBoard` (SurfaceGui front and back, top `LEADERBOARD_BOARD_ROWS` 10) at x = 60 between the plot rows, refreshed with the leaderboard.

**Physical stock.** Placed Shelves carry `assignedSku` ("" = empty) and `level` (1 Wire, 2 Metal, 3 Pallet Rack). Capacity `SHELF_CAPACITY` 20/45/100 space; `UpgradeShelf(uid)` costs `SHELF_UPGRADE_COST` $500 / $4,000 (Pallet Rack T3+). Product `unitSize`: Tee 1, Phone Case 0.5, Candle 1, Hoodie 2, Sneakers 2, Fragrance 0.5, Smartwatch 0.25.
- `Economy.MaxStock` = Σ capacity of its Shelves ÷ unitSize; `RoomFor` = max − stock − incoming; `ShelfShares` fills Shelves in uid order (for visuals).
- `RestockRequest(skuId, units?)`: `no_room` if it doesn't fit (cost per unit = restockCost ÷ restockUnits, rounded up); `no_shelf` if the product has no Shelf. Buyer / AutoRestock / emergency restocks are capped by room.
- `AssignShelf(uid, skuId)` only while that Shelf holds none of its product (`shelf_not_empty`); a Shelf holding stock can't be sold. Launching a product needs one of its Shelves or an empty Shelf (auto-assigned; `no_slots`). Starting stock is capped at max. Discontinue empties its Shelves. Product slots = Shelves assigned to distinct products.
- Stored Shelves keep level and product. Old saves migrate (`BuildService.migrateShelves`).
- Client `ShelfStockController` fills your Shelves (Board1–3, or the model's top) with `ReplicatedStorage/ProductModels/<skuId>` (scaled) or coloured boxes sized by unitSize, count proportional to fill (max 120 per shelf), and a label with your product name "Glow Case · 12/20 · Wire". Redraws on snapshots and when Items are rebuilt.

## Monetization (Phase 3, built)
**Credits** (`CreditService`): `data.credits`, kept on rebirth. Earned: `CREDITS_PER_MOVE` 5, `CREDITS_PER_REBIRTH` 25, daily login (`CreditService.OnLoaded`, UTC day `os.time() // 86400`, `DAILY_CREDITS` 2/3/4/5/6/8/10 by streak, a missed day resets), Robux packs (`CREDIT_PACKS` 50/150/500, dev products). Spent on: `InstantDelivery(skuId)` (every restock of that product on the way goes onto the Shelves now, `INSTANT_DELIVERY_CREDITS` 2/4/8/16 per delivery by tier), `UnlockDecor(itemId)` (premium decor `credits` price → `data.unlockedDecor`), `SetSignStyle(index)` (`SIGN_STYLES`, bought once into `data.unlockedSignStyles`, applied to the facility Sign by `FacilityService.ApplyCustomization` and the van sign by `ShippingController`), loan unlocks. Never buys cash, multipliers or revenue boosts. `EventFired "CreditsEarned" / "DailyCredits"` toasts.
**Loans** (`LoanService`): `LOANS` Small 10 Credits / 5 min of income / T1, Medium 40 / 15 min / T2, Large 120 / 40 min / T3; amount `Economy.LoanAmount` = income/min (`Economy.IncomePerMinute`) × minutes, at least `LOAN_MIN_AMOUNT` $500. `data.loanUnlocks[size]`, `data.loan = { size, owed, borrowed }` (size "" = none). Owe amount × 1.15; `PayoutService` takes `LOAN_REPAY_SHARE` 25% of every van payout / Ship Now (`LoanService.TakeRepayment`, `VanVisit.repaid`); `RepayLoan` pays from cash. `RebirthService` refuses with `loan_open`.
**Purchases:** client `Purchases.lua` opens Roblox prompts (ids of 0 show "isn't set up yet"). `GamepassService` caches ownership on join and live-updates. `DevProductService.ProcessReceipt` is the only handler: grants, remembers the PurchaseId in `data.receipts` (last 50), then `DataService.Save` (waits for ProfileStore to confirm) and returns PurchaseGranted only once the save is confirmed. Gamepasses: DoubleCash (×2 revenue), AutoRestock, PremiumAdReach (ad level 3), PremiumDecor, **VIPBrandPack** (cosmetic, every tier: black-and-gold trim on the facility exterior via `FacilityService.ApplyCustomization`, gold van body in `ShippingController`, gold "VIP" BillboardGui above the head via `GamepassService`; `GamepassService.Refresh` re-applies after a purchase or dev toggle; old `VIPHQSkin` saves migrate). Dev products: InstantRestock, AdBoost24h, RebirthSkip, PremiumDecor set, credit packs. All ids are placeholders in `Constants.lua` — replace before publish.
**UI:** Phone → **Store** app opens `StoreUI` (Credits + daily streak, credit packs, loans, sign styles with preview, premium decor, gamepasses, boosts); Shelf screen "Deliver now · N Credits"; Stats card shows Credits and loan left. Studio dev: +100 Credits, Toggle passes, Next day.

## Phase 3.5 — Own brand, not dropshipping (built — see PLAYTEST.md section P)
Goal: stay clearly apart from Dropshipping Tycoon. Packing stays automatic (no manual box carrying). AutoRestock gamepass and Buyer staff stay the automated restock path.

**Own-brand products (Product Launch, from an empty Shelf's "Launch product" prompt).** Pick a product type (ProductCatalog types unchanged) → pick quality → name it (≤24 chars, TextService-filtered, rejected on failure). `data.inventory[skuId].quality` ("Budget" | "Standard" | "Premium") and `.customName`; the name shows in order toasts, reviews, shelf labels.
| Quality | Restock cost | Sell price | Star odds | Review followers |
|---|---|---|---|---|
| Budget | 0.7× | 0.75× | shifted down | 1× |
| Standard | 1× | 1× | base | 1× |
| Premium | 1.5× | 1.5× | shifted up | 1.5× |
Changing quality later costs 50% of the product's unlock cost (relaunch fee); stock already on hand keeps selling at its old quality until gone (stock tracked per quality batch).

**Customer stars.** Every order gets a customer rating 1–5★. Base weights 1★ 30%, 2★ 30%, 3★ 25%, 4★ 10%, 5★ 5%. Premium moves 10 points from 1★ to 4–5★ (Budget the reverse); followers move up to 10 more points from 1★ to 4–5★ (scaling to the full 10 at 1M followers); Founder Perks can add 5★ odds. Order total × star multiplier: 1★ 0.8, 2★ 0.9, 3★ 1.0, 4★ 1.25, 5★ 1.5. Accepting a 4–5★ order leaves a review (Brand Feed) that adds followers: 4★ +0.3%, 5★ +0.6% of current followers (min 1; ×1.5 for Premium), with total review gains capped at +3% of current followers per minute. Declining has no penalty except Rush (−2% followers); Return orders lose their decline penalty. CustomerService auto-accepts only 3★+ Normal orders.

**Phone apps.** Home screen = **Brand Feed**: follower count, recent reviews, creator outcomes. Apps: **Storefront** (order queue), **DMs** (creator offers), **Retail** (T3+), **Store** (Credits, loans, sign styles, premium decor, passes — moved from the Ops Computer).

**Retail Placement (replaces WholesaleDeal, T3+).** A store offers to carry one SKU for 10 min. Accepting gives that SKU passive sales at 0.5× its sell rate on top of online sales, from your stock, with the store keeping 30%. Retail sales don't count toward the customer ceiling. If the SKU gets bad reputation during the contract, the store drops it and you lose 5% followers. WholesaleDeal, `inventory.reserved` and the Dock pallet are removed.

**Hiring at Desks.** An empty Desk has a ProximityPrompt "Post Job": pick a role, see 3 random candidates (name, speed 0.8–1.2× effect, wage scaled to speed), hire one; reroll costs 5% of the role's hire cost. Staff sit at their Desk. An occupied Desk's prompt fires them. `data.staff` becomes per-desk hires (`{ deskUid, role, name, speed, wage }`).

**Restock at Shelves.** Each Shelf has a ProximityPrompt "Restock [product name]" (full/partial restock, instant delivery with Credits).

**Ops Computer** keeps only **Analytics** and **Ads**. Phone: Brand Feed home + Storefront, DMs, Retail, Store. Empty Shelf prompt: "Launch product"; stocked Shelf prompt: "Restock [name]".

**Save Layout / Rebuild.** Placed items and tile levels are saved per tier (`data.savedLayouts[tier]`). After Sell the Brand, a "Rebuild Layout" button re-buys and places everything you can afford, in the saved order.

**Founder Perks — the rolodex** (`shared/Perks.lua`, see PLAYTEST Y10–Y14). Each Sell the Brand deals `PERK_CHOICES` (3) cards (`data.perkChoices = { { id, rarity } }`): each card rolls a rarity first (Basic 62 / Rare 26 / Epic 9 / Legendary 3) and then a different perk that exists at that rarity. Keep one (`ChoosePerk(index)`) or Redeal for `PERK_REDEAL_CREDITS` (10) Credits (`RedealPerks`). `data.perks[id]` is the running **total** of values kept (`Perks.Total`, capped per perk); rarer cards give more. 13 perks (Basic / Rare / Epic / Legendary): Brand Buzz demand +3/6/10/16%, Supplier Friend restock −4/8/12/20% (cap 70%), Fast Couriers van −1/2/3/5s, Creator Network +4/8/12/20%, Loyal Customers +2/4/7/12 points of 5★, Loyal Fans followers kept +4/8/12/20%, Head Start +1/2/3 starter Shelves (Rare+), Angel Investor +$500/1.5K/4K/12K starting cash, Ad Wizard ad cost −5/10/15/25% (cap 60%), Great Culture wages −5/10/15/25% (cap 60%), Contractor station/decor prices −5/10/15/25% (cap 60%), Viral Founder ad reach +5/10/18/30%, Side Hustle +5/12/30/75 Credits (one-off). Head Start, Angel Investor and Side Hustle also pay out the moment you keep them. Hooks: `Economy` (RestockCost, StarWeights, PayoutCycleSeconds, rawSellRate, WagesPerTick, AdCostPerSecond, ReachPerSecond/ReachMultiplier), `BuildRules.ItemCost`, `InboxService` (creator), `RebirthService` (followers, cash), `BuildService` (starter Shelves). Old saves stored stack counts of six perks: `DataService.Load` → `Perks.Migrate` turns them into totals (`data.perkVersion` 2). Client: Dashboard "The Founder Rolodex" (slots flip with sounds `perkTick` / `perkLand` / `perkEpic` / `perkLegendary`, Legendary cards shimmer, "You have: …" totals). DEV **Perk rolodex** deals a hand without selling.

**Implementation.**
- Shared: `Economy.QualityDef/QualityOf/ProductName/UnitPrice/RestockCost`, `StarWeights/RollStars`, `PerkTotal`, `StaffPower/RoleCount/WageFor`, `RawSellRate` (retail). Constants: QUALITY*, STAR_*, REVIEW_*, RETAIL_*, CANDIDATE_*, STAFF_NAMES, PERK_CHOICES, PERK_REDEAL_CREDITS, PRODUCT_NAME_MAX_LENGTH.
- Server: `ProductService.BuySKU(skuId, quality, name, shelfUid)` / `Relaunch(skuId, quality, name)`; names via `TextFilter.Name` (also used for brand names). `OrderService`: `order.quality` (legacy stock first), `order.stars`, `order.customer`, `leaveReview` (`data.reviews`, `data.reviewWindow` cap). `InboxService`: `RetailPlacement` offers, `data.deals.retail` contracts sell in `Tick` (`OrderService.RecordRevenue`), dropped on bad rep. `StaffService`: server-kept candidates (`StaffCandidates` S→C), `Hire(deskUid, index)`, `Fire(deskUid)`, legacy `data.staff` counts migrate to hires on load. `FacilityService` draws Desks with a seated, labelled staff figure and adds `ShelfAction` / `DeskAction` prompts (ActionText "Launch product" / "Restock <name>" / "Post Job" / "Manage <name>"). `BuildService.SaveLayout` (on move and rebirth) / `RebuildLayout` / `PlaceFreeShelf`. `DataService` migrates wholesale saves (reserved → stock).
- Remotes: `BuyProduct(skuId, quality, name, shelfUid)`, `RelaunchProduct`, `RequestCandidates(deskUid, role, reroll)`, `HireCandidate(deskUid, index)`, `FireStaff(deskUid)`, `StaffCandidates` (S→C), `RebuildLayout`, `ChoosePerk(index)`, `RedealPerks`. `OrderPlaced` also sends stars and customer.
- Client: `Modal.lua` (shared window), `Prompts.lua` (own-plot prompts), `ShelfUI` (launch/restock/relaunch), `HiringUI` (roles/candidates/fire), `StoreUI`, `UIEvents` (Phone → Store), `PhoneUI` (Feed/Storefront/DMs/Retail/Store), `OpsUI` (Ads/Analytics), Dashboard perk rolodex + Rebuild button.

## Phase 6 — Onboarding (built — see PLAYTEST.md section T)
A guided first five minutes, one step at a time, with a gold arrow on the thing to press. Steps and text live in `shared/Tutorial.lua`:
| Step | Do | Done when (server) | Tip |
|---|---|---|---|
| 1 | Walk to the Shelf, press E, Restock | `RestockRequest` succeeds | "No stock, no sales. Keep that shelf fed." |
| 2 | Phone > Orders > Accept | `AcceptOrder` succeeds | "Every brand starts with one sale." |
| 3 | Watch the van pick up and pay | a van visit (or Ship Now) takes parcels | "Money moves when the van moves." |
| 4 | Build > Floor > Buy / upgrade tiles > a faint tile | `BuyTile` succeeds | "More floor, better rating, more customers." |
| 5 | Phone > DMs > Accept or Decline | `InboxRespond` succeeds | "Creators move product. Scammers ask for cash upfront." |
| 6 | Build > Stations > Shelf, then its prompt > launch | `BuyProduct` succeeds | "One product is a side hustle. Two is a business." |
- **State:** `data.tutorialStep` (1–6 active, `Tutorial.DONE` = 7 finished/skipped), `data.tutorialReplay` (started from Settings: shows "Next step", no stock changes).
- **New vs old saves:** `DataService.Load` returns `data, isNew` (isNew = empty profile and no PlayerData_v1). Saves without `tutorialStep` are set to DONE, so existing players never see it. `TutorialService.OnLoaded` starts new saves at step 1 and trims the Basic Tee to `Tutorial.START_STOCK` (8) so step 1's restock has room. Dev Reset save does the same.
- **Server (`TutorialService`):** InitServer's `reply()` calls `OnAction(player, action)` for every successful action; `PayoutService` calls `OnVanVisit`. `Tick` (end of the 5s loop) keeps the step supplied: step 2 gets a 4/5 Normal order for 1–2 units when nothing is waiting (`OrderService.TutorialOrder`); step 5 gets a Small creator DM (`InboxService.TutorialOffer`: 4K–15K followers, never a scam, no tells, asks for 1 free sample, stays up 5 min, re-sent if it lapses, bypasses the 10K-reach lock) whose post always lands (`deal.tutorial` → "good"). Remote `TutorialCommand("skip" | "next" | "replay")`.
- **Money:** `STARTING_CASH` $1,000 covers the worst case with zero income: restock 12 Tees ($44) + a tile ($10) + Shelf ($400) + the priciest Garage product (Snapback $400) with the $90 restock reserve kept.
- **Client:** `TutorialController` — tip card top-right (step n/6, what to do, the tip, Skip with a second-click confirm, "Next step" on replays; moves left of an open Phone), a pulsing gold ring + bouncing arrow on the next button, and a Highlight + floating arrow in the world (step 1 Shelf, step 3 Dock, step 6 the new empty Shelf). Panels tag buttons with `TutorialTargets.Tag(object, name, skip)` (CollectionService tag `TutorialTarget`); each step lists names in priority order and the first visible, non-skipped one wins (e.g. `OrderAccept` > `PhoneApp_Storefront` > `PhoneButton`). "{press}"/"{click}" in step text become "press E"/"click", "tap the prompt"/"tap" on touch, "press X"/"select" on gamepad. Step 3 stays up until the cash lands. Toasts: "Tutorial done. You're in business. Now build the empire." / "Tutorial skipped. Replay it any time from Settings."
- **Settings** (`SettingsUI`): top-right pill → window with Replay tutorial / Restart from step 1 and Skip tutorial.

## Phase 7 — Feel (built — see PLAYTEST.md section V)
- **Sounds:** every id lives in `shared/Sounds.lua` (free Roblox / ProSoundEffects Creator Store audio; `volume`, optional `pitch`, `layers` = extra sounds played with it). Client `Audio.lua` plays them through one `SoundService.SFX` SoundGroup at Master × SFX volume; `Audio.Play(name, { volume, pitch })` is throttled to once per 0.2s per sound. Nothing else in the game makes sound — new sounds go through `Audio`.
- **Volume:** `data.settings = { master, sfx }` (0–1, 5% resolution), remote `SetVolume(master, sfx)`; Settings → Sound has − / + rows (10% steps). The client applies a change at once (`Audio.SetLocal`) and follows the saved value after the server confirms.
- **FeelController:** cash landing (`ShippingSignals.CashArrived`) → payoutSmall / payout / payoutBig (+coins) by the payout ÷ running average of van payouts (weight 0.2, needs 3 payouts first); a van payout (or Ship Now) ≥ 10× that average also shakes the camera (`Feel.Shake`). `OrderPlaced` → orderDing. `EventFired "CreatorResult" { good }` (fired by `InboxService.resolveCreator`) → creatorGood / creatorBad. Tier up → tierUp + `Feel.Celebrate` (confetti + "WELCOME TO THE …" banner); `data.rebirths` up → brandSold + "BRAND SOLD" banner. `ActionResult` ok → purchase (buys, restocks, hires, unlocks, loans) / buildPlace (place, move, tiles) / buildSell; not ok → error buzz. PhoneUI's buzz plays phoneBuzz.
- **Number pops** (`Feel.Pop` + `Feel.Bump`, Dashboard): cash (payouts keep the green "+$X"; spending pops red "−$X"; other cash green), followers and Facility Rating pop their change and bump. Every Feel effect is also throttled per key to once per 0.2s.

## Phase 8 — Art pass (in progress; plan in TASKS.md)
**See ART.md** (style, contracts, bake command, previews, screenshot checklist, mesh wishlist).
- Every facility, station, decor item, the van (+ gold VIP van) and all 15 products are part-based models built in `src/server/Art` (`ArtKit` palette/helpers; `Facilities`, `Stations`, `Decor`, `Vehicles`, `Products`). `InitServer` calls `ArtLibrary.Install()` first: missing models go into `ServerStorage/PlayerFacilityModels`, `ServerStorage/StationModels`, `ReplicatedStorage/Vehicles`, `ReplicatedStorage/ProductModels` (tagged `GeneratedArt`); existing models are kept. Baking into the place: `require(game.ServerScriptService.Art.ArtLibrary).Install({ replace = true })` in the command bar.
- Style: soft white, light oak, matte black, one accent (the UI blue). 1 m ≈ 3 studs.
- Hooks: `FacilityService` uses `Shelf_2` / `Shelf_3` for upgraded Shelves and `Facilities.Build` as its fallback building; `ShippingController` uses `DeliveryVanVIP` for VIP owners and writes the brand on every van `Sign` part.
- **Pivots:** with a `PrimaryPart`, Roblox ignores `Model.WorldPivot` and uses `PrimaryPart.CFrame * PrimaryPart.PivotOffset`. Always set the pivot with `ArtKit.setPivot` / `Kit.finish` (sets `PivotOffset`). `tools/artpreview` warns when a model's real pivot isn't at its base centre. (This was why the van drove sunk into the ground, the Desk top sat at floor level, the Ring Light and plant pots spawned on their side and the Server Rack sat half a tile off.)
- Generated models (`GeneratedArt`) are rebuilt every boot; models without that attribute are kept.
- Coplanar faces flicker: wall dressing stands at least 0.02 studs off any face it covers; the back wall fits between the side walls; portal posts/header stand 0.05 proud of the walls.
- **Push-out:** `FacilityService.RenderLayout` remembers each item's cell/rotation (`lastLayout`) and only nudges a character out of an item that was just placed or moved, by the nearest side (hiring/restock redraws no longer teleport you).
- **Colourable decor:** `DecorCatalog` `colorable = true` (Couch, Rug); fabric parts carry `Paint = "fabric"`; `placed[i].color` indexes `Constants.FABRIC_COLORS` (kept in storage, saved layouts and rebuilds); remote `SetItemColor(uid, index)` → `BuildService.SetItemColor`; the Build Move/Sell popup shows swatches.
- **Conveyors:** `Economy.Layout(data).conveyors[cellKey] = { x, z, linked, e, w, n, s }` and `.routes[shelfUid] = { cells, table }` (BFS from Packing-Table-adjacent conveyors). `RenderLayout` turns each Conveyor along its chain (straight along X or Z; `Conveyor_Junction` ball table where it turns/branches) and colours its `Paint = "status"` lights accent when linked, charcoal when not. Client `WarehouseActivity` sends a box along the route on each accepted order.
- **Packers walk and work** (client `WarehouseActivity`; Packers no longer sit at their Desk): one figure per Packer hire, PathfindingService paths around the item colliders. Jobs: pack (Shelf → Packing Table → Dock, for orders without a conveyor route), carry (conveyor box at the table → Dock), unload (restock crates the van leaves at the Dock → Shelf; `ShippingSignals.Unload`, and `ShippingController` skips the flying crates when Packers exist). Purely visual; the economy is unchanged.
- **Second playtest round:** Build mode selects items by a ray against `Items` only, falling back to the grid cell under the pointer, and turns `ProximityPromptService` off while Build is open (the Shelf / Ops prompts sat on the items and ate the click). Items are drawn on top of the floor tiles (`TILE_THICKNESS` up; the Rug was hidden inside them). The van is snapped to the ground under it every frame (`onGround` raycast in `ShippingController`). Parcels on their way (conveyor or Packer) are held off the Dock pile (`ShippingSignals.Hold/Land/Held/Clear/NextSlot`) and set down on it when they arrive; without Packers a conveyor parcel hops from the Packing Table onto the pile. Couch / Rug get a `ColorAction` prompt ("Colour: <next>"). HQ fascia carries `Paint = "walls"`; its canopy is 4.5 deep so the planter trees stand in front of it. Locked premium decor points to Phone > Store and opens it.
- **Camera shake** only on a van payout ≥ 10× the running average after 8+ payouts and ≥ $500, with a "Huge payout!" toast; Settings → Camera shake on/off (`data.settings.shake`, remote `SetShake`).

## Style
Clean, bright, modern startup/e-commerce dashboard. Not cartoonish.
- Every ScreenGui comes from `Theme.Screen`, which adds a `UIScale` (`Theme.ScreenScale()`: 1 at 1280×800+, down to 0.7; 0.8 on touch). UI placed at screen pixel positions must divide by `Theme.ScreenScale()`.
- **Small screens / touch (Phase 4):** `Theme.IsTouch()` (touch and no mouse; in Studio touch alone, since the device emulator keeps the mouse), `Theme.ViewSize()` (usable area in UI units), `Theme.Compact()` (under 900×600 UI units), `Theme.TouchReserve()` (bottom-right area the jump button covers), `Theme.OnResize(fn)`. On touch the Phone button sits bottom centre right of Build (the jump button owns the corner), the Phone panel fits the screen height and steps left of the jump button (or above it when there's no room), and the Build panel stops short of it. Compact screens collapse the Facility card to tier + rating (tap the title row; Move / Sell the Brand / Rebuild stay visible). Build on touch: picking a tool hides the cards and shows Rotate · Place/Buy (with the cost) · Cancel; the ghost starts mid-screen, a tap aims it, tapping the aimed cell again or the button confirms; with no tool, tap an item for Move / Sell. Build uses one pointer position below the top-bar inset (`ScreenPointToRay`). The game is landscape (Roblox default `ScreenOrientation`).
- Don't use symbols the UI font lacks (they render as empty boxes): no ✓ ✗ ✕ ⚡ ▸ ▾ →. Use words, "X", ">", or small coloured Frames. · × − — are fine.
- Bottom panels are exclusive via `Panels.lua` (Build and Phone close each other). The Build panel sits right of the left column (x = 308) and never covers it.
- Studio DEV tools: small orange "DEV" pill top-right opening a grouped 2-column grid (max 55% screen height, scrolls).
- All panels use `src/client/UI/Theme.lua` (colours, fonts, `Card`, `Label`, `Button`, `Bar`, `Stack`/`Row`). Don't hard-code colours or fonts in panels.
- Screen layout: left column = Stats card and Facility card. Bottom centre = Build button/panel. Bottom right = Phone (Brand Feed + Storefront, DMs, Retail, Store apps; slides up). Top centre = toasts, order cards under them. Top right = Studio DEV pill. In the world: Shelves (launch/restock), Desks (hiring), Ops Computer (Ads, Analytics). Modal screens share `Modal.lua`.

## Workflow
Work through TASKS.md phase by phase. Do not skip Phase 0 (boot + data) — everything depends on it. After each phase: `rojo build -o build.rbxl` must succeed and Studio must boot with no output errors.
