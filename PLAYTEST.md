# Studio Playtest — Phase 2.5 + Phase 3

## Setup
1. `git pull origin main`, `rojo serve`, connect the Rojo plugin in Studio.
2. Game Settings → Security → **Enable Studio Access to API Services** = On (needed for saving).
3. Play → orange **DEV** button (top right) → **Reset save** → Stop → Play. Start every section from here unless it says otherwise.
4. Keep the **Output** window open. Any red error text is a fail for the step you were on.

**Since Phase 3.5** the Ops Computer only has Ads and Analytics. Where an older step says Ops → Inventory / Products / Shelves, use the **Shelf's prompt**; Ops → Staff → the **Desk's prompt**; Ops → Store → **Phone → Store**. Wholesale (F4) is replaced by Retail (P15).

**Since Phase 6** new saves start with **$1,000** and the tutorial (section T); older steps that quote $500 mean $1,000. To skip the tutorial while testing other sections: Settings (top right) → Skip tutorial.

**Since the balance pass** (section R) move goals are $4K / $40K / $400K, move costs $1K / $12K / $120K and Sell the Brand needs $2.5M; older steps that quote $5K / $2K / $1M mean these.

**Report back like this:** `B3 FAIL — saw X instead of Y` (plus any red Output text). You only need to list fails; say "all others pass".

---

## A. Start state and HUD
| ID | Do | Pass | Fail |
|---|---|---|---|
| A0 | Look at the whole screen | Nothing overlaps: left cards, bottom-centre Build, bottom-right Phone, small orange DEV button top-right. No empty-box symbols anywhere (requirements use coloured dots, close buttons say X) | Overlapping panels, empty boxes |

| ID | Do | Pass | Fail |
|---|---|---|---|
| A1 | Join after Reset save | Cash $1,000. Left: Stats card (cash, pending + van bar, Ship Now, income, followers 100, Credits) and Facility card (Garage, rating bar) | Missing card, cash ≠ $500, red Output |
| A2 | Look at the Facility card | Rating ~35% with "Floors 10/50 · Decor 0/25 · Operations 25/25" | Rating 20%, no breakdown line |
| A3 | Look at your facility | Packing Table at the yellow Dock, Shelf beside it full of blue boxes labelled "Basic Tee · 20/20 · Wire", Ops Computer centred behind them | Anything missing, Ops Computer in a corner, empty shelf |
| A4 | ~4s after joining | Toast "Daily reward: +2 Credits (day 1 streak)"; Stats card shows 2 Credits | No toast or 0 Credits |
| A5 | Walk toward the road between the plot rows (x = 60) | "Top Brands" board, readable from both sides | No board |

## A2. Layout
| ID | Do | Pass | Fail |
|---|---|---|---|
| U1 | Click DEV | Compact 2-column grid grouped Money / Progress / Orders & events / Save, scrolls if it doesn't fit | Long single column running off screen |
| U2 | Open Build, then open the Phone | Build closes when the Phone opens (and the reverse) | Both open and overlapping |
| U3 | Open Build | Panel sits right of the Stats/Facility cards and doesn't cover them; hint text doesn't run into the tabs | Covers the Facility card |
| U4 | Make the Studio window smaller | Whole HUD shrinks to fit (down to 70%); Build hover label and click popup still appear next to the mouse | UI cut off, popup far from the mouse |

## B. Orders (Phone → Orders)
| ID | Do | Pass | Fail |
|---|---|---|---|
| B1 | Wait 1 minute, open the Phone | ~3–5 order cards for 1–3 Basic Tees, blue countdown bars (red under 10s); badges on the Phone button and the Orders tab | 10+ orders a minute, orders for 4+ units, no badges |
| B2 | Don't accept anything for 2 min | Queued units never add up to more than 20 (the shelf stock) | An order for stock you don't have |
| B3 | Accept one order | Card disappears, "Order packed · … · +$X" toast, shelf boxes/label drop, boxes appear on the Dock with "N parcels" matching the units | Parcel count ≠ units accepted, stock unchanged |
| B4 | Let one order run out | Disappears after 60s; Ops → Analytics "Orders missed" goes up | Stays forever, missed count unchanged |
| B5 | DEV **Rush order** | Red RUSH card, "Ships on next van", no bar, phone buzzes | Countdown bar, no buzz |
| B6 | Let the Rush miss the van | Toast "A Rush order missed the van: −2% followers"; followers drop | No toast, no drop |
| B7 | DEV **Return order** → Refund | Pending (or cash) drops by the refund | Nothing changes |
| B8 | DEV **Event now** until "Bulk order!" | Gold-bordered BULK ORDER card | No card, normal border |

## C. Van, parcels and restocks
| ID | Do | Pass | Fail |
|---|---|---|---|
| C1 | Accept 2–3 orders, watch the Dock | Van drives in ~3s before the "van in Xs" timer ends, parcels fly into it, it drives off, cash counts up | Van never comes, parcels stay, cash jumps before van leaves |
| C2 | With 0 parcels and nothing on order | No van trip | Empty van comes and goes |
| C3 | Accept orders until stock ~5 → Ops → Inventory → restock | Button offers "Only room for 15 — restock 15?"; click twice; about $72 charged; "+15 coming on the van in X" | Full restock accepted past shelf space |
| C4 | Wait for that van | Wooden crates fly from the van to the Shelf, then parcels load; shelf fills | Stock appears before the van, no crates |
| C5 | Ship Now (with pending) | Van rushes in, parcels load, cash counts up at 90% | Nothing happens |

## D. Shelves and products
| ID | Do | Pass | Fail |
|---|---|---|---|
| D1 | DEV **+$10K** → Build → place a Shelf | "Empty Shelf · Wire" label | No label |
| D2 | Ops → Products → launch Phone Case | Takes the empty Shelf, fills with pink boxes, "Phone Case · …/40 · Wire" | "No empty Shelf" error |
| D3 | Ops → Inventory → Shelves → Upgrade ($500) | Shelf becomes Metal, max rises to 45 space | No change |
| D4 | Try to reassign or sell a Shelf holding stock | Toast "Sell that Shelf's stock first" | It works |
| D5 | Build → click the Ops Computer | Popup shows Move only (no Sell); moving it keeps the prompt working | Sell button, prompt broken |

## E. Ops Computer, ads and ceiling
| ID | Do | Pass | Fail |
|---|---|---|---|
| E1 | Walk to the Ops Computer, press E | Full-screen panel: Staff, Ads, Inventory, Products, Analytics, Store | Nothing opens, missing tab |
| E2 | Ads tab | Reach line, "Customers: X orders/min · ceiling 8/min", orders/min per product | Missing lines |
| E3 | Both products at max ads, wait 2 min | About 8 orders/min total, not 20+ | 15+ orders/min |
| E4 | Analytics tab after a few minutes | Revenue chart, top 3 products, orders missed, Top Brands list | Blank chart, red Output |

## F. Phone inbox (DMs today)
| ID | Do | Pass | Fail |
|---|---|---|---|
| F1 | Open Phone → Inbox on a fresh save | "Nobody knows your brand yet… 10K people (now X)" | Offers arrive with no ads |
| F2 | Run ads until reach passes 10K (~3 min at level 2) | ~20s later a creator offer arrives asking for samples | No offer after 10K |
| F3 | Accept it | Stock drops by the sample count | Stock unchanged |
| F4 | DEV **Next tier** ×2 (Warehouse), **Message now** until a wholesale deal → Accept | Stock leaves the Shelf; purple "Wholesale: N held" pallet by the Dock | Stock stays on the shelf, no pallet |

## G. Staff
| ID | Do | Pass | Fail |
|---|---|---|---|
| G1 | Place a Desk → Ops → Staff → hire Customer Service | Normal orders get accepted automatically; Rush/Return stay | Specials auto-accepted, nothing accepted |
| G2 | Hire a Packer | "van in Xs" cycle is 2s shorter | No change |

## H. Facility Rating and build
| ID | Do | Pass | Fail |
|---|---|---|---|
| H1 | Build → Decor tab | Cards show "+N appeal"; premium items say "Unlock in Ops Computer → Store (N Credits)" | Missing text |
| H2 | Place 5 Potted Plants | Decor rises 5 per plant up to 25/25 | No change |
| H3 | Let Basic Tee sell out | Operations drops, rating falls | Rating unchanged |

## I. Tier move (expanding base)
| ID | Do | Pass | Fail |
|---|---|---|---|
| I1 | With items placed and parcels on the Dock: DEV **Next tier** | Bigger building; your tiles and items keep the same layout relative to the Dock; new floor unbought; Ops Computer at back-centre; toast "+5 Credits" | Items in storage/lost, Ops in a corner |
| I2 | Check the Dock right after | Parcel pile is on the new Dock, not in the middle of the base | Boxes floating in the middle |
| I3 | Next van, then repeat I1–I2 up to HQ | Van parks outside the new Dock each time; parcels load | Parcels fly into the building |

## J. Sell the Brand (rebirth)
| ID | Do | Pass | Fail |
|---|---|---|---|
| J1 | DEV **Rebirth ready** → Sell the Brand | Modal lists what you keep (followers, Credits, name, paint, sign style, decor unlocks) and "+25 Credits" | No modal |
| J2 | Confirm | Back to Garage starter kit, cash $500, x1.5 multiplier, toast "+25 Credits · Sold the brand", Credits kept | Credits reset, cash kept |

## K. Credits (Phase 3)
| ID | Do | Pass | Fail |
|---|---|---|---|
| K1 | DEV **Next day** | Toast right away "Daily reward: +3 Credits (day 2 streak)"; Credits +3. Press again: day 3, +4 | Nothing happens |
| K2 | DEV **+100 Credits** → Ops → Store | Sections: Credits (streak), credit packs, Loans, Sign styles (with previews), Premium decor, Gamepasses, Boosts | Missing section |
| K3 | Click "Buy with Robux" on a pack | Toast "isn't set up yet (placeholder id)" | Nothing / red Output |
| K4 | Restock a product → Inventory → "Deliver now · 2 Credits" | Stock goes onto the Shelf immediately; 2 Credits spent | Waits for van, no charge |
| K5 | Store → Sign styles → buy Retro | Building sign turns dark red with yellow text; next van's sign matches; switching back to Classic is free | No change, charged twice |
| K6 | Store → unlock Gold Plant (60) → Build → Decor | Gold Plant placeable, +8 appeal | Still locked |

## L. Loans
| ID | Do | Pass | Fail |
|---|---|---|---|
| L1 | Store → Small loan → Unlock (10 Credits) | Row changes to "Borrow $X" | Stays locked |
| L2 | Borrow → click again to confirm | Cash +$X (≥ $500); Stats card "Loan: $Y left" (Y = X × 1.15) | No cash, no loan line |
| L3 | Try another loan | "Repay current loan first" | Second loan allowed |
| L4 | Wait for a van payout | Count-up is 25% smaller; loan left goes down by that 25% | Full payout, loan unchanged |
| L5 | DEV **Rebirth ready** → Sell the Brand | Toast "Pay off your loan first" | Rebirth goes through |
| L6 | Store → Repay now | Loan line disappears | Still owing |

## M. Gamepasses (via DEV Toggle passes)
| ID | Do | Pass | Fail |
|---|---|---|---|
| M1 | Ops → Ads → press + at level 2 (passes off) | Toast about Premium Ad Reach | Level 3 set |
| M2 | DEV **Toggle passes** | Store shows passes "Owned"; ad level 3 works; new order totals double | Not owned, no effect |
| M3 | (VIP Brand Pack, same toggle) | Black-and-gold trim around the building; gold "VIP" tag above your head; next van is gold | Missing any of the three |
| M4 | Let a product sell out (AutoRestock on) | It restocks itself | Stays empty |
| M5 | DEV **Toggle passes** again | Trim, tag and gold van go away; ad level 3 blocked again | Stuck on |

## N. Saving
| ID | Do | Pass | Fail |
|---|---|---|---|
| N1 | With a restock on the way, a loan open, Credits, placed decor → Stop → Play | Cash, Credits, loan, stock, the delivery, layout, sign style all kept | Anything reset |
| N2 | Output after Stop | "[DataService] Saved … on leave" and no red errors | Save errors |

## P. Phase 3.5 — own brand, stars, retail, desks, perks
| ID | Do | Pass | Fail |
|---|---|---|---|
| P1 | DEV **+$10K** → Build → place a Shelf → walk up to it | Prompt "Launch product" (E). Screen lists "Put one of your products here" and "Launch a new product" | No prompt, or prompt on other players' shelves |
| P2 | Choose Phone Case → Premium → type "Glow Case" → Launch | Shelf label "Glow Case · 20/40 · Wire"; the Shelf's prompt now says "Restock Glow Case" | Name missing, label shows "Phone Case" |
| P3 | Wait for orders → Phone → Orders | Cards show a coloured "x/5" chip and your product names; 4/5 and 5/5 say "will leave a review" | No chip, catalog names |
| P4 | Accept a 4/5 or 5/5 order | Toast shows "4/5" or "5/5"; Phone → Feed shows the review with "+N followers"; followers go up | No review, no follower gain |
| P5 | Decline a Normal order, then DEV Next tier → **Return order** → Decline | Followers unchanged both times. A declined Rush still costs 2% | Followers drop on Normal/Return |
| P6 | Basic Tee's Shelf → Relaunch: pick Budget, name "Cheap Tee" → Relaunch as Budget · Free → click again | Name changes everywhere; "N Standard units sell first" while old stock remains; price per unit drops to 0.75× after | Stock converted instantly, name unchanged |
| P7 | Shelf screen on a stocked Shelf | Stock bar, Restock (partial asks to confirm), Deliver now (with a restock on the way), Upgrade, Empty Shelf (when it holds none), Discontinue | Missing actions |
| P8 | Place a Desk → prompt "Post Job" → Packer → See candidates | 3 candidates with names, speed % and wage | No prompt, empty list |
| P9 | Reroll | $50 charged, 3 new candidates | Free, or same list |
| P10 | Hire one | Figure sits at the Desk with "Name · Packer" above; prompt says "Manage Name"; van cycle shorter | Nobody at the desk |
| P11 | Try to sell that Desk in Build | Toast "Someone works at that Desk — let them go first". Prompt → Fire works | Desk sold with staff |
| P12 | Hire Customer Service at another Desk | Only Normal orders rated 3/5+ get auto-accepted | Low-rated or special orders auto-accepted |
| P13 | Ops Computer | Only Ads and Analytics tabs; product names in Ads | Old tabs still there |
| P14 | Phone app bar | Feed, Orders, DMs, Retail, Store. Store opens the Store screen. Badges on Orders / DMs / Retail | Missing apps |
| P15 | DEV Next tier to Warehouse → **Message now** until a store offer (Phone jumps to Retail) → Accept | "In stores now" card with a timer; "Sold N" rises, stock drops, parcels grow | No sales |
| P16 | DEV **Rebirth ready** → Sell the Brand | Modal mentions Founder Perks and Rebuild; after confirming, a "Pick a Founder Perk" window with 3 choices | No picker |
| P17 | Pick one (Head Start if offered) | Toast "Founder Perk: …"; Head Start adds a free empty Shelf | Picker stays, no effect |
| P18 | Facility card → "Rebuild saved layout · N items" → DEV +$10K → click | Your old Garage layout is re-bought; toast "Rebuilt N items" | Nothing placed |
| P19 | Stop → Play | Product names, quality, hires (still at their desks), perks and reviews kept | Anything reset |

## T. Tutorial (Phase 6)
Needs **Enable Studio Access to API Services** on — with it off every Play is a brand-new save, so the tutorial always starts.

**Old save first** (do T1 before T2, or you'll lose the old save to Reset):
| ID | Do | Pass | Fail |
|---|---|---|---|
| T1 | With a save made **before** this update: pull, `rojo serve`, Play | No tutorial card. Output "[DataService] Loaded … new=false". Cash, products, layout as before | Tutorial card shows, progress lost |
| T2 | Settings (top right, DEV is left of it) | Window: "Getting started · Finished or skipped" + **Replay tutorial** | No Settings pill, or it says "On step 1" |
| T3 | Replay tutorial | Card "GETTING STARTED · 1/6", toast "Tutorial restarted…". A **Next step** button is on the card (replays only) | No card |
| T4 | Press Next step until done (or Skip tutorial twice) | Card goes away; Skip shows "Tutorial skipped. Replay it any time from Settings." | Card stuck |

**Fresh save** — DEV **Reset save** (it restarts the tutorial like a new player; no need to Stop):
| ID | Do | Pass | Fail |
|---|---|---|---|
| T5 | Look at the screen | Cash $1,000. Tip card top right: "1/6 · Restock your shelf", tip "No stock, no sales…", 6-segment bar. Gold arrow + glow over your Shelf. Shelf label "Basic Tee · 8/20". No "Next step" button | Card missing, shelf full (20/20), Next button shows |
| T6 | Walk to the Shelf, press E | Shelf screen opens; gold ring + arrow on the Restock button ("Only room for 12 — restock 12?") | Ring somewhere else |
| T7 | Click Restock twice | ~$44 charged; card → "2/6 · Take your first order", "Every brand starts with one sale." Ring on the **Phone** button; an order appears within 5s | Step doesn't advance, no order |
| T8 | Open Phone | Ring on the **Orders** app, then on the newest order's **Accept**. If no order was waiting when step 2 began, the tutorial adds a 4/5 one ("will leave a review"). The tip card sits left of the Phone | Card covers the Phone |
| T9 | Accept | Card → "3/6 · Ship it"; gold arrow over the yellow Dock with parcels on it | — |
| T10 | Wait for the van | Van loads, drives off, cash counts up. Card shows "Paid. That's the loop…" with segment 3 green, then moves to "4/6 · Grow the floor" | Step 4 appears before the van leaves |
| T11 | Follow the ring: Build → Floor → "Buy / upgrade tiles" → click a faint tile | Ring moves Build > Floor tab > tiles card, then disappears while the tool is on. Buying one tile ($10) → "5/6 · Answer your first DM" | Ring on the "Done" button or the selected tab |
| T12 | (DM step) | Within 5s the Phone buzzes and opens on DMs: a creator with 4K–15K followers, "No charge, I just like the product", asks "1× Basic Tee (sample)". Ring on Accept. No round follower number, no "guaranteed" | No DM (the inbox is still reach-locked), scam tells |
| T13 | Accept (or Decline — both count) | Card → "6/6 · Launch product #2": "Open Build, go to Stations, pick Shelf…". After the next van + 20–60s, Feed: "@… posted your Basic Tee — +N followers" (always a good result) | Scam / dud result |
| T14 | Build → Stations → Shelf ($400) → place it | Card text switches to "Walk to your new Shelf, press E…"; gold arrow over the new Shelf | Arrow on the old Shelf |
| T15 | Press E → ring on the first **Choose** (Stickers) → then on **Launch · $150** → Launch | "Launched!" toast, then "Tutorial done. You're in business. Now build the empire." Card and arrows gone | Can't afford it ("keep cash for restocks") |
| T16 | Cash check: Reset save, go through again but accept only the one order step 2 needs, and in T15 pick **Snapback Hat ($400)** (the priciest Garage product) | Launch still affordable (Stats card still shows ≥ $90 kept for restocks) | "You need to keep enough cash for a restock" |
| T17 | Reset save → at step 3 Stop → Play | Card resumes at 3/6 (progress saved) | Back to 1/6 or gone |
| T18 | Reset save → Skip tutorial (click twice) | "Tutorial skipped…" toast, card and arrows gone; Settings says "Finished or skipped" | Card comes back |

## U. Mobile / touch (Phase 4)
Studio → **Test** tab → **Device** (emulator) → pick an **iPhone** (e.g. iPhone X or iPhone SE) in **landscape**, then Play. Repeat with the **smallest Android phone** in the list. Clicks act as taps in the emulator. Settings → Skip tutorial first unless the step says otherwise.
| ID | Do | Pass | Fail |
|---|---|---|---|
| U1 | Look at the whole screen | Touch mode is on: **Phone** button sits bottom centre just right of **Build**, not in the bottom-right corner (that's the jump button's). Thumbstick bottom-left doesn't cover the Stats card's Ship now button. Settings pill top right | Phone button in the corner (touch not detected — tell me), anything cut off |
| U2 | Facility card | Collapsed: tier, "Tier 1 · x1.0 · More", rating bar. Tap the title row: breakdown + move requirements appear, "Less"; tap again to hide | Full card runs off the bottom |
| U3 | Open the Phone | Panel fits between the bottom and the top bar, left of the jump button (its app bar isn't under the jump button). Orders / DMs / Store apps all tappable; list scrolls | Panel top cut off, apps under the jump button |
| U4 | Walk to the Shelf | Roblox's tap prompt "Restock Basic Tee" shows; tapping it opens the Shelf screen; X closes it | Prompt not tappable |
| U5 | Build → Floor → Buy / upgrade tiles | Cards hide; a bar shows Cancel and "Buy Concrete $10"; a green/red tile ghost sits mid-screen with the cost label beside it | Nothing happens, no ghost |
| U6 | Tap a faint tile, then tap it again | First tap moves the ghost exactly under where you tapped (not a row off); second tap buys it. Tapping the bar button also buys. Dragging turns the camera without buying | Buys on the first tap, drags buy tiles |
| U7 | Cancel → Stations → Shelf | Bar: Rotate · "Shelf · $400" · Cancel. Rotate turns the ghost; place it with a second tap or the button | Rotate missing, can't place |
| U8 | Cancel, then tap a placed Shelf | Move / Sell popup next to your finger | Popup far away or missing |
| U9 | Build panel with no tool | Right end stops before the jump button; Stations / Decor / Floor / Style tabs all tappable | Cards under the jump button |
| U10 | Settings → Replay tutorial | Card top right, narrower. Step text says "**tap the prompt**" (step 1) and "**tap**" (step 4). Open the Phone: the card hides and the gold ring stays on the button to press; close the Phone: card is back | "press E", card over the Phone |
| U11 | Step 4 on touch | Ring: Build → Floor tab → tiles card → the bar's **Buy** button | Ring stuck on a hidden card |
| U12 | Ops Computer, Store, Desk hiring, Sell the Brand modal | Windows fit the screen; X closes; content scrolls | Buttons off screen |
| U14 | Replay tutorial, walk to the Shelf, open it | Tip card hides while the Shelf screen is open (ring + arrow still on Restock); comes back when you close it | Card covers the Restock button |
| U15 | Step 6 world arrow over the new Shelf | Arrow sits above the "Empty Shelf · Wire" label, pointing down at it; label readable | Arrow on top of the label text |
| U16 | Open the Phone (compact screen) | Panel top stays below the DEV / Settings pills | Pills sit on the phone's header |
| U17 | Walk into a Shelf from every side, jump onto its boards | You bump into it like a solid block; you can't get between the frames or under a board | Character wedged inside |
| U18 | Stand on an empty floor spot, Build → Shelf → place it right where you stand | You're moved out to the front of the plot, not trapped inside | Stuck in the new Shelf |
| U13 | Switch back to desktop (Device off) | Layout as before: Phone button bottom-right, full Facility card, click-to-place Build | Touch layout on desktop |

## V. Feel — 2-minute check (Phase 7)
Sound on. Settings → Skip tutorial first (or Reset save → Skip). Have the DEV panel open.
| ID | Do (~time) | Pass | Fail |
|---|---|---|---|
| V1 | Accept an order (0:10) | Soft bell ding; cash doesn't pop (it's pending) | Silence |
| V2 | DEV **Rush order** twice quickly (0:15) | Phone buzzes with a notification sound | No sound |
| V3 | Wait for the van (0:45) | Cha-ching as the cash counts up; green "+$X" and the cash number bumps | No sound, pop before the van leaves |
| V4 | Restock on the Shelf screen (1:00) | Purchase click; cash pops red "−$X" | No pop |
| V5 | Phone → Store → Small loan **Unlock · 10 Credits** with fewer than 10 Credits (fresh save has 2) | Short error buzz + "Not enough Credits" toast | Silent fail |
| V6 | Build → Floor → buy a tile, then Sell upgrades on it after upgrading | Thud on buy/upgrade, rating pops "+1%"; recycle sound on sell | — |
| V7 | DEV **+$10K** ×3, then **Ship now** after 3+ normal vans with a big pending (DEV Bulk order via Event now helps) | Big cha-ching with coins; if it's 10× your usual van, the camera shakes briefly | Shake on every payout |
| V8 | Settings → Sound: SFX to 0%, accept an order | Silent. Master back up doesn't help while SFX is 0; set SFX 100%, Master 30%: quieter ding. Stop → Play: levels kept | Sound still plays at 0% |
| V9 | DEV **Next tier** (1:40) | Fanfare + party horn, confetti falls, "WELCOME TO THE STORAGE UNIT" banner for ~3s | No banner |
| V10 | DEV **Rebirth ready** → Sell the Brand → confirm (2:00) | Fanfare + applause, confetti, "BRAND SOLD · All revenue now x1.5" banner, then the perk picker | — |
| V11 | Hire Customer Service, let it auto-accept several orders in one tick | One ding, not a burst | Machine-gun dings |
| V12 | (Anytime) creator DM result (Message now → accept → wait) | Bright sting on "posted your…", low decline tone on a scam/dud; followers pop | — |

## W. Art pass (Phase 8)
Output on Play: `[ArtLibrary] Installed N models (M already there, kept)` with no warnings. Screenshots per group are listed in ART.md → Screenshot checklist.
| ID | Do | Pass | Fail |
|---|---|---|---|
| W1 | Reset save, look at the Garage, then DEV Next tier ×3 | White walls, black portal and header beam with your sign on it, blue Dock with a black edge, apron with two white bay lines. Garage: rolled door, oak joists, windows. Storage Unit: black roll-up door, black pilasters, oak band inside. Warehouse: glass band up top, black columns + trusses, pendant lights, oak slat wall. HQ: glass walls with black mullions, white roof edge, oak canopy + light line, planters with trees, blue glow behind the sign | Grey boxes (art didn't install), sign floating |
| W2 | Build → Style → wall paint | Only the white wall surfaces change (HQ: the low base) | Trim, glass or posts repainted |
| W3 | Place one of each station; upgrade a Shelf to Metal and (Warehouse) Pallet Rack | Wire = black wire rack, Metal = white frame + oak shelves, Pallet Rack = black uprights, blue beams, pallets; product sits on every level | Same model at every level, boxes floating |
| W4 | Hire at a Desk | Staff figure sits in the black office chair facing the monitor | Figure inside the desk |
| W5 | Ops Computer prompt | "Manage Business" still opens | No prompt |
| W6 | Van at each tier; set a brand name; DEV Toggle passes | White van with blue stripe parks on the apron, brand on both sides; VIP: gold van, black trim | Van inside the building, no sign |
| W7 | Stock a few products | Each shows as its own shape on the boards (folded tees, candle jars, sneakers…), flush on the board | Floating or sunk into the board |
| W8 | Place every decor item | Snake plant, palm, easel print, sofa, rug, neon "#", floor light strip, gold planter with tree; nothing overlaps neighbouring cells badly | — |

## X. Art playtest fixes
| ID | Do | Pass | Fail |
|---|---|---|---|
| X1 | Wait for a van | Wheels on the apron, whole van visible; brand on both sides | Sunk into the ground |
| X2 | Place a Desk, a Ring Light, a Server Rack (HQ) and every decor item | Desk at desk height with chair; Ring Light upright on its tripod; Server Rack fills exactly its 1×2 tiles; plants upright in their pots | Anything sunk, on its side or half a tile off |
| X3 | Build → click a Shelf → Move → place it elsewhere | Moves; you stay where you are unless it lands on you (then you step out beside it) | Can't select it, or you're sent to the Dock |
| X4 | Garage from outside, walk around the corners and front | No flickering between the black posts / header and the white walls; windows clean | Stripes flicker |
| X5 | HQ planters | Green tree crowns on light-oak planters | Trees look like wood |
| X6 | Hire a Packer at a Desk | You stay at the Desk; no one sits there; a figure in a blue apron with "Name · Packer" walks the floor | You're teleported to the Dock |
| X7 | Accept orders with a Packer and a Packing Table | The Packer walks to the Shelf, picks up a box, packs it at the Table (~1s, box turns kraft), carries it to the Dock and drops it on the pile; walks around Shelves, not through | Walks through items, stands still |
| X8 | Restock, wait for the van (with a Packer) | Crates are left at the Dock and the Packer carries them to the Shelf | Crates fly in as well |
| X9 | Warehouse: Shelf → 3 Conveyors in a line → Packing Table | Conveyors line up along the chain, their rail lights turn blue; accepting an order sends a box along the rollers to the Table (a Packer then takes it to the Dock) | Conveyors face the wrong way, lights stay dark |
| X10 | Add a Conveyor that turns a corner, and one that doesn't reach a Table | The corner piece becomes a ball table; the unconnected chain's lights stay dark | — |
| X11 | Build → click a Couch (and a Rug) | Popup has 8 colour swatches; picking one recolours the cushions/rug; kept after Stop → Play | No swatches |
| X12 | Play a few minutes | The camera only shakes on a payout at least 10× your usual van (with a "Huge payout!" toast); Settings → Camera shake Off stops it | Random shakes |

## Y. Second playtest fixes + Founder Perk rolodex
| ID | Do | Pass | Fail |
|---|---|---|---|
| Y1 | Build → click the starter Shelf, the starter Packing Table and the Ops Computer (stand right next to them too) | Move / Sell popup each time (Ops Computer: Move only); no Shelf/Ops window opens while Build is on; prompts come back after Done | Nothing happens, or the Shelf / Ops window opens |
| Y2 | Wait for a van | It drives in and parks with its wheels on the road/apron, not hovering | Floating |
| Y3 | No Packers. Warehouse: Shelf → Conveyors → Packing Table, accept an order | The box rides the rollers, turns kraft at the Table, then hops onto the Dock pile (the pile grows when it lands) | The box vanishes at the Table |
| Y4 | Hire a Packer, accept orders | Arms reach forward under the box; at the Dock the box is set down onto the pile and stays there until the van takes it | Arms behind the back; box vanishes at the Dock |
| Y5 | HQ: Build → Style → Wall paint | The thick roof edge changes colour with the low walls | Roof edge stays white |
| Y6 | HQ from the road | Both planter trees stand in front of the entrance canopy, crowns fully visible | Crowns cut by the canopy |
| Y7 | Place a Rug and a Neon Strip | Both visible on top of the floor tiles | Rug missing |
| Y8 | Build → Decor → a locked premium item (Neon Strip) | Toast "Premium: unlock in Phone > Store (30 Credits)" and the Store opens | Mentions the Ops Computer |
| Y9 | Walk up to a Couch (no Build) | Prompt "Colour: Charcoal"; E recolours it ("Colour changed"), next press the next colour; Build popup swatches work too | No prompt / nothing changes |
| Y10 | DEV **Perk rolodex** | Three cards flip like a rolodex and stop one by one, with rarity colours (Basic grey, Rare blue, Epic purple, Legendary gold shimmer) and a sound per flip; Keep buttons only after all three land | Static cards |
| Y11 | Keep a card | Toast "Rare Fast Couriers · −2s van cycle"; the rolodex closes; DEV Perk rolodex again shows "You have: …" with the total | Picks fail |
| Y12 | DEV +100 Credits, open the rolodex, Redeal | 10 Credits spent, three new cards spin in | No change / free |
| Y13 | Keep Angel Investor, Side Hustle or Head Start | Cash / Credits / free Shelves arrive right away | Nothing until next run |
| Y14 | Old save with perks from before (e.g. 2× Creator Network) | They show as "+20% creator deal success" in "You have" | Lost or doubled |

## S. Save system (ProfileStore, Phase 5)
Needs **Enable Studio Access to API Services** on (a published place). Do S1 **before** pulling the update.
| ID | Do | Pass | Fail |
|---|---|---|---|
| S1 | On the old version: Play, note cash, Credits, a product name and your tier → Stop | Output "[DataService] Saved … on leave" | — (setup) |
| S2 | `git pull origin main`, `rojo serve`, Play | Output "[ProfileStore]: Roblox API services available - data will be saved", then "[DataService] Migrated <you> from PlayerData_v1 (cash=…)". Cash, Credits, product names, tier, layout, staff all as in S1 | Fresh save, missing progress, red errors |
| S3 | DEV **+$10K** → Stop → Play | "[DataService] Loaded …" with **no** "Migrated" line; the extra $10K is still there | Old S1 cash comes back (migrated twice) |
| S4 | DEV **Reset save** → Stop → Play | Fresh start ($500), no "Migrated" line | Old progress comes back |
| S5 | Turn API access **off** → Play | Output "Roblox API services unavailable - data will not be saved" and "Loaded … saving=false"; the game plays normally | Kicked, or errors |
| S6 | Turn API access back on → Play | The save from S4 loads (API-off play didn't touch it) | Reset or wrong data |

## Q. Catalog (15 products) and shipments
| ID | Do | Pass | Fail |
|---|---|---|---|
| Q1 | Empty Shelf → Launch a new product | Stickers ($150) and Snapback Hat ($400) at Tier 1; Water Bottle and Tote Bag need Storage Unit; Headphones and Jacket need Warehouse; Gaming Chair and Luxury Watch Collection need HQ | Missing products |
| Q2 | Launch Stickers | Orders for 3–12 stickers at a time; a Wire shelf holds 200 | 1–3 per order |
| Q3 | DEV Next tier ×3 → launch Gaming Chair | Wire shelf label "…/2", orders are always 1 chair | More than fits |
| Q4 | Run ads past 10K reach → accept a creator DM that asks for product | Stock drops right away; pink ribboned boxes on the Dock; label "… · N for creators"; Feed "packed for @…" | Stock unchanged, no boxes |
| Q5 | Wait for the van | Pink boxes load with the rest; Feed "Shipped N× … to @…"; the creator's result arrives 20–60s after that | Result before the van |
| Q6 | Get a DM asking for more than your free stock (or queue orders for all of it) | Accept is grey: "Need X in stock" | Accept works |
| Q7 | At Warehouse, accept a Retail offer | Violet boxes appear on the Dock as the store sells ("… · N for stores") and leave on the van | Stock drops with no boxes |

## R. Balance feel (no DEV cash)
Play from **Reset save** without DEV money tools; note the time at each step.
| ID | Do | Pass | Fail |
|---|---|---|---|
| R1 | Garage → Storage Unit | Roughly 20–35 min; you can afford a second and third Shelf ($640, $1,024) along the way | Stuck with no way to earn, or done in under 10 min |
| R2 | Order sizes | Tier 1 orders are 1–4 units (Stickers 3–12) | Mostly single units |
| R3 | Restock costs | Basic Tee full restock (25) costs $90; Jacket feels cheaper to restock for its price | Old prices ($120) |
| R4 | Storage Unit → Warehouse → HQ (DEV allowed if short on time: report the $/min shown in Ops → Analytics at each tier) | Income per minute climbs each tier; nothing feels free or impossible | A tier that stalls |
