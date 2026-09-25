-- Static SKU definitions. Read-only, shared client+server.
-- baseSellRate = units/second at ad level 0
return {
	basic_tshirt = {
		name = "Basic Tee", unlockTier = 1, unlockCost = 0,
		sellPrice = 12, baseSellRate = 0.4, adSellBoost = 0.6, adCostPerLevel = 1.5,
		restockCost = 80, restockUnits = 25, startingStock = 20, supplyDelaySeconds = 30,
	},
	phone_case = {
		name = "Phone Case", unlockTier = 1, unlockCost = 250,
		sellPrice = 18, baseSellRate = 0.5, adSellBoost = 0.7, adCostPerLevel = 2.5,
		restockCost = 150, restockUnits = 30, startingStock = 15, supplyDelaySeconds = 45,
	},
	hoodie = {
		name = "Hoodie", unlockTier = 2, unlockCost = 1200,
		sellPrice = 45, baseSellRate = 0.3, adSellBoost = 0.8, adCostPerLevel = 6,
		restockCost = 500, restockUnits = 25, startingStock = 10, supplyDelaySeconds = 60,
	},
	candle = {
		name = "Scented Candle", unlockTier = 2, unlockCost = 900,
		sellPrice = 28, baseSellRate = 0.6, adSellBoost = 0.6, adCostPerLevel = 4,
		restockCost = 350, restockUnits = 40, startingStock = 20, supplyDelaySeconds = 50,
	},
	sneakers = {
		name = "Sneakers", unlockTier = 3, unlockCost = 8000,
		sellPrice = 120, baseSellRate = 0.25, adSellBoost = 1.0, adCostPerLevel = 18,
		restockCost = 2500, restockUnits = 20, startingStock = 8, supplyDelaySeconds = 90,
	},
	fragrance = {
		name = "Signature Fragrance", unlockTier = 3, unlockCost = 15000,
		sellPrice = 200, baseSellRate = 0.2, adSellBoost = 1.2, adCostPerLevel = 30,
		restockCost = 4000, restockUnits = 20, startingStock = 8, supplyDelaySeconds = 120,
	},
	smartwatch = {
		name = "Smartwatch", unlockTier = 4, unlockCost = 60000,
		sellPrice = 450, baseSellRate = 0.15, adSellBoost = 1.5, adCostPerLevel = 80,
		restockCost = 12000, restockUnits = 25, startingStock = 10, supplyDelaySeconds = 180,
	},
}
