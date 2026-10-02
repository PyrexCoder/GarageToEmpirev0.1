local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProductCatalog = require(ReplicatedStorage.Shared.ProductCatalog)
local Constants = require(ReplicatedStorage.Shared.Constants)
local Economy = require(ReplicatedStorage.Shared.Economy)
local DataService = require(script.Parent.DataService)

local AdSpendService = {}

-- Running costs come out of pending sales first, then cash, so cash only
-- moves on payouts unless pending runs dry. Neither goes below 0.
local function charge(data, amount)
	local fromPending = math.min(data.pendingBalance, amount)
	data.pendingBalance -= fromPending
	data.cash = math.max(0, data.cash - (amount - fromPending))
end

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
-- Staff wages are charged here too.
function AdSpendService.Tick(player, dt)
	local data = DataService.Get(player)
	if not data then return end
	local wages = Economy.WagesPerTick(data) * dt / Constants.SELL_TICK_SECONDS
	if wages > 0 then
		charge(data, wages)
	end
	for skuId, inv in pairs(data.inventory) do
		local sku = ProductCatalog[skuId]
		if sku then
			local cost = Economy.ActiveAdCostPerSecond(sku, inv, data) * dt
			if cost > 0 then
				charge(data, cost)
				-- Ads reach people (unlocks the inbox); a few of them follow you
				local reached = Economy.ActiveAdCostPerSecond(sku, inv) * dt * Constants.REACH_PER_AD_DOLLAR * Economy.ReachMultiplier(data)
				data.adReach += reached
				data.followers += reached * Constants.AD_FOLLOW_SHARE
			end
		end
	end
end

return AdSpendService
