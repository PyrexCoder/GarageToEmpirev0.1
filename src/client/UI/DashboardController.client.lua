-- Builds the main dashboard: cash, pending payout + Ship Now, income rate,
-- tier label, rebirth button. Cash only moves on payouts: PayoutReceived
-- animates it counting up with a "+$X" pop.
-- TODO (Phase 4): replace placeholder Frames with final styled UI.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Constants = require(ReplicatedStorage.Shared.Constants)
local ProductCatalog = require(ReplicatedStorage.Shared.ProductCatalog)
local Economy = require(ReplicatedStorage.Shared.Economy)
local ClientState = require(script.Parent.ClientState)
local Format = require(script.Parent.Format)
local Toast = require(script.Parent.Toast) -- also shows failed-action messages from the server

local COUNT_UP_SECONDS = 1
local GREEN = Color3.fromRGB(22, 163, 74)
local RED = Color3.fromRGB(220, 38, 38)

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

local pendingLabel = cashLabel:Clone()
pendingLabel.Position = UDim2.new(0, 16, 0, 50)
pendingLabel.Size = UDim2.new(0, 300, 0, 20)
pendingLabel.TextSize = 15
pendingLabel.Font = Enum.Font.GothamMedium
pendingLabel.TextColor3 = Color3.fromRGB(80, 86, 98)
pendingLabel.Parent = gui

local shipBtn = Instance.new("TextButton")
shipBtn.Size = UDim2.new(0, 150, 0, 26)
shipBtn.Position = UDim2.new(0, 16, 0, 74)
shipBtn.Font = Enum.Font.GothamBold
shipBtn.TextSize = 13
shipBtn.TextColor3 = Color3.new(1, 1, 1)
shipBtn.Text = ("Ship now (−%d%% fee)"):format(Constants.SHIP_NOW_FEE * 100)
shipBtn.Parent = gui
Instance.new("UICorner", shipBtn).CornerRadius = UDim.new(0, 8)
shipBtn.Activated:Connect(function()
	Remotes.ShipNow:FireServer()
end)

local incomeLabel = cashLabel:Clone()
incomeLabel.Position = UDim2.new(0, 16, 0, 104)
incomeLabel.Size = UDim2.new(0, 260, 0, 22)
incomeLabel.TextSize = 16
incomeLabel.Parent = gui

local tierLabel = cashLabel:Clone()
tierLabel.Position = UDim2.new(0, 16, 0, 128)
tierLabel.Size = UDim2.new(0, 260, 0, 22)
tierLabel.TextSize = 16
tierLabel.Font = Enum.Font.Gotham
tierLabel.Parent = gui

local followersLabel = tierLabel:Clone()
followersLabel.Position = UDim2.new(0, 16, 0, 150)
followersLabel.Parent = gui

-- Facility Rating bar + next-tier requirements + Move button
local progress = Instance.new("Frame")
progress.Position = UDim2.new(0, 16, 0, 178)
progress.Size = UDim2.new(0, 260, 0, 0)
progress.AutomaticSize = Enum.AutomaticSize.Y
progress.BackgroundColor3 = Color3.new(1, 1, 1)
progress.Parent = gui
Instance.new("UICorner", progress).CornerRadius = UDim.new(0, 12)
local progressPadding = Instance.new("UIPadding")
progressPadding.PaddingTop = UDim.new(0, 10)
progressPadding.PaddingBottom = UDim.new(0, 10)
progressPadding.PaddingLeft = UDim.new(0, 12)
progressPadding.PaddingRight = UDim.new(0, 12)
progressPadding.Parent = progress
local progressLayout = Instance.new("UIListLayout")
progressLayout.Padding = UDim.new(0, 4)
progressLayout.SortOrder = Enum.SortOrder.LayoutOrder
progressLayout.Parent = progress

local function progressLabel(order, size, bold)
	local l = Instance.new("TextLabel")
	l.LayoutOrder = order
	l.Size = UDim2.new(1, 0, 0, size + 4)
	l.BackgroundTransparency = 1
	l.Font = if bold then Enum.Font.GothamBold else Enum.Font.Gotham
	l.TextSize = size
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextColor3 = Color3.fromRGB(20, 22, 28)
	l.Parent = progress
	return l
end

local ratingLabel = progressLabel(1, 14, true)
local ratingBar = Instance.new("Frame")
ratingBar.LayoutOrder = 2
ratingBar.Size = UDim2.new(1, 0, 0, 8)
ratingBar.BackgroundColor3 = Color3.fromRGB(226, 232, 240)
ratingBar.Parent = progress
Instance.new("UICorner", ratingBar).CornerRadius = UDim.new(1, 0)
local ratingFill = Instance.new("Frame")
ratingFill.Size = UDim2.new(0, 0, 1, 0)
ratingFill.BackgroundColor3 = Color3.fromRGB(37, 99, 235)
ratingFill.Parent = ratingBar
Instance.new("UICorner", ratingFill).CornerRadius = UDim.new(1, 0)
-- Marker at the rating needed to move
local ratingMark = Instance.new("Frame")
ratingMark.AnchorPoint = Vector2.new(0.5, 0.5)
ratingMark.Position = UDim2.new(Constants.MOVE_RATING_REQUIRED, 0, 0.5, 0)
ratingMark.Size = UDim2.new(0, 2, 1, 6)
ratingMark.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
ratingMark.BorderSizePixel = 0
ratingMark.Parent = ratingBar

local nextLabel = progressLabel(3, 13, true)
local revenueReq = progressLabel(4, 13)
local ratingReq = progressLabel(5, 13)
local cashReq = progressLabel(6, 13)

local moveBtn = Instance.new("TextButton")
moveBtn.LayoutOrder = 7
moveBtn.Size = UDim2.new(1, 0, 0, 30)
moveBtn.BackgroundColor3 = Color3.fromRGB(22, 163, 74)
moveBtn.TextColor3 = Color3.new(1, 1, 1)
moveBtn.Font = Enum.Font.GothamBold
moveBtn.TextSize = 14
moveBtn.Visible = false
moveBtn.Parent = progress
Instance.new("UICorner", moveBtn).CornerRadius = UDim.new(0, 8)
moveBtn.Activated:Connect(function()
	Remotes.MoveFacility:FireServer()
end)

local function requirementText(label, ok, text)
	label.Text = (if ok then "✓ " else "✗ ") .. text
	label.TextColor3 = if ok then Color3.fromRGB(22, 163, 74) else Color3.fromRGB(220, 38, 38)
end

local function renderProgress(data)
	local rating = Economy.FacilityRating(data)
	ratingLabel.Text = ("Facility Rating %d%%"):format(math.floor(rating * 100))
	ratingFill.Size = UDim2.new(rating, 0, 1, 0)

	local req = Economy.MoveRequirements(data)
	local showReq = req ~= nil
	for _, l in ipairs({ nextLabel, revenueReq, ratingReq, cashReq }) do
		l.Visible = showReq
	end
	moveBtn.Visible = showReq and req.ready
	if not req then return end
	local nextName = Constants.TIER_NAMES[req.nextTier]
	nextLabel.Text = "Next: " .. nextName
	requirementText(revenueReq, req.revenueOk, ("Revenue %s / %s"):format(Format.Money(data.stats.totalRevenue), Format.Money(req.threshold)))
	requirementText(ratingReq, req.ratingOk, ("Rating %d%% / %d%%"):format(math.floor(req.rating * 100), Constants.MOVE_RATING_REQUIRED * 100))
	requirementText(cashReq, req.cashOk, ("Cash %s / %s move cost"):format(Format.Money(data.cash), Format.Money(req.cost)))
	moveBtn.Text = ("Move to %s · %s"):format(nextName, Format.Money(req.cost))
end

-- "+$X" that floats up next to the cash label on payouts
local popLabel = cashLabel:Clone()
popLabel.TextColor3 = GREEN
popLabel.TextTransparency = 1
popLabel.ZIndex = 2
popLabel.Parent = gui

local rebirthBtn = Instance.new("TextButton")
rebirthBtn.Size = UDim2.new(0, 220, 0, 36)
rebirthBtn.Position = UDim2.new(1, -236, 0, 16)
rebirthBtn.Text = "Sell the Brand"
rebirthBtn.Font = Enum.Font.GothamBold
rebirthBtn.TextSize = 16
rebirthBtn.Visible = false
rebirthBtn.Parent = gui
-- Two-click confirm: selling the brand wipes this run (cash is kept)
local REBIRTH_TEXT = "Sell the Brand"
local rebirthArmedUntil = 0
rebirthBtn.Activated:Connect(function()
	local data = ClientState.data
	if not data then return end
	if os.clock() < rebirthArmedUntil then
		rebirthArmedUntil = 0
		rebirthBtn.Text = REBIRTH_TEXT
		Remotes.RequestRebirth:FireServer()
		return
	end
	local nextMultiplier = 1 + (data.rebirths + 1) * Constants.REBIRTH_MULTIPLIER_STEP
	rebirthBtn.Text = ("Confirm? Reset run · x%.1f"):format(nextMultiplier)
	rebirthArmedUntil = os.clock() + 3
	task.delay(3, function()
		if os.clock() >= rebirthArmedUntil then rebirthBtn.Text = REBIRTH_TEXT end
	end)
end)

Remotes.ActionResult.OnClientEvent:Connect(function(action, ok, multiplier)
	if action == "RequestRebirth" and ok then
		Toast.Show(("Brand sold! All revenue now x%.1f"):format(multiplier or 1))
	end
end)

-- Net rate into pending: sales from in-stock products minus active ad spend
local function netRate(data, now)
	local total = 0
	for skuId, inv in pairs(data.inventory) do
		local sku = ProductCatalog[skuId]
		if sku and inv.stock > 0 then
			total += Economy.RevenuePerSecond(sku, Economy.EffectiveAdLevel(data, inv, now), data)
			total -= Economy.ActiveAdCostPerSecond(sku, inv)
		end
	end
	return total
end

-- Cash display: still between payouts, counts up over COUNT_UP_SECONDS after one
local shownCash = nil
local countFrom, countStartedAt = 0, nil
local lastTier = nil

local function render(data)
	if not countStartedAt then
		shownCash = data.cash
		cashLabel.Text = Format.Money(data.cash)
	end

	local net = netRate(data, workspace:GetServerTimeNow())
	incomeLabel.Text = (net >= 0 and "+" or "") .. Format.Rate(net)
	incomeLabel.TextColor3 = if net >= 0 then GREEN else RED
	tierLabel.Text = string.format("Tier %d · %s · x%.1f", data.facilityTier, Constants.TIER_NAMES[data.facilityTier], data.rebirthMultiplier)
	rebirthBtn.Visible = data.stats.totalRevenue >= Constants.REBIRTH_REVENUE_THRESHOLD
	shipBtn.BackgroundColor3 = if data.pendingBalance > 0 then Color3.fromRGB(37, 99, 235) else Color3.fromRGB(200, 204, 212)

	followersLabel.Text = ("Followers %s"):format(Format.Money(data.followers):sub(2))
	renderProgress(data)

	if lastTier and data.facilityTier > lastTier then
		Toast.Show(("Moved to %s! Your stations are in storage — place them in Build mode"):format(Constants.TIER_NAMES[data.facilityTier]))
	end
	lastTier = data.facilityTier
end

ClientState.Changed.Event:Connect(render)
if ClientState.data then
	render(ClientState.data)
end

local function showPop(amount)
	local start = UDim2.new(0, 16 + cashLabel.TextBounds.X + 12, 0, 16)
	popLabel.Text = "+" .. Format.Money(amount)
	popLabel.Position = start
	popLabel.TextTransparency = 0
	TweenService:Create(popLabel, TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = start - UDim2.new(0, 0, 0, 24),
		TextTransparency = 1,
	}):Play()
end

-- Payouts, Ship Now, and (Phase 2.5) wholesale/creator results all arrive here.
-- This is the only place the money pop shows.
Remotes:WaitForChild("PayoutReceived").OnClientEvent:Connect(function(amount, _source)
	countFrom = shownCash or 0
	countStartedAt = os.clock()
	showPop(amount)
end)

RunService.RenderStepped:Connect(function()
	local data = ClientState.data
	if not data then return end

	local secondsLeft = math.max(0, math.ceil(data.nextPayoutAt - workspace:GetServerTimeNow()))
	pendingLabel.Text = ("Pending %s · next payout in %ds"):format(Format.Money(data.pendingBalance), secondsLeft)

	-- Count cash up toward the real value after a payout
	if countStartedAt then
		local alpha = math.min(1, (os.clock() - countStartedAt) / COUNT_UP_SECONDS)
		local eased = 1 - (1 - alpha) ^ 3
		shownCash = countFrom + (data.cash - countFrom) * eased
		cashLabel.Text = Format.Money(shownCash)
		if alpha >= 1 then
			countStartedAt = nil
			shownCash = data.cash
		end
	end
end)
