# Build Order

## Phase 0 — Boot & Data (do first)
- [x] InitServer creates all Remotes in ReplicatedStorage/Remotes at boot
- [x] DataService: Load on join, Save on leave, autosave 120s, BindToClose
- [x] Schema merge so new fields don't break old saves
- [ ] Verify: join → leave → rejoin keeps cash  *(needs Studio run — see steps below)*
- [x] `rojo build -o build.rbxl` succeeds

**Verify steps:** publish the place, enable Game Settings → Security → "Enable Studio Access to API Services", Play → note `[DataService] Loaded <name> (cash=…)` → let it run ~30s so starter sales/ad spend change cash → Stop (look for `Saved <name> on leave (cash=X)` or `Saved <userId> on shutdown (cash=X)`) → Play again → `Loaded` shows the same X and `new=false`.

## Phase 1 — Core Loop
- [ ] ProductService.BuySKU with tier + slot-count gating
- [ ] Tick loop (5s heartbeat) → AdSpend cost, then sales revenue
- [ ] InventoryService.Restock with real `task.delay` supply delay
- [ ] Stock-out = zero sales (no negative stock)
- [ ] DashboardController renders cash, per-SKU stock/incoming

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
