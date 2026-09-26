-- Phone (bottom-right) with two tabs:
--   Orders — the order queue (data.orderQueue): Normal / Rush / Bundle / Return cards
--            with Accept / Decline and a countdown bar ("Ships on next van" for Rush);
--            big BulkOrder orders get a gold border
--   Inbox  — creator offers and wholesale deals (InboxUpdated), plus outcome notes
-- The phone buzzes and slides open on new Inbox offers and special orders.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Constants = require(ReplicatedStorage.Shared.Constants)
local ProductCatalog = require(ReplicatedStorage.Shared.ProductCatalog)
local ClientState = require(script.Parent.ClientState)
local Panels = require(script.Parent.Panels)
local Format = require(script.Parent.Format)
local Theme = require(script.Parent.Theme)

local C = Theme.Colors
local WIDTH, HEIGHT = 340, 460
local GOLD = Color3.fromRGB(234, 179, 8)
local NAMES = {
	"Maya", "Liam", "Zoe", "Noah", "Ava", "Ethan", "Mia", "Lucas", "Aria", "Leo",
	"Ivy", "Owen", "Nora", "Kai", "Ruby", "Eli", "Luna", "Milo", "Isla", "Theo",
}
local TYPE_COLORS = {
	Rush = Color3.fromRGB(220, 38, 38),
	Bundle = Color3.fromRGB(124, 58, 237),
	Return = Color3.fromRGB(234, 88, 12),
}
local gui = Theme.Screen("Phone", Players.LocalPlayer:WaitForChild("PlayerGui"), 8)

-- Button with a total badge
local button = Theme.Button(gui, "Phone", "Secondary", UDim2.new(0, 120, 0, 40))
button.AnchorPoint = Vector2.new(1, 1)
button.Position = UDim2.new(1, -Theme.Margin, 1, -Theme.Margin)
button.TextSize = 16
local buttonStroke = Instance.new("UIStroke")
buttonStroke.Color = C.Stroke
buttonStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
buttonStroke.Parent = button

local function badgeLabel(parent, position)
	local badge = Theme.Label(parent, "", "Label", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position,
		Size = UDim2.new(0, 22, 0, 22),
		BackgroundColor3 = C.Danger,
		BackgroundTransparency = 0,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Visible = false,
		ZIndex = 3,
	})
	Theme.Corner(badge, 999)
	return badge
end
local buttonBadge = badgeLabel(button, UDim2.new(1, -4, 0, 4))

-- Phone panel (slides up from off-screen)
local OPEN_POS = UDim2.new(1, -Theme.Margin, 1, -(Theme.Margin + 48))
local CLOSED_POS = UDim2.new(1, -Theme.Margin, 1, HEIGHT + 20)
local phone = Theme.Card(gui, UDim.new(0, WIDTH), HEIGHT)
phone.AnchorPoint = Vector2.new(1, 1)
phone.Position = CLOSED_POS
phone.Visible = false
phone.BackgroundColor3 = Color3.fromRGB(248, 250, 252)

local header = Theme.Group(phone, 30)
local tabs = {}
local tab = "Orders"
for i, name in ipairs({ "Orders", "Inbox" }) do
	local b = Theme.Button(header, name, "Secondary", UDim2.new(0, 110, 1, 0))
	b.Position = UDim2.new(0, (i - 1) * 118, 0, 0)
	b.TextSize = 14
	tabs[name] = { button = b, badge = badgeLabel(b, UDim2.new(1, -2, 0, 2)) }
end
local close = Theme.Button(header, "X", "Ghost", UDim2.new(0, 28, 0, 28))
close.TextSize = 16
close.Position = UDim2.new(1, -28, 0, 0)

local list = Instance.new("ScrollingFrame")
list.Position = UDim2.new(0, 0, 0, 38)
list.Size = UDim2.new(1, 0, 1, -38)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 4
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.CanvasSize = UDim2.new()
list.Parent = phone
Theme.Stack(list, 8)

local open = false
local function setOpen(value)
	open = value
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
local countdowns = {} -- { fill, label, expiresAt, total }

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

local function acceptDecline(parent, order, onAccept, onDecline, acceptText, disabled)
	local buttons = Theme.Group(parent, 28)
	buttons.LayoutOrder = order
	local accept = Theme.Button(buttons, acceptText or "Accept", if disabled then "Disabled" else "Success", UDim2.new(0.5, -4, 1, 0))
	local decline = Theme.Button(buttons, "Decline", "Secondary", UDim2.new(0.5, -4, 1, 0))
	decline.Position = UDim2.new(0.5, 4, 0, 0)
	accept.TextSize, decline.TextSize = 13, 13
	if not disabled then accept.Activated:Connect(onAccept) end
	decline.Activated:Connect(onDecline)
end

-- Orders tab ------------------------------------------------------------------------------------
local function orderItems(o)
	local sku = ProductCatalog[o.skuId]
	local text = ("%s ×%d"):format(sku and sku.name or o.skuId, o.units)
	if o.skuId2 then
		local sku2 = ProductCatalog[o.skuId2]
		text ..= (" + %s ×%d"):format(sku2 and sku2.name or o.skuId2, o.units2)
	end
	return text
end

local function renderOrders(data)
	local queue = table.clone(data.orderQueue)
	table.sort(queue, function(a, b) return a.id > b.id end) -- newest first
	if #queue == 0 then
		Theme.Label(list, "No orders waiting. New orders arrive as your products sell.", "Caption", {
			TextWrapped = true,
			Size = UDim2.new(1, -8, 0, 36),
		})
	end
	for i, o in ipairs(queue) do
		local c = card(i, if o.big then GOLD else TYPE_COLORS[o.type])
		local top = Theme.Group(c, 18)
		top.LayoutOrder = 1
		local who = NAMES[o.id % #NAMES + 1]
		local kind = if o.big then "BULK ORDER" elseif o.type == "Normal" then "Order" else string.upper(o.type)
		Theme.Label(top, ("%s  ·  %s"):format(kind, who), "Title", {
			Size = UDim2.new(0.65, 0, 1, 0),
			TextSize = 14,
			TextColor3 = if o.big then GOLD else (TYPE_COLORS[o.type] or C.Text),
		})
		local value = if o.type == "Return" then "−" .. Format.Money(o.refund) else "+" .. Format.Money(o.total)
		Theme.Label(top, value, "Title", {
			Size = UDim2.new(0.35, 0, 1, 0),
			Position = UDim2.new(0.65, 0, 0, 0),
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextColor3 = if o.type == "Return" then C.Danger else C.Success,
		})
		local detail = if o.type == "Return"
			then ("Wants a refund of %s. Declining or ignoring costs 1%% of followers."):format(Format.Money(o.refund))
			elseif o.type == "Rush" then orderItems(o) .. "  ·  +50%, must ship on the next van"
			elseif o.type == "Bundle" then orderItems(o) .. "  ·  +25% bundle"
			else orderItems(o)
		Theme.Label(c, detail, "Caption", {
			LayoutOrder = 2,
			TextWrapped = true,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, 0, 0, 0),
		})
		if o.type == "Rush" then
			Theme.Label(c, "Ships on next van", "Label", { LayoutOrder = 3, TextColor3 = TYPE_COLORS.Rush })
		else
			local track, fill = Theme.Bar(c, 5, C.Primary)
			track.LayoutOrder = 3
			table.insert(countdowns, { fill = fill, expiresAt = o.expiresAt, total = Constants.ORDER_EXPIRY_SECONDS })
		end
		-- Stock can drop after an order arrives (creator samples, wholesale holds)
		local inv = data.inventory[o.skuId]
		local inv2 = o.skuId2 and data.inventory[o.skuId2]
		local short = o.type ~= "Return" and ((not inv or inv.stock < o.units) or (o.skuId2 ~= nil and (not inv2 or inv2.stock < o.units2)))
		acceptDecline(c, 4, function()
			Remotes.AcceptOrder:FireServer(o.id)
		end, function()
			Remotes.DeclineOrder:FireServer(o.id)
		end, if short then "Not enough stock" elseif o.type == "Return" then "Refund" else "Accept", short)
	end
end

-- Inbox tab -------------------------------------------------------------------------------------
local function renderInbox()
	if #inboxFeed == 0 then
		local data = ClientState.data
		local reach, unlockAt = data and data.adReach or 0, Constants.CREATOR_REACH.Small
		local text = if reach < unlockAt
			then ("Nobody knows your brand yet. Run ads (Ops Computer > Ads) — creators reach out once your ads reach %s people (now %s)."):format(Format.Count(unlockAt), Format.Count(reach))
			else "No messages yet. Creators and buyers will reach out as your brand grows."
		Theme.Label(list, text, "Caption", {
			TextWrapped = true,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, -8, 0, 0),
		})
	end
	for i, item in ipairs(inboxFeed) do
		if item.kind == "offer" then
			local c = card(i)
			local top = Theme.Group(c, 18)
			top.LayoutOrder = 1
			Theme.Label(top, item.sender, "Title", { Size = UDim2.new(0.6, 0, 1, 0), TextSize = 14, TextTruncate = Enum.TextTruncate.AtEnd })
			Theme.Label(top, if item.senderFollowers then Format.Count(item.senderFollowers) .. " followers" else "Wholesale", "Caption", {
				Size = UDim2.new(0.4, 0, 1, 0),
				Position = UDim2.new(0.6, 0, 0, 0),
				TextXAlignment = Enum.TextXAlignment.Right,
			})
			Theme.Label(c, item.text, "Body", {
				LayoutOrder = 2,
				TextSize = 13,
				TextWrapped = true,
				TextYAlignment = Enum.TextYAlignment.Top,
				AutomaticSize = Enum.AutomaticSize.Y,
				Size = UDim2.new(1, 0, 0, 0),
			})
			Theme.Label(c, "Asks: " .. item.askText, "Caption", { LayoutOrder = 3, TextTruncate = Enum.TextTruncate.AtEnd })
			local track, fill = Theme.Bar(c, 5, C.Primary)
			track.LayoutOrder = 4
			table.insert(countdowns, { fill = fill, expiresAt = item.expiresAt, total = Constants.INBOX_EXPIRY_SECONDS })
			acceptDecline(c, 5, function()
				Remotes.InboxRespond:FireServer(item.id, true)
			end, function()
				Remotes.InboxRespond:FireServer(item.id, false)
			end)
		else
			local note = Instance.new("Frame")
			note.LayoutOrder = i
			note.Size = UDim2.new(1, -8, 0, 0)
			note.AutomaticSize = Enum.AutomaticSize.Y
			note.BackgroundColor3 = if item.good then Color3.fromRGB(220, 252, 231) else Color3.fromRGB(254, 226, 226)
			note.Parent = list
			Theme.Corner(note, 10)
			Theme.Pad(note, 8)
			Theme.Label(note, item.text, "Caption", {
				TextWrapped = true,
				TextColor3 = C.Text,
				AutomaticSize = Enum.AutomaticSize.Y,
				Size = UDim2.new(1, 0, 0, 0),
			})
		end
	end
end

-- Render + badges ----------------------------------------------------------------------------
local function counts()
	local offers = 0
	for _, item in ipairs(inboxFeed) do
		if item.kind == "offer" then offers += 1 end
	end
	local orders = if ClientState.data then #ClientState.data.orderQueue else 0
	return orders, offers
end

local function setBadge(badge, n)
	badge.Text = tostring(n)
	badge.Visible = n > 0
end

local function render()
	local orders, offers = counts()
	setBadge(tabs.Orders.badge, orders)
	setBadge(tabs.Inbox.badge, offers)
	setBadge(buttonBadge, orders + offers)
	for name, t in pairs(tabs) do
		Theme.SetVariant(t.button, if name == tab then "Primary" else "Secondary")
	end
	if not open then return end
	clearList()
	if tab == "Orders" then
		if ClientState.data then renderOrders(ClientState.data) end
	else
		renderInbox()
	end
end

for name, t in pairs(tabs) do
	t.button.Activated:Connect(function()
		tab = name
		render()
	end)
end
button.Activated:Connect(render)

Remotes:WaitForChild("InboxUpdated").OnClientEvent:Connect(function(feed)
	inboxFeed = feed
	local isNew, seen = false, {}
	for _, item in ipairs(feed) do
		if item.kind == "offer" then
			seen[item.id] = true
			if not knownOffers[item.id] then isNew = true end
		end
	end
	knownOffers = seen
	if isNew and not firstFeed then
		task.spawn(buzz)
		tab = "Inbox"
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
