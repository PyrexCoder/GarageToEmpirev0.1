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
- [x] New players start with Basic Tee + Phone Case, ads off; Garage has 2 slots
- [x] Ads pause (no charge) while a product is out of stock
- [x] Tier-up toast ("Upgraded to Storage Unit! 3 product slots")
- [x] Smooth cash ticker between 5s server updates (display only, snaps to server value)
- [x] Low-stock warning: stock text + Restock button turn orange when < `LOW_STOCK_SECONDS` of sales left and nothing incoming
- [ ] Verify the adjustments above in Studio (Reset save first)

**Verify steps:** Play → Reset save → both products show "Ads off" and an Earning $/s → cash counts up smoothly → turn ads on, let a product sell out → its ad label says "paused" and the green total drops by only that product's sales → near sell-out, stock text and Restock go orange → dev "Next tier" → toast "Upgraded to Storage Unit! 3 product slots".

## Phase 2 — Progression
- [ ] FacilityService: plot assignment, clone facility model on tier-up
- [ ] Auto tier-up when lifetime revenue crosses threshold
- [ ] RebirthService: threshold gate, wipe run, keep cash, bump multiplier
- [ ] LeaderboardService: OrderedDataStore, refresh 60s, push top 20

## Phase 2.5 — Economy Depth (after Progression, before Monetization)
Design only — not built yet. See CLAUDE.md → "Phase 2.5 design" for the rules.

### Big number formatting
- [ ] `src/shared/NumberFormat.lua`: 3 significant digits + suffix: K, M, B, T, Qa, Qi, then aa, ab … az, ba … (no upper limit)
- [ ] Client uses it everywhere cash, revenue, costs or $/sec are shown (client `Format.lua` delegates to it)
- [ ] Cash stays a plain number, no cap; guard against NaN/inf before saving

### Customer & order feedback
- [ ] `CustomerService` (server). `ProductService.Tick` reports sales to it
- [ ] Server→Client `OrderPlaced(skuId, revenue)` fired for every unit sold
- [ ] Client toast "New order · [customer name] · +$X" (random display-only names, throttled on the client)
- [ ] If the player's facility model has an `EntryPoint` Attachment: client spawns a simple NPC that walks in and despawns (client-only visual, capped count)
- [ ] Random events per player every 60–180s, broadcast via Server→Client `EventFired(eventId, payload)`:
  - [ ] BulkOrder: one random in-stock SKU sells 10x on the next tick, once (still capped by stock)
  - [ ] Viral: 30s of +1 free ad level on all SKUs (no ad cost)
  - [ ] SupplierDelay: the next restock's supply delay is doubled
- [ ] Event state lives in `data.events` so `Economy.lua` and the UI see it

### Staff
- [ ] `data.staff = { [role] = count }` in `PlayerDataSchema`
- [ ] `src/shared/StaffCatalog.lua`: role → name, hireCost, wagePerTick, max, unlockTier, effect
  - [ ] Packer: −20% supply delay each, max 3
  - [ ] Marketer: +0.15 sell-rate multiplier each, max 3
  - [ ] Buyer: auto-restock (same rule as the gamepass), max 1, Tier 3+
  - [ ] Manager: +25% all revenue, max 1, Tier 4
- [ ] Wages deducted every tick in `AdSpendService.Tick` (cash floors at 0, like ads)
- [ ] Client→Server `HireStaff(role)` → `StaffService.Hire` validates tier, max count, cash
- [ ] Staff effects go through `Economy.lua` so shown $/sec stays correct
- [ ] AutoRestock gamepass stays its own always-on path; Buyer is a separate check (both skip SKUs with incoming stock, so no double restock)
- [ ] Staff UI: hire buttons with cost, wage/s, count/max, locked-tier label

## Phase 3 — Monetization
- [ ] GamepassService: cache ownership on join, live-update on purchase
- [ ] AutoRestock gamepass hooks into tick (restock when stock == 0 and incoming == 0)
- [ ] PremiumAdReach gates ad level 3
- [ ] DevProductService.ProcessReceipt — idempotent via receipt-id memo

## Phase 4 — UI Polish
- [ ] AdSpendSlider (0–3, level 3 locked without gamepass)
- [x] InventoryPanel with restock buttons + incoming timer (done in Phase 1)
- [ ] LeaderboardPanel
- [ ] Rebirth confirm modal

## Phase 5 — Launch Prep
- [ ] Replace DataService internals with ProfileService (session locking)
- [ ] Replace placeholder gamepass/dev product IDs
- [ ] Balance pass on ProductCatalog numbers
