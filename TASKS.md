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
- [ ] Verify in Studio (steps below)

**Verify steps:** Play → Products panel shows Basic Tee with stock 20 → after it sells out, Stock turns red and cash only drops (ads) → press Restock → "+25 on the way · next in 0:30" counts down → stock goes up by 25 → set ads with −/+ and watch the cost label change → "Launch a product" shows Phone Case as "No free slots" (Garage has 1 slot) → press Restock, Stop before it arrives, Play again → the delivery still arrives.

## Phase 2 — Progression
- [ ] FacilityService: plot assignment, clone facility model on tier-up
- [ ] Auto tier-up when lifetime revenue crosses threshold
- [ ] RebirthService: threshold gate, wipe run, keep cash, bump multiplier
- [ ] LeaderboardService: OrderedDataStore, refresh 60s, push top 20

## Phase 3 — Monetization
- [ ] GamepassService: cache ownership on join, live-update on purchase
- [ ] AutoRestock gamepass hooks into tick (restock when stock == 0 and incoming == 0)
- [ ] PremiumAdReach gates ad level 3
- [ ] DevProductService.ProcessReceipt — idempotent via receipt-id memo

## Phase 4 — UI Polish
- [ ] AdSpendSlider (0–3, level 3 locked without gamepass)
- [ ] InventoryPanel with restock buttons + incoming timer
- [ ] LeaderboardPanel
- [ ] Rebirth confirm modal

## Phase 5 — Launch Prep
- [ ] Replace DataService internals with ProfileService (session locking)
- [ ] Replace placeholder gamepass/dev product IDs
- [ ] Balance pass on ProductCatalog numbers
