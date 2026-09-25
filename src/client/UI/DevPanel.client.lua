-- Studio-only test buttons (top, left of the Products panel; click DEV to expand). Never shows in the live game.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

if not RunService:IsStudio() then return end

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DevCommand", 10)
if not remote then return end

local BUTTONS = {
	{ "AddCash", "+$10,000" },
	{ "AddCredits", "+100 Credits" },
	{ "TogglePasses", "Toggle passes" },
	{ "NextDay", "Next day (rejoin)" },
	{ "NextTier", "Next tier" },
	{ "BuyAllTiles", "Buy all tiles" },
	{ "RebirthReady", "Rebirth ready" },
	{ "DeliverNow", "Deliver now" },
	{ "MessageNow", "Message now" },
	{ "EventNow", "Event now" },
	{ "RushOrder", "Rush order" },
	{ "BundleOrder", "Bundle order" },
	{ "ReturnOrder", "Return order" },
	{ "ResetSave", "Reset save" },
}

local gui = Instance.new("ScreenGui")
gui.Name = "DevPanel"
gui.ResetOnSpawn = false
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local frame = Instance.new("Frame")
frame.AnchorPoint = Vector2.new(1, 0)
frame.Position = UDim2.new(1, -16, 0, 16)
frame.Size = UDim2.new(0, 0, 0, 0)
frame.AutomaticSize = Enum.AutomaticSize.XY
frame.BackgroundColor3 = Color3.fromRGB(255, 237, 213)
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)

local padding = Instance.new("UIPadding")
padding.PaddingTop = UDim.new(0, 8)
padding.PaddingBottom = UDim.new(0, 8)
padding.PaddingLeft = UDim.new(0, 8)
padding.PaddingRight = UDim.new(0, 8)
padding.Parent = frame

local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 6)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = frame

local title = Instance.new("TextButton")
title.Size = UDim2.new(0, 124, 0, 18)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextColor3 = Color3.fromRGB(154, 52, 18)
title.Parent = frame

local buttons = {}
local expanded = false
local function setExpanded(value)
	expanded = value
	title.Text = if expanded then "DEV TOOLS  ▾" else "DEV  ▸"
	for _, b in ipairs(buttons) do b.Visible = expanded end
end
title.Activated:Connect(function()
	setExpanded(not expanded)
end)

for index, entry in ipairs(BUTTONS) do
	local command, text = entry[1], entry[2]
	local b = Instance.new("TextButton")
	b.LayoutOrder = index
	b.Size = UDim2.new(0, 124, 0, 28)
	b.BackgroundColor3 = Color3.fromRGB(234, 88, 12)
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 13
	b.Text = text
	b.Parent = frame
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
	b.Activated:Connect(function()
		remote:FireServer(command)
	end)
	table.insert(buttons, b)
end
setExpanded(false)
