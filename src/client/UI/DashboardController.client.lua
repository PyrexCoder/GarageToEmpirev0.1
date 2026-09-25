-- Builds the main dashboard: revenue ticker, tier label, rebirth button.
-- TODO (Phase 1/4): replace placeholder Frames with final styled UI.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Constants = require(ReplicatedStorage.Shared.Constants)
local ProductCatalog = require(ReplicatedStorage.Shared.ProductCatalog)
local Economy = require(ReplicatedStorage.Shared.Economy)
local ClientState = require(script.Parent.ClientState)
local Format = require(script.Parent.Format)
local Toast = require(script.Parent.Toast) -- also shows failed-action messages from the server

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

local incomeLabel = cashLabel:Clone()
incomeLabel.Position = UDim2.new(0, 16, 0, 50)
incomeLabel.Size = UDim2.new(0, 260, 0, 22)
incomeLabel.TextSize = 16
incomeLabel.Parent = gui

local tierLabel = cashLabel:Clone()
tierLabel.Position = UDim2.new(0, 16, 0, 74)
tierLabel.Size = UDim2.new(0, 260, 0, 22)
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

-- Cash expected after `seconds` more of selling: sales (capped by stock) minus active ad spend
local function projectedGain(data, seconds, now)
	local total = 0
	for skuId, inv in pairs(data.inventory) do
		local sku = ProductCatalog[skuId]
		if sku and inv.stock > 0 then
			local units = math.min(inv.stock, Economy.SellRate(sku, Economy.EffectiveAdLevel(data, inv, now)) * seconds)
			total += units * sku.sellPrice * Economy.RevenueMultiplier(data)
			total -= Economy.ActiveAdCostPerSecond(sku, inv) * seconds
		end
	end
	return total
end

local lastTier = nil
local snapshotCash = 0
local snapshotAt = os.clock()

local function render(data)
	snapshotCash = data.cash
	snapshotAt = os.clock()
	cashLabel.Text = Format.Money(data.cash)

	local net = projectedGain(data, 1, workspace:GetServerTimeNow())
	incomeLabel.Text = (net >= 0 and "+" or "") .. Format.Rate(net)
	incomeLabel.TextColor3 = if net >= 0 then Color3.fromRGB(22, 163, 74) else Color3.fromRGB(220, 38, 38)
	tierLabel.Text = string.format("Tier %d · %s · x%.1f", data.facilityTier, Constants.TIER_NAMES[data.facilityTier], data.rebirthMultiplier)
	rebirthBtn.Visible = data.stats.totalRevenue >= Constants.REBIRTH_REVENUE_THRESHOLD

	if lastTier and data.facilityTier > lastTier then
		local slots = Constants.TIER_SLOTS[data.facilityTier]
		local slotText = if slots == math.huge then "unlimited product slots" else ("%d product slots"):format(slots)
		Toast.Show(("Upgraded to %s! %s"):format(Constants.TIER_NAMES[data.facilityTier], slotText))
	end
	lastTier = data.facilityTier
end

ClientState.Changed.Event:Connect(render)
if ClientState.data then
	render(ClientState.data)
end

-- Smooth cash ticker: counts up between server updates using the current rate.
-- Display only; every server snapshot snaps it back to the real value.
RunService.RenderStepped:Connect(function()
	local data = ClientState.data
	if not data then return end
	local elapsed = math.min(os.clock() - snapshotAt, Constants.SELL_TICK_SECONDS)
	local shown = math.max(0, snapshotCash + projectedGain(data, elapsed, workspace:GetServerTimeNow()))
	cashLabel.Text = Format.Money(shown)
end)
