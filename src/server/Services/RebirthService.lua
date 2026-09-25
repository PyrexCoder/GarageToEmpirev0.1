local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local DataService = require(script.Parent.DataService)
local FacilityService = require(script.Parent.FacilityService)

local RebirthService = {}

function RebirthService.CanRebirth(player)
	local data = DataService.Get(player)
	return data ~= nil and data.stats.totalRevenue >= Constants.REBIRTH_REVENUE_THRESHOLD
end

function RebirthService.Rebirth(player)
	if not RebirthService.CanRebirth(player) then return false, "threshold_not_met" end
	local data = DataService.Get(player)

	data.rebirths += 1
	data.rebirthMultiplier = 1.0 + data.rebirths * Constants.REBIRTH_MULTIPLIER_STEP
	data.ownedSKUs = { [Constants.STARTER_SKU] = true }
	data.inventory = { [Constants.STARTER_SKU] = { stock = 10, incoming = 0, adSpendLevel = 0, sellCarry = 0 } }
	data.deliveries = {}
	data.facilityTier = 1
	-- totalRevenue is lifetime (leaderboard); reset the rebirth progress marker instead
	data.stats.totalRevenue = 0

	FacilityService.SetTier(player, 1)
	DataService.Sync(player)
	return true, data.rebirthMultiplier
end

return RebirthService
