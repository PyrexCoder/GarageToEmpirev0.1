return {
	SELL_TICK_SECONDS = 5,
	-- Products every new player (and every rebirth) starts with
	STARTER_SKUS = { "basic_tshirt", "phone_case" },
	STARTING_CASH = 100,

	-- lifetime revenue required to reach each tier (index = tier)
	TIER_THRESHOLDS = { 0, 5000, 50000, 500000 },
	TIER_SLOTS = { 2, 3, 6, math.huge },
	TIER_NAMES = { "Garage", "Storage Unit", "Warehouse", "HQ" },

	REBIRTH_REVENUE_THRESHOLD = 1000000,
	REBIRTH_MULTIPLIER_STEP = 0.5,

	MAX_AD_LEVEL = 3,
	AD_LEVEL_FREE_CAP = 2, -- level 3 requires PremiumAdReach

	LEADERBOARD_REFRESH_SECONDS = 60,
	LEADERBOARD_SIZE = 20,
	AUTOSAVE_SECONDS = 120,
	LOW_STOCK_SECONDS = 20,

	-- Payouts: sales collect in pendingBalance and are paid to cash every cycle
	PAYOUT_CYCLE_SECONDS = { 30, 25, 20, 15 }, -- by facility tier
	PAYOUT_MIN_CYCLE_SECONDS = 10,
	PACKER_PAYOUT_REDUCTION_SECONDS = 2, -- per Packer (Phase 2.5 staff)
	SHIP_NOW_FEE = 0.10, -- Ship Now pays out immediately at 90%
	VAN_LEAD_SECONDS = 3,

	CLEARANCE_RATE = 0.5, -- discontinued stock sells at this fraction of sellPrice (into pending) -- delivery van arrives this long before a payout (client visual)
 -- UI warns when a product will sell out within this many seconds

	-- PLACEHOLDER IDS — replace before publishing
	GAMEPASS_DOUBLE_CASH_ID = 0,
	GAMEPASS_AUTO_RESTOCK_ID = 0,
	GAMEPASS_AD_REACH_ID = 0,
	GAMEPASS_VIP_HQ_SKIN_ID = 0,
	DEVPRODUCT_INSTANT_RESTOCK = 0,
	DEVPRODUCT_AD_BOOST = 0,
	DEVPRODUCT_REBIRTH_SKIP = 0,
}
