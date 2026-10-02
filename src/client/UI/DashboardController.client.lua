-- Left column: Stats card (cash, pending payout, Ship Now, income, followers) and
-- Facility card (tier, rating, next-tier requirements, Move, Sell the Brand).
-- Cash only moves on payouts. For a payout / Ship Now the number holds still while the
-- parcels load and the van leaves (ShippingController), then counts up with a "+$X" pop.
-- Sell the Brand opens a confirm modal listing what you keep and lose.
-- Number pops (Feel): cash (−$X when you spend; +$X for cash that doesn't come by van),
-- followers and Facility Rating float their change up from the number and bump it.
-- Compact (phone) screens: the Facility card starts collapsed to tier + rating (tap its
-- title row to expand); Move / Sell the Brand / Rebuild stay visible either way.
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
local Feel = require(script.Parent.Feel)
local Audio = require(script.Parent.Audio)
local Perks = require(ReplicatedStorage.Shared.Perks)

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
-- Tapping the title row shows / hides the details (defaults: open on big screens, closed on phones)
local expanded = nil -- nil = follow the screen size
local function isExpanded()
	if expanded == nil then return not Theme.Compact() end
	return expanded
end
local detailsToggle = Instance.new("TextButton")
detailsToggle.Name = "DetailsToggle"
detailsToggle.BackgroundTransparency = 1
detailsToggle.Text = ""
detailsToggle.Size = UDim2.fromScale(1, 1)
detailsToggle.Parent = tierName.Parent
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

-- After Sell the Brand: re-buy the saved layout for this facility
local rebuildBtn = Theme.Button(facility, "Rebuild saved layout", "Secondary")
rebuildBtn.LayoutOrder = 8
rebuildBtn.Visible = false
rebuildBtn.Activated:Connect(function()
	Remotes.RebuildLayout:FireServer()
end)

-- Saved-layout items for this tier that aren't placed yet
local function missingLayoutItems(data)
	local layout = data.savedLayouts and data.savedLayouts[tostring(data.facilityTier)]
	if not layout or (data.rebirths or 0) == 0 then return 0 end
	local missing = 0
	for _, item in ipairs(layout.items) do
		local found = false
		for _, entry in ipairs(data.placed) do
			if entry.itemId == item.itemId and entry.cell == item.cell and entry.rotation == item.rotation then
				found = true
				break
			end
		end
		if not found then missing += 1 end
	end
	return missing
end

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
	local keep = Constants.REBIRTH_FOLLOWER_KEEP + Economy.PerkTotal(data, "followers")
	local keptFollowers = math.max(Constants.STARTING_FOLLOWERS, data.followers * math.min(1, keep))
	modalBody.Text = table.concat({
		("<b>Income multiplier:</b> x%.1f to <b>x%.1f</b>"):format(data.rebirthMultiplier, nextMultiplier),
		"",
		("<b>You keep:</b> %s followers, Credits, your brand name, paint, sign style and decor unlocks. <b>+%d Credits</b>"):format(Format.Count(keptFollowers), Constants.CREDITS_PER_REBIRTH),
		"",
		("<b>You lose:</b> cash (%s back to %s), products, staff, stations, floor tiles and your facility tier"):format(
			Format.Money(data.cash + data.pendingBalance),
			Format.Money(Constants.STARTING_CASH)
		),
		"",
		"<b>Then:</b> pick a Founder Perk (they stack forever), and use Rebuild saved layout to re-buy your setup.",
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

-- Founder Perk rolodex (after Sell the Brand, while data.perkChoices has cards) ----------
-- Three card slots flip through random perks like a rolodex and stop one by one on the cards
-- the server dealt (Basic, Rare, Epic or Legendary). Keep one; Redeal costs Credits.
local perkGui = Theme.Screen("PerkPicker", playerGui, 21)
perkGui.Enabled = false
local perkOverlay = Instance.new("Frame")
perkOverlay.Size = UDim2.fromScale(1, 1)
perkOverlay.BackgroundColor3 = C.Overlay
perkOverlay.BackgroundTransparency = 0.45
perkOverlay.Active = true
perkOverlay.Parent = perkGui
local perkCard = Theme.Card(perkGui, UDim.new(0, 640))
perkCard.AnchorPoint = Vector2.new(0.5, 0.5)
perkCard.Position = UDim2.fromScale(0.5, 0.5)
Theme.Stack(perkCard, 10)
Theme.Label(perkCard, "The Founder Rolodex", "Title", { LayoutOrder = 1, TextSize = 20 })
Theme.Label(perkCard, "Keep one card. Perks stack across every Sell the Brand and never reset.", "Caption", {
	LayoutOrder = 2, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y,
})
local perkRow = Theme.Group(perkCard, 210)
perkRow.LayoutOrder = 3
local oddsParts = {}
for _, r in ipairs(Perks.RARITIES) do
	table.insert(oddsParts, ("%s %d%%"):format(r.id, r.weight))
end
Theme.Label(perkCard, "Odds per card: " .. table.concat(oddsParts, " · "), "Caption", { LayoutOrder = 4 })
local perkFooter = Theme.Group(perkCard, 34)
perkFooter.LayoutOrder = 5
local redealBtn = Theme.Button(perkFooter, "", "Secondary", UDim2.new(0, 190, 1, 0))
local perkOwned = Theme.Label(perkFooter, "", "Caption", {
	Position = UDim2.new(0, 202, 0, 0), Size = UDim2.new(1, -202, 1, 0), TextWrapped = true, TextTruncate = Enum.TextTruncate.AtEnd,
})
redealBtn.Activated:Connect(function()
	Remotes.RedealPerks:FireServer()
end)

local shownChoices = ""
local spinning = false
local slots = {} -- { frame, stroke, rarity, name, text, keep, gradient }

local function newSlot(i, count)
	local c = Instance.new("Frame")
	c.Size = UDim2.new(1 / count, -8, 1, 0)
	c.Position = UDim2.new((i - 1) / count, 4, 0, 0)
	c.BackgroundColor3 = C.Inset
	c.ClipsDescendants = true
	c.Parent = perkRow
	Theme.Corner(c, 12)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = c
	local gradient = Instance.new("UIGradient") -- Legendary shimmer
	gradient.Enabled = false
	gradient.Parent = c
	-- The flipping face: rarity chip, name, effect
	local face = Instance.new("Frame")
	face.BackgroundTransparency = 1
	face.Size = UDim2.new(1, 0, 1, -46)
	face.Parent = c
	Theme.Pad(face, 10)
	local rarity = Theme.Label(face, "", "Label", { Size = UDim2.new(1, 0, 0, 16), TextSize = 12 })
	local name = Theme.Label(face, "", "Title", { Position = UDim2.new(0, 0, 0, 22), Size = UDim2.new(1, 0, 0, 24), TextSize = 17, TextTruncate = Enum.TextTruncate.AtEnd })
	local text = Theme.Label(face, "", "Body", {
		Position = UDim2.new(0, 0, 0, 52), Size = UDim2.new(1, 0, 0, 80),
		TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextSize = 15,
	})
	local keep = Theme.Button(c, "Keep", "Primary", UDim2.new(1, -20, 0, 34))
	keep.AnchorPoint = Vector2.new(0.5, 1)
	keep.Position = UDim2.new(0.5, 0, 1, -10)
	keep.Activated:Connect(function()
		if not spinning then Remotes.ChoosePerk:FireServer(i) end
	end)
	return { frame = c, face = face, stroke = stroke, gradient = gradient, rarity = rarity, name = name, text = text, keep = keep }
end

local function showCard(slot, card, final)
	local def = Perks.Def(card.id)
	local r = Perks.RARITIES[card.rarity] or Perks.RARITIES[1]
	slot.rarity.Text = string.upper(r.id)
	slot.rarity.TextColor3 = r.color
	slot.name.Text = def and def.name or card.id
	slot.text.Text = Perks.Describe(card.id, Perks.Value(card))
	slot.stroke.Color = r.color
	slot.stroke.Transparency = if final then 0 else 0.5
	slot.gradient.Enabled = final and card.rarity == #Perks.RARITIES
	slot.frame.BackgroundColor3 = if final then r.color:Lerp(Color3.new(1, 1, 1), 0.88) else C.Inset
end

-- A random card for the flipping blur
local spinRng = Random.new()
local function randomCard()
	local def = Perks.LIST[spinRng:NextInteger(1, #Perks.LIST)]
	local rarity = spinRng:NextInteger(1, #Perks.RARITIES)
	while def.values[rarity] == nil do rarity += 1 end
	return { id = def.id, rarity = rarity }
end

-- One flip: the face slides up out of the slot and the next card slides in from below
local function flip(slot, card, seconds, final)
	slot.face.Position = UDim2.fromScale(0, 0)
	TweenService:Create(slot.face, TweenInfo.new(seconds * 0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.fromScale(0, -1) }):Play()
	task.wait(seconds * 0.5)
	showCard(slot, card, final)
	slot.face.Position = UDim2.fromScale(0, 1)
	TweenService:Create(slot.face, TweenInfo.new(seconds * 0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromScale(0, 0) }):Play()
	task.wait(seconds * 0.5)
end

local function spin(choices)
	spinning = true
	local landed = 0
	for i, slot in ipairs(slots) do
		slot.keep.Visible = false
		task.spawn(function()
			-- Each slot flips a little longer than the one before, slowing down as it goes
			local flips = 10 + i * 4
			for f = 1, flips do
				local t = f / flips
				flip(slot, randomCard(), 0.06 + 0.22 * t * t, false)
				Audio.Play("perkTick", { pitch = 0.9 + t * 0.3 })
			end
			local card = choices[i]
			flip(slot, card, 0.3, true)
			Feel.Bump(slot.name)
			Audio.Play(if card.rarity >= #Perks.RARITIES then "perkLegendary" elseif card.rarity >= 3 then "perkEpic" else "perkLand")
			landed += 1
			if landed == #slots then
				spinning = false
				for _, s2 in ipairs(slots) do s2.keep.Visible = true end
			end
		end)
	end
end

-- Legendary cards shimmer
RunService.RenderStepped:Connect(function()
	if not perkGui.Enabled then return end
	local t = os.clock()
	for _, slot in ipairs(slots) do
		if slot.gradient.Enabled then
			slot.gradient.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 236, 170)),
				ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
			})
			slot.gradient.Offset = Vector2.new(math.sin(t * 2) * 0.6, 0)
			slot.gradient.Rotation = 25
		end
	end
end)

local function renderPerks(data)
	local choices = {}
	for _, c in ipairs(data.perkChoices or {}) do
		if type(c) == "table" and Perks.Def(c.id) then table.insert(choices, c) end
	end
	perkGui.Enabled = #choices > 0
	-- Redeal button and the perks you already have (refreshed every snapshot)
	local canRedeal = (data.credits or 0) >= Constants.PERK_REDEAL_CREDITS
	redealBtn.Text = ("Redeal · %d Credits"):format(Constants.PERK_REDEAL_CREDITS)
	Theme.SetVariant(redealBtn, if canRedeal then "Secondary" else "Disabled")
	redealBtn.Visible = not spinning
	local owned = {}
	for _, def in ipairs(Perks.LIST) do
		local total = Perks.Total(data, def.id)
		if total > 0 and def.id ~= "credits" then table.insert(owned, Perks.Describe(def.id, total)) end
	end
	perkOwned.Text = if #owned > 0 then "You have: " .. table.concat(owned, " · ") else "No perks yet."
	local keyParts = {}
	for _, c in ipairs(choices) do table.insert(keyParts, c.id .. c.rarity) end
	local key = table.concat(keyParts, ",")
	if key == shownChoices or #choices == 0 then
		shownChoices = key
		return
	end
	shownChoices = key
	for _, slot in ipairs(slots) do slot.frame:Destroy() end
	table.clear(slots)
	for i = 1, #choices do
		table.insert(slots, newSlot(i, #choices))
	end
	redealBtn.Visible = false
	task.spawn(function()
		spin(choices)
		while spinning do task.wait(0.1) end
		redealBtn.Visible = true
	end)
end

Remotes.ActionResult.OnClientEvent:Connect(function(action, ok, value)
	if not ok then return end
	if action == "RequestRebirth" then
		Toast.Show(("Brand sold! All revenue now x%.1f"):format(value or 1))
	elseif action == "ChoosePerk" and type(value) == "table" then
		local def = Perks.Def(value.id)
		local r = Perks.RARITIES[value.rarity] or Perks.RARITIES[1]
		Toast.Show(("%s %s · %s"):format(r.id, def and def.name or "perk", Perks.Describe(value.id, value.value or 0)))
	elseif action == "RebuildLayout" and type(value) == "table" then
		Toast.Show(if (value.skipped or 0) > 0
			then ("Rebuilt %d items · %d skipped (not enough cash)"):format(value.placed or 0, value.skipped)
			else ("Rebuilt %d items"):format(value.placed or 0))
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
local lastCash, lastFollowers, lastRatingPct = nil, nil, nil

-- Floating +/− pops when a number changes (not on the first snapshot)
local function pops(data, ratingPct)
	local counting = countStartedAt ~= nil or os.clock() < holdUntil
	if lastCash and data.cash ~= lastCash and not counting then
		-- Payouts pop from CashArrived; this covers spending (and cash that arrives some other way)
		local delta = data.cash - lastCash
		if math.abs(delta) >= 1 then
			Feel.Pop(cashLabel, (if delta > 0 then "+" else "−") .. Format.Money(math.abs(delta)), if delta > 0 then C.Success else C.Danger, "cash")
			Feel.Bump(cashLabel)
		end
	end
	if lastFollowers and math.floor(data.followers) ~= math.floor(lastFollowers) then
		local delta = math.floor(data.followers) - math.floor(lastFollowers)
		Feel.Pop(followersRight, (if delta > 0 then "+" else "−") .. Format.Count(math.abs(delta)), if delta > 0 then C.Success else C.Danger, "followers")
		Feel.Bump(followersRight)
	end
	if lastRatingPct and ratingPct ~= lastRatingPct then
		local delta = ratingPct - lastRatingPct
		Feel.Pop(ratingValue, ("%s%d%%"):format(if delta > 0 then "+" else "−", math.abs(delta)), if delta > 0 then C.Success else C.Danger, "rating")
		Feel.Bump(ratingValue)
	end
	lastCash, lastFollowers, lastRatingPct = data.cash, data.followers, ratingPct
end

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
		.. (if Theme.Compact() then (if isExpanded() then "  ·  Less" else "  ·  More") else "")
	local parts = Economy.RatingBreakdown(data)
	local w = Constants.RATING_WEIGHTS
	ratingParts.Text = ("Floors %d/%d · Decor %d/%d · Operations %d/%d"):format(
		math.floor(parts.floors * w.floors * 100), w.floors * 100,
		math.floor(parts.decor * w.decor * 100), w.decor * 100,
		math.floor(parts.operations * w.operations * 100), w.operations * 100
	)
	local open = isExpanded()
	ratingParts.Visible = open
	local rating = parts.total
	ratingValue.Text = ("%d%%"):format(math.floor(rating * 100))
	pops(data, math.floor(rating * 100))
	ratingFill.Size = UDim2.fromScale(rating, 1)
	ratingFill.BackgroundColor3 = if rating >= Constants.MOVE_RATING_REQUIRED then C.Success else C.Primary

	local req = Economy.MoveRequirements(data)
	reqGroup.Visible = req ~= nil and open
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
	local missing = missingLayoutItems(data)
	rebuildBtn.Visible = missing > 0
	rebuildBtn.Text = ("Rebuild saved layout  ·  %d items"):format(missing)
	renderPerks(data)

	if lastTier and data.facilityTier > lastTier then
		Toast.Show(("Moved to %s! Your base came with you — the new floor space is ready to buy"):format(Constants.TIER_NAMES[data.facilityTier]))
	end
	lastTier = data.facilityTier
end

ClientState.Changed.Event:Connect(render)
if ClientState.data then
	render(ClientState.data)
end
detailsToggle.Activated:Connect(function()
	expanded = not isExpanded()
	if ClientState.data then render(ClientState.data) end
end)
Theme.OnResize(function()
	if ClientState.data then render(ClientState.data) end
end)

local function showPop(amount)
	popLabel.Text = "+" .. Format.Money(amount)
	popLabel.Position = UDim2.new(0, 0, 0, 0)
	popLabel.TextTransparency = 0
	TweenService:Create(popLabel, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.new(0, 0, 0, -18),
		TextTransparency = 1,
	}):Play()
end

-- Payouts, Ship Now, and other cash (creator results etc.) all arrive here.
-- This is the only place the money pop shows.
-- Payout / Ship Now: hold the number until the van leaves (max 5s as a safety net)
Remotes:WaitForChild("PayoutReceived").OnClientEvent:Connect(function(_amount, source)
	if source == "payout" or source == "shipNow" then
		holdUntil = os.clock() + 5
	end
end)

-- Fired by ShippingController once the parcels are loaded (immediately for other sources)
ShippingSignals.CashArrived.Event:Connect(function(amount)
	Feel.Bump(cashLabel)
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
