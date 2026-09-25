-- Phone (bottom-right). Buzzes and slides open when a new offer arrives.
-- Newest first: offer cards (sender, followers, message, ask, time left,
-- Accept / Ignore) and outcome notes. Scam tells are just part of the message text.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Format = require(script.Parent.Format)
local Theme = require(script.Parent.Theme)

local C = Theme.Colors
local WIDTH, HEIGHT = 320, 440
local gui = Theme.Screen("Phone", Players.LocalPlayer:WaitForChild("PlayerGui"), 8)

-- Button with unread badge
local button = Theme.Button(gui, "Phone", "Secondary", UDim2.new(0, 120, 0, 40))
button.AnchorPoint = Vector2.new(1, 1)
button.Position = UDim2.new(1, -Theme.Margin, 1, -Theme.Margin)
button.TextSize = 16
local buttonStroke = Instance.new("UIStroke")
buttonStroke.Color = C.Stroke
buttonStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
buttonStroke.Parent = button
local badge = Theme.Label(button, "", "Label", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(1, -4, 0, 4),
	Size = UDim2.new(0, 22, 0, 22),
	BackgroundColor3 = C.Danger,
	BackgroundTransparency = 0,
	TextColor3 = Color3.new(1, 1, 1),
	TextXAlignment = Enum.TextXAlignment.Center,
	Visible = false,
})
Theme.Corner(badge, 999)

-- Phone panel (slides up from off-screen)
local OPEN_POS = UDim2.new(1, -Theme.Margin, 1, -(Theme.Margin + 48))
local CLOSED_POS = UDim2.new(1, -Theme.Margin, 1, HEIGHT + 20)
local phone = Theme.Card(gui, UDim.new(0, WIDTH), HEIGHT)
phone.AnchorPoint = Vector2.new(1, 1)
phone.Position = CLOSED_POS
phone.Visible = false
phone.BackgroundColor3 = Color3.fromRGB(248, 250, 252)

local header = Theme.Group(phone, 24)
Theme.Label(header, "Inbox", "Title", { Size = UDim2.new(1, -30, 1, 0), TextSize = 17 })
local close = Theme.Button(header, "✕", "Ghost", UDim2.new(0, 24, 0, 24))
close.Position = UDim2.new(1, -24, 0, 0)

local list = Instance.new("ScrollingFrame")
list.Position = UDim2.new(0, 0, 0, 32)
list.Size = UDim2.new(1, 0, 1, -32)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 4
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.CanvasSize = UDim2.new()
list.Parent = phone
Theme.Stack(list, 8)
local empty = Theme.Label(list, "No messages yet. Creators and buyers will reach out as your brand grows.", "Caption", {
	TextWrapped = true,
	Size = UDim2.new(1, -8, 0, 40),
})

local open = false
local function setOpen(value)
	open = value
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
button.Activated:Connect(function()
	setOpen(not open)
end)
close.Activated:Connect(function()
	setOpen(false)
end)

local function buzz()
	local base = button.Position
	for i = 1, 6 do
		button.Position = base + UDim2.new(0, if i % 2 == 0 then -3 else 3, 0, 0)
		task.wait(0.04)
	end
	button.Position = base
end

-- Feed rendering -------------------------------------------------------------------------
local countdowns = {} -- { label, expiresAt }

local function offerCard(order, item)
	local card = Theme.Card(list, UDim.new(1, -8))
	card.LayoutOrder = order
	Theme.Stack(card, 4)
	local top = Theme.Group(card, 18)
	top.LayoutOrder = 1
	Theme.Label(top, item.sender, "Title", { Size = UDim2.new(0.6, 0, 1, 0), TextSize = 14, TextTruncate = Enum.TextTruncate.AtEnd })
	Theme.Label(top, if item.senderFollowers then Format.Count(item.senderFollowers) .. " followers" else "Wholesale", "Caption", {
		Size = UDim2.new(0.4, 0, 1, 0),
		Position = UDim2.new(0.6, 0, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	Theme.Label(card, item.text, "Body", {
		LayoutOrder = 2,
		TextSize = 13,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
	})
	local meta = Theme.Group(card, 16)
	meta.LayoutOrder = 3
	Theme.Label(meta, "Asks: " .. item.askText, "Caption", { Size = UDim2.new(0.7, 0, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd })
	local timer = Theme.Label(meta, "", "Caption", {
		Size = UDim2.new(0.3, 0, 1, 0),
		Position = UDim2.new(0.7, 0, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	table.insert(countdowns, { label = timer, expiresAt = item.expiresAt })

	local buttons = Theme.Group(card, 28)
	buttons.LayoutOrder = 4
	local accept = Theme.Button(buttons, "Accept", "Success", UDim2.new(0.5, -4, 1, 0))
	local ignore = Theme.Button(buttons, "Ignore", "Secondary", UDim2.new(0.5, -4, 1, 0))
	ignore.Position = UDim2.new(0.5, 4, 0, 0)
	accept.TextSize, ignore.TextSize = 13, 13
	accept.Activated:Connect(function()
		Remotes.InboxRespond:FireServer(item.id, true)
	end)
	ignore.Activated:Connect(function()
		Remotes.InboxRespond:FireServer(item.id, false)
	end)
end

local function noteCard(order, item)
	local card = Instance.new("Frame")
	card.LayoutOrder = order
	card.Size = UDim2.new(1, -8, 0, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.BackgroundColor3 = if item.good then Color3.fromRGB(220, 252, 231) else Color3.fromRGB(254, 226, 226)
	card.Parent = list
	Theme.Corner(card, 10)
	Theme.Pad(card, 8)
	Theme.Label(card, item.text, "Caption", {
		TextWrapped = true,
		TextColor3 = C.Text,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
	})
end

local knownOffers = {}
local firstFeed = true

local function render(feed)
	for _, child in ipairs(list:GetChildren()) do
		if child:IsA("GuiObject") and child ~= empty then child:Destroy() end
	end
	table.clear(countdowns)
	empty.Visible = #feed == 0

	local pending, isNew = 0, false
	local seen = {}
	for i, item in ipairs(feed) do
		if item.kind == "offer" then
			pending += 1
			seen[item.id] = true
			if not knownOffers[item.id] then isNew = true end
			offerCard(i, item)
		else
			noteCard(i, item)
		end
	end
	knownOffers = seen

	badge.Text = tostring(pending)
	badge.Visible = pending > 0
	if isNew and not firstFeed then
		task.spawn(buzz)
		setOpen(true)
	end
	firstFeed = false
end

Remotes:WaitForChild("InboxUpdated").OnClientEvent:Connect(render)

-- Live "time left" on offers
RunService.Heartbeat:Connect(function()
	if not open then return end
	local now = workspace:GetServerTimeNow()
	for _, c in ipairs(countdowns) do
		c.label.Text = Format.Duration(c.expiresAt - now) .. " left"
	end
end)
