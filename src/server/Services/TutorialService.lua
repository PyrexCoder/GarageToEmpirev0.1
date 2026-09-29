-- Onboarding (shared/Tutorial.lua): advances data.tutorialStep when the player does each step.
--   * OnAction(player, action): InitServer calls it for every successful remote action
--     (RestockRequest, AcceptOrder, BuyTile, InboxRespond, BuyProduct)
--   * OnVanVisit: step 3 finishes when the van picks up parcels
--   * Tick: keeps step 2 supplied with an order and step 5 with a safe Small creator DM
--   * Command(player, "skip" | "next" | "replay"): Settings / the tutorial card
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Tutorial = require(ReplicatedStorage.Shared.Tutorial)
local DataService = require(script.Parent.DataService)
local OrderService = require(script.Parent.OrderService)
local InboxService = require(script.Parent.InboxService)

local TutorialService = {}

-- Remote action that finishes each step
local ACTION_STEP = {
	RestockRequest = 1,
	AcceptOrder = 2,
	BuyTile = 4,
	InboxRespond = 5,
	BuyProduct = 6,
}

-- Makes sure the current step has what it needs (an order to accept, a DM to answer)
local function supply(player, data)
	local step = data.tutorialStep
	if step == 2 then
		OrderService.TutorialOrder(player)
	elseif step == 5 then
		InboxService.TutorialOffer(player)
	end
end

local function advance(player, data)
	data.tutorialStep += 1
	if data.tutorialStep >= Tutorial.DONE then
		data.tutorialStep = Tutorial.DONE
		data.tutorialReplay = false
		print(("[TutorialService] %s finished the tutorial"):format(player.Name))
	end
	supply(player, data)
	DataService.Sync(player)
end

-- Starts the tutorial at step 1. fresh = a brand-new save: the Basic Tee starts part-stocked
-- so step 1's restock has room. Replays (from Settings) don't touch stock and allow "next".
function TutorialService.Begin(player, fresh)
	local data = DataService.Get(player)
	if not data then return end
	data.tutorialStep = 1
	data.tutorialReplay = not fresh
	if fresh then
		local tee = data.inventory.basic_tshirt
		if tee then tee.stock = math.min(tee.stock, Tutorial.START_STOCK) end
	end
end

-- After load: new saves start the tutorial (old saves were set to DONE by DataService)
function TutorialService.OnLoaded(player, isNew)
	if isNew then TutorialService.Begin(player, true) end
end

function TutorialService.OnAction(player, action)
	local data = DataService.Get(player)
	local step = ACTION_STEP[action]
	if data and step and data.tutorialStep == step then
		advance(player, data)
	end
end

-- Called by PayoutService on every van visit
function TutorialService.OnVanVisit(player, data, parcels)
	if data.tutorialStep == 3 and parcels > 0 then
		advance(player, data)
	end
end

function TutorialService.Tick(player)
	local data = DataService.Get(player)
	if data and Tutorial.Active(data) then supply(player, data) end
end

function TutorialService.Command(player, command)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	if command == "skip" then
		if not Tutorial.Active(data) then return false, "tutorial_off" end
		data.tutorialStep = Tutorial.DONE
		data.tutorialReplay = false
	elseif command == "next" then
		-- Replays only: a step may not be doable on an older save (e.g. a full Shelf)
		if not Tutorial.Active(data) or not data.tutorialReplay then return false, "tutorial_off" end
		advance(player, data)
		return true
	elseif command == "replay" then
		TutorialService.Begin(player, false)
		supply(player, data)
	else
		return false, "invalid_command"
	end
	DataService.Sync(player)
	return true
end

return TutorialService
