-- Products panel: owned SKUs (stock, incoming + arrival timer, ad level,
-- Restock, Discontinue) and a "Launch a product" list for SKUs not owned yet.
-- Only renders server snapshots and fires requests; the server decides everything.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Constants = require(ReplicatedStorage.Shared.Constants)
local ProductCatalog = require(ReplicatedStorage.Shared.ProductCatalog)
local Economy = require(ReplicatedStorage.Shared.Economy)
local ClientState = require(script.Parent.ClientState)
local AdSpendSlider = require(script.Parent.AdSpendSlider)
local Format = require(script.Parent.Format)
local Theme = require(script.Parent.Theme)
local Toast = require(script.Parent.Toast)

local CONFIRM_SECONDS = 3

local COLORS = {
	Panel = Theme.Colors.Card,
	Row = Theme.Colors.Inset,
	Text = Theme.Colors.Text,
	SubText = Theme.Colors.SubText,
	Primary = Theme.Colors.Primary,
	Success = Theme.Colors.Success,
	Disabled = Theme.Colors.Disabled,
	Warning = Theme.Colors.Danger,
	LowStock = Theme.Colors.Warning,
}

-- Catalog in display order: by tier, then price
local SKU_ORDER = {}
for skuId in pairs(ProductCatalog) do
	table.insert(SKU_ORDER, skuId)
end
table.sort(SKU_ORDER, function(a, b)
	local sa, sb = ProductCatalog[a], ProductCatalog[b]
	if sa.unlockTier ~= sb.unlockTier then return sa.unlockTier < sb.unlockTier end
	return sa.unlockCost < sb.unlockCost
end)

local function corner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function label(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Theme.Fonts.Medium
	l.TextSize = 14
	l.TextColor3 = COLORS.Text
	l.TextXAlignment = Enum.TextXAlignment.Left
	for k, v in pairs(props) do
		l[k] = v
	end
	l.Parent = parent
	return l
end

local function button(parent, props)
	local b = Instance.new("TextButton")
	b.Font = Theme.Fonts.Bold
	b.TextSize = 14
	b.TextColor3 = Color3.new(1, 1, 1)
	b.BackgroundColor3 = COLORS.Primary
	b.AutoButtonColor = true
	for k, v in pairs(props) do
		b[k] = v
	end
	corner(b, 8)
	b.Parent = parent
	return b
end

-- Panel shell
local gui = Theme.Screen("InventoryPanel", Players.LocalPlayer:WaitForChild("PlayerGui"))

-- Right column, top to just above the bottom toolbar
local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(1, 0)
panel.Position = UDim2.new(1, -Theme.Margin, 0, Theme.Margin)
panel.Size = UDim2.new(0, 340, 1, -(Theme.Margin * 2 + 64))
panel.BackgroundColor3 = COLORS.Panel
panel.Parent = gui
corner(panel, Theme.Radius)
local panelStroke = Instance.new("UIStroke")
panelStroke.Color = Theme.Colors.Stroke
panelStroke.Parent = panel

label(panel, {
	Text = "Products",
	Font = Theme.Fonts.Bold,
	TextSize = 20,
	Position = UDim2.new(0, 16, 0, 12),
	Size = UDim2.new(1, -32, 0, 26),
})
local slotsLabel = label(panel, {
	TextColor3 = COLORS.SubText,
	TextXAlignment = Enum.TextXAlignment.Right,
	Position = UDim2.new(0, 16, 0, 12),
	Size = UDim2.new(1, -32, 0, 26),
})

local list = Instance.new("ScrollingFrame")
list.Position = UDim2.new(0, 10, 0, 48)
list.Size = UDim2.new(1, -20, 1, -58)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 5
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.CanvasSize = UDim2.new()
list.Parent = panel

local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 8)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = list

local shopHeader = label(list, {
	Text = "Launch a product",
	Font = Theme.Fonts.Bold,
	TextSize = 16,
	Size = UDim2.new(1, -8, 0, 28),
	LayoutOrder = 1000,
})

-- One owned row and one shop row per SKU; visibility follows ownership
local ownedRows = {}
local shopRows = {}

for index, skuId in ipairs(SKU_ORDER) do
	local sku = ProductCatalog[skuId]

	-- Owned row
	local row = Instance.new("Frame")
	row.Name = skuId
	row.LayoutOrder = index
	row.Size = UDim2.new(1, -8, 0, 100)
	row.BackgroundColor3 = COLORS.Row
	row.Visible = false
	row.Parent = list
	corner(row, 10)

	label(row, {
		Text = sku.name,
		Font = Theme.Fonts.Bold,
		TextSize = 16,
		Position = UDim2.new(0, 12, 0, 8),
		Size = UDim2.new(1, -140, 0, 20),
	})

	-- Two-click Discontinue: first click shows the clearance amount, second confirms
	local discontinue = button(row, {
		Text = "Discontinue",
		TextSize = 12,
		Font = Theme.Fonts.Medium,
		TextColor3 = COLORS.SubText,
		BackgroundTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 8),
		Size = UDim2.new(0, 130, 0, 20),
	})
	local armedUntil = 0
	local function disarm()
		armedUntil = 0
		discontinue.Text = "Discontinue"
		discontinue.TextColor3 = COLORS.SubText
	end
	discontinue.Activated:Connect(function()
		local data = ClientState.data
		local inv = data and data.inventory[skuId]
		if not inv then return end
		if os.clock() < armedUntil then
			disarm()
			Remotes.DiscontinueProduct:FireServer(skuId)
			return
		end
		local clearance = inv.stock * sku.sellPrice * Constants.CLEARANCE_RATE * Economy.RevenueMultiplier(data)
		discontinue.Text = ("Confirm? +%s"):format(Format.Money(clearance))
		discontinue.TextColor3 = COLORS.Warning
		armedUntil = os.clock() + CONFIRM_SECONDS
		task.delay(CONFIRM_SECONDS, function()
			if os.clock() >= armedUntil then disarm() end
		end)
	end)
	local stockLabel = label(row, {
		Position = UDim2.new(0, 12, 0, 30),
		Size = UDim2.new(1, -24, 0, 18),
	})
	local incomingLabel = label(row, {
		TextColor3 = COLORS.SubText,
		TextSize = 13,
		Position = UDim2.new(0, 12, 0, 48),
		Size = UDim2.new(1, -24, 0, 16),
	})

	local minus = button(row, {
		Text = "−",
		TextSize = 18,
		Position = UDim2.new(0, 12, 1, -32),
		Size = UDim2.new(0, 26, 0, 24),
	})
	local adLabel = label(row, {
		TextXAlignment = Enum.TextXAlignment.Center,
		TextSize = 13,
		Position = UDim2.new(0, 40, 1, -32),
		Size = UDim2.new(0, 96, 0, 24),
	})
	local plus = button(row, {
		Text = "+",
		TextSize = 18,
		Position = UDim2.new(0, 138, 1, -32),
		Size = UDim2.new(0, 26, 0, 24),
	})
	local restock = button(row, {
		BackgroundColor3 = COLORS.Success,
		TextSize = 13,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 1, -34),
		Size = UDim2.new(0, 132, 0, 28),
		Text = ("Restock +%d · %s"):format(sku.restockUnits, Format.Money(sku.restockCost)),
	})

	minus.Activated:Connect(function()
		local inv = ClientState.data and ClientState.data.inventory[skuId]
		if inv then AdSpendSlider.Set(skuId, inv.adSpendLevel - 1) end
	end)
	plus.Activated:Connect(function()
		local inv = ClientState.data and ClientState.data.inventory[skuId]
		if inv then AdSpendSlider.Set(skuId, inv.adSpendLevel + 1) end
	end)
	restock.Activated:Connect(function()
		Remotes.RestockRequest:FireServer(skuId)
	end)

	ownedRows[skuId] = {
		Frame = row,
		Stock = stockLabel,
		Incoming = incomingLabel,
		Ad = adLabel,
		Restock = restock,
	}

	-- Shop row
	local shopRow = Instance.new("Frame")
	shopRow.Name = skuId
	shopRow.LayoutOrder = 1000 + index
	shopRow.Size = UDim2.new(1, -8, 0, 60)
	shopRow.BackgroundColor3 = COLORS.Row
	shopRow.Parent = list
	corner(shopRow, 10)

	label(shopRow, {
		Text = sku.name,
		Font = Theme.Fonts.Bold,
		TextSize = 15,
		Position = UDim2.new(0, 12, 0, 10),
		Size = UDim2.new(1, -150, 0, 20),
	})
	local shopInfo = label(shopRow, {
		TextColor3 = COLORS.SubText,
		TextSize = 13,
		Position = UDim2.new(0, 12, 0, 32),
		Size = UDim2.new(1, -150, 0, 16),
	})
	local launch = button(shopRow, {
		TextSize = 13,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.new(0, 124, 0, 32),
	})
	launch.Activated:Connect(function()
		Remotes.BuyProduct:FireServer(skuId)
	end)

	shopRows[skuId] = { Frame = shopRow, Button = launch, Info = shopInfo }
end

local function countOwned(data)
	local n = 0
	for _ in pairs(data.ownedSKUs) do n += 1 end
	return n
end

-- Soonest arrival per SKU from the pending deliveries
local function nextArrivals(data)
	local soonest = {}
	for _, delivery in ipairs(data.deliveries or {}) do
		local current = soonest[delivery.skuId]
		if not current or delivery.arrivesAt < current then
			soonest[delivery.skuId] = delivery.arrivesAt
		end
	end
	return soonest
end

local function updateIncoming(data)
	local soonest = nextArrivals(data)
	local now = workspace:GetServerTimeNow()
	for skuId, row in pairs(ownedRows) do
		local inv = data.inventory[skuId]
		if inv and inv.incoming > 0 then
			local remaining = (soonest[skuId] or now) - now
			row.Incoming.Text = if remaining > 0
				then ("+%d on the way · next in %s"):format(inv.incoming, Format.Duration(remaining))
				else ("+%d arriving now"):format(inv.incoming)
		elseif inv then
			row.Incoming.Text = "Nothing on order"
		end
	end
end

local function render(data)
	local owned = countOwned(data)
	local slots = Economy.SkuSlots(data) -- one product per placed Shelf
	slotsLabel.Text = if slots == math.huge then ("%d products"):format(owned) else ("Slots %d/%d"):format(owned, slots)

	local anyForSale = false
	local now = workspace:GetServerTimeNow()
	for skuId, sku in pairs(ProductCatalog) do
		local inv = data.inventory[skuId]
		local row = ownedRows[skuId]
		row.Frame.Visible = inv ~= nil
		if inv then
			local earning = if inv.stock > 0
				then Economy.RevenuePerSecond(sku, Economy.EffectiveAdLevel(data, inv, now), data)
				else 0
			row.Stock.Text = if inv.stock > 0
				then ("Stock: %d  ·  Earning %s"):format(inv.stock, Format.Rate(earning))
				else "Out of stock  ·  Earning $0/s"
			if (inv.reserved or 0) > 0 then
				row.Stock.Text ..= ("  ·  %d reserved"):format(inv.reserved) -- held for a wholesale deal
			end
			row.Stock.TextColor3 = if inv.stock == 0 then COLORS.Warning else COLORS.Text
			row.Ad.Text = if inv.adSpendLevel == 0
				then "Ads off"
				elseif inv.stock == 0 then ("Ads Lv%d · paused"):format(inv.adSpendLevel)
				else ("Ads Lv%d · -%s"):format(inv.adSpendLevel, Format.Rate(Economy.AdCostPerSecond(sku, inv.adSpendLevel)))

			-- Orange when it will sell out soon and nothing is on the way
			local lowStock = inv.incoming == 0 and Economy.SecondsOfStock(sku, inv, data, now) <= Constants.LOW_STOCK_SECONDS
			if lowStock and inv.stock > 0 then
				row.Stock.TextColor3 = COLORS.LowStock
			end
			local emergency = Economy.EmergencyRestockSku(data) == skuId
			row.Restock.Text = if emergency
				then ("Emergency restock · Free")
				else ("Restock +%d · %s"):format(sku.restockUnits, Format.Money(sku.restockCost))
			row.Restock.BackgroundColor3 = if emergency then COLORS.Primary
				elseif data.cash < sku.restockCost then COLORS.Disabled
				elseif lowStock then COLORS.LowStock
				else COLORS.Success
		end

		local shop = shopRows[skuId]
		local isOwned = data.ownedSKUs[skuId] == true
		shop.Frame.Visible = not isOwned
		if not isOwned then
			anyForSale = true
			local relaunch = data.launchedSKUs and data.launchedSKUs[skuId]
			shop.Info.Text = ("Earns ~%s  ·  %s"):format(
				Format.Rate(Economy.RevenuePerSecond(sku, 0, data)),
				if relaunch then "no starting stock" else ("%s each"):format(Format.Money(sku.sellPrice))
			)
			local canBuy = false
			if data.facilityTier < sku.unlockTier then
				shop.Button.Text = ("Needs %s"):format(Constants.TIER_NAMES[sku.unlockTier])
			elseif owned >= slots then
				shop.Button.Text = "Needs a Shelf"
			else
				-- Relaunching a product you've sold before comes with no starting stock
				local verb = if data.launchedSKUs and data.launchedSKUs[skuId] then "Relaunch" else "Launch"
				shop.Button.Text = if sku.unlockCost == 0 then verb .. " · Free" else ("%s · %s"):format(verb, Format.Money(sku.unlockCost))
				canBuy = Economy.CanInvest(data, sku.unlockCost)
			end
			shop.Button.BackgroundColor3 = if canBuy then COLORS.Primary else COLORS.Disabled
		end
	end
	shopHeader.Visible = anyForSale

	updateIncoming(data)
end

Remotes.ActionResult.OnClientEvent:Connect(function(action, ok, clearance)
	if action == "DiscontinueProduct" and ok then
		Toast.Show(("Discontinued · %s clearance added to Pending"):format(Format.Money(clearance or 0)))
	end
end)

ClientState.Changed.Event:Connect(render)
if ClientState.data then
	render(ClientState.data)
end

-- Keep the arrival timers counting down between server updates
task.spawn(function()
	while true do
		task.wait(0.5)
		if ClientState.data then
			updateIncoming(ClientState.data)
		end
	end
end)
