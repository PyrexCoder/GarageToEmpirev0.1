-- Top brands by lifetime revenue (left side, under the dashboard and facility progress). Click the
-- header to collapse. Your own row is highlighted.
-- TODO (Phase 4): final styling.
local Players = game:GetService("Players")
local ClientState = require(script.Parent.ClientState)
local Format = require(script.Parent.Format)

local ROW_HEIGHT = 22
local VISIBLE_ROWS = 10

local gui = Instance.new("ScreenGui")
gui.Name = "LeaderboardPanel"
gui.ResetOnSpawn = false
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local panel = Instance.new("Frame")
panel.Position = UDim2.new(0, 16, 0, 370)
panel.Size = UDim2.new(0, 260, 0, 36 + ROW_HEIGHT * VISIBLE_ROWS + 8)
panel.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
panel.Parent = gui
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 12)

local header = Instance.new("TextButton")
header.Size = UDim2.new(1, -24, 0, 30)
header.Position = UDim2.new(0, 12, 0, 4)
header.BackgroundTransparency = 1
header.Font = Enum.Font.GothamBold
header.TextSize = 16
header.TextXAlignment = Enum.TextXAlignment.Left
header.TextColor3 = Color3.fromRGB(20, 22, 28)
header.Text = "Top Brands ▾"
header.Parent = panel

local list = Instance.new("ScrollingFrame")
list.Position = UDim2.new(0, 8, 0, 36)
list.Size = UDim2.new(1, -16, 1, -44)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 4
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.CanvasSize = UDim2.new()
list.Parent = panel

local layout = Instance.new("UIListLayout")
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = list

local empty = Instance.new("TextLabel")
empty.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
empty.BackgroundTransparency = 1
empty.Font = Enum.Font.Gotham
empty.TextSize = 13
empty.TextColor3 = Color3.fromRGB(105, 112, 125)
empty.Text = "Loading…"
empty.Parent = list

local collapsed = false
header.Activated:Connect(function()
	collapsed = not collapsed
	list.Visible = not collapsed
	header.Text = if collapsed then "Top Brands ▸" else "Top Brands ▾"
	panel.Size = if collapsed then UDim2.new(0, 260, 0, 38) else UDim2.new(0, 260, 0, 36 + ROW_HEIGHT * VISIBLE_ROWS + 8)
end)

local function cell(parent, text, xScale, xOffset, width, align, bold, color)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = UDim2.new(xScale, xOffset, 0, 0)
	l.Size = UDim2.new(0, width, 1, 0)
	l.Font = if bold then Enum.Font.GothamBold else Enum.Font.Gotham
	l.TextSize = 13
	l.TextXAlignment = align
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.TextColor3 = color
	l.Text = text
	l.Parent = parent
	return l
end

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
		row.Size = UDim2.new(1, -6, 0, ROW_HEIGHT)
		row.BackgroundColor3 = Color3.fromRGB(219, 234, 254)
		row.BackgroundTransparency = if isMe then 0 else 1
		row.Parent = list
		Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

		local text = Color3.fromRGB(20, 22, 28)
		cell(row, "#" .. entry.rank, 0, 6, 30, Enum.TextXAlignment.Left, true, Color3.fromRGB(105, 112, 125))
		cell(row, entry.name, 0, 38, 120, Enum.TextXAlignment.Left, isMe, text)
		cell(row, Format.Money(entry.revenue), 1, -90, 84, Enum.TextXAlignment.Right, true, Color3.fromRGB(22, 163, 74))
		table.insert(rows, row)
	end
end

ClientState.LeaderboardChanged.Event:Connect(render)
if #ClientState.leaderboard > 0 then
	render(ClientState.leaderboard)
end
