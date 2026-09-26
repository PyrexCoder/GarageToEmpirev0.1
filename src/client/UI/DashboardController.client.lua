-- Left column: Stats card (cash, pending payout, Ship Now, income, followers) and
-- Facility card (tier, rating, next-tier requirements, Move, Sell the Brand).
-- Cash only moves on payouts. For a payout / Ship Now the number holds still while the
-- parcels load and the van leaves (ShippingController), then counts up with a "+$X" pop.
-- Sell the Brand opens a confirm modal listing what you keep and lose.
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
local Theme = require(script.Parent.Theme)
local Toast = require(script.Parent.Toast) -- also shows failed-action messages from the server
local ShippingSignals = require(script.Parent.ShippingSignals)

local C = Theme.Colors
local COUNT_UP_SECONDS = 1
local COLUMN_WIDTH = 280
local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

local gui = Theme.Screen("Dashboard", playerGui)

local column = Instance.new("Frame")
column.Position = UDim2.new(0, Theme.Margin, 0, Theme.Margin)
column.Size = UDim2.new(0, COLUMN_WIDTH, 0, 0)
column.AutomaticSize = Enum.AutomaticSize.Y
column.BackgroundTransparency = 1
column.Parent = gui
Theme.Stack(column, 10)

-- Two-column row: left text, right text
local function splitRow(parent, order, leftStyle, rightStyle)
	local row = Theme.Group(parent, 20)
	row.LayoutOrder = order
	local left = Theme.Label(row, "", leftStyle)
	left.Size = UDim2.new(0.6, 0, 1, 0)
	local right = Theme.Label(row, "", rightStyle, { TextXAlignment = Enum.TextXAlignment.Right })
	right.Size = UDim2.new(0.4, 0, 1, 0)
	right.Position = UDim2.new(0.6, 0, 0, 0)
	return left, right
end

-- Stats card -------------------------------------------------------------------
local stats = Theme.Card(column, UDim.new(1, 0))
stats.LayoutOrder = 1
Theme.Stack(stats, 6)

Theme.Label(stats, "CASH", "Label").LayoutOrder = 1
local cashRow = Theme.Group(stats, 36)
cashRow.LayoutOrder = 2
local cashLabel = Theme.Label(cashRow, "$0", "Hero", { Size = UDim2.new(1, 0, 1, 0) })
local popLabel = Theme.Label(cashRow, "", "Title", {
	TextColor3 = C.Success,
	TextTransparency = 1,
	TextXAlignment = Enum.TextXAlignment.Right,
	Size = UDim2.new(1, 0, 1, 0),
})

-- What can be spent on tiles/stations/launches; the rest is kept for a restock
local reserveLabel = Theme.Label(stats, "", "Caption", { LayoutOrder = 3 })
local pendingLeft, pendingRight = splitRow(stats, 4, "Body", "Caption")
local _, payoutFill = Theme.Bar(stats, 6, C.Success)
payoutFill.Parent.LayoutOrder = 5

local shipBtn = Theme.Button(stats, "", "Secondary", UDim2.new(1, 0, 0, 30))
shipBtn.LayoutOrder = 6
shipBtn.TextSize = 13
shipBtn.Activated:Connect(function()
	Remotes.ShipNow:FireServer()
end)

local incomeLeft, followersRight = splitRow(stats, 7, "Body", "Caption")
local creditsLeft, loanRight = splitRow(stats, 8, "Body", "Caption")

-- Facility card ----------------------------------------------------------------
local facility = Theme.Card(column, UDim.new(1, 0))
facility.LayoutOrder = 2
Theme.Stack(facility, 6)

local tierName, tierChip = splitRow(facility, 1, "Title", "Caption")
local ratingLabel, ratingValue = splitRow(facility, 2, "Label", "Caption")
ratingLabel.Text = "FACILITY RATING"
local ratingTrack, ratingFill = Theme.Bar(facility, 8, C.Primary)
ratingTrack.LayoutOrder = 3
local ratingMark = Instance.new("Frame")
ratingMark.AnchorPoint = Vector2.new(0.5, 0.5)
ratingMark.Position = UDim2.new(Constants.MOVE_RATING_REQUIRED, 0, 0.5, 0)
ratingMark.Size = UDim2.new(0, 2, 1, 6)
ratingMark.BackgroundColor3 = C.Text
ratingMark.BorderSizePixel = 0
ratingMark.Parent = ratingTrack

local ratingParts = Theme.Label(facility, "", "Caption", { LayoutOrder = 4, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y })

local reqGroup = Theme.Group(facility)
reqGroup.LayoutOrder = 5
Theme.Stack(reqGroup, 2)
local nextLabel = Theme.Label(reqGroup, "", "Label")
nextLabel.LayoutOrder = 1
local reqLabels = {}
for i = 1, 3 do
	reqLabels[i] = Theme.Label(reqGroup, "", "Caption", { LayoutOrder = i + 1 })
end

local moveBtn = Theme.Button(facility, "", "Success")
moveBtn.LayoutOrder = 6
moveBtn.Visible = false
moveBtn.Activated:Connect(function()
	Remotes.MoveFacility:FireServer()
end)

local rebirthBtn = Theme.Button(facility, "Sell the Brand", "Primary")
rebirthBtn.LayoutOrder = 7
rebirthBtn.BackgroundColor3 = C.Text
rebirthBtn.Visible = false

-- Sell the Brand modal -----------------------------------------------------------
local modalGui = Theme.Screen("RebirthModal", playerGui, 20)
modalGui.Enabled = false
local overlay = Instance.new("TextButton") -- swallows clicks behind the modal
overlay.Size = UDim2.fromScale(1, 1)
overlay.BackgroundColor3 = C.Overlay
overlay.BackgroundTransparency = 0.45
overlay.Text = ""
overlay.AutoButtonColor = false
overlay.Parent = modalGui
local modal = Theme.Card(modalGui, UDim.new(0, 380))
modal.AnchorPoint = Vector2.new(0.5, 0.5)
modal.Position = UDim2.fromScale(0.5, 0.5)
local modalPadding = modal:FindFirstChildOfClass("UIPadding") :: UIPadding
modalPadding.PaddingTop, modalPadding.PaddingBottom = UDim.new(0, 18), UDim.new(0, 18)
modalPadding.PaddingLeft, modalPadding.PaddingRight = UDim.new(0, 18), UDim.new(0, 18)
Theme.Stack(modal, 10)
Theme.Label(modal, "Sell the Brand?", "Title", { LayoutOrder = 1, TextSize = 20 })
local modalBody = Theme.Label(modal, "", "Body", {
	LayoutOrder = 2,
	TextWrapped = true,
	TextYAlignment = Enum.TextYAlignment.Top,
	AutomaticSize = Enum.AutomaticSize.Y,
	Size = UDim2.new(1, 0, 0, 0),
	RichText = true,
})
local modalButtons = Theme.Group(modal, 36)
modalButtons.LayoutOrder = 3
local cancelBtn = Theme.Button(modalButtons, "Cancel", "Secondary", UDim2.new(0.5, -5, 1, 0))
local confirmBtn = Theme.Button(modalButtons, "Sell the Brand", "Danger", UDim2.new(0.5, -5, 1, 0))
confirmBtn.Position = UDim2.new(0.5, 5, 0, 0)

local function openModal()
	local data = ClientState.data
	if not data then return end
	local nextMultiplier = 1 + (data.rebirths + 1) * Constants.REBIRTH_MULTIPLIER_STEP
	local keptFollowers = math.max(Constants.STARTING_FOLLOWERS, data.followers * Constants.REBIRTH_FOLLOWER_KEEP)
	modalBody.Text = table.concat({
		("<b>Income multiplier:</b> x%.1f to <b>x%.1f</b>"):format(data.rebirthMultiplier, nextMultiplier),
		"",
		("<b>You keep:</b> %s followers, Credits, your brand name, paint, sign style and decor unlocks. <b>+%d Credits</b>"):format(Format.Count(keptFollowers), Constants.CREDITS_PER_REBIRTH),
		"",
		("<b>You lose:</b> cash (%s back to %s), products, stations, floor tiles and your facility tier"):format(
			Format.Money(data.cash + data.pendingBalance),
			Format.Money(Constants.STARTING_CASH)
		),
	}, "\n")
	modalGui.Enabled = true
end

rebirthBtn.Activated:Connect(openModal)
cancelBtn.Activated:Connect(function()
	modalGui.Enabled = false
end)
overlay.Activated:Connect(function()
	modalGui.Enabled = false
end)
confirmBtn.Activated:Connect(function()
	modalGui.Enabled = false
	Remotes.RequestRebirth:FireServer()
end)

Remotes.ActionResult.OnClientEvent:Connect(function(action, ok, multiplier)
	if action == "RequestRebirth" and ok then
		Toast.Show(("Brand sold! All revenue now x%.1f"):format(multiplier or 1))
	end
end)

-- Rendering ------------------------------------------------------------------------
local function netRate(data, now)
	local total = 0
	for skuId, inv in pairs(data.inventory) do
		local sku = ProductCatalog[skuId]
		if sku and inv.stock > 0 then
			total += Economy.RevenuePerSecond(sku, Economy.EffectiveAdLevel(data, inv, now), data)
			total -= Economy.ActiveAdCostPerSecond(sku, inv, data)
		end
	end
	return total - Economy.WagesPerTick(data) / Constants.SELL_TICK_SECONDS
end

-- Requirement row: coloured dot + text (no special glyphs; the font lacks ✓/✗)
local function requirement(label, ok, text)
	local dot = label:FindFirstChild("Dot")
	if not dot then
		dot = Instance.new("Frame")
		dot.Name = "Dot"
		dot.AnchorPoint = Vector2.new(0, 0.5)
		-- The label's left padding (below) also shifts children, so pull the dot back into the gap
		dot.Position = UDim2.new(0, -14, 0.5, 0)
		dot.Size = UDim2.new(0, 8, 0, 8)
		dot.BorderSizePixel = 0
		dot.Parent = label
		Theme.Corner(dot, 999)
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 14)
		pad.Parent = label
	end
	dot.BackgroundColor3 = if ok then C.Success else C.Danger
	label.Text = text
	label.TextColor3 = if ok then C.Success else C.Danger
end

local shownCash = nil
local countFrom, countStartedAt = 0, nil
local holdUntil = 0 -- while > now, cash stays at shownCash (shipping animation playing)
local lastTier = nil

local function render(data)
	if not countStartedAt and os.clock() >= holdUntil then
		shownCash = data.cash
		cashLabel.Text = Format.Money(data.cash)
	end

	local reserve = Economy.RestockReserve(data)
	reserveLabel.Visible = reserve > 0
	reserveLabel.Text = ("Spendable %s  ·  %s kept for restocks"):format(Format.Money(Economy.SpendableCash(data)), Format.Money(reserve))

	local net = netRate(data, workspace:GetServerTimeNow())
	incomeLeft.Text = (net >= 0 and "+" or "") .. Format.Rate(net)
	incomeLeft.TextColor3 = if net >= 0 then C.Success else C.Danger
	followersRight.Text = Format.Count(data.followers) .. " followers"
	creditsLeft.Text = ("%s Credits"):format(Format.Count(data.credits or 0))
	local owed = data.loan and data.loan.owed or 0
	loanRight.Text = if owed > 0 then ("Loan: %s left"):format(Format.Money(owed)) else ""
	loanRight.TextColor3 = C.Danger

	shipBtn.Text = ("Ship now  ·  −%d%% fee"):format(Constants.SHIP_NOW_FEE * 100)
	Theme.SetVariant(shipBtn, if data.pendingBalance > 0 then "Secondary" else "Disabled")

	-- Facility
	tierName.Text = Constants.TIER_NAMES[data.facilityTier]
	tierChip.Text = ("Tier %d  ·  x%.1f"):format(data.facilityTier, data.rebirthMultiplier)
	local parts = Economy.RatingBreakdown(data)
	local w = Constants.RATING_WEIGHTS
	ratingParts.Text = ("Floors %d/%d · Decor %d/%d · Operations %d/%d"):format(
		math.floor(parts.floors * w.floors * 100), w.floors * 100,
		math.floor(parts.decor * w.decor * 100), w.decor * 100,
		math.floor(parts.operations * w.operations * 100), w.operations * 100
	)
	local rating = parts.total
	ratingValue.Text = ("%d%%"):format(math.floor(rating * 100))
	ratingFill.Size = UDim2.fromScale(rating, 1)
	ratingFill.BackgroundColor3 = if rating >= Constants.MOVE_RATING_REQUIRED then C.Success else C.Primary

	local req = Economy.MoveRequirements(data)
	reqGroup.Visible = req ~= nil
	moveBtn.Visible = req ~= nil and req.ready
	if req then
		local nextName = Constants.TIER_NAMES[req.nextTier]
		nextLabel.Text = "TO MOVE TO " .. string.upper(nextName)
		requirement(reqLabels[1], req.revenueOk, ("Revenue %s / %s"):format(Format.Money(data.stats.totalRevenue), Format.Money(req.threshold)))
		requirement(reqLabels[2], req.ratingOk, ("Rating %d%% / %d%%"):format(math.floor(req.rating * 100), Constants.MOVE_RATING_REQUIRED * 100))
		requirement(reqLabels[3], req.cashOk, ("Cash %s / %s + %s reserve"):format(Format.Money(data.cash), Format.Money(req.cost), Format.Money(reserve)))
		moveBtn.Text = ("Move to %s  ·  %s"):format(nextName, Format.Money(req.cost))
	end
	rebirthBtn.Visible = data.stats.totalRevenue >= Constants.REBIRTH_REVENUE_THRESHOLD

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
	popLabel.Text = "+" .. Format.Money(amount)
	popLabel.Position = UDim2.new(0, 0, 0, 0)
	popLabel.TextTransparency = 0
	TweenService:Create(popLabel, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.new(0, 0, 0, -18),
		TextTransparency = 1,
	}):Play()
end

-- Payouts, Ship Now, and (Phase 2.5) wholesale/creator results all arrive here.
-- This is the only place the money pop shows.
-- Payout / Ship Now: hold the number until the van leaves (max 5s as a safety net)
Remotes:WaitForChild("PayoutReceived").OnClientEvent:Connect(function(_amount, source)
	if source == "payout" or source == "shipNow" then
		holdUntil = os.clock() + 5
	end
end)

-- Fired by ShippingController once the parcels are loaded (immediately for other sources)
ShippingSignals.CashArrived.Event:Connect(function(amount)
	holdUntil = 0
	countFrom = shownCash or 0
	countStartedAt = os.clock()
	showPop(amount)
end)

RunService.RenderStepped:Connect(function()
	local data = ClientState.data
	if not data then return end

	local cycle = Economy.PayoutCycleSeconds(data)
	local secondsLeft = math.max(0, data.nextPayoutAt - workspace:GetServerTimeNow())
	pendingLeft.Text = "Pending " .. Format.Money(data.pendingBalance)
	pendingRight.Text = ("van in %ds"):format(math.ceil(secondsLeft))
	payoutFill.Size = UDim2.fromScale(math.clamp(1 - secondsLeft / cycle, 0, 1), 1)

	if holdUntil > 0 and os.clock() >= holdUntil and not countStartedAt then
		-- Safety net: animation never reported back
		holdUntil = 0
		shownCash = data.cash
		cashLabel.Text = Format.Money(data.cash)
	end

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
