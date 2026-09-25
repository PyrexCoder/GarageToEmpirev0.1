-- Global leaderboard by lifetime revenue (stats.lifetimeRevenue, never reset).
-- Pushes online players' scores and broadcasts the top LEADERBOARD_SIZE every
-- LEADERBOARD_REFRESH_SECONDS, plus a final push when a player leaves.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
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

-- Physical "Top Brands" board in the world (between the plot rows), top 10
local BOARD_CFRAME = CFrame.new(60, 10, 0) * CFrame.Angles(0, math.pi / 2, 0)
local boardRows = {}

local function buildBoard()
	local board = Instance.new("Part")
	board.Name = "TopBrandsBoard"
	board.Anchored = true
	board.Size = Vector3.new(18, 15, 0.6)
	board.CFrame = BOARD_CFRAME
	board.Color = Color3.fromRGB(15, 23, 42)
	board.Material = Enum.Material.SmoothPlastic
	for _, post in ipairs({ -7, 7 }) do
		local leg = Instance.new("Part")
		leg.Anchored = true
		leg.Size = Vector3.new(0.8, 3, 0.8)
		leg.CFrame = BOARD_CFRAME * CFrame.new(post, -9, 0)
		leg.Color = Color3.fromRGB(51, 65, 85)
		leg.Parent = board
	end
	-- Both faces, so it reads from either side of the road
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 30
		gui.Parent = board
		local layout = Instance.new("UIListLayout")
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Padding = UDim.new(0, 4)
		layout.Parent = gui
		local padding = Instance.new("UIPadding")
		padding.PaddingTop, padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 16), UDim.new(0, 24), UDim.new(0, 24)
		padding.Parent = gui
		local title = Instance.new("TextLabel")
		title.LayoutOrder = 0
		title.Size = UDim2.new(1, 0, 0, 56)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.GothamBlack
		title.TextScaled = true
		title.TextColor3 = Color3.fromRGB(250, 204, 21)
		title.Text = "TOP BRANDS"
		title.Parent = gui
		for i = 1, Constants.LEADERBOARD_BOARD_ROWS do
			local row = Instance.new("TextLabel")
			row.LayoutOrder = i
			row.Size = UDim2.new(1, 0, 0, 34)
			row.BackgroundTransparency = 1
			row.Font = Enum.Font.GothamBold
			row.TextScaled = true
			row.TextXAlignment = Enum.TextXAlignment.Left
			row.TextColor3 = Color3.new(1, 1, 1)
			row.Text = ""
			row.Parent = gui
			boardRows[i] = boardRows[i] or {}
			table.insert(boardRows[i], row)
		end
	end
	board.Parent = workspace
end

local function updateBoard(top)
	for i = 1, Constants.LEADERBOARD_BOARD_ROWS do
		local entry = top[i]
		for _, row in ipairs(boardRows[i] or {}) do
			row.Text = if entry then ("#%d  %s  —  $%s"):format(entry.rank, entry.name, NumberFormat.Short(entry.revenue)) else ""
		end
	end
end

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
	updateBoard(top)
	ReplicatedStorage.Remotes.LeaderboardUpdated:FireAllClients(top)
end

-- Sends the latest top list to one player (their UI missed the last broadcast)
function LeaderboardService.SendTo(player)
	ReplicatedStorage.Remotes.LeaderboardUpdated:FireClient(player, lastTop)
end

function LeaderboardService.Start()
	buildBoard()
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
