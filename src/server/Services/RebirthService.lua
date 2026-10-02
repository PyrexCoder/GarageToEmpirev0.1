local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local DataService = require(script.Parent.DataService)
local FacilityService = require(script.Parent.FacilityService)
local BuildService = require(script.Parent.BuildService)
local InboxService = require(script.Parent.InboxService)
local Perks = require(ReplicatedStorage.Shared.Perks)
local CreditService = require(script.Parent.CreditService)

local RebirthService = {}
local rng = Random.new()

-- The rolodex: PERK_CHOICES cards, each a different perk at a rolled rarity
local function dealPerks()
	return Perks.Deal(Constants.PERK_CHOICES, rng)
end

-- Founder Perk pick after Sell the Brand: card `index` of data.perkChoices.
-- Returns true, { id, rarity, value }.
function RebirthService.ChoosePerk(player, index)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local card = data.perkChoices[index]
	local def = card and Perks.Def(card.id)
	if not def then return false, "invalid_perk" end
	local value = Perks.Value(card)
	data.perks[card.id] = (data.perks[card.id] or 0) + value
	data.perkChoices = {}
	-- Perks that also pay out right away (this run has already started)
	if card.id == "shelf" then
		for _ = 1, value do BuildService.PlaceFreeShelf(player) end
	elseif card.id == "cash" then
		data.cash += value
	elseif card.id == "credits" then
		CreditService.Award(player, value, Perks.Def("credits").name)
	end
	DataService.Sync(player)
	return true, { id = card.id, rarity = card.rarity, value = value }
end

-- Shuffle the rolodex again for PERK_REDEAL_CREDITS Credits
function RebirthService.RedealPerks(player)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	if #data.perkChoices == 0 then return false, "invalid_perk" end
	if data.credits < Constants.PERK_REDEAL_CREDITS then return false, "not_enough_credits" end
	data.credits -= Constants.PERK_REDEAL_CREDITS
	data.perkChoices = dealPerks()
	DataService.Sync(player)
	return true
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
	data.cash = Constants.STARTING_CASH + Perks.Total(data, "cash") -- + Angel Investor perk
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
	local keep = Constants.REBIRTH_FOLLOWER_KEEP + Perks.Total(data, "followers")
	data.followers = math.max(Constants.STARTING_FOLLOWERS, data.followers * math.min(1, keep))
	data.perkChoices = dealPerks() -- client spins the Founder Perk rolodex
	-- totalRevenue is lifetime (leaderboard); reset the rebirth progress marker instead
	data.stats.totalRevenue = 0

	FacilityService.SetTier(player, 1)
	DataService.Sync(player)
	return true, data.rebirthMultiplier
end

return RebirthService
