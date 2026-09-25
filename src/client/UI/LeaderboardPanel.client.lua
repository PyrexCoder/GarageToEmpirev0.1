-- Top brands by lifetime revenue. A "Top Brands" button (bottom-left) opens a
-- centred panel above everything else; close with ✕, a click outside, or Q.
-- Your own row is highlighted.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ClientState = require(script.Parent.ClientState)
local Format = require(script.Parent.Format)
local Theme = require(script.Parent.Theme)

local C = Theme.Colors
local ROW_HEIGHT = 28
local VISIBLE_ROWS = 10
local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

-- Open button
local buttonGui = Theme.Screen("LeaderboardButton", playerGui)
local openBtn = Theme.Button(buttonGui, "Top Brands", "Secondary", UDim2.new(0, 140, 0, 36))
openBtn.AnchorPoint = Vector2.new(0, 1)
openBtn.Position = UDim2.new(0, Theme.Margin, 1, -Theme.Margin)
local openStroke = Instance.new("UIStroke")
openStroke.Color = C.Stroke
openStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
openStroke.Parent = openBtn

-- Panel (above other UI)
local gui = Theme.Screen("LeaderboardPanel", playerGui, 15)
gui.Enabled = false
local overlay = Instance.new("TextButton")
overlay.Size = UDim2.fromScale(1, 1)
overlay.BackgroundColor3 = C.Overlay
overlay.BackgroundTransparency = 0.55
overlay.Text = ""
overlay.AutoButtonColor = false
overlay.Parent = gui

local panel = Theme.Card(gui, UDim.new(0, 360))
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
Theme.Stack(panel, 8)

local header = Theme.Group(panel, 26)
header.LayoutOrder = 1
Theme.Label(header, "Top Brands", "Title", { Size = UDim2.new(1, -30, 1, 0), TextSize = 18 })
local closeBtn = Theme.Button(header, "✕", "Ghost", UDim2.new(0, 26, 0, 26))
closeBtn.Position = UDim2.new(1, -26, 0, 0)
closeBtn.TextSize = 16
Theme.Label(panel, "Lifetime revenue across all runs", "Caption", { LayoutOrder = 2 })

local list = Instance.new("ScrollingFrame")
list.LayoutOrder = 3
list.Size = UDim2.new(1, 0, 0, ROW_HEIGHT * VISIBLE_ROWS)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 4
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.CanvasSize = UDim2.new()
list.Parent = panel
Theme.Stack(list, 2)

local empty = Theme.Label(list, "Loading…", "Caption")

local function setOpen(open)
	gui.Enabled = open
end
openBtn.Activated:Connect(function()
	setOpen(not gui.Enabled)
end)
closeBtn.Activated:Connect(function()
	setOpen(false)
end)
overlay.Activated:Connect(function()
	setOpen(false)
end)
UserInputService.InputBegan:Connect(function(input)
	if gui.Enabled and (input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.Escape) then
		setOpen(false)
	end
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

		Theme.Label(row, "#" .. entry.rank, "Caption", { Position = UDim2.new(0, 8, 0, 0), Size = UDim2.new(0, 34, 1, 0) })
		Theme.Label(row, entry.name, "Body", {
			Position = UDim2.new(0, 44, 0, 0),
			Size = UDim2.new(1, -150, 1, 0),
			TextTruncate = Enum.TextTruncate.AtEnd,
			Font = if isMe then Theme.Fonts.Bold else Theme.Fonts.Medium,
		})
		Theme.Label(row, Format.Money(entry.revenue), "Body", {
			Position = UDim2.new(1, -104, 0, 0),
			Size = UDim2.new(0, 96, 1, 0),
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
