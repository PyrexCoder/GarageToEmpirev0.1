local Constants = require(script.Parent.Constants)
return {
	cash = Constants.STARTING_CASH,
	facilityTier = 1,
	rebirths = 0,
	rebirthMultiplier = 1.0,
	adBoostExpiresAt = 0,

	ownedSKUs = { [Constants.STARTER_SKU] = true },
	inventory = {
		[Constants.STARTER_SKU] = { stock = 20, incoming = 0, adSpendLevel = 1, sellCarry = 0 },
	},
	-- Pending restocks: { skuId, units, arrivesAt (os.time) }
	deliveries = {},

	gamepasses = {
		DoubleCash = false,
		AutoRestock = false,
		PremiumAdReach = false,
		VIPHQSkin = false,
	},

	stats = {
		totalRevenue = 0,
		sessionRevenue = 0,
	},
}
