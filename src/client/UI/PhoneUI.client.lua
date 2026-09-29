-- Phone (bottom-right). Home screen is the Brand Feed; apps along the bottom:
--   Feed       — followers, recent 4–5★ reviews, creator and store outcomes (inbox notes)
--   Storefront — the order queue: Normal / Rush / Bundle / Return cards with the customer's
--                star rating, Accept / Decline, countdown bar ("Ships on next van" for Rush);
--                big BulkOrder orders get a gold border
--   DMs        — creator offers (locked until ads reach CREATOR_REACH.Small people)
--   Retail     — Retail Placement offers and running contracts (Warehouse+)
--   Store      — opens the Store screen (StoreUI)
-- Buzzes and opens on new DMs / retail offers; buzzes on new special orders.
-- Small / touch screens: the panel shrinks to fit the height; on touch the button sits at the
-- bottom centre (right of Build) and the panel stays clear of the jump button.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Constants = require(ReplicatedStorage.Shared.Constants)
local Economy = require(ReplicatedStorage.Shared.Economy)
local ClientState = require(script.Parent.ClientState)
local Panels = require(script.Parent.Panels)
local UIEvents = require(script.Parent.UIEvents)
local Format = require(script.Parent.Format)
local Theme = require(script.Parent.Theme)
local TutorialTargets = require(script.Parent.TutorialTargets)
local Audio = require(script.Parent.Audio)

local C = Theme.Colors
local WIDTH, HEIGHT = 340, 500 -- largest size; smaller screens get less
local LEFT_COLUMN = 312 -- Stats/Facility cards (16 + 280 + gap); the panel never covers them if it can help it
local GOLD = Color3.fromRGB(234, 179, 8)
local TYPE_COLORS = {
	Rush = Color3.fromRGB(220, 38, 38),
	Bundle = Color3.fromRGB(124, 58, 237),
	Return = Color3.fromRGB(234, 88, 12),
}
local STAR_COLORS = { Color3.fromRGB(220, 38, 38), Color3.fromRGB(234, 88, 12), Color3.fromRGB(100, 116, 139), Color3.fromRGB(22, 163, 74), GOLD }
local APPS = { "Feed", "Storefront", "DMs", "Retail", "Store" }
local gui = Theme.Screen("Phone", Players.LocalPlayer:WaitForChild("PlayerGui"), 8)

-- Button with a total badge
local button = Theme.Button(gui, "Phone", "Secondary", UDim2.new(0, 120, 0, 40))
button.AnchorPoint = Vector2.new(1, 1)
button.Position = UDim2.new(1, -Theme.Margin, 1, -Theme.Margin)
button.TextSize = 16
TutorialTargets.Tag(button, "PhoneButton")
local buttonStroke = Instance.new("UIStroke")
buttonStroke.Color = C.Stroke
buttonStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
buttonStroke.Parent = button

local function badgeLabel(parent, position)
	local badge = Theme.Label(parent, "", "Label", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position,
		Size = UDim2.new(0, 20, 0, 20),
		BackgroundColor3 = C.Danger,
		BackgroundTransparency = 0,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextSize = 11,
		Visible = false,
		ZIndex = 3,
	})
	Theme.Corner(badge, 999)
	return badge
end
local buttonBadge = badgeLabel(button, UDim2.new(1, -4, 0, 4))

-- Phone panel (slides up from off-screen; positions set by layout())
local OPEN_POS = UDim2.new(1, -Theme.Margin, 1, -(Theme.Margin + 48))
local CLOSED_POS = UDim2.new(1, -Theme.Margin, 1, HEIGHT + 20)
local phone = Theme.Card(gui, UDim.new(0, WIDTH), HEIGHT)
phone.Name = "PhonePanel"
phone.AnchorPoint = Vector2.new(1, 1)
phone.Position = CLOSED_POS
phone.Visible = false
phone.BackgroundColor3 = Color3.fromRGB(248, 250, 252)

local header = Theme.Group(phone, 28)
local title = Theme.Label(header, "Brand Feed", "Title", { Size = UDim2.new(1, -36, 1, 0), TextSize = 17 })
local close = Theme.Button(header, "X", "Ghost", UDim2.new(0, 28, 0, 28))
close.Position = UDim2.new(1, -28, 0, 0)
close.TextSize = 16

local list = Instance.new("ScrollingFrame")
list.Position = UDim2.new(0, 0, 0, 34)
list.Size = UDim2.new(1, 0, 1, -34 - 50)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 4
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.CanvasSize = UDim2.new()
list.Parent = phone
Theme.Stack(list, 8)

-- App bar
local appBar = Instance.new("Frame")
appBar.AnchorPoint = Vector2.new(0, 1)
appBar.Position = UDim2.new(0, 0, 1, 0)
appBar.Size = UDim2.new(1, 0, 0, 42)
appBar.BackgroundTransparency = 1
appBar.Parent = phone
local apps = {}
for i, name in ipairs(APPS) do
	local b = Theme.Button(appBar, if name == "Storefront" then "Orders" else name, "Secondary", UDim2.new(1 / #APPS, -4, 1, 0))
	b.Position = UDim2.new((i - 1) / #APPS, 2, 0, 0)
	b.TextSize = 12
	apps[name] = { button = b, badge = badgeLabel(b, UDim2.new(1, -3, 0, 3)) }
end

local open = false
local app = "Feed"
local render -- forward

-- Fit the button and panel to the screen (runs on every resize)
local function layout()
	local view = Theme.ViewSize()
	local reserve = Theme.TouchReserve()
	local right, bottom = Theme.Margin, Theme.Margin + 48
	if Theme.IsTouch() then
		-- The jump button owns the bottom-right corner: Phone button goes right of Build
		button.AnchorPoint = Vector2.new(0, 1)
		button.Position = UDim2.new(0.5, 68, 1, -Theme.Margin)
		-- Panel: step left of the jump button if there's room beside the left cards, else sit above it
		if view.X - reserve.X - 8 - WIDTH >= LEFT_COLUMN then
			right = reserve.X + 8
		else
			bottom = math.max(bottom, reserve.Y + 8)
		end
	else
		button.AnchorPoint = Vector2.new(1, 1)
		button.Position = UDim2.new(1, -Theme.Margin, 1, -Theme.Margin)
	end
	local width = math.min(WIDTH, view.X - 2 * Theme.Margin)
	-- Top stays below the Settings / DEV pills
	local height = math.max(200, math.min(HEIGHT, view.Y - bottom - Theme.TOP_PILLS))
	phone.Size = UDim2.new(0, width, 0, height)
	OPEN_POS = UDim2.new(1, -right, 1, -bottom)
	CLOSED_POS = UDim2.new(1, -right, 1, height + 20)
	phone.Position = if open then OPEN_POS else CLOSED_POS
end
Theme.OnResize(layout)

local function setOpen(value)
	open = value
	gui:SetAttribute("Open", value) -- the tutorial card moves aside while the Phone is open
	TutorialTargets.Tag(button, "PhoneButton", value)
	if value then Panels.Opened("Phone") end
	if value then
		phone.Visible = true
		TweenService:Create(phone, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = OPEN_POS }):Play()
	else
		local tween = TweenService:Create(phone, TweenInfo.new(0.2), { Position = CLOSED_POS })
		tween.Completed:Connect(function()
			if not open then phone.Visible = false end
		end)
		tween:Play()
	end
end
Panels.OnOtherOpened("Phone", function()
	if open then setOpen(false) end
end)
button.Activated:Connect(function() setOpen(not open) end)
close.Activated:Connect(function() setOpen(false) end)

local buzzing = false
local function buzz()
	if buzzing then return end
	buzzing = true
	Audio.Play("phoneBuzz")
	local base = button.Position
	for i = 1, 6 do
		button.Position = base + UDim2.new(0, if i % 2 == 0 then -3 else 3, 0, 0)
		task.wait(0.04)
	end
	button.Position = base
	buzzing = false
end

-- State -------------------------------------------------------------------------------------
local inboxFeed = {}
local knownOffers, knownSpecials = {}, {}
local firstFeed, firstOrders = true, true
local countdowns = {} -- { fill, expiresAt, total }

local function clearList()
	for _, child in ipairs(list:GetChildren()) do
		if child:IsA("GuiObject") then child:Destroy() end
	end
	table.clear(countdowns)
end

local function card(order, strokeColor)
	local c = Theme.Card(list, UDim.new(1, -8))
	c.LayoutOrder = order
	Theme.Stack(c, 4)
	if strokeColor then
		local stroke = c:FindFirstChildOfClass("UIStroke")
		stroke.Color = strokeColor
		stroke.Thickness = 2
	end
	return c
end

local function empty(text)
	Theme.Label(list, text, "Caption", {
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, -8, 0, 0),
	})
end

local function countdown(parent, order, expiresAt, total)
	local track, fill = Theme.Bar(parent, 5, C.Primary)
	track.LayoutOrder = order
	table.insert(countdowns, { fill = fill, expiresAt = expiresAt, total = total })
end

local function acceptDecline(parent, order, onAccept, onDecline, acceptText, disabled)
	local buttons = Theme.Group(parent, 28)
	buttons.LayoutOrder = order
	local accept = Theme.Button(buttons, acceptText or "Accept", if disabled then "Disabled" else "Success", UDim2.new(0.5, -4, 1, 0))
	local decline = Theme.Button(buttons, "Decline", "Secondary", UDim2.new(0.5, -4, 1, 0))
	decline.Position = UDim2.new(0.5, 4, 0, 0)
	accept.TextSize, decline.TextSize = 13, 13
	if not disabled then accept.Activated:Connect(onAccept) end
	decline.Activated:Connect(onDecline)
	return accept
end

-- "4/5" chip coloured by rating (the font has no star glyph)
local function starChip(parent, stars, position)
	local chip = Theme.Label(parent, ("%d/5"):format(stars), "Label", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = position,
		Size = UDim2.new(0, 34, 0, 16),
		BackgroundTransparency = 0,
		BackgroundColor3 = STAR_COLORS[stars] or C.SubText,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextSize = 11,
	})
	Theme.Corner(chip, 999)
	return chip
end

local function offersOf(offerType)
	local out = {}
	for _, item in ipairs(inboxFeed) do
		if item.kind == "offer" and item.offerType == offerType then table.insert(out, item) end
	end
	return out
end

-- Feed ----------------------------------------------------------------------------------------
local function renderFeed(data)
	local top = card(1)
	Theme.Label(top, "FOLLOWERS", "Label", { LayoutOrder = 1 })
	Theme.Label(top, Format.Count(data.followers), "Hero", { LayoutOrder = 2, TextSize = 28, Size = UDim2.new(1, 0, 0, 32) })
	Theme.Label(top, ("Ad reach %s people"):format(Format.Count(data.adReach or 0)), "Caption", { LayoutOrder = 3 })

	Theme.Label(list, "RECENT REVIEWS", "Label", { LayoutOrder = 2 })
	local reviews = data.reviews or {}
	if #reviews == 0 then
		local e = Theme.Label(list, "No reviews yet. Accept 4/5 and 5/5 customers' orders to get reviews (they bring followers).", "Caption", {
			LayoutOrder = 3, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, -8, 0, 0),
		})
		e.Name = "Empty"
	end
	for i, review in ipairs(reviews) do
		if i > 6 then break end
		local c = card(2 + i)
		local row = Theme.Group(c, 18)
		row.LayoutOrder = 1
		Theme.Label(row, ("%s on %s"):format(review.name or "Customer", review.product or "?"), "Title", {
			Size = UDim2.new(1, -40, 1, 0), TextSize = 13, TextTruncate = Enum.TextTruncate.AtEnd,
		})
		starChip(row, review.stars or 5, UDim2.new(1, 0, 0.5, 0))
		Theme.Label(c, ("\"%s\"%s"):format(review.text or "", if (review.followers or 0) > 0 then ("  +%s followers"):format(Format.Count(review.followers)) else ""), "Caption", {
			LayoutOrder = 2, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0),
		})
	end

	Theme.Label(list, "BRAND NEWS", "Label", { LayoutOrder = 20 })
	local notes = 0
	for _, item in ipairs(inboxFeed) do
		if item.kind == "note" then
			notes += 1
			local note = Instance.new("Frame")
			note.LayoutOrder = 20 + notes
			note.Size = UDim2.new(1, -8, 0, 0)
			note.AutomaticSize = Enum.AutomaticSize.Y
			note.BackgroundColor3 = if item.good then Color3.fromRGB(220, 252, 231) else Color3.fromRGB(254, 226, 226)
			note.Parent = list
			Theme.Corner(note, 10)
			Theme.Pad(note, 8)
			Theme.Label(note, item.text, "Caption", {
				TextWrapped = true, TextColor3 = C.Text, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0),
			})
		end
	end
	if notes == 0 then
		local e = Theme.Label(list, "Creator posts and store news show up here.", "Caption", { LayoutOrder = 21 })
		e.Name = "Empty"
	end
end

-- Storefront ------------------------------------------------------------------------------------
local function orderItems(data, o)
	local text = ("%s ×%d"):format(Economy.ProductName(data, o.skuId), o.units)
	if o.skuId2 then
		text ..= (" + %s ×%d"):format(Economy.ProductName(data, o.skuId2), o.units2)
	end
	return text
end

local function renderOrders(data)
	local queue = table.clone(data.orderQueue)
	table.sort(queue, function(a, b) return a.id > b.id end) -- newest first
	if #queue == 0 then
		empty("No orders waiting. Customers order as your products sell — more followers and ads bring more.")
	end
	local tagged = false
	for i, o in ipairs(queue) do
		local c = card(i, if o.big then GOLD else TYPE_COLORS[o.type])
		local top = Theme.Group(c, 18)
		top.LayoutOrder = 1
		local kind = if o.big then "BULK ORDER" elseif o.type == "Normal" then "Order" else string.upper(o.type)
		Theme.Label(top, ("%s  ·  %s"):format(kind, o.customer or "Customer"), "Title", {
			Size = UDim2.new(0.55, 0, 1, 0),
			TextSize = 14,
			TextColor3 = if o.big then GOLD else (TYPE_COLORS[o.type] or C.Text),
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		if o.stars then starChip(top, o.stars, UDim2.new(0.66, 0, 0.5, 0)) end
		local value = if o.type == "Return" then "−" .. Format.Money(o.refund) else "+" .. Format.Money(o.total)
		Theme.Label(top, value, "Title", {
			Size = UDim2.new(0.34, 0, 1, 0),
			Position = UDim2.new(0.66, 0, 0, 0),
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextColor3 = if o.type == "Return" then C.Danger else C.Success,
		})
		local detail = if o.type == "Return"
			then ("Wants a refund of %s. Declining is free."):format(Format.Money(o.refund))
			elseif o.type == "Rush" then orderItems(data, o) .. "  ·  +50%, must ship on the next van"
			elseif o.type == "Bundle" then orderItems(data, o) .. "  ·  +25% bundle"
			else orderItems(data, o)
		if (o.stars or 0) >= 4 then detail ..= "  ·  will leave a review" end
		Theme.Label(c, detail, "Caption", {
			LayoutOrder = 2, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0),
		})
		if o.type == "Rush" then
			Theme.Label(c, "Ships on next van  ·  declining costs 2% followers", "Label", { LayoutOrder = 3, TextColor3 = TYPE_COLORS.Rush })
		else
			countdown(c, 3, o.expiresAt, Constants.ORDER_EXPIRY_SECONDS)
		end
		-- Stock can drop after an order arrives (creator samples, retail sales)
		local inv = data.inventory[o.skuId]
		local inv2 = o.skuId2 and data.inventory[o.skuId2]
		local short = o.type ~= "Return" and ((not inv or inv.stock < o.units) or (o.skuId2 ~= nil and (not inv2 or inv2.stock < o.units2)))
		local accept = acceptDecline(c, 4, function()
			Remotes.AcceptOrder:FireServer(o.id)
		end, function()
			Remotes.DeclineOrder:FireServer(o.id)
		end, if short then "Not enough stock" elseif o.type == "Return" then "Refund" else "Accept", short)
		if not short and o.type == "Normal" and not tagged then
			tagged = true
			TutorialTargets.Tag(accept, "OrderAccept")
		end
	end
end

-- DMs and Retail offers -----------------------------------------------------------------------
local function offerCard(order, item, followersText)
	local c = card(order)
	local top = Theme.Group(c, 18)
	top.LayoutOrder = 1
	Theme.Label(top, item.sender, "Title", { Size = UDim2.new(0.6, 0, 1, 0), TextSize = 14, TextTruncate = Enum.TextTruncate.AtEnd })
	Theme.Label(top, followersText, "Caption", {
		Size = UDim2.new(0.4, 0, 1, 0),
		Position = UDim2.new(0.6, 0, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	Theme.Label(c, item.text, "Body", {
		LayoutOrder = 2, TextSize = 13, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top,
		AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0),
	})
	Theme.Label(c, "Asks: " .. item.askText, "Caption", { LayoutOrder = 3, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0) })
	countdown(c, 4, item.expiresAt, Constants.INBOX_EXPIRY_SECONDS)
	-- Creator shipments need that much free stock (not promised to orders)
	local data = ClientState.data
	local need = item.units or 0
	local short = need > 0 and data ~= nil and item.skuId ~= nil and Economy.FreeStock(data, item.skuId) < need
	local accept = acceptDecline(c, 5, function()
		Remotes.InboxRespond:FireServer(item.id, true)
	end, function()
		Remotes.InboxRespond:FireServer(item.id, false)
	end, if short then ("Need %d in stock"):format(need) else nil, short)
	if order == 1 and item.offerType == "CreatorOffer" then TutorialTargets.Tag(accept, "DMAccept") end
end

local function renderDMs(data)
	local offers = offersOf("CreatorOffer")
	if #offers == 0 then
		local reach, unlockAt = data.adReach or 0, Constants.CREATOR_REACH.Small
		empty(if reach < unlockAt
			then ("Nobody knows your brand yet. Run ads (Ops Computer > Ads) — creators message you once your ads reach %s people (now %s)."):format(Format.Count(unlockAt), Format.Count(reach))
			else "No messages right now. Creators reach out as your brand grows.")
	end
	for i, item in ipairs(offers) do
		offerCard(i, item, Format.Count(item.senderFollowers or 0) .. " followers")
	end
end

local function renderRetail(data)
	if data.facilityTier < Constants.RETAIL_TIER then
		empty(("Stores start asking to carry your products once you move to the %s."):format(Constants.TIER_NAMES[Constants.RETAIL_TIER]))
		return
	end
	local order = 1
	local deals = data.deals and data.deals.retail or {}
	if #deals > 0 then
		Theme.Label(list, "IN STORES NOW", "Label", { LayoutOrder = order })
		for _, deal in ipairs(deals) do
			order += 1
			local c = card(order, Color3.fromRGB(124, 58, 237))
			Theme.Label(c, ("%s  ·  %s"):format(deal.store, Economy.ProductName(data, deal.skuId)), "Title", { LayoutOrder = 1, TextSize = 14 })
			Theme.Label(c, ("Sold %d  ·  %s after the store's %d%%"):format(deal.units or 0, Format.Money(deal.revenue or 0), Constants.RETAIL_STORE_CUT * 100), "Caption", { LayoutOrder = 2 })
			countdown(c, 3, deal.endsAt, Constants.RETAIL_SECONDS)
		end
	end
	local offers = offersOf("RetailPlacement")
	order += 1
	Theme.Label(list, "OFFERS", "Label", { LayoutOrder = order })
	if #offers == 0 then
		order += 1
		local e = Theme.Label(list, "No store offers right now.", "Caption", { LayoutOrder = order })
		e.Name = "Empty"
	end
	for _, item in ipairs(offers) do
		order += 1
		offerCard(order, item, "Store")
	end
end

-- Render + badges ----------------------------------------------------------------------------
local function counts(data)
	local orders = if data then #data.orderQueue else 0
	return orders, #offersOf("CreatorOffer"), #offersOf("RetailPlacement")
end

local function setBadge(badge, n)
	badge.Text = tostring(n)
	badge.Visible = n > 0
end

local TITLES = { Feed = "Brand Feed", Storefront = "Storefront", DMs = "DMs", Retail = "Retail", Store = "Store" }

function render()
	local data = ClientState.data
	local orders, dms, retail = counts(data)
	setBadge(apps.Storefront.badge, orders)
	setBadge(apps.DMs.badge, dms)
	setBadge(apps.Retail.badge, retail)
	setBadge(buttonBadge, orders + dms + retail)
	for name, a in pairs(apps) do
		Theme.SetVariant(a.button, if name == app then "Primary" else "Secondary")
		TutorialTargets.Tag(a.button, "PhoneApp_" .. name, open and name == app)
	end
	TutorialTargets.Tag(button, "PhoneButton", open)
	title.Text = TITLES[app]
	if not open or not data then return end
	local scroll = list.CanvasPosition
	clearList()
	if app == "Feed" then renderFeed(data)
	elseif app == "Storefront" then renderOrders(data)
	elseif app == "DMs" then renderDMs(data)
	else renderRetail(data) end
	list.CanvasPosition = scroll
end

for name, a in pairs(apps) do
	a.button.Activated:Connect(function()
		if name == "Store" then
			setOpen(false)
			UIEvents.OpenStore:Fire()
			return
		end
		app = name
		list.CanvasPosition = Vector2.zero
		render()
	end)
end
button.Activated:Connect(render)

Remotes:WaitForChild("InboxUpdated").OnClientEvent:Connect(function(feed)
	inboxFeed = feed
	local newApp, seen = nil, {}
	for _, item in ipairs(feed) do
		if item.kind == "offer" then
			seen[item.id] = true
			if not knownOffers[item.id] then
				newApp = if item.offerType == "RetailPlacement" then "Retail" else "DMs"
			end
		end
	end
	knownOffers = seen
	if newApp and not firstFeed then
		task.spawn(buzz)
		app = newApp
		setOpen(true)
	end
	firstFeed = false
	render()
end)

ClientState.Changed.Event:Connect(function(data)
	-- Buzz for new special orders (Rush / Bundle / Return / bulk); normal orders just badge
	local isNew, seen = false, {}
	for _, o in ipairs(data.orderQueue) do
		if o.type ~= "Normal" or o.big then
			seen[o.id] = true
			if not knownSpecials[o.id] then isNew = true end
		end
	end
	knownSpecials = seen
	if isNew and not firstOrders then task.spawn(buzz) end
	firstOrders = false
	render()
end)

-- Countdown bars
RunService.Heartbeat:Connect(function()
	if not open then return end
	local now = workspace:GetServerTimeNow()
	for _, c in ipairs(countdowns) do
		c.fill.Size = UDim2.fromScale(math.clamp((c.expiresAt - now) / c.total, 0, 1), 1)
		c.fill.BackgroundColor3 = if c.expiresAt - now < 10 then C.Danger else C.Primary
	end
end)

render()
