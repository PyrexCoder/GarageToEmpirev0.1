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
- [x] RebirthService: threshold gate ($1M this run), wipe run (Tee only, Garage, deliveries, launched list), keep cash and pending, multiplier +0.5
- [x] Sell the Brand needs a second click to confirm ("Confirm? Reset run · x1.5"); success toast
- [x] LeaderboardService: `stats.lifetimeRevenue` (never reset) → OrderedDataStore, refresh 60s, push top 20; skips unchanged writes, caches names, final push on leave
- [x] Basic LeaderboardPanel (left, collapsible, your row highlighted)
- [x] Dev tool: "Rebirth ready"
- [ ] Verify in Studio (steps below)

### Grid building (new design — replaces auto tier-up; not built yet, open questions in CLAUDE.md)
- [ ] Each facility tier model has a `BuildArea` part and a `Dock` part; grid of 4-stud cells over BuildArea (placeholders get both)
- [ ] `data.tiles[cellKey] = level` (0 unbought, 1 concrete, 2 epoxy, 3 polished); Tier 1 starts with 40% of cells at level 1
- [ ] `BuyTile` / `UpgradeTile` remotes; cost scales by tier and level
- [ ] `src/shared/StationCatalog.lua`: Shelf (+1 SKU slot), PackingTable (−1s payout cycle, floor 10s), Desk (1 staff seat), RingLight (+followers/min), Conveyor (T3), ServerRack (T4); each has cost, footprint, tierUnlock
- [ ] `data.placed = { { itemId, cell, rotation } }`; `PlaceItem` / `MoveItem` / `SellItem` (50% refund) remotes; server checks bought cells, footprint fits, no overlap
- [ ] Tile level under a station: +2% per level to that station's effect
- [ ] Adjacency (in `Economy.lua`): PackingTable touching Dock +10%; Shelf touching a PackingTable +5% sell rate
- [ ] SKU slots = Shelf count (replaces `TIER_SLOTS`); staff cap = Desk count (Phase 2.5 staff)
- [ ] Conveyor (T3): a Shelf connected to a PackingTable through a chain of Conveyors counts as adjacent
- [ ] ServerRack (T4): +1 max inbox messages and −15% inbox interval each, max 3
- [ ] RingLight: +followers/min by tier (T1 5, T2 20, T3 80, T4 300), written to `data.followers` now
- [ ] Starter kit: new players and every rebirth get 1 free Shelf + 1 free PackingTable pre-placed next to the Dock
- [ ] Client build mode: toggle button; click to place; click a placed item to Move or Sell; Esc exits; only inside your own plot
- [ ] Price table (costs, footprints) — proposed, awaiting approval

### Tier move
- [ ] "Move to <next facility>" button appears when ALL are true: this run's revenue ≥ threshold, Facility Rating ≥ 80%, cash ≥ move cost (`Constants.MOVE_COST`, ~40% of threshold)
- [ ] Moving spends the cash; all stations and decor go to `data.storage` (re-place free); new facility starts at 40% concrete; paint and brand name carry over

### Customization (cosmetic only)
- [ ] `shared/DecorCatalog.lua`: plants, posters, couches, neon signs, rugs; placed on the grid with the same Place/Move/Sell remotes, `cosmetic = true`
- [ ] `data.paint = { walls, floor }` + `SetPaint` remote
- [ ] `data.brandName` (max 20 chars, `TextService:FilterStringAsync`, rejected if filtering fails) + `SetBrandName`; shown on the facility sign and delivery van (SurfaceGui)
- [ ] `data.unlockedDecor[itemId]`; premium decor sets unlock via gamepass/dev product (placeholder IDs in Constants)

### Rebirth changes
- [ ] Tiles, placed items and storage reset to the starter kit; decor unlocks, paint and brand name are kept

**Verify steps (current build):** Play → you spawn on your own plot next to a grey "Garage" placeholder → dev "Next tier" → building becomes a blue "Storage Unit" and toast shows → "Rebirth ready" → over the next ticks it climbs to HQ (yellow) → "Sell the Brand" appears top-right → click once: "Confirm? Reset run · x1.5" (reverts after 3s) → click twice: toast "Brand sold! All revenue now x1.5", back to Garage + Basic Tee, cash kept, tier label shows x1.5 → Top Brands shows your name within 60s with your lifetime revenue → Stop/Play: still x1.5 and the leaderboard entry is kept.

## Phase 2.5 — Economy Depth (after Progression, before Monetization)
Design only — not built yet. See CLAUDE.md → "Phase 2.5 design" for the rules.

### Big number formatting
- [ ] `src/shared/NumberFormat.lua`: 3 significant digits + suffix: K, M, B, T, Qa, Qi, then aa, ab … az, ba … (no upper limit)
- [ ] Client uses it everywhere cash, revenue, costs or $/sec are shown (client `Format.lua` delegates to it)
- [ ] Cash stays a plain number, no cap; guard against NaN/inf before saving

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
- [ ] GamepassService: cache ownership on join, live-update on purchase
- [ ] AutoRestock gamepass hooks into tick (restock when stock == 0 and incoming == 0)
- [ ] PremiumAdReach gates ad level 3
- [ ] DevProductService.ProcessReceipt — idempotent via receipt-id memo

## Phase 4 — UI Polish
- [ ] AdSpendSlider (0–3, level 3 locked without gamepass)
- [x] InventoryPanel with restock buttons + incoming timer (done in Phase 1)
- [ ] LeaderboardPanel
- [ ] Rebirth confirm modal — must show "You keep X followers" once followers exist (Phase 2.5)

## Phase 5 — Launch Prep
- [ ] Replace DataService internals with ProfileService (session locking)
- [ ] Replace placeholder gamepass/dev product IDs
- [ ] Balance pass on ProductCatalog numbers
