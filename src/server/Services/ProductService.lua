local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProductCatalog = require(ReplicatedStorage.Shared.ProductCatalog)
local Constants = require(ReplicatedStorage.Shared.Constants)
local DataService = require(script.Parent.DataService)

local ProductService = {}

local function countOwned(data)
	local n = 0
	for _ in pairs(data.ownedSKUs) do n += 1 end
	return n
end

function ProductService.BuySKU(player, skuId)
	local sku = ProductCatalog[skuId]
	if not sku then return false, "invalid_sku" end
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	if data.facilityTier < sku.unlockTier then return false, "tier_locked" end
	if data.ownedSKUs[skuId] then return false, "already_owned" end
	if countOwned(data) >= Constants.TIER_SLOTS[data.facilityTier] then return false, "no_slots" end
	if data.cash < sku.unlockCost then return false, "insufficient_funds" end

	data.cash -= sku.unlockCost
	data.ownedSKUs[skuId] = true
	data.inventory[skuId] = { stock = sku.startingStock, incoming = 0, adSpendLevel = 0, sellCarry = 0 }
	DataService.Sync(player)
	return true
end

function ProductService.Tick(player, dt)
	local data = DataService.Get(player)
	if not data then return end
	local adBoost = os.time() < (data.adBoostExpiresAt or 0)
	for skuId, inv in pairs(data.inventory) do
		local sku = ProductCatalog[skuId]
		if sku then
			local level = inv.adSpendLevel + (adBoost and 1 or 0)
			local sellRate = sku.baseSellRate * (1 + level * sku.adSellBoost)
			-- Carry fractional units between ticks so slow sell rates aren't rounded away
			local exact = sellRate * dt + inv.sellCarry
			local wanted = math.floor(exact)
			local unitsSold = math.min(inv.stock, wanted)
			inv.sellCarry = if unitsSold == wanted then exact - wanted else 0
			if unitsSold > 0 then
				inv.stock -= unitsSold
				local revenue = unitsSold * sku.sellPrice * data.rebirthMultiplier
				if data.gamepasses.DoubleCash then revenue *= 2 end
				data.cash += revenue
				data.stats.totalRevenue += revenue
				data.stats.sessionRevenue += revenue
			end
		end
	end
end

return ProductService
