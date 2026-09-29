-- The delivery van visits on a timer (nextPayoutAt), or immediately with Ship Now
-- for a fee. Each visit drops off ready restocks, picks up the parcel pile and pays
-- pendingBalance (sales revenue) into cash, then fires VanVisit for the client
-- animation. Timing is saved, so a visit that came due offline happens on return.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local Economy = require(ReplicatedStorage.Shared.Economy)
local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)
local LoanService = require(script.Parent.LoanService)
local InboxService = require(script.Parent.InboxService)
local TutorialService = require(script.Parent.TutorialService)

local CHECK_INTERVAL = 0.25

local PayoutService = {}

local function scheduleNext(data)
	data.nextPayoutAt = os.time() + Economy.PayoutCycleSeconds(data)
end

local function pay(player, data, amount, source)
	if amount > 0 then
		data.cash += amount
		ReplicatedStorage.Remotes.PayoutReceived:FireClient(player, amount, source)
	end
end

-- Drop off ready restocks, pick up parcels, tell the client what happened
local function vanVisit(player, data, amount, source, repaid)
	local delivered = InventoryService.DeliverReady(player)
	local parcels = data.parcels
	local tags = data.parcelTags
	data.parcels = 0
	data.parcelTags = { creator = 0, retail = 0 }
	InboxService.OnVanLeft(player, data) -- creator shipments are on their way
	TutorialService.OnVanVisit(player, data, parcels)
	ReplicatedStorage.Remotes.VanVisit:FireClient(player, {
		amount = amount, parcels = parcels, delivered = delivered, source = source, repaid = repaid,
		creatorParcels = tags.creator, retailParcels = tags.retail,
	})
end

-- Scheduled van: pays out whatever is pending and starts the next cycle
local function payout(player, data)
	local amount, repaid = LoanService.TakeRepayment(data, data.pendingBalance)
	data.pendingBalance = 0
	pay(player, data, amount, "payout")
	vanVisit(player, data, amount, "payout", repaid)
	scheduleNext(data)
	DataService.Sync(player)
end

-- Call once after load: pays out a cycle that finished while offline, or schedules the first one
function PayoutService.OnLoaded(player)
	local data = DataService.Get(player)
	if not data then return end
	if data.nextPayoutAt == 0 then
		scheduleNext(data)
	elseif os.time() >= data.nextPayoutAt then
		payout(player, data)
	end
end

-- Ship Now: pay pending immediately minus SHIP_NOW_FEE, and restart the cycle
function PayoutService.ShipNow(player)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	if data.pendingBalance <= 0 then return false, "nothing_pending" end

	local amount, repaid = LoanService.TakeRepayment(data, data.pendingBalance * (1 - Constants.SHIP_NOW_FEE))
	data.pendingBalance = 0
	pay(player, data, amount, "shipNow")
	vanVisit(player, data, amount, "shipNow", repaid)
	scheduleNext(data)
	DataService.Sync(player)
	return true
end

-- For anything paid straight to cash (not via the van), with the client money pop
function PayoutService.Award(player, amount, source)
	local data = DataService.Get(player)
	if not data then return end
	pay(player, data, amount, source)
	DataService.Sync(player)
end

function PayoutService.Start()
	task.spawn(function()
		while true do
			task.wait(CHECK_INTERVAL)
			local now = os.time()
			for _, player in ipairs(Players:GetPlayers()) do
				local data = DataService.Get(player)
				if data then
					if data.nextPayoutAt == 0 then
						scheduleNext(data) -- e.g. after a dev Reset save
					elseif now >= data.nextPayoutAt then
						payout(player, data)
					end
				end
			end
		end
	end)
end

return PayoutService
