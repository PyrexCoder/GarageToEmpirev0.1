local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local DataService = require(script.Parent.DataService)

local ordered = DataStoreService:GetOrderedDataStore("LifetimeRevenue_v1")
local LeaderboardService = {}

local function push(player)
	local data = DataService.Get(player)
	if not data then return end
	local prev = player:GetAttribute("LeaderboardLifetime") or 0
	local lifetime = prev + data.stats.sessionRevenue
	pcall(function() ordered:SetAsync(tostring(player.UserId), math.floor(lifetime)) end)
end

function LeaderboardService.Refresh()
	for _, p in ipairs(Players:GetPlayers()) do push(p) end
	local ok, pages = pcall(function()
		return ordered:GetSortedAsync(false, Constants.LEADERBOARD_SIZE)
	end)
	if not ok then return end
	local top = {}
	for rank, entry in ipairs(pages:GetCurrentPage()) do
		local name = "Unknown"
		local okName, n = pcall(Players.GetNameFromUserIdAsync, Players, tonumber(entry.key))
		if okName then name = n end
		top[rank] = { rank = rank, userId = tonumber(entry.key), name = name, revenue = entry.value }
	end
	ReplicatedStorage.Remotes.LeaderboardUpdated:FireAllClients(top)
end

function LeaderboardService.Start()
	task.spawn(function()
		while true do
			LeaderboardService.Refresh()
			task.wait(Constants.LEADERBOARD_REFRESH_SECONDS)
		end
	end)
end

return LeaderboardService
