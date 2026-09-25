-- Static SKU definitions. Read-only, shared client+server.
-- baseSellRate = units/second at ad level 0, before Constants.DEMAND_SCALE and the demand multipliers
-- unitSize = shelf space per unit (Shelf capacity: Wire 20, Metal 45, Pallet Rack 100)
-- restockCost is derived below: RESTOCK_COST_SHARE × restockUnits × sellPrice
local Constants = require(script.Parent.Constants)

local catalog = {
	basic_tshirt = {
		name = "Basic Tee", unitSize = 1, unlockTier = 1, unlockCost = 0,
		sellPrice = 12, baseSellRate = 0.4, adSellBoost = 0.6, adCostPerLevel = 1.5,
		restockUnits = 25, startingStock = 20, supplyDelaySeconds = 30,
	},
	phone_case = {
		name = "Phone Case", unitSize = 0.5, unlockTier = 1, unlockCost = 250,
		sellPrice = 18, baseSellRate = 0.5, adSellBoost = 0.7, adCostPerLevel = 2.5,
		restockUnits = 30, startingStock = 15, supplyDelaySeconds = 45,
	},
	hoodie = {
		name = "Hoodie", unitSize = 2, unlockTier = 2, unlockCost = 1200,
		sellPrice = 45, baseSellRate = 0.3, adSellBoost = 0.8, adCostPerLevel = 6,
		restockUnits = 25, startingStock = 10, supplyDelaySeconds = 60,
	},
	candle = {
		name = "Scented Candle", unitSize = 1, unlockTier = 2, unlockCost = 900,
		sellPrice = 28, baseSellRate = 0.6, adSellBoost = 0.6, adCostPerLevel = 4,
		restockUnits = 40, startingStock = 20, supplyDelaySeconds = 50,
	},
	sneakers = {
		name = "Sneakers", unitSize = 2, unlockTier = 3, unlockCost = 8000,
		sellPrice = 120, baseSellRate = 0.25, adSellBoost = 1.0, adCostPerLevel = 18,
		restockUnits = 20, startingStock = 8, supplyDelaySeconds = 90,
	},
	fragrance = {
		name = "Signature Fragrance", unitSize = 0.5, unlockTier = 3, unlockCost = 15000,
		sellPrice = 200, baseSellRate = 0.2, adSellBoost = 1.2, adCostPerLevel = 30,
		restockUnits = 20, startingStock = 8, supplyDelaySeconds = 120,
	},
	smartwatch = {
		name = "Smartwatch", unitSize = 0.25, unlockTier = 4, unlockCost = 60000,
		sellPrice = 450, baseSellRate = 0.15, adSellBoost = 1.5, adCostPerLevel = 80,
		restockUnits = 25, startingStock = 10, supplyDelaySeconds = 180,
	},
}

for skuId, sku in pairs(catalog) do
	sku.id = skuId
	sku.restockCost = math.floor(Constants.RESTOCK_COST_SHARE * sku.restockUnits * sku.sellPrice)
end

return catalog
