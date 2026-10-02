# Build Order

## Phase 0 — Boot & Data (do first)
- [x] InitServer creates all Remotes in ReplicatedStorage/Remotes at boot
- [x] DataService: Load on join, Save on leave, autosave 120s, BindToClose
- [x] Schema merge so new fields don't break old saves
- [x] Verify: join → leave → rejoin keeps cash (passed in Studio)
- [x] `rojo build -o build.rbxl` succeeds

**Verify steps:** publish the place, enable Game Settings → Security → "Enable Studio Access to API Services", Play → note `[DataService] Loaded <name> (cash=…)` → let it run ~30s so starter sales/ad spend change cash → Stop (look for `Saved <name> on leave (cash=X)` or `Saved <userId> on shutdown (cash=X)`) → Play again → `Loaded` shows the same X and `new=false`.

## Phase 1 — Core Loop
- [x] ProductService.BuySKU with tier + slot-count gating
- [x] Tick loop (5s heartbeat) → deliveries, AdSpend cost, then sales revenue (fractional sales carry over between ticks)
- [x] InventoryService.Restock with supply delay — deliveries saved with arrival time, so they survive leave/rejoin
- [x] Stock-out = zero sales (no negative stock)
- [x] Dashboard renders cash; InventoryPanel renders per-SKU stock/incoming timer, ad level, Restock, Launch
- [x] Per-product and total $/sec shown (shared `Economy.lua` so UI matches server payouts)
- [x] New players start with Basic Tee only, ads off; Garage has 2 slots so a second product (e.g. Phone Case, $250) can be launched before Storage Unit
- [x] Ads pause (no charge) while a product is out of stock
- [x] Tier-up toast ("Upgraded to Storage Unit! 3 product slots")
- [x] Smooth cash ticker between 5s server updates (display only, snaps to server value)
- [x] Low-stock warning: stock text + Restock button turn orange when < `LOW_STOCK_SECONDS` of sales left and nothing incoming
- [x] Verify the adjustments above in Studio (all 14 checks passed)

### Payouts (sales → pending → cash)
- [x] `ProductService.Tick` adds revenue to `data.pendingBalance` (not cash); `stats.totalRevenue` still counts it at sale time
- [x] `PayoutService`: `data.nextPayoutAt`; cycle T1 30s / T2 25s / T3 20s / T4 15s, −2s per Packer, floor 10s (`Economy.PayoutCycleSeconds`)
- [x] At `nextPayoutAt`: cash += pending, pending = 0, `PayoutReceived(amount, source)` to client, timer reset
- [x] `ShipNow` (C→S): pays pending now at 90% (10% fee), resets timer; ignored when pending is 0
- [x] `pendingBalance`/`nextPayoutAt` saved; a payout that came due while offline is paid on load
- [x] Ad spend is charged from pending first, then cash (so cash only moves on payouts)
- [x] Van: if the plot's facility model has `VanSpawn` + `VanDock` Attachments and `ReplicatedStorage/Vehicles/DeliveryVan` exists, a client-only van drives in `VAN_LEAD_SECONDS` (3s) before payout and leaves on payout
- [x] Dashboard: cash still between payouts; "Pending $X · next payout in Ns"; Ship Now button; on `PayoutReceived` cash counts up over 1s with a "+$X" pop (only on payouts; later also wholesale/creator results)
- [x] Verify payouts in Studio (passed)

**Payout verify steps:** Play → Reset save → cash stays $100 while "Pending" grows and "next payout in 30s" counts down → at 0, cash counts up with a green "+$X" pop and Pending resets to $0 → Ship Now with some pending: cash rises by 90% of it, timer restarts at 30s → Ship Now with $0 pending does nothing → turn ads on: Pending grows slower, cash doesn't drop → let Pending build, Stop, wait 30s+, Play: the pending amount is added to cash on join → (optional) add `VanSpawn`/`VanDock` Attachments to a facility model + a `DeliveryVan` model in ReplicatedStorage/Vehicles: van arrives 3s before payout and leaves on payout.

### Discontinue products
- [x] `DiscontinueProduct(skuId)` (C→S) → `ProductService.Discontinue`: frees the slot; leftover stock sells at `CLEARANCE_RATE` (50%) into pending
- [x] Blocked while a delivery is on the way (`delivery_pending`) and for the last product (`last_product`)
- [x] `data.launchedSKUs`: first launch gets startingStock; relaunch costs unlockCost again and starts at 0 stock. Reset to starters on rebirth
- [x] Products panel: two-click "Discontinue" (shows "Confirm? +$X" for 3s), success toast, "Relaunch" label in the shop
- [x] Verify in Studio (passed)

**Discontinue verify steps:** Play → Reset save → +$10,000 → Next tier → Discontinue on Basic Tee: first click shows "Confirm? +$X", wait 3s and it reverts → click twice: Tee disappears, toast "Discontinued · $X clearance added to Pending", Pending jumps by X, slots 1/3 → Restock Phone Case, then Discontinue it: "Wait for your delivery…" → Deliver now → launch Hoodie (Stock 10) → shop shows Basic Tee as "Relaunch · Free · no starting stock" → relaunch: Stock 0 → discontinue down to one product: "You can't discontinue your last product".

## Phase 2 — Progression
- [x] FacilityService: plot assignment, clone facility model on tier-up
  - Empty `Workspace/Plots` → 6 placeholder plots are generated; missing tier model → placeholder building (with `EntryPoint`, `VanDock`, `VanSpawn` Attachments)
  - Models are placed on the plot's top surface (real models: pivot at base centre, front facing the plot's LookVector)
  - Players spawn at their own plot
- [x] ~~Auto tier-up when this run's revenue crosses a threshold~~ — **replaced by the Move button (below)**
- [x] RebirthService: threshold gate ($1M this run), wipe run (Tee only, Garage, deliveries, launched list), cash reset to $100 and pending cleared, multiplier +0.5
- [x] Sell the Brand opens a confirm modal (multiplier change, what you keep incl. followers, what you lose); success toast
- [x] LeaderboardService: `stats.lifetimeRevenue` (never reset) → OrderedDataStore, refresh 60s, push top 20; skips unchanged writes, caches names, final push on leave
- [x] Basic LeaderboardPanel (left, collapsible, your row highlighted)
- [x] Dev tool: "Rebirth ready"
- [x] Verify in Studio (steps below)

### Grid building
- [x] Facility models have `BuildArea` + `Dock` parts (placeholders include both); 4-stud cells; grid size per tier in `Constants.GRID_SIZES`
- [x] `data.tiles[cellKey]` (1 concrete, 2 epoxy, 3 polished); fresh facilities start with 40% concrete from the front row back
- [x] `BuyTile` / `UpgradeTile`: $20/$60/$250/$1,000 per cell by tier; epoxy 3×, polished 8×
- [x] `shared/StationCatalog.lua` (approved price table): Shelf $800 ×1.9 each, Packing Table $300 ×1.5, Desk $1,000, Ring Light $500, Conveyor $250 (T3), Server Rack $50,000 (T4, max 3)
- [x] `data.placed` / `data.storage`; `PlaceItem` (storage first, free) / `MoveItem` / `SellItem` (50% refund); shared `BuildRules.CanPlace` checks bought cells, bounds, overlap, tier, premium
- [x] `Economy.Layout`: tile bonus (+2% per level of the lowest tile under a station), Packing Table at Dock +10%, linked Shelves +5% sell rate each, Conveyor chains link, slots = Shelves, staff seats = Desks, Ring Light followers/min, Server Racks
- [x] Payout cycle also reduced by Packing Tables (−1s each, with bonuses)
- [x] Starter kit (new players, old saves, rebirths): free Packing Table at the Dock + free Shelf beside it
- [x] Build mode: Build button → Stations / Decor / Floor / Style tabs; ghost preview (green/red) with cost; click to place, R rotate; click a placed item → Move / Sell; Q / right-click cancels (Esc also, if Roblox doesn't take it for its menu); only on your own plot
- [x] Facility Rating (concrete 1, epoxy 2, polished 3; points ÷ (cells × 2), max 100%) with a bar on the dashboard

### Tier move
- [x] Dashboard lists next-tier requirements (revenue ✓/✗, rating ✓/✗, cash ✓/✗); "Move to …" button appears when all are met
- [x] `MoveFacility`: spends `MOVE_COST` ($2K / $20K / $200K); the base expands — tiles and items keep their spots (shifted to stay lined up with the Dock), new cells unbought; Ops Computer moves to the back-centre; paint and brand name carry over
- [x] Auto tier-up removed from the tick loop

### Customization (cosmetic only)
- [x] `shared/DecorCatalog.lua`: Potted Plant, Palm, Poster, Couch, Rug; premium Neon Sign, Neon Strip, Gold Plant
- [x] `SetPaint` (walls / floor, 8 colours); walls = parts named "Wall…", floor = tile colour
- [x] `SetBrandName` (≤20 chars, `TextService` filtered, rejected on failure, 5s cooldown); shown on the facility `Sign` part and the van's `Sign` part
- [x] Premium decor: `PremiumDecor` gamepass or `DEVPRODUCT_PREMIUM_DECOR` (placeholder IDs)

### Other changes in this build
- [x] Restock cost = 40% × restockUnits × sellPrice for every product (derived in `ProductCatalog.lua`)
- [x] `data.followers` (starts 100); rebirth keeps 25% (min 100)
- [x] Dev tools: "Next tier" now moves for free; "Buy all tiles"
- [x] Verify in Studio (steps below)

**Grid verify steps:** Play → Reset save → Garage shows a floor grid (front rows concrete, back rows faint), a yellow Dock, a Packing Table and Shelf → Products header "Slots 1/1", Phone Case says "Needs a Shelf" → Build → Stations → Shelf ($800, after +$10,000) → green ghost on concrete, red on faint tiles → place → Slots 1/2, launch Phone Case → click the new Shelf → Move (R to rotate) → Sell (+$400) → Floor tab → click faint tiles to buy, click again to upgrade (Rating bar rises) → Style → paint walls/floor, set a brand name (appears on the sign) → "Buy all tiles" then epoxy a few → Rating ≥ 80% → "Rebirth ready" for revenue → Move button appears → Move: Storage Unit, stations in storage ("Free · 1 in storage") → re-place them.

**Earlier Phase 2 verify steps (plots, leaderboard, rebirth):** Play → you spawn on your own plot next to a grey "Garage" placeholder → dev "Next tier" → building becomes a blue "Storage Unit" and toast shows → "Rebirth ready" → over the next ticks it climbs to HQ (yellow) → "Sell the Brand" appears top-right → click once: "Confirm? Reset run · x1.5" (reverts after 3s) → click twice: toast "Brand sold! All revenue now x1.5", back to Garage + Basic Tee, cash kept, tier label shows x1.5 → Top Brands shows your name within 60s with your lifetime revenue → Stop/Play: still x1.5 and the leaderboard entry is kept.

### UI cleanup
- [x] Shared `Theme.lua` (colours, fonts, cards, buttons, bars); every panel uses it
- [x] Dashboard rebuilt as Stats + Facility cards (no text floating over the world); payout progress bar
- [x] Products panel pinned top-right above the toolbar; Top Brands bottom-left, collapsed; DEV tools collapsed
- [x] Top Brands is a button that opens a centred panel above all other UI (was hidden behind the Stats card)
- [x] Sell prices shown up front: popup "Sell for $X", cards "Sells back for 50%", Floor tab lists upgrade refunds
- [ ] Verify layout in Studio at 1280×720 and 1920×1080; send screenshots of anything still messy

### Soft-lock fixes (playtest feedback)
- [x] `SellTileUpgrade`: refund 50% of an epoxy/polished upgrade ("Sell upgrades" tool in the Floor tab); concrete can't be sold
- [x] Emergency restock: fully stuck players get their cheapest restock free
- [x] Restock reserve replaces the warning: tiles, stations, decor, launches and moving can't take cash below the cheapest restock; Stats card shows spendable cash
- [x] Phase 4: small-screen / mobile scaling (see Phase 4 below)

## Later
- [ ] Tier 4 Flagship Store — retail storefront station where walk-in customers visit and buy directly, bonus revenue on top of online sales (reuse the disabled walk-in customer code / `ReplicatedStorage/Customers`)
- [x] Expand `ProductCatalog` to 15 SKUs

## Phase 2.5 — Economy Depth (after Progression, before Monetization)
Built — see CLAUDE.md → "Phase 2.5" for the rules.

### Big number formatting
- [x] `src/shared/NumberFormat.lua`: 3 significant digits + suffix: K, M, B, T, Qa, Qi, then aa, ab … az, ba … (no upper limit)
- [x] Client uses it everywhere cash, revenue, costs or $/sec are shown (client `Format.lua` delegates to it)
- [x] Cash stays a plain number, no cap; NaN/inf replaced with 0 (and warned) before saving; leaderboard values capped at 2^53

### Customer & order feedback
- [x] `OrderPlaced(skuId, units, revenue)` fired when an order is accepted
- [x] Client order cards "Order packed · [name] · [product] ×N · +$X" under the top toast, one at a time, queue max 5 (oldest dropped)
- [x] ~~Walk-in customers~~ — disabled (sales are online); code kept behind `CUSTOMERS_ENABLED`
- [x] Random events per player every 60–180s via `EventFired(eventId, payload)`, state in `data.events`:
  - [x] BulkOrder: one in-stock SKU's next order is a big ×10 order (capped by stock)
  - [x] Viral: +1 free ad level on all SKUs for 30s
  - [x] SupplierDelay: next restock's delay ×2
- [x] Verify in Studio

### Dock parcels & shipping (replaces walk-in customers)
- [x] Client parcel pile on the Dock part: neat grid, sized from `pendingBalance` on a log scale (max 40 boxes)
- [x] Payout: van (DeliveryVan model or built-in placeholder) arrives 3s early; parcels fly into the van (~1s); van drives off; then the cash count-up plays; pile clears
- [x] Ship Now plays the same sequence immediately (van rushes in if it isn't there)
- [x] Order cards kept
- [x] Verify in Studio

### Order queue
- [x] `OrderService.Tick` (replaces `ProductService.Tick`): one order per stocked SKU per tick holding that tick's units (sell-rate carry kept) into `data.orderQueue` `{ id, skuId, units, total, type, expiresAt }`, max 10 (excess counts as missed)
- [x] Normal orders expire after 60s (missed); `AcceptOrder(id)` checks + deducts stock, adds total to pending (→ Dock parcels) and fires `OrderPlaced`; `DeclineOrder(id)`
- [x] Special orders (8/10/12/15% by tier): Rush (+50%, expires when the next van leaves, declining/expiring −2% followers), Bundle (2 stocked SKUs, +25%, T2+), Return (accept refunds 50% of a recent order from pending then cash; decline/ignore −1% followers; T2+)
- [x] BulkOrder event → one big Normal order (×10 units, gold border)
- [x] Staff role CustomerService ($2,000, $1/s, Desk, max 2, T1): auto-accepts up to 3 Normal orders per tick each; never special orders
- [x] Phone tabs Orders | Inbox, badge on each; Orders show countdown bars ("Ships on next van" on Rush)
- [x] Toasts for missed Rush / ignored Return; Studio dev buttons Rush / Bundle / Return order
- [x] Verify in Studio

### Ops Computer
- [x] `OpsComputer` station (2×2, free, max 1): auto-placed in every facility (starter kit, rebirth, tier move); movable, not sellable or storable; ProximityPrompt "Manage Business" (only the owner's prompt is enabled)
- [x] Full-screen OpsUI: Staff, Ads, Inventory, Products, Analytics (revenue/min over last 10 min, top 3 SKUs, orders missed, Top Brands)
- [x] Hire/fire, ad levels, restock, launch and discontinue moved into OpsUI; old Products / Staff / Top Brands panels removed. HUD: Stats + Facility cards, Build (bottom centre), Phone (bottom right)
- [x] Physical Top Brands board (top 10, SurfaceGui both sides) between the plot rows near spawn
- [x] Verify in Studio

### Physical stock (Shelves)
- [x] Placed Shelves have `assignedSku` and `level` (1 Wire 20 space, 2 Metal 45 for $500, 3 Pallet Rack 100 for $4,000 at T3+); `AssignShelf(uid, skuId)` (only while that shelf holds none of its product), `UpgradeShelf(uid)`
- [x] unitSize: Tee 1, Phone Case 0.5, Candle 1, Hoodie 2, Sneakers 2, Fragrance 0.5, Smartwatch 0.25; max stock = Σ capacity ÷ unitSize (`Economy.MaxStock`); stock + reserved + incoming counts against it
- [x] Restock rejected if it doesn't fit (`no_room`); the UI offers "Only room for X — restock X?" (cost scales per unit); no shelf → can't launch or restock
- [x] Launching uses an empty Shelf (auto-assigned); product slots = Shelves; discontinue empties its Shelves; a Shelf holding stock can't be sold or reassigned
- [x] Stored Shelves keep level and product; the starter Shelf is set to Basic Tee; old saves migrate
- [x] Client fills your Shelves with `ReplicatedStorage/ProductModels/<skuId>` or coloured boxes sized by unitSize, label "Product · n/max · Level"; updates every snapshot
- [x] Ops Computer Inventory tab: stock/max bar per product, Shelves list with product picker and upgrade button
- [x] Verify in Studio

### Playtest fixes (orders, van, inbox)
- [x] Orders only use stock not already promised to queued orders (Rush/Bundle/Bulk can't show stock you don't have); cards whose stock ran out show "Not enough stock"
- [x] Parcel pile = one box per unit packed (`data.parcels`) with a count label; the van takes exactly those
- [x] One van: restocks wait for the next van visit, crates fly from the van to the Shelf, then parcels are loaded; Inventory shows "coming on the van in X"
- [x] Wholesale-held stock leaves the Shelves and sits on a pallet at the Dock; creator deals send 1–3 samples from stock
- [x] Inbox locked until ads reach 10K people (bigger creators need more reach); Phone explains how to unlock; Ads tab shows reach
- [x] Customer rate depends on ads, followers, Facility Rating, linked Shelves, Marketers and reputation; orders of 1–3 units at T1 (bigger per tier); ~5.5 orders/min for a new Basic Tee business; ad cost scaled with demand
- [x] Customer ceiling per business: orders/min level off toward 8/16/32/64 by tier × follower multiplier; ads pay per customer (cheaper near the ceiling); Ops → Ads shows customers vs ceiling
- [x] Verify in Studio

### Facility Rating sources
- [x] Rating = Floors 50% + Decor 25% (appeal per item vs a tier target) + Operations 25% (stocked Shelves, Shelves linked to a Packing Table)
- [x] Facility card shows "Floors x/50 · Decor x/25 · Operations x/25"; Build shop decor cards show "+N appeal"
- [x] Verify in Studio

### Base expansion (playtest)
- [x] Tier move keeps tiles and placed items and expands the grid around them
- [x] Ops Computer placed at the middle of the back wall, or as far back as the floor allows; starter floor's partial row fills from the centre
- [x] Parcel pile / pallet / parked van rebuilt on the new Dock after a move (parcels no longer stuck in the middle of a bigger base)
- [x] Verify in Studio

### Staff
- [x] `data.staff = { [role] = count }`; `shared/StaffCatalog.lua` (hireCost, wagePerTick, max, unlockTier):
  Packer $1,000 / $0.50/s / max 3 / T1 · Marketer $1,500 / $1/s / max 3 / T1 · Buyer $20,000 / $10/s / max 1 / T3 · Manager $150,000 / $25/s / max 1 / T4
- [x] Effects via `Economy`: Packer −20% supply delay and −2s payout each; Marketer +15% sell rate each; Manager +25% revenue; Buyer auto-restocks empty products (separate from the AutoRestock gamepass)
- [x] Hiring needs a free Desk seat, the tier, and cash above the restock reserve; `FireStaff` removes one, no refund
- [x] Wages charged every tick in `AdSpendService.Tick` (pending first, then cash); dashboard income includes wages
- [x] Staff resets on rebirth
- [x] Staff tab in the Ops Computer
- [x] Verify in Studio

### Phone: followers, creator offers, wholesale deals
- [x] `data.followers` (start 100, min 1) → sell rate × `1 + log10(followers/100) × 0.3`, clamped 0.5–4.0 (`Economy.FollowerMultiplier`)
- [x] `InboxService`: first message 20s after joining, then every 40–120s; max 4 pending; unanswered expire after 45s (not saved); Server Racks: +1 max and −15% interval each
- [x] `shared/CreatorPool.lua`: generated handles, follower counts (Small 1K–50K T1+, Mid 50K–1M T2+, Big 1M+ T3+), buyer names, message wording
- [x] CreatorOffer: ask FreeStock / CashFee / None, paid on accept (fees respect the restock reserve); resolves 20–60s later with the approved odds; scams 12.5% / 10% / 10% always dud (−5% / −8% / −15%); Big bad also halves that SKU's sell rate for 5 min (`data.badRep`)
- [x] Scam tells (cash upfront, round follower count, "guaranteed results", no product) only in scam messages; `isScam` never sent to the client
- [x] WholesaleDeal (Warehouse+): units 0.6–1.5× restock size at 1.3–2.0× price, 90–180s deadline; accepting moves stock into `inventory.reserved`; deliveries keep filling it; success pays straight to cash (`PayoutService.Award`, money pop) +3% followers; failure returns stock, −6% followers; can't discontinue a product with a deal
- [x] Accepted deals saved in `data.deals` and resolved after rejoining; rebirth clears deals and bad reputation
- [x] Remotes `InboxUpdated` (feed) / `InboxRespond(id, accepted)`
- [x] PhoneUI bottom-right: badge, buzz + slide-in on new offers, newest first, Accept / Ignore, time left, green/red outcome notes
- [x] Followers shown on the Stats card; Ops Computer Inventory shows reserved units
- [x] Verify in Studio

## Phase 3 — Monetization
### Credits (second currency)
- [x] `data.credits`; earned: 5 per facility move, 25 per Sell the Brand, daily login streak 2/3/4/5/6/8/10 (UTC day, missing a day resets); bought in Robux packs 50/150/500 (dev products, `CREDIT_PACKS`)
- [x] Credits buy: instant delivery of restocks on the way (2/4/8/16 per delivery by tier, skips the van), premium decor per item (Neon Sign 30, Neon Strip 30, Gold Plant 60), brand sign styles (Minimal 15, Retro 20, Neon Blue 25, Gold 40; facility sign + van). **Never** cash, multipliers or revenue boosts
- [x] Ops Computer → Store tab; Credits on the Stats card; toasts for earned/daily Credits
- [x] Verify in Studio
### Loans (unlocked with Credits)
- [x] One-time unlocks: Small (10 Credits, 5 min of current income), Medium (40, 15 min, T2+), Large (120, 40 min, T3+); at least $500
- [x] One loan open at a time; flat 15% fee; auto-repaid as 25% of every van payout (and Ship Now) until cleared; "Repay now" from cash
- [x] Loaned money is plain cash (the restock reserve already applies)
- [x] Sell the Brand blocked while a loan is open (`loan_open`); loan shown on the Stats card
- [x] Verify in Studio
### Gamepasses / dev products
- [x] GamepassService: cache ownership on join, live-update on purchase
- [x] AutoRestock gamepass hooks into tick (restock when stock == 0 and incoming == 0)
- [x] PremiumAdReach gates ad level 3 (pressing + past level 2 opens the purchase prompt)
- [x] DevProductService.ProcessReceipt — idempotent via PurchaseIds saved in the player's data; PurchaseGranted only after the save succeeds
- [x] Store tab lists passes and boosts (placeholder ids show "isn't set up yet")
- [x] Studio dev tools: +100 Credits, Toggle passes, Next day
- [x] VIP Brand Pack (renamed from VIP HQ Skin): black-and-gold facility trim at every tier, gold van, gold "VIP" head tag; cosmetic only
- [x] Verify in Studio

## Phase 3.5 — Own brand, not dropshipping (built — test with PLAYTEST.md section P)
Packing stays automatic; AutoRestock gamepass and Buyer staff stay the automated restock path.
### Own-brand products (Product Launch)
- [x] Empty Shelf ProximityPrompt "Launch product" → product type → quality (Budget / Standard / Premium) → name (≤24 chars, TextService-filtered)
- [x] `inventory[skuId].quality`, `.customName`; name in order toasts, reviews, shelf labels
- [x] Budget: restock 0.7×, price 0.75×, star odds down · Premium: restock 1.5×, price 1.5×, star odds up, reviews 1.5× followers
- [x] Change quality later for 50% of unlock cost; existing stock sells at its old quality until gone
### Customer stars
- [x] Each order rolls 1–5★ (1★ 30%, 2★ 30%, 3★ 25%, 4★ 10%, 5★ 5%); Premium moves 10 pts 1★→4–5★ (Budget reverse); followers up to 10 more pts (full at 1M); perks add 5★ odds
- [x] Total × 0.8 / 0.9 / 1.0 / 1.25 / 1.5 by stars; accepted 4–5★ orders leave a review: 4★ +0.3%, 5★ +0.6% of followers (min 1, ×1.5 Premium), review gains capped at +3% of followers per minute
- [x] Declining: no penalty except Rush; remove the Return decline penalty
- [x] CustomerService auto-accepts only 3★+ Normal orders
### Phone
- [x] Home = Brand Feed (followers, recent reviews, creator outcomes); apps Storefront (orders), DMs (creator offers), Retail (T3+), Store (Credits/loans/passes, moved from the Ops Computer)
### Retail Placement (replaces WholesaleDeal)
- [x] T3+: a store offers to carry one SKU for 10 min; passive sales 0.5× its sell rate from your stock, store keeps 30%; not counted toward the customer ceiling
- [x] Bad reputation on that SKU during the contract → store drops it, −5% followers
- [x] Remove WholesaleDeal, `inventory.reserved` and the Dock pallet
### Hiring at Desks
- [x] Empty Desk ProximityPrompt "Post Job" → pick role → 3 candidates (name, speed 0.8–1.2×, wage scaled) → hire; reroll costs 5% of the role's hire cost
- [x] Staff sit at their Desk; occupied Desk prompt fires them; staff stored per desk
### Restock at Shelves
- [x] Shelf ProximityPrompt "Restock [product name]" (full/partial, instant delivery with Credits)
### Ops Computer / Phone split
- [x] Ops Computer keeps only Analytics and Ads
### Save Layout / Rebuild
- [x] Save placed items + tile levels per tier; after Sell the Brand, "Rebuild Layout" re-buys and places what you can afford, in order
### Founder Perks
- [x] On Sell the Brand pick 1 of 3 random perks; perks stack across rebirths and persist
- [x] Verify in Studio (PLAYTEST.md section P)

## Phase 4 — UI Polish
- [x] Ad levels (0–3, level 3 locked without gamepass) — Ops Computer → Ads
- [x] InventoryPanel with restock buttons + incoming timer (done in Phase 1)
- [x] Leaderboard — Ops Computer → Analytics + world Top Brands board
- [x] Rebirth confirm modal (shows "You keep X followers")
### Mobile / touch
- [x] Touch detection + screen helpers in `Theme` (IsTouch, ViewSize, Compact, TouchReserve, OnResize); minimum UI scale 0.8 on touch
- [x] Prompts: tutorial says "tap the prompt" / "tap" on touch ("press X" on gamepad); Build hints have no keyboard keys on touch; Shelf / Desk / Ops prompts are tappable (Roblox default)
- [x] Build ghost on touch: tap to aim (starts mid-screen), tap again or Place/Buy to confirm, Rotate and Cancel buttons, tap an item for Move / Sell; panel clear of the jump button
- [x] Phone on narrow screens: fits the height, clear of the jump button; Phone button bottom centre on touch; Facility card collapses on phones
- [ ] Verify with Studio's device emulator, iPhone and a small Android (PLAYTEST.md section U)

## Phase 8 — Art pass (code-built part models — see ART.md)
- [x] Preview harness: `tools/artpreview` renders the builders without Studio
- [x] Group 1 — Facilities: Garage, Storage Unit, Warehouse, HQ (BuildArea, Dock, VanSpawn/VanDock, Sign + BrandGui)
- [ ] Checkpoint 1 screenshots (ART.md checklist 1)
- [x] Group 2 — Stations: Shelf (Wire / Metal / Pallet Rack look different), PackingTable, Desk + chair + monitor, RingLight, Conveyor, ServerRack, OpsComputer
- [ ] Checkpoint 2 screenshots
- [x] Group 3 — Delivery van + gold VIP van
- [ ] Checkpoint 3 screenshots
- [x] Group 4 — Product models for all 15 SKUs
- [ ] Checkpoint 4 screenshots
- [x] Group 5 — Decor items
- [ ] Checkpoint 5 screenshots
- [x] Playtest fixes: pivots (van in the ground, desk, ring light, server rack, decor), Garage wall flicker, HQ tree material, hire/restock no longer teleports you, couch + rug colours, conveyors follow their chain and light up when linked with boxes riding them, Packers walk and work, shake rarer + toggle
- [ ] Verify the playtest fixes (PLAYTEST.md section X)
- [ ] Later: World (plots, road, board, lighting), HUD polish, meshes from the ART.md wishlist

## Phase 7 — Feel (built — test with PLAYTEST.md section V)
- [x] Sounds (ids in `shared/Sounds.lua`): payout cha-ching sized by payout, order ding, phone buzz, creator good/bad, tier-up fanfare, Sell the Brand fanfare, purchase click, build place/sell, error buzz
- [x] Settings → Sound: Master + SFX volume, saved; every sound respects it
- [x] Camera shake on van payouts over 10× your average; confetti + banner on tier-up and Sell the Brand
- [x] Number pops on cash, followers and rating
- [x] Nothing plays more than once per 0.2s
- [ ] Verify in Studio (PLAYTEST.md section V) — listen to each sound and swap any you don't like in `shared/Sounds.lua`

## Phase 6 — Onboarding (built — test with PLAYTEST.md section T)
- [x] Guided first 5 minutes, one step at a time with an arrow/highlight on the thing to click: restock the Shelf, accept an order, watch the van, buy a floor tile, answer a creator DM (forced safe Small creator), launch a second product on a new Shelf
- [x] One-line hustle tip per step; skippable; progress in `data.tutorialStep`; replayable from Settings
- [x] Existing saves skip it automatically; Dev Reset save plays it like a new save
- [x] Starting cash $1,000 covers every tutorial purchase
- [ ] Verify in Studio (PLAYTEST.md section T)

## Phase 5 — Launch Prep
- [x] Replace DataService internals with ProfileStore (session locking) — same DataService API; PlayerData_v1 saves migrate once, then never written
- [ ] Verify the save system in Studio (PLAYTEST.md section S)
- [ ] Replace placeholder gamepass/dev product IDs
- [x] Catalog expanded to 15 products (restockShare, orderUnits fields); creator shipments and retail sales ship on the van
- [x] Balance pass: restock share 30% (Jacket 20%), orders up to 4/5/6/8 units, Shelf $400 ×1.6, tiles $10/$50/$200/$800, move $1K/$12K/$120K, tier goals $4K/$40K/$400K, Sell the Brand $2.5M (model: ~30/34/35/35 min per tier)
- [ ] Verify catalog, shipments and balance feel in Studio (PLAYTEST.md sections Q and R)
