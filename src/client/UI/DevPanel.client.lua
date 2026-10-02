-- Studio-only test buttons: a small "DEV" pill top-right that opens a compact,
-- grouped, scrollable grid. Never shows in the live game.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

if not RunService:IsStudio() then return end

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DevCommand", 10)
if not remote then return end

local Theme = require(script.Parent.Theme)

local GROUPS = {
	{ "Money", { { "AddCash", "+$10K" }, { "AddCredits", "+100 Credits" }, { "TogglePasses", "Toggle passes" }, { "NextDay", "Next day" } } },
	{ "Progress", { { "NextTier", "Next tier" }, { "BuyAllTiles", "All tiles" }, { "RebirthReady", "Rebirth ready" }, { "DealPerks", "Perk rolodex" }, { "DeliverNow", "Deliver now" } } },
	{ "Orders & events", { { "RushOrder", "Rush order" }, { "BundleOrder", "Bundle order" }, { "ReturnOrder", "Return order" }, { "EventNow", "Event now" }, { "MessageNow", "Message now" } } },
	{ "Save", { { "ResetSave", "Reset save" } } },
}

local ORANGE = Color3.fromRGB(234, 88, 12)
local DARK_ORANGE = Color3.fromRGB(154, 52, 18)
local PALE = Color3.fromRGB(255, 237, 213)

local gui = Theme.Screen("DevPanel", Players.LocalPlayer:WaitForChild("PlayerGui"), 20)

local pill = Instance.new("TextButton")
pill.AnchorPoint = Vector2.new(1, 0)
pill.Position = UDim2.new(1, -(Theme.Margin + 84 + 8), 0, Theme.Margin) -- left of the Settings pill
pill.Size = UDim2.new(0, 64, 0, 28)
pill.BackgroundColor3 = ORANGE
pill.TextColor3 = Color3.new(1, 1, 1)
pill.Font = Theme.Fonts.Bold
pill.TextSize = 13
pill.Text = "DEV"
pill.Parent = gui
Theme.Corner(pill, 999)

local panel = Instance.new("ScrollingFrame")
panel.AnchorPoint = Vector2.new(1, 0)
panel.Position = UDim2.new(1, -Theme.Margin, 0, Theme.Margin + 34)
panel.Size = UDim2.new(0, 236, 0.55, 0)
panel.BackgroundColor3 = PALE
panel.BorderSizePixel = 0
panel.ScrollBarThickness = 4
panel.AutomaticCanvasSize = Enum.AutomaticSize.Y
panel.CanvasSize = UDim2.new()
panel.Visible = false
panel.Parent = gui
Theme.Corner(panel, 10)
Theme.Pad(panel, 8)
local list = Instance.new("UIListLayout")
list.Padding = UDim.new(0, 6)
list.SortOrder = Enum.SortOrder.LayoutOrder
list.Parent = panel

for g, group in ipairs(GROUPS) do
	local heading = Theme.Label(panel, string.upper(group[1]), "Label", {
		LayoutOrder = g * 2 - 1,
		TextColor3 = DARK_ORANGE,
		Size = UDim2.new(1, 0, 0, 14),
		TextSize = 11,
	})
	heading.Name = "Heading"
	local grid = Instance.new("Frame")
	grid.LayoutOrder = g * 2
	grid.BackgroundTransparency = 1
	grid.Size = UDim2.new(1, 0, 0, 0)
	grid.AutomaticSize = Enum.AutomaticSize.Y
	grid.Parent = panel
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.new(0.5, -3, 0, 26)
	layout.CellPadding = UDim2.new(0, 6, 0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = grid
	for i, entry in ipairs(group[2]) do
		local command, text = entry[1], entry[2]
		local b = Instance.new("TextButton")
		b.LayoutOrder = i
		b.BackgroundColor3 = if command == "ResetSave" then Color3.fromRGB(185, 28, 28) else ORANGE
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Font = Theme.Fonts.Bold
		b.TextSize = 12
		b.TextWrapped = true
		b.Text = text
		b.Parent = grid
		Theme.Corner(b, 6)
		b.Activated:Connect(function()
			remote:FireServer(command)
		end)
	end
end

pill.Activated:Connect(function()
	panel.Visible = not panel.Visible
	pill.Text = if panel.Visible then "Hide" else "DEV"
end)
