-- Studio-only test commands (add cash, tier up, reset save). Does nothing on
-- live servers: RunService:IsStudio() is false there, so clients can't use it.
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local Grid = require(ReplicatedStorage.Shared.Grid)
local Perks = require(ReplicatedStorage.Shared.Perks)
local DataService = require(script.Parent.DataService)
local FacilityService = require(script.Parent.FacilityService)
local InventoryService = require(script.Parent.InventoryService)
local BuildService = require(script.Parent.BuildService)
local InboxService = require(script.Parent.InboxService)
local GamepassService = require(script.Parent.GamepassService)
local CreditService = require(script.Parent.CreditService)
local OrderService = require(script.Parent.OrderService)
local TutorialService = require(script.Parent.TutorialService)

local DevService = {}

local COMMANDS = {
	AddCash = function(player, data)
		data.cash += 10000
	end,

	AddCredits = function(player, data)
		data.credits += 100
	end,

	-- Turns every gamepass on (or all off if they're all on) to test their effects
	TogglePasses = function(player, data)
		local allOn = true
		for _, owned in pairs(data.gamepasses) do
			if not owned then allOn = false end
		end
		for key in pairs(data.gamepasses) do
			data.gamepasses[key] = not allOn
		end
		print("[DevService] Gamepasses", if allOn then "off" else "on")
		GamepassService.Refresh(player)
	end,

	-- Pretends the last claim was yesterday and claims today's reward now (streak +1)
	NextDay = function(player, data)
		data.daily.lastDay = os.time() // 86400 - 1
		CreditService.OnLoaded(player, 0)
	end,

	-- Jumps to the next tier and sets lifetime revenue to match, like earning it
	-- Moves to the next facility for free, skipping the revenue/rating/cash checks
	NextTier = function(player, data)
		local nextTier = data.facilityTier + 1
		if not Constants.TIER_THRESHOLDS[nextTier] then return end
		data.stats.totalRevenue = math.max(data.stats.totalRevenue, Constants.TIER_THRESHOLDS[nextTier])
		BuildService.MoveFacility(player, true)
	end,

	-- Buys every cell at concrete so the Facility Rating reaches 50%+
	BuyAllTiles = function(player, data)
		local cols, rows = Grid.Size(data.facilityTier)
		for x = 0, cols - 1 do
			for z = 0, rows - 1 do
				local key = Grid.Key(x, z)
				data.tiles[key] = math.max(data.tiles[key] or 0, 1)
			end
		end
		data.layoutVersion += 1
		FacilityService.SetTier(player, data.facilityTier)
	end,

	-- Adds enough revenue to unlock Sell the Brand (counts toward the leaderboard too)
	RebirthReady = function(player, data)
		local missing = Constants.REBIRTH_REVENUE_THRESHOLD - data.stats.totalRevenue
		if missing > 0 then
			data.stats.totalRevenue += missing
			data.stats.lifetimeRevenue += missing
		end
	end,

	-- Opens the Founder Perk rolodex without selling the brand
	DealPerks = function(_player, data)
		data.perkChoices = Perks.Deal(Constants.PERK_CHOICES, Random.new())
	end,

	-- Phone message / random event on the next tick (≤5s)
	MessageNow = function(player)
		InboxService.ForceNext(player)
	end,
	EventNow = function(player, data)
		data.events.nextEventAt = 1
	end,

	-- Queues a special order now (needs stock; Bundle needs 2 stocked products)
	RushOrder = function(player)
		if not OrderService.DevSpecial(player, "Rush") then warn("[DevService] Rush needs a product in stock") end
	end,
	BundleOrder = function(player)
		if not OrderService.DevSpecial(player, "Bundle") then warn("[DevService] Bundle needs 2 products in stock") end
	end,
	ReturnOrder = function(player)
		if not OrderService.DevSpecial(player, "Return") then warn("[DevService] Return needs a product in stock") end
	end,

	-- Delivers every pending restock now (without waiting for the van)
	DeliverNow = function(player, data)
		for _, delivery in ipairs(data.deliveries) do
			delivery.arrivesAt = 0
		end
		InventoryService.DeliverReady(player)
	end,

	ResetSave = function(player)
		local data = DataService.Reset(player)
		if data then
			TutorialService.Begin(player, true) -- plays like a brand-new save
			BuildService.OnLoaded(player)
			FacilityService.SetTier(player, data.facilityTier)
		end
	end,
}

function DevService.Start()
	if not RunService:IsStudio() then return end

	local remote = Instance.new("RemoteEvent")
	remote.Name = "DevCommand"
	remote.Parent = ReplicatedStorage.Remotes

	remote.OnServerEvent:Connect(function(player, command)
		local run = type(command) == "string" and COMMANDS[command]
		local data = DataService.Get(player)
		if not run or not data then return end
		run(player, data)
		print(("[DevService] %s ran %s"):format(player.Name, command))
		DataService.Sync(player)
	end)

	print("[DevService] Studio dev tools enabled")
end

return DevService
