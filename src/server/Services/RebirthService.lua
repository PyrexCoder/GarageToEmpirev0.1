local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local DataService = require(script.Parent.DataService)
local FacilityService = require(script.Parent.FacilityService)
local BuildService = require(script.Parent.BuildService)
local InboxService = require(script.Parent.InboxService)
local Economy = require(ReplicatedStorage.Shared.Economy)
local CreditService = require(script.Parent.CreditService)

local RebirthService = {}
local rng = Random.new()

-- PERK_CHOICES random different perk ids
local function rollPerkChoices()
	local ids = {}
	for _, perk in ipairs(Constants.FOUNDER_PERKS) do
		table.insert(ids, perk.id)
	end
	local picks = {}
	for _ = 1, math.min(Constants.PERK_CHOICES, #ids) do
		table.insert(picks, table.remove(ids, rng:NextInteger(1, #ids)))
	end
	return picks
end

-- Founder Perk pick after Sell the Brand (one of data.perkChoices). Returns true, perkId.
function RebirthService.ChoosePerk(player, perkId)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	if not table.find(data.perkChoices, perkId) then return false, "invalid_perk" end
	data.perks[perkId] = (data.perks[perkId] or 0) + 1
	data.perkChoices = {}
	if perkId == "shelf" then
		BuildService.PlaceFreeShelf(player) -- Head Start applies right away too
	end
	DataService.Sync(player)
	return true, perkId
end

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
		data.inventory[skuId] = {
			stock = 10, incoming = 0, adSpendLevel = 0, sellCarry = 0,
			quality = "Standard", customName = "", legacyQuality = "", legacyUnits = 0,
		}
	end
	data.deliveries = {}
	data.staff = {}
	data.hires = {}
	data.reviews = {}
	data.reviewWindow = { start = 0, gained = 0 }
	data.orderQueue = {}
	data.parcels = 0
	data.parcelTags = { creator = 0, retail = 0 }
	data.adReach = 0
	data.analytics = { minutes = {}, skuRevenue = {}, recentTotals = {}, ordersMissed = 0 }
	InboxService.OnRebirth(player, data)
	-- Remember this facility's layout for "Rebuild Layout", then back to the Garage
	BuildService.SaveLayout(data)
	data.facilityTier = 1
	-- Grid back to the starter kit; decor unlocks, paint and brand name are kept
	BuildService.ResetForRebirth(data)
	-- You sold the brand and its audience; you keep your founder following
	local keep = Constants.REBIRTH_FOLLOWER_KEEP + Economy.PerkStacks(data, "followers") * Constants.PERK_EFFECT.followers
	data.followers = math.max(Constants.STARTING_FOLLOWERS, data.followers * math.min(1, keep))
	data.perkChoices = rollPerkChoices() -- client shows the Founder Perk picker
	-- totalRevenue is lifetime (leaderboard); reset the rebirth progress marker instead
	data.stats.totalRevenue = 0

	FacilityService.SetTier(player, 1)
	DataService.Sync(player)
	return true, data.rebirthMultiplier
end

return RebirthService
