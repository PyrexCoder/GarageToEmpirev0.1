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
- [ ] Verify in Studio (steps below)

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
- [x] `MoveFacility`: spends `MOVE_COST` ($2K / $20K / $200K), everything to storage, new facility at 40% concrete; paint and brand name carry over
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
- [ ] Verify in Studio (steps below)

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
- [ ] Phase 4: small-screen / mobile scaling

## Later
- [ ] Expand `ProductCatalog` to ~15 SKUs (2–4 per tier) so Tier 4 shelves stay useful

## Phase 2.5 — Economy Depth (after Progression, before Monetization)
Design only — not built yet. See CLAUDE.md → "Phase 2.5 design" for the rules.

### Big number formatting
- [x] `src/shared/NumberFormat.lua`: 3 significant digits + suffix: K, M, B, T, Qa, Qi, then aa, ab … az, ba … (no upper limit)
- [x] Client uses it everywhere cash, revenue, costs or $/sec are shown (client `Format.lua` delegates to it)
- [x] Cash stays a plain number, no cap; NaN/inf replaced with 0 (and warned) before saving; leaderboard values capped at 2^53

### Customer & order feedback
- [ ] `CustomerService` (server). `ProductService.Tick` reports sales to it
- [ ] Server→Client `OrderPlaced(skuId, units, revenue)` batched: one message per SKU per tick that sold
- [ ] Client toast "New order · [customer name] · +$X" (random display-only names); toasts queue and show one at a time, queue capped at 5 (drop oldest)
- [ ] If the player's facility model has an `EntryPoint` Attachment: client spawns a simple NPC that walks in and despawns (client-only visual, capped count)
- [ ] Random events per player every 60–180s, broadcast via Server→Client `EventFired(eventId, payload)`:
  - [ ] BulkOrder: one random in-stock SKU sells 10x on the next tick, once (still capped by stock)
  - [ ] Viral: 30s of +1 free ad level on all SKUs (no ad cost)
  - [ ] SupplierDelay: the next restock's supply delay is doubled
- [ ] Event state lives in `data.events` so `Economy.lua` and the UI see it

### Staff
- [ ] `data.staff = { [role] = count }` in `PlayerDataSchema`
- [ ] `src/shared/StaffCatalog.lua`: role → name, hireCost, wagePerTick, max, unlockTier, effect
  - [ ] Packer: −20% supply delay and −2s payout cycle each, max 3
  - [ ] Marketer: +0.15 sell-rate multiplier each, max 3
  - [ ] Buyer: auto-restock (same rule as the gamepass), max 1, Tier 3+
  - [ ] Manager: +25% all revenue, max 1, Tier 4
- [ ] Wages deducted every tick in `AdSpendService.Tick` (cash floors at 0, like ads)
- [ ] Client→Server `HireStaff(role)` → `StaffService.Hire` validates tier, max count, cash
- [ ] Client→Server `FireStaff(role)` → removes one, no refund, wages stop from the next tick
- [ ] Staff resets on rebirth
- [ ] Staff effects go through `Economy.lua` so shown $/sec stays correct
- [ ] AutoRestock gamepass stays its own always-on path; Buyer is a separate check (both skip SKUs with incoming stock, so no double restock)
- [ ] Staff UI: hire/fire buttons with cost, wage/s, count/max, locked-tier label

### Phone: followers, creator offers, wholesale deals
- [ ] `data.followers` (start 100). Sell-rate multiplier `1 + log10(followers/100) * 0.3`, clamped 0.5–4.0, in `Economy.lua` (applied by `ProductService.Tick`); followers never below 1
- [ ] `InboxService` (server): new message every 40–120s, max 4 pending, unanswered messages expire after 45s
- [ ] `src/shared/CreatorPool.lua`: generated creator names + follower counts. Buckets: Small 1K–50K (T1+), Mid 50K–1M (T2+), Big 1M+ (T3+)
- [ ] CreatorOffer fields: creatorName, creatorFollowers, skuId, askType (FreeStock units | CashFee | None), isScam (server only), tells
- [ ] Wholesale payouts and creator results pay straight to cash via `PayoutService.Award` (money pop), not pending
- [ ] Scam rate at generation: Small 12.5%, Mid 10%, Big 10%. Scams always resolve as a dud with the follower loss (Big: bad outcome)
- [ ] Accept pays the ask (stock or cash) up front, then resolves after 20–60s:
  - [ ] Small: 60% modest (+2–5% of creator followers), 15% viral (+15–25%), 25% dud (0; scam: −5% your followers)
  - [ ] Mid: 70% modest, 10% viral, 20% dud (0; scam: −8%)
  - [ ] Big: 75% good, 5% viral, 20% bad (−15% followers + SKU `badRepUntil = now + 300`, halving its sell rate)
- [ ] Scams carry 1–2 tells (asks cash upfront, round follower numbers, "guaranteed results", no product mentioned); non-scams never use those phrases
- [ ] WholesaleDeal (T3+): buyerName, skuId, units, pricePerUnit (1.3–2.0x sellPrice), deadlineAt
- [ ] Accept reserves stock (`inventory[skuId].reserved`, not sellable); new deliveries keep topping up the reservation until the deadline. At deadline: reserved ≥ units → payout + followers +3%; otherwise release the stock, followers −6%
- [ ] Persistence: accepted creator deals and accepted wholesale deals are saved and resolve on return (like restocks); deadlines that passed while offline resolve on load. Unanswered inbox messages are not saved
- [ ] Rebirth keeps 25% of followers (min 100): "you sold the brand, the audience goes with it; you keep your founder following"
- [ ] Remotes: `InboxUpdated` (S→C), `InboxRespond(messageId, accepted)` (C→S)
- [ ] PhoneUI bottom-right: buzz + slide-in on new message; newest-first list; card = sender, follower count, offer, tells as normal text (no scam label), Accept / Ignore
- [ ] Outcomes post back as follow-up messages ("@creator posted your Hoodie — +2,400 followers" / "@creator called it a scam — −900 followers")
- [ ] Dashboard shows followers with NumberFormat suffixes

## Phase 3 — Monetization
### Credits (second currency)
- [ ] `data.credits`; earned: 5 per facility move, 25 per Sell the Brand, small daily login reward; bought in Robux packs (dev products)
- [ ] Credits buy: instant restock delivery (skip supplyDelay, cost scales by tier), premium decor, brand sign styles. **Never** cash, multipliers or revenue boosts
### Loans (unlocked with Credits)
- [ ] One-time unlocks: Small (10 Credits, up to 5 min of current income), Medium (40 Credits, 15 min, T2+), Large (120 Credits, 40 min, T3+)
- [ ] One loan open at a time; flat 15% fee; auto-repaid as 25% of every payout until cleared
- [ ] Loaned money is plain cash (the restock reserve already applies)
- [ ] Sell the Brand blocked while a loan is open
### Gamepasses / dev products
- [ ] GamepassService: cache ownership on join, live-update on purchase
- [ ] AutoRestock gamepass hooks into tick (restock when stock == 0 and incoming == 0)
- [ ] PremiumAdReach gates ad level 3
- [ ] DevProductService.ProcessReceipt — idempotent via receipt-id memo

## Phase 4 — UI Polish
- [ ] AdSpendSlider (0–3, level 3 locked without gamepass)
- [x] InventoryPanel with restock buttons + incoming timer (done in Phase 1)
- [ ] LeaderboardPanel
- [x] Rebirth confirm modal (shows "You keep X followers")

## Phase 5 — Launch Prep
- [ ] Replace DataService internals with ProfileService (session locking)
- [ ] Replace placeholder gamepass/dev product IDs
- [ ] Balance pass on ProductCatalog numbers
