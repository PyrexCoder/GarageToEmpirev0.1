local Constants = require(script.Parent.Constants)
local ProductCatalog = require(script.Parent.ProductCatalog)

local ownedSKUs, inventory, launchedSKUs = {}, {}, {}
for _, skuId in ipairs(Constants.STARTER_SKUS) do
	ownedSKUs[skuId] = true
	launchedSKUs[skuId] = true
	inventory[skuId] = { stock = ProductCatalog[skuId].startingStock, incoming = 0, adSpendLevel = 0, sellCarry = 0 }
end

return {
	cash = Constants.STARTING_CASH,
	facilityTier = 1,
	rebirths = 0,
	rebirthMultiplier = 1.0,
	adBoostExpiresAt = 0,

	-- Sales revenue waiting for the next payout, and when that payout happens (os.time; 0 = not scheduled)
	pendingBalance = 0,
	nextPayoutAt = 0,

	ownedSKUs = ownedSKUs,
	inventory = inventory,
	-- Every SKU ever launched this run; relaunching one starts with 0 stock
	launchedSKUs = launchedSKUs,
	-- Pending restocks: { skuId, units, arrivesAt (os.time) }
	deliveries = {},

	gamepasses = {
		DoubleCash = false,
		AutoRestock = false,
		PremiumAdReach = false,
		VIPHQSkin = false,
	},

	stats = {
		totalRevenue = 0, -- this run (tiers, rebirth gate); reset on rebirth
		lifetimeRevenue = 0, -- all runs, never reset (leaderboard)
		sessionRevenue = 0,
	},
}
