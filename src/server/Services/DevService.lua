-- Studio-only test commands (add cash, tier up, reset save). Does nothing on
-- live servers: RunService:IsStudio() is false there, so clients can't use it.
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local DataService = require(script.Parent.DataService)
local FacilityService = require(script.Parent.FacilityService)
local InventoryService = require(script.Parent.InventoryService)

local DevService = {}

local COMMANDS = {
	AddCash = function(player, data)
		data.cash += 10000
	end,

	-- Jumps to the next tier and sets lifetime revenue to match, like earning it
	NextTier = function(player, data)
		local nextTier = data.facilityTier + 1
		if not Constants.TIER_THRESHOLDS[nextTier] then return end
		data.facilityTier = nextTier
		data.stats.totalRevenue = math.max(data.stats.totalRevenue, Constants.TIER_THRESHOLDS[nextTier])
		FacilityService.SetTier(player, nextTier)
	end,

	-- Adds enough revenue to unlock Sell the Brand (counts toward the leaderboard too)
	RebirthReady = function(player, data)
		local missing = Constants.REBIRTH_REVENUE_THRESHOLD - data.stats.totalRevenue
		if missing > 0 then
			data.stats.totalRevenue += missing
			data.stats.lifetimeRevenue += missing
		end
	end,

	-- Delivers every pending restock now
	DeliverNow = function(player, data)
		for _, delivery in ipairs(data.deliveries) do
			delivery.arrivesAt = 0
		end
		InventoryService.Tick(player)
	end,

	ResetSave = function(player)
		local data = DataService.Reset(player)
		if data then FacilityService.SetTier(player, data.facilityTier) end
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
