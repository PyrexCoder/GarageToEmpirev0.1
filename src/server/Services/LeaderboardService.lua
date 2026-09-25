-- Global leaderboard by lifetime revenue (stats.lifetimeRevenue, never reset).
-- Pushes online players' scores and broadcasts the top LEADERBOARD_SIZE every
-- LEADERBOARD_REFRESH_SECONDS, plus a final push when a player leaves.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local DataService = require(script.Parent.DataService)

local ordered
do
	local ok, result = pcall(function() return DataStoreService:GetOrderedDataStore("LifetimeRevenue_v1") end)
	if ok then
		ordered = result
	else
		warn("[LeaderboardService] OrderedDataStore unavailable, leaderboard disabled:", result)
	end
end

local LeaderboardService = {}

local lastPushed = {} -- [userId] = value last written, to skip unchanged writes
local nameCache = {} -- [userId] = display name
local lastTop = {} -- latest broadcast, for players whose UI just started

-- Writes the player's lifetime revenue if it changed since the last write
function LeaderboardService.Push(player)
	local data = DataService.Get(player)
	if not data or not ordered then return end
	local userId = player.UserId
	-- OrderedDataStore values are 64-bit integers; cap far below that
	local value = math.floor(math.min(data.stats.lifetimeRevenue, 2 ^ 53))
	if lastPushed[userId] == value then return end
	local ok, err = pcall(function() ordered:SetAsync(tostring(userId), value) end)
	if ok then
		lastPushed[userId] = value
	else
		warn("[LeaderboardService] Push failed for", player.Name, err)
	end
end

local function nameFor(userId)
	if nameCache[userId] then return nameCache[userId] end
	local player = Players:GetPlayerByUserId(userId)
	if player then
		nameCache[userId] = player.Name
		return player.Name
	end
	local ok, name = pcall(Players.GetNameFromUserIdAsync, Players, userId)
	if ok then
		nameCache[userId] = name
		return name
	end
	return "Unknown"
end

function LeaderboardService.Refresh()
	if not ordered then return end
	for _, p in ipairs(Players:GetPlayers()) do LeaderboardService.Push(p) end
	local ok, pages = pcall(function()
		return ordered:GetSortedAsync(false, Constants.LEADERBOARD_SIZE)
	end)
	if not ok then
		warn("[LeaderboardService] Refresh failed:", pages)
		return
	end
	local top = {}
	for rank, entry in ipairs(pages:GetCurrentPage()) do
		local userId = tonumber(entry.key)
		top[rank] = { rank = rank, userId = userId, name = nameFor(userId), revenue = entry.value }
	end
	lastTop = top
	ReplicatedStorage.Remotes.LeaderboardUpdated:FireAllClients(top)
end

-- Sends the latest top list to one player (their UI missed the last broadcast)
function LeaderboardService.SendTo(player)
	ReplicatedStorage.Remotes.LeaderboardUpdated:FireClient(player, lastTop)
end

function LeaderboardService.Start()
	Players.PlayerRemoving:Connect(function(player)
		lastPushed[player.UserId] = nil
	end)
	task.spawn(function()
		while true do
			LeaderboardService.Refresh()
			task.wait(Constants.LEADERBOARD_REFRESH_SECONDS)
		end
	end)
end

return LeaderboardService
