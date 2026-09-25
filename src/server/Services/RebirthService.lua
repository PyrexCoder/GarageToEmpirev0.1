local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local DataService = require(script.Parent.DataService)
local FacilityService = require(script.Parent.FacilityService)
local BuildService = require(script.Parent.BuildService)
local InboxService = require(script.Parent.InboxService)
local CreditService = require(script.Parent.CreditService)

local RebirthService = {}

function RebirthService.CanRebirth(player)
	local data = DataService.Get(player)
	return data ~= nil and data.stats.totalRevenue >= Constants.REBIRTH_REVENUE_THRESHOLD
end

function RebirthService.Rebirth(player)
	if not RebirthService.CanRebirth(player) then return false, "threshold_not_met" end
	local data = DataService.Get(player)
	if data.loan.owed > 0 then return false, "loan_open" end
	CreditService.Award(player, Constants.CREDITS_PER_REBIRTH, "Sold the brand")

	data.rebirths += 1
	-- Selling the brand is a fresh start: cash back to the starting amount, pending cleared
	data.cash = Constants.STARTING_CASH
	data.pendingBalance = 0
	data.nextPayoutAt = 0 -- PayoutService schedules a fresh cycle
	data.rebirthMultiplier = 1.0 + data.rebirths * Constants.REBIRTH_MULTIPLIER_STEP
	data.ownedSKUs = {}
	data.inventory = {}
	data.launchedSKUs = {}
	for _, skuId in ipairs(Constants.STARTER_SKUS) do
		data.ownedSKUs[skuId] = true
		data.launchedSKUs[skuId] = true
		data.inventory[skuId] = { stock = 10, incoming = 0, adSpendLevel = 0, sellCarry = 0 }
	end
	data.deliveries = {}
	data.staff = { CustomerService = 0, Packer = 0, Marketer = 0, Buyer = 0, Manager = 0 }
	data.orderQueue = {}
	data.parcels = 0
	data.adReach = 0
	data.analytics = { minutes = {}, skuRevenue = {}, recentTotals = {}, ordersMissed = 0 }
	InboxService.OnRebirth(player, data)
	data.facilityTier = 1
	-- Grid back to the starter kit; decor unlocks, paint and brand name are kept
	BuildService.ResetForRebirth(data)
	-- You sold the brand and its audience; you keep your founder following
	data.followers = math.max(Constants.STARTING_FOLLOWERS, data.followers * Constants.REBIRTH_FOLLOWER_KEEP)
	-- totalRevenue is lifetime (leaderboard); reset the rebirth progress marker instead
	data.stats.totalRevenue = 0

	FacilityService.SetTier(player, 1)
	DataService.Sync(player)
	return true, data.rebirthMultiplier
end

return RebirthService
