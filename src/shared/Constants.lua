return {
	SELL_TICK_SECONDS = 5,
	-- Products every new player (and every rebirth) starts with
	STARTER_SKUS = { "basic_tshirt" },
	STARTING_CASH = 500,

	-- This run's revenue required to move to each tier (index = tier)
	TIER_THRESHOLDS = { 0, 5000, 50000, 500000 },
	TIER_NAMES = { "Garage", "Storage Unit", "Warehouse", "HQ" },
	-- Cash cost to move into each tier (~40% of its revenue threshold)
	MOVE_COST = { 0, 2000, 20000, 200000 },
	MOVE_RATING_REQUIRED = 0.8, -- Facility Rating needed to move

	REBIRTH_REVENUE_THRESHOLD = 1000000,
	REBIRTH_MULTIPLIER_STEP = 0.5,

	MAX_AD_LEVEL = 3,
	AD_LEVEL_FREE_CAP = 2, -- level 3 requires PremiumAdReach

	LEADERBOARD_REFRESH_SECONDS = 60,
	LEADERBOARD_SIZE = 20,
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
	RESTOCK_COST_SHARE = 0.4, -- every restock costs this share of (restockUnits × sellPrice)

	-- Build grid (facility floor)
	GRID_CELL_SIZE = 4, -- studs per cell
	GRID_SIZES = { { 8, 8 }, { 12, 10 }, { 16, 14 }, { 20, 18 } }, -- { columns, rows } per tier
	DOCK_WIDTH = 3, -- cells; the Dock sits centred just outside the front row
	START_CONCRETE_SHARE = 0.4, -- share of cells that start as concrete, filled from the front
	MAX_TILE_LEVEL = 3, -- 1 concrete, 2 epoxy, 3 polished
	TILE_BUY_COST = { 20, 60, 250, 1000 }, -- per cell, by tier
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

	STARTING_FOLLOWERS = 100,
	REBIRTH_FOLLOWER_KEEP = 0.25, -- share of followers kept on rebirth (min STARTING_FOLLOWERS)

	-- Customization
	BRAND_NAME_MAX_LENGTH = 20,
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
	GAMEPASS_DOUBLE_CASH_ID = 0,
	GAMEPASS_AUTO_RESTOCK_ID = 0,
	GAMEPASS_AD_REACH_ID = 0,
	GAMEPASS_VIP_HQ_SKIN_ID = 0,
	GAMEPASS_PREMIUM_DECOR_ID = 0, -- unlocks every premium decor item
	DEVPRODUCT_INSTANT_RESTOCK = 0,
	DEVPRODUCT_AD_BOOST = 0,
	DEVPRODUCT_REBIRTH_SKIP = 0,
	DEVPRODUCT_PREMIUM_DECOR = 0, -- one-time purchase of the premium decor set
}
