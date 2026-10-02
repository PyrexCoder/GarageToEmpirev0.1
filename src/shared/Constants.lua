return {
	SELL_TICK_SECONDS = 5,
	-- Products every new player (and every rebirth) starts with
	STARTER_SKUS = { "basic_tshirt" },
	STARTING_CASH = 1000, -- covers every tutorial purchase (restock, tile, Shelf, any Garage product) with the restock reserve kept

	-- This run's revenue required to move to each tier (index = tier)
	TIER_THRESHOLDS = { 0, 4000, 40000, 400000 },
	TIER_NAMES = { "Garage", "Storage Unit", "Warehouse", "HQ" },
	-- Cash cost to move into each tier (~40% of its revenue threshold)
	MOVE_COST = { 0, 1000, 12000, 120000 },
	MOVE_RATING_REQUIRED = 0.8, -- Facility Rating needed to move
	-- Facility Rating = Floors + Decor + Operations (weights sum to 1). Floors alone max out at 50%.
	RATING_WEIGHTS = { floors = 0.5, decor = 0.25, operations = 0.25 },
	DECOR_APPEAL_TARGET = { 10, 20, 35, 55 }, -- decor appeal for a full Decor score, by tier

	REBIRTH_REVENUE_THRESHOLD = 2500000,
	REBIRTH_MULTIPLIER_STEP = 0.5,

	MAX_AD_LEVEL = 3,
	AD_LEVEL_FREE_CAP = 2, -- level 3 requires PremiumAdReach

	LEADERBOARD_REFRESH_SECONDS = 60,
	LEADERBOARD_SIZE = 20,
	LEADERBOARD_BOARD_ROWS = 10, -- physical board near spawn
	AUTOSAVE_SECONDS = 120,
	LOW_STOCK_SECONDS = 20, -- UI warns when a product will sell out within this many seconds

	-- Payouts: sales collect in pendingBalance and are paid to cash every cycle
	PAYOUT_CYCLE_SECONDS = { 30, 25, 20, 15 }, -- by facility tier
	PAYOUT_MIN_CYCLE_SECONDS = 10,
	PACKER_PAYOUT_REDUCTION_SECONDS = 2, -- per Packer
	PACKER_SUPPLY_DELAY_REDUCTION = 0.2, -- per Packer, share of supply delay removed
	MARKETER_SELL_BONUS = 0.15, -- per Marketer, sell-rate multiplier
	MANAGER_REVENUE_BONUS = 0.25, -- Manager, all revenue
	SHIP_NOW_FEE = 0.10, -- Ship Now pays out immediately at 90%
	VAN_LEAD_SECONDS = 3, -- delivery van arrives this long before a payout (client visual)

	CLEARANCE_RATE = 0.5, -- discontinued stock sells at this fraction of sellPrice (into pending)
	RESTOCK_COST_SHARE = 0.3, -- default share of (restockUnits × sellPrice) a restock costs (products can override)

	-- Build grid (facility floor)
	GRID_CELL_SIZE = 4, -- studs per cell
	GRID_SIZES = { { 8, 8 }, { 12, 10 }, { 16, 14 }, { 20, 18 } }, -- { columns, rows } per tier
	DOCK_WIDTH = 3, -- cells; the Dock sits centred just outside the front row
	START_CONCRETE_SHARE = 0.4, -- share of cells that start as concrete, filled from the front
	MAX_TILE_LEVEL = 3, -- 1 concrete, 2 epoxy, 3 polished
	TILE_BUY_COST = { 10, 50, 200, 800 }, -- per cell, by tier
	TILE_LEVEL_COST_MULT = { 1, 3, 8 }, -- cost to reach level N = buy cost × this
	TILE_EFFECT_BONUS = 0.02, -- per tile level under a station, to that station's effect
	DOCK_BONUS = 0.10, -- PackingTable touching the Dock
	SHELF_LINK_SELL_BONUS = 0.05, -- sell rate per Shelf linked to a PackingTable
	PACKING_TABLE_PAYOUT_REDUCTION_SECONDS = 1,
	RINGLIGHT_FOLLOWERS_PER_MIN = { 5, 20, 80, 300 }, -- by tier
	SELL_REFUND = 0.5, -- selling a placed item refunds this share of what was paid

	-- Random events (per player)
	EVENT_INTERVAL_MIN = 60,
	EVENT_INTERVAL_MAX = 180,
	BULK_ORDER_MULTIPLIER = 10,
	VIRAL_SECONDS = 30,
	SUPPLIER_DELAY_MULTIPLIER = 2,

	-- Order queue (sales arrive as orders you accept)
	ORDER_QUEUE_MAX = 10, -- extra orders are lost (count as missed)
	ORDER_EXPIRY_SECONDS = 60, -- Normal / Bundle / Return; Rush expires when the next van leaves
	SPECIAL_ORDER_CHANCE = { 0.08, 0.10, 0.12, 0.15 }, -- by tier, per generated order
	RUSH_BONUS = 0.5,
	RUSH_FAIL_FOLLOWERS = 0.02, -- Rush expired or declined
	BUNDLE_BONUS = 0.25,
	RETURN_REFUND_SHARE = 0.5, -- of a recent order's value
	SPECIAL_ORDER_MIN_TIER = { Rush = 1, Bundle = 2, Return = 2 },
	CUSTOMER_SERVICE_ORDERS_PER_TICK = 3, -- per Customer Service staff member

	-- Demand: units/s = baseSellRate × DEMAND_SCALE × ads × followers × rating × layout × staff.
	-- Orders arrive at units/s ÷ average units per order; each order is 1..ORDER_UNITS_MAX[tier] units.
	DEMAND_SCALE = 0.5, -- also scales ad cost, so ads pay off the same as before
	ORDER_UNITS_MAX = { 4, 5, 6, 8 }, -- by tier (bigger baskets, same order count)
	RATING_DEMAND_MIN = 0.8, -- demand × (MIN + RANGE × Facility Rating): 0.8 at 0%, 1.2 at 100%
	RATING_DEMAND_RANGE = 0.4,
	-- Customer ceiling: total orders/min across all products levels off toward
	-- MARKET_ORDERS_PER_MIN[tier] × follower multiplier (soft cap: cap × (1 − e^(−raw/cap)))
	MARKET_ORDERS_PER_MIN = { 8, 16, 32, 64 },

	-- Ad reach: every $1 of ad spend reaches this many people; a share of them follow you
	REACH_PER_AD_DOLLAR = 40,
	AD_FOLLOW_SHARE = 0.005,

	-- Physical stock on shelves (space units)
	SHELF_CAPACITY = { 20, 45, 100 }, -- by shelf level
	SHELF_LEVEL_NAMES = { "Wire", "Metal", "Pallet Rack" },
	SHELF_UPGRADE_COST = { 0, 500, 4000 }, -- cost to reach that level
	SHELF_LEVEL_TIER = { 1, 1, 3 }, -- facility tier needed for that level

	STARTING_FOLLOWERS = 100,
	-- Followers → sell rate: 1 + log10(followers / 100) × FOLLOWER_SELL_SCALE, clamped
	FOLLOWER_SELL_SCALE = 0.3,
	FOLLOWER_MULT_MIN = 0.5,
	FOLLOWER_MULT_MAX = 4.0,

	-- Phone inbox
	INBOX_INTERVAL_MIN = 40,
	INBOX_INTERVAL_MAX = 120,
	INBOX_MAX_PENDING = 4,
	INBOX_EXPIRY_SECONDS = 45,
	INBOX_FIRST_MESSAGE_SECONDS = 20, -- after the inbox unlocks (or after joining)
	-- Ad reach (people) needed before each creator size reaches out; the inbox opens at Small
	CREATOR_REACH = { Small = 10000, Mid = 150000, Big = 1500000 },
	CREATOR_SAMPLE_UNITS = { 1, 3 }, -- product samples sent with every creator deal that names a product
	SERVER_RACK_INTERVAL_REDUCTION = 0.15, -- per Server Rack (also +1 max pending each)

	-- Creator offers
	CREATOR_RESOLVE_MIN = 20,
	CREATOR_RESOLVE_MAX = 60,
	CREATOR_SCAM_RATE = { Small = 0.125, Mid = 0.10, Big = 0.10 },
	-- Chance of a good/modest and a viral result; the rest is dud (Small/Mid) or bad (Big)
	CREATOR_OUTCOMES = { Small = { good = 0.60, viral = 0.15 }, Mid = { good = 0.70, viral = 0.10 }, Big = { good = 0.75, viral = 0.05 } },
	CREATOR_GAIN = { good = { 0.02, 0.05 }, viral = { 0.15, 0.25 } }, -- share of the creator's followers
	CREATOR_LOSS = { Small = 0.05, Mid = 0.08, Big = 0.15 }, -- share of yours (scams; Big bad always)
	BAD_REP_SECONDS = 300, -- Big bad outcome: that product sells at half rate
	CREATOR_FEE = { Small = { 150, 400 }, Mid = { 1500, 5000 }, Big = { 20000, 60000 } },
	CREATOR_STOCK_ASK = { Small = { 3, 8 }, Mid = { 8, 15 }, Big = { 15, 30 } },

	-- Wholesale deals (Warehouse and up)
	-- Retail Placement (T3+, replaces wholesale): a store carries one product for a while
	RETAIL_TIER = 3,
	RETAIL_SECONDS = 600,
	RETAIL_SELL_SHARE = 0.5, -- × the product's sell rate, on top of online sales (outside the customer ceiling)
	RETAIL_STORE_CUT = 0.3, -- the store keeps this share
	RETAIL_DROP_FOLLOWERS = 0.05, -- store drops you when the product gets bad reputation
	RETAIL_STORES = { "Corner Mart", "Urban Outfit Co.", "Mall Central", "Daily Goods", "Trendy Threads", "Metro Market", "Boutique 22", "Main St. Shop" },
	REBIRTH_FOLLOWER_KEEP = 0.25, -- share of followers kept on rebirth (min STARTING_FOLLOWERS)

	-- Customization
	BRAND_NAME_MAX_LENGTH = 20,
	PRODUCT_NAME_MAX_LENGTH = 24,

	-- Own-brand product quality (Phase 3.5)
	QUALITY_ORDER = { "Budget", "Standard", "Premium" },
	QUALITY = {
		Budget = { restock = 0.7, price = 0.75, starShift = -10, reviewFollowers = 1 },
		Standard = { restock = 1, price = 1, starShift = 0, reviewFollowers = 1 },
		Premium = { restock = 1.5, price = 1.5, starShift = 10, reviewFollowers = 1.5 },
	},
	RELAUNCH_FEE_SHARE = 0.5, -- changing quality costs this share of the product's unlock cost

	-- Customer stars (every order)
	STAR_WEIGHTS = { 30, 30, 25, 10, 5 }, -- % for 1★..5★
	STAR_MULTIPLIER = { 0.8, 0.9, 1.0, 1.25, 1.5 },
	STAR_FOLLOWER_SHIFT = 10, -- points moved from 1★ to 4–5★, reaching the full amount at 1M followers
	REVIEW_FOLLOWERS = { [4] = 0.003, [5] = 0.006 }, -- share of current followers (min 1)
	REVIEW_CAP_PER_MINUTE = 0.03, -- review follower gains per minute capped at this share of followers
	CUSTOMER_SERVICE_MIN_STARS = 3,

	-- Hiring at Desks
	CANDIDATE_COUNT = 3,
	CANDIDATE_SPEED = { 0.8, 1.2 }, -- effect multiplier; wage scales with it
	CANDIDATE_REROLL_SHARE = 0.05, -- of the role's hire cost
	STAFF_NAMES = { "Alex", "Sam", "Jordan", "Taylor", "Riley", "Casey", "Morgan", "Jamie", "Avery", "Quinn", "Drew", "Parker", "Reese", "Skyler", "Rowan", "Emery", "Hayden", "Kai", "Nico", "Remy" },

	-- Founder Perks: pick 1 of PERK_CHOICES on every Sell the Brand; they stack and persist
	PERK_CHOICES = 3,
	FOUNDER_PERKS = {
		{ id = "creator", name = "Creator Network", text = "+10% creator deal success" },
		{ id = "shelf", name = "Head Start", text = "+1 free Shelf in the starter kit" },
		{ id = "van", name = "Fast Couriers", text = "−3s van cycle" },
		{ id = "stars", name = "Loyal Customers", text = "+5% 5★ customer odds" },
		{ id = "restock", name = "Supplier Friend", text = "−10% restock cost" },
		{ id = "followers", name = "Loyal Fans", text = "+10% followers kept on Sell the Brand" },
	},
	PERK_EFFECT = { creator = 0.1, van = 3, stars = 5, restock = 0.1, followers = 0.1 },
	-- Fabric colours for colourable decor (Couch, Rug); index 1 is the default
	FABRIC_COLORS = {
		{ name = "Oat", color = Color3.fromRGB(232, 228, 218) },
		{ name = "Charcoal", color = Color3.fromRGB(70, 72, 76) },
		{ name = "Sage", color = Color3.fromRGB(156, 175, 136) },
		{ name = "Terracotta", color = Color3.fromRGB(196, 120, 90) },
		{ name = "Navy", color = Color3.fromRGB(44, 62, 98) },
		{ name = "Blush", color = Color3.fromRGB(226, 180, 170) },
		{ name = "Mustard", color = Color3.fromRGB(214, 170, 70) },
		{ name = "Blue", color = Color3.fromRGB(37, 99, 235) },
	},
	PAINT_COLORS = {
		{ name = "White", color = Color3.fromRGB(241, 245, 249) },
		{ name = "Slate", color = Color3.fromRGB(100, 116, 139) },
		{ name = "Charcoal", color = Color3.fromRGB(51, 65, 85) },
		{ name = "Sky", color = Color3.fromRGB(125, 211, 252) },
		{ name = "Mint", color = Color3.fromRGB(110, 231, 183) },
		{ name = "Sunflower", color = Color3.fromRGB(253, 224, 71) },
		{ name = "Coral", color = Color3.fromRGB(252, 165, 165) },
		{ name = "Lavender", color = Color3.fromRGB(196, 181, 253) },
	},

	-- PLACEHOLDER IDS — replace before publishing
	-- Credits (second currency). Never buys cash, multipliers or revenue boosts.
	CREDITS_PER_MOVE = 5,
	CREDITS_PER_REBIRTH = 25,
	DAILY_CREDITS = { 2, 3, 4, 5, 6, 8, 10 }, -- login streak day 1..7 (day 8+ repeats day 7)
	INSTANT_DELIVERY_CREDITS = { 2, 4, 8, 16 }, -- per delivery skipped to the shelf now, by tier
	-- Robux credit packs (dev products). Replace ids before publish.
	CREDIT_PACKS = {
		{ id = 0, credits = 50, name = "Handful of Credits" },
		{ id = 0, credits = 150, name = "Stack of Credits" },
		{ id = 0, credits = 500, name = "Vault of Credits" },
	},
	-- Brand sign styles (facility Sign + van). Index 1 is free. font = Enum.Font name.
	SIGN_STYLES = {
		{ name = "Classic", credits = 0, font = "GothamBlack", text = Color3.fromRGB(255, 255, 255), back = Color3.fromRGB(15, 23, 42) },
		{ name = "Minimal", credits = 15, font = "Gotham", text = Color3.fromRGB(15, 23, 42), back = Color3.fromRGB(248, 250, 252) },
		{ name = "Retro", credits = 20, font = "Arcade", text = Color3.fromRGB(250, 204, 21), back = Color3.fromRGB(127, 29, 29) },
		{ name = "Neon Blue", credits = 25, font = "FredokaOne", text = Color3.fromRGB(56, 189, 248), back = Color3.fromRGB(2, 6, 23), neon = true },
		{ name = "Gold", credits = 40, font = "Garamond", text = Color3.fromRGB(234, 179, 8), back = Color3.fromRGB(28, 25, 23) },
	},

	-- Loans (unlocked once with Credits). Amount = minutes of current income, at least LOAN_MIN_AMOUNT.
	LOANS = {
		{ size = "Small", unlockCredits = 10, minutes = 5, tier = 1 },
		{ size = "Medium", unlockCredits = 40, minutes = 15, tier = 2 },
		{ size = "Large", unlockCredits = 120, minutes = 40, tier = 3 },
	},
	LOAN_FEE = 0.15, -- owed = amount × (1 + fee)
	LOAN_REPAY_SHARE = 0.25, -- of every van payout until repaid
	LOAN_MIN_AMOUNT = 500,

	GAMEPASS_DOUBLE_CASH_ID = 0,
	GAMEPASS_AUTO_RESTOCK_ID = 0,
	GAMEPASS_AD_REACH_ID = 0,
	GAMEPASS_VIP_BRAND_PACK_ID = 0, -- cosmetic: black-and-gold facility trim, gold van, VIP head tag
	GAMEPASS_PREMIUM_DECOR_ID = 0, -- unlocks every premium decor item
	DEVPRODUCT_INSTANT_RESTOCK = 0,
	DEVPRODUCT_AD_BOOST = 0,
	DEVPRODUCT_REBIRTH_SKIP = 0,
	DEVPRODUCT_PREMIUM_DECOR = 0, -- one-time purchase of the premium decor set
}
