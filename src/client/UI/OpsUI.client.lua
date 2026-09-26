-- Ops Computer "Manage Business" screen. Opens from the Ops Computer's ProximityPrompt
-- on your own plot. Tabs: Ads (levels, reach, customer ceiling) and Analytics (revenue
-- chart, top products, orders missed, Top Brands). Staff are hired at Desks, stock is
-- handled at Shelves, and the Store is a Phone app.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local Economy = require(ReplicatedStorage.Shared.Economy)
local ProductCatalog = require(ReplicatedStorage.Shared.ProductCatalog)
local ClientState = require(script.Parent.ClientState)
local Format = require(script.Parent.Format)
local Theme = require(script.Parent.Theme)
local AdSpendSlider = require(script.Parent.AdSpendSlider)
local Modal = require(script.Parent.Modal)
local Prompts = require(script.Parent.Prompts)

local C = Theme.Colors
local player = Players.LocalPlayer
local TABS = { "Ads", "Analytics" }

-- Catalog in display order: by tier, then price
local SKU_ORDER = {}
for skuId in pairs(ProductCatalog) do table.insert(SKU_ORDER, skuId) end
table.sort(SKU_ORDER, function(a, b)
	local sa, sb = ProductCatalog[a], ProductCatalog[b]
	if sa.unlockTier ~= sb.unlockTier then return sa.unlockTier < sb.unlockTier end
	return sa.unlockCost < sb.unlockCost
end)

local m = Modal.new("OpsUI")
m.setTitle("Manage Business")
m.tabBar.Visible = true
local tab = "Ads"
local tabButtons = {}
local render -- forward

for i, name in ipairs(TABS) do
	local b = Theme.Button(m.tabBar, name, "Secondary", UDim2.new(0, 120, 1, 0))
	b.LayoutOrder = i
	b.TextSize = 14
	b.Activated:Connect(function()
		tab = name
		render()
	end)
	tabButtons[name] = b
end

Prompts.On("ManageBusiness", function()
	m.setOpen(true)
	render()
end)

local function renderAds(data)
	m.section(1, "AD SPEND  ·  PAUSED WHILE A PRODUCT IS OUT OF STOCK")
	local reachCard = m.row(2, 40)
	local unlockAt = Constants.CREATOR_REACH.Small
	local reachText = ("Ad reach: %s people  ·  +%s/min"):format(Format.Count(data.adReach or 0), Format.Count(Economy.ReachPerSecond(data) * 60))
	if (data.adReach or 0) < unlockAt then
		reachText ..= ("  ·  creators notice you at %s"):format(Format.Count(unlockAt))
	end
	Theme.Label(reachCard, reachText, "Body", { Size = UDim2.fromScale(1, 1), TextWrapped = true })

	-- Customer ceiling: total orders/min levels off toward it
	local customers = 0
	local now = workspace:GetServerTimeNow()
	for skuId, inv in pairs(data.inventory) do
		local sku = ProductCatalog[skuId]
		if sku and inv.stock > 0 then
			customers += Economy.OrderRate(sku, Economy.EffectiveAdLevel(data, inv, now), data) * 60
		end
	end
	local ceilingCard = m.row(3, 40)
	Theme.Label(ceilingCard, ("Customers: %.1f orders/min  ·  ceiling %.0f/min (more followers or a bigger facility raise it; ads cost less near it)"):format(
		customers, Economy.MarketOrdersPerMinute(data)
	), "Caption", { Size = UDim2.fromScale(1, 1), TextWrapped = true })
	local order = 4
	for _, skuId in ipairs(SKU_ORDER) do
		local inv = data.inventory[skuId]
		if inv then
			local sku = ProductCatalog[skuId]
			local card = m.row(order, 52)
			order += 1
			Theme.Label(card, Economy.ProductName(data, skuId), "Title", { Size = UDim2.new(0.35, 0, 1, 0), TextSize = 15, TextTruncate = Enum.TextTruncate.AtEnd })
			local earning = Economy.RevenuePerSecond(sku, Economy.EffectiveAdLevel(data, inv, workspace:GetServerTimeNow()), data)
			local ordersPerMin = Economy.OrderRate(sku, Economy.EffectiveAdLevel(data, inv, workspace:GetServerTimeNow()), data) * 60
			Theme.Label(card, ("~%.1f orders/min  ·  up to %s"):format(ordersPerMin, Format.Rate(earning)), "Caption", {
				Position = UDim2.new(0.35, 0, 0, 0),
				Size = UDim2.new(0.3, 0, 1, 0),
			})
			local minus = Theme.Button(card, "−", "Secondary", UDim2.new(0, 36, 0, 32))
			minus.AnchorPoint = Vector2.new(1, 0.5)
			minus.Position = UDim2.new(1, -196, 0.5, 0)
			Theme.Label(card, if inv.adSpendLevel == 0 then "Ads off" else ("Lv%d · -%s"):format(inv.adSpendLevel, Format.Rate(Economy.AdCostPerSecond(sku, inv.adSpendLevel, data))), "Body", {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -44, 0.5, 0),
				Size = UDim2.new(0, 148, 0, 32),
				TextXAlignment = Enum.TextXAlignment.Center,
				TextSize = 13,
			})
			local plus = Theme.Button(card, "+", "Secondary", UDim2.new(0, 36, 0, 32))
			plus.AnchorPoint = Vector2.new(1, 0.5)
			plus.Position = UDim2.new(1, 0, 0.5, 0)
			minus.Activated:Connect(function() AdSpendSlider.Set(skuId, inv.adSpendLevel - 1) end)
			plus.Activated:Connect(function() AdSpendSlider.Set(skuId, inv.adSpendLevel + 1) end)
		end
	end
end

local function renderAnalytics(data)
	local analytics = data.analytics
	m.section(1, "REVENUE PER MINUTE  ·  LAST 10 MINUTES")
	local chart = m.row(2, 170)
	local nowMinute = math.floor(workspace:GetServerTimeNow() / 60)
	local values, peak = {}, 1
	for i = 1, 10 do
		local minute = nowMinute - 10 + i
		local value = 0
		for _, bucket in ipairs(analytics.minutes) do
			if bucket.t == minute then value = bucket.revenue end
		end
		values[i] = value
		peak = math.max(peak, value)
	end
	Theme.Label(chart, "Peak " .. Format.Money(peak) .. "/min", "Caption", { Size = UDim2.new(1, 0, 0, 16) })
	local plot = Instance.new("Frame")
	plot.Position = UDim2.new(0, 0, 0, 20)
	plot.Size = UDim2.new(1, 0, 1, -20)
	plot.BackgroundTransparency = 1
	plot.Parent = chart
	-- Line: dots joined by rotated segments (drawn after layout so sizes are known)
	task.defer(function()
		local k = Theme.ScreenScale() -- AbsoluteSize is scaled, offsets are not
		local w, h = plot.AbsoluteSize.X / k, plot.AbsoluteSize.Y / k
		if w <= 0 then return end
		local points = {}
		for i, v in ipairs(values) do
			points[i] = Vector2.new((i - 1) / 9 * (w - 8) + 4, h - 4 - (v / peak) * (h - 8))
		end
		for i, p in ipairs(points) do
			local dot = Instance.new("Frame")
			dot.AnchorPoint = Vector2.new(0.5, 0.5)
			dot.Size = UDim2.new(0, 7, 0, 7)
			dot.Position = UDim2.new(0, p.X, 0, p.Y)
			dot.BackgroundColor3 = C.Primary
			dot.Parent = plot
			Theme.Corner(dot, 999)
			local nextPoint = points[i + 1]
			if nextPoint then
				local delta = nextPoint - p
				local seg = Instance.new("Frame")
				seg.AnchorPoint = Vector2.new(0.5, 0.5)
				seg.Size = UDim2.new(0, delta.Magnitude, 0, 2)
				seg.Position = UDim2.new(0, (p.X + nextPoint.X) / 2, 0, (p.Y + nextPoint.Y) / 2)
				seg.Rotation = math.deg(math.atan2(delta.Y, delta.X))
				seg.BackgroundColor3 = C.Primary
				seg.BorderSizePixel = 0
				seg.Parent = plot
			end
		end
	end)

	m.section(3, "TOP PRODUCTS THIS RUN")
	local ranked = {}
	for skuId, revenue in pairs(analytics.skuRevenue) do
		if ProductCatalog[skuId] then table.insert(ranked, { skuId = skuId, revenue = revenue }) end
	end
	table.sort(ranked, function(a, b) return a.revenue > b.revenue end)
	local top = m.row(4)
	Theme.Stack(top, 4)
	if #ranked == 0 then Theme.Label(top, "No sales yet", "Caption") end
	for i = 1, math.min(3, #ranked) do
		Theme.Label(top, ("#%d  %s  —  %s"):format(i, Economy.ProductName(data, ranked[i].skuId), Format.Money(ranked[i].revenue)), "Body", { LayoutOrder = i })
	end

	m.section(5, "ORDERS MISSED THIS RUN")
	local missed = m.row(6, 40)
	Theme.Label(missed, ("%d  ·  expired or arrived when the queue was full"):format(analytics.ordersMissed), "Body", { Size = UDim2.new(1, 0, 1, 0) })

	m.section(7, "TOP BRANDS  ·  LIFETIME REVENUE")
	local brands = m.row(8)
	Theme.Stack(brands, 3)
	local board = ClientState.leaderboard or {}
	if #board == 0 then Theme.Label(brands, "Loading…", "Caption") end
	for _, entry in ipairs(board) do
		Theme.Label(brands, ("#%d  %s  —  %s"):format(entry.rank, entry.name, Format.Money(entry.revenue)), "Body", {
			LayoutOrder = entry.rank,
			Font = if entry.userId == player.UserId then Theme.Fonts.Bold else Theme.Fonts.Medium,
			TextColor3 = if entry.userId == player.UserId then C.Primary else C.Text,
		})
	end
end

function render()
	local data = ClientState.data
	if not m.isOpen() or not data then return end
	for name, b in pairs(tabButtons) do
		Theme.SetVariant(b, if name == tab then "Primary" else "Secondary")
	end
	local scroll = m.content.CanvasPosition
	m.clear()
	if tab == "Ads" then renderAds(data) else renderAnalytics(data) end
	m.content.CanvasPosition = scroll
end

ClientState.Changed.Event:Connect(function()
	if m.isOpen() and not m.armed() then render() end
end)
ClientState.LeaderboardChanged.Event:Connect(function()
	if m.isOpen() and tab == "Analytics" then render() end
end)
