-- Top brands by lifetime revenue. Bottom-left, collapsed by default; click the
-- header to expand. Your own row is highlighted.
local Players = game:GetService("Players")
local ClientState = require(script.Parent.ClientState)
local Format = require(script.Parent.Format)
local Theme = require(script.Parent.Theme)

local C = Theme.Colors
local ROW_HEIGHT = 24
local VISIBLE_ROWS = 8
local WIDTH = 260

local gui = Theme.Screen("LeaderboardPanel", Players.LocalPlayer:WaitForChild("PlayerGui"))

local panel = Theme.Card(gui, UDim.new(0, WIDTH))
panel.AnchorPoint = Vector2.new(0, 1)
panel.Position = UDim2.new(0, Theme.Margin, 1, -Theme.Margin)
Theme.Stack(panel, 6)

local header = Instance.new("TextButton")
header.LayoutOrder = 1
header.Size = UDim2.new(1, 0, 0, 22)
header.BackgroundTransparency = 1
header.Font = Theme.Fonts.Bold
header.TextSize = 15
header.TextXAlignment = Enum.TextXAlignment.Left
header.TextColor3 = C.Text
header.Parent = panel

local list = Instance.new("ScrollingFrame")
list.LayoutOrder = 2
list.Size = UDim2.new(1, 0, 0, ROW_HEIGHT * VISIBLE_ROWS)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 4
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.CanvasSize = UDim2.new()
list.Parent = panel
Theme.Stack(list, 2)

local empty = Theme.Label(list, "Loading…", "Caption")

local collapsed = true
local function setCollapsed(value)
	collapsed = value
	list.Visible = not collapsed
	header.Text = if collapsed then "Top Brands  ▸" else "Top Brands  ▾"
end
setCollapsed(true)
header.Activated:Connect(function()
	setCollapsed(not collapsed)
end)

local rows = {}

local function render(top)
	for _, row in ipairs(rows) do row:Destroy() end
	table.clear(rows)
	empty.Visible = #top == 0
	empty.Text = "No brands yet"

	for _, entry in ipairs(top) do
		local isMe = entry.userId == Players.LocalPlayer.UserId
		local row = Instance.new("Frame")
		row.LayoutOrder = entry.rank
		row.Size = UDim2.new(1, -6, 0, ROW_HEIGHT - 2)
		row.BackgroundColor3 = Color3.fromRGB(219, 234, 254)
		row.BackgroundTransparency = if isMe then 0 else 1
		row.Parent = list
		Theme.Corner(row, 6)

		Theme.Label(row, "#" .. entry.rank, "Caption", { Position = UDim2.new(0, 6, 0, 0), Size = UDim2.new(0, 30, 1, 0) })
		Theme.Label(row, entry.name, "Body", {
			Position = UDim2.new(0, 38, 0, 0),
			Size = UDim2.new(1, -130, 1, 0),
			TextSize = 13,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Font = if isMe then Theme.Fonts.Bold else Theme.Fonts.Medium,
		})
		Theme.Label(row, Format.Money(entry.revenue), "Body", {
			Position = UDim2.new(1, -92, 0, 0),
			Size = UDim2.new(0, 86, 1, 0),
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextColor3 = C.Success,
			Font = Theme.Fonts.Bold,
		})
		table.insert(rows, row)
	end
end

ClientState.LeaderboardChanged.Event:Connect(render)
if #ClientState.leaderboard > 0 then
	render(ClientState.leaderboard)
end
