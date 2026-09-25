-- Builds the main dashboard: revenue ticker, tier label, rebirth button.
-- TODO (Phase 1/4): replace placeholder Frames with final styled UI.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Constants = require(ReplicatedStorage.Shared.Constants)
local ClientState = require(script.Parent.ClientState)
local Format = require(script.Parent.Format)
require(script.Parent.Toast) -- shows failed-action messages from the server

local gui = Instance.new("ScreenGui")
gui.Name = "Dashboard"
gui.ResetOnSpawn = false
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local cashLabel = Instance.new("TextLabel")
cashLabel.Size = UDim2.new(0, 260, 0, 40)
cashLabel.Position = UDim2.new(0, 16, 0, 16)
cashLabel.Font = Enum.Font.GothamBold
cashLabel.TextSize = 22
cashLabel.TextXAlignment = Enum.TextXAlignment.Left
cashLabel.BackgroundTransparency = 1
cashLabel.TextColor3 = Color3.fromRGB(20, 20, 20)
cashLabel.Parent = gui

local tierLabel = cashLabel:Clone()
tierLabel.Position = UDim2.new(0, 16, 0, 56)
tierLabel.TextSize = 16
tierLabel.Font = Enum.Font.Gotham
tierLabel.Parent = gui

local rebirthBtn = Instance.new("TextButton")
rebirthBtn.Size = UDim2.new(0, 180, 0, 36)
rebirthBtn.Position = UDim2.new(1, -196, 0, 16)
rebirthBtn.Text = "Sell the Brand"
rebirthBtn.Font = Enum.Font.GothamBold
rebirthBtn.TextSize = 16
rebirthBtn.Visible = false
rebirthBtn.Parent = gui
rebirthBtn.MouseButton1Click:Connect(function()
	Remotes.RequestRebirth:FireServer()
end)

local function render(data)
	cashLabel.Text = Format.Money(data.cash)
	tierLabel.Text = string.format("Tier %d · %s · x%.1f", data.facilityTier, Constants.TIER_NAMES[data.facilityTier], data.rebirthMultiplier)
	rebirthBtn.Visible = data.stats.totalRevenue >= Constants.REBIRTH_REVENUE_THRESHOLD
end

ClientState.Changed.Event:Connect(render)
if ClientState.data then
	render(ClientState.data)
end
