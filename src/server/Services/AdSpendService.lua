local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProductCatalog = require(ReplicatedStorage.Shared.ProductCatalog)
local Constants = require(ReplicatedStorage.Shared.Constants)
local Economy = require(ReplicatedStorage.Shared.Economy)
local DataService = require(script.Parent.DataService)

local AdSpendService = {}

function AdSpendService.SetLevel(player, skuId, level)
	if type(level) ~= "number" or level < 0 or level > Constants.MAX_AD_LEVEL then
		return false, "invalid_level"
	end
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local inv = data.inventory[skuId]
	if not inv then return false, "not_owned" end

	local maxLevel = data.gamepasses.PremiumAdReach and Constants.MAX_AD_LEVEL or Constants.AD_LEVEL_FREE_CAP
	inv.adSpendLevel = math.floor(math.min(level, maxLevel))
	DataService.Sync(player)
	return true
end

-- Runs before ProductService.Tick. Ads are paused (not charged) while a SKU is out of stock.
function AdSpendService.Tick(player, dt)
	local data = DataService.Get(player)
	if not data then return end
	for skuId, inv in pairs(data.inventory) do
		local sku = ProductCatalog[skuId]
		if sku then
			local cost = Economy.ActiveAdCostPerSecond(sku, inv) * dt
			if cost > 0 then
				data.cash = math.max(0, data.cash - cost)
			end
		end
	end
end

return AdSpendService
