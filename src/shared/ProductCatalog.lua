-- Static SKU definitions. Read-only, shared client+server.
-- baseSellRate = units/second at ad level 0, before Constants.DEMAND_SCALE and the demand multipliers
-- unitSize = shelf space per unit (Shelf capacity: Wire 20, Metal 45, Pallet Rack 100)
-- restockCost is derived below: restockShare (default RESTOCK_COST_SHARE 0.4) × restockUnits × sellPrice;
--   a partial restock costs units ÷ restockUnits of that, with the same supply delay
-- orderUnits = { min, max } units per customer order (default 1 .. ORDER_UNITS_MAX[tier])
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

	-- Tier 1
	stickers = {
		name = "Stickers", unitSize = 0.1, unlockTier = 1, unlockCost = 150,
		sellPrice = 4, baseSellRate = 1.2, adSellBoost = 0.5, adCostPerLevel = 1,
		restockUnits = 100, startingStock = 60, supplyDelaySeconds = 20,
		orderUnits = { 3, 12 }, -- sticker packs: fewer, bigger orders
	},
	snapback = {
		name = "Snapback Hat", unitSize = 1, unlockTier = 1, unlockCost = 400,
		sellPrice = 15, baseSellRate = 0.35, adSellBoost = 0.6, adCostPerLevel = 2,
		restockUnits = 25, startingStock = 15, supplyDelaySeconds = 35,
	},
	-- Tier 2
	water_bottle = {
		name = "Water Bottle", unitSize = 1, unlockTier = 2, unlockCost = 700,
		sellPrice = 22, baseSellRate = 0.55, adSellBoost = 0.6, adCostPerLevel = 3,
		restockUnits = 40, startingStock = 20, supplyDelaySeconds = 45,
	},
	tote_bag = {
		name = "Tote Bag", unitSize = 0.5, unlockTier = 2, unlockCost = 1500,
		sellPrice = 32, baseSellRate = 0.4, adSellBoost = 0.7, adCostPerLevel = 5,
		restockUnits = 30, startingStock = 15, supplyDelaySeconds = 55,
	},
	-- Tier 3
	headphones = {
		name = "Headphones", unitSize = 0.5, unlockTier = 3, unlockCost = 12000,
		sellPrice = 180, baseSellRate = 0.18, adSellBoost = 1.1, adCostPerLevel = 25,
		restockUnits = 20, startingStock = 8, supplyDelaySeconds = 100,
	},
	jacket = {
		name = "Jacket", unitSize = 3, unlockTier = 3, unlockCost = 10000,
		sellPrice = 150, baseSellRate = 0.22, adSellBoost = 0.9, adCostPerLevel = 20,
		restockUnits = 15, startingStock = 6, supplyDelaySeconds = 110,
		restockShare = 0.25, -- bulky but high margin
	},
	-- Tier 4
	gaming_chair = {
		name = "Gaming Chair", unitSize = 10, unlockTier = 4, unlockCost = 40000,
		sellPrice = 600, baseSellRate = 0.08, adSellBoost = 1.2, adCostPerLevel = 50,
		restockUnits = 10, startingStock = 2, supplyDelaySeconds = 90,
		orderUnits = { 1, 1 },
	},
	luxury_watch = {
		name = "Luxury Watch Collection", unitSize = 0.1, unlockTier = 4, unlockCost = 150000,
		sellPrice = 2500, baseSellRate = 0.03, adSellBoost = 2.0, adCostPerLevel = 150,
		restockUnits = 10, startingStock = 3, supplyDelaySeconds = 300,
		orderUnits = { 1, 1 },
	},
}

for skuId, sku in pairs(catalog) do
	sku.id = skuId
	sku.restockShare = sku.restockShare or Constants.RESTOCK_COST_SHARE
	sku.restockCost = math.floor(sku.restockShare * sku.restockUnits * sku.sellPrice)
end

return catalog
