-- Ops Computer "Manage Business" screen (full-screen). Opens from the Ops Computer's
-- ProximityPrompt on your own plot. Tabs: Staff, Ads, Inventory (stock, restock,
-- instant delivery, shelves), Products (launch / discontinue), Analytics (revenue chart,
-- top products, orders missed, Top Brands), Store (Credits, loans, sign styles, premium
-- decor, Robux passes and boosts). Close with ✕, Q or Esc.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Constants = require(ReplicatedStorage.Shared.Constants)
local Economy = require(ReplicatedStorage.Shared.Economy)
local ProductCatalog = require(ReplicatedStorage.Shared.ProductCatalog)
local StaffCatalog = require(ReplicatedStorage.Shared.StaffCatalog)
local ClientState = require(script.Parent.ClientState)
local Format = require(script.Parent.Format)
local Theme = require(script.Parent.Theme)
local Toast = require(script.Parent.Toast)
local AdSpendSlider = require(script.Parent.AdSpendSlider)
local Purchases = require(script.Parent.Purchases)
local DecorCatalog = require(ReplicatedStorage.Shared.DecorCatalog)

local C = Theme.Colors
local player = Players.LocalPlayer
local TABS = { "Staff", "Ads", "Inventory", "Products", "Analytics", "Store" }
local CONFIRM_SECONDS = 4

-- Catalog in display order: by tier, then price
local SKU_ORDER = {}
for skuId in pairs(ProductCatalog) do table.insert(SKU_ORDER, skuId) end
table.sort(SKU_ORDER, function(a, b)
	local sa, sb = ProductCatalog[a], ProductCatalog[b]
	if sa.unlockTier ~= sb.unlockTier then return sa.unlockTier < sb.unlockTier end
	return sa.unlockCost < sb.unlockCost
end)
local ROLES = {}
for role in pairs(StaffCatalog) do table.insert(ROLES, role) end
table.sort(ROLES, function(a, b) return StaffCatalog[a].order < StaffCatalog[b].order end)

-- Shell ------------------------------------------------------------------------------
local gui = Theme.Screen("OpsUI", player:WaitForChild("PlayerGui"), 18)
gui.Enabled = false
local overlay = Instance.new("TextButton")
overlay.Size = UDim2.fromScale(1, 1)
overlay.BackgroundColor3 = C.Overlay
overlay.BackgroundTransparency = 0.4
overlay.Text = ""
overlay.AutoButtonColor = false
overlay.Parent = gui

local window = Theme.Card(gui, UDim.new(0.86, 0), 0)
window.AutomaticSize = Enum.AutomaticSize.None
window.Size = UDim2.new(0.86, 0, 0.84, 0)
window.AnchorPoint = Vector2.new(0.5, 0.5)
window.Position = UDim2.fromScale(0.5, 0.5)
local sizeLimit = Instance.new("UISizeConstraint")
sizeLimit.MaxSize = Vector2.new(1100, 720)
sizeLimit.Parent = window

local header = Theme.Group(window, 32)
Theme.Label(header, "Manage Business", "Title", { TextSize = 20, Size = UDim2.new(0.5, 0, 1, 0) })
local close = Theme.Button(header, "X", "Ghost", UDim2.new(0, 32, 0, 32))
close.AnchorPoint = Vector2.new(1, 0)
close.Position = UDim2.new(1, 0, 0, 0)
close.TextSize = 18

local tabBar = Instance.new("Frame")
tabBar.Position = UDim2.new(0, 0, 0, 40)
tabBar.Size = UDim2.new(1, 0, 0, 32)
tabBar.BackgroundTransparency = 1
tabBar.Parent = window
Theme.Row(tabBar, 6)

local content = Instance.new("ScrollingFrame")
content.Position = UDim2.new(0, 0, 0, 80)
content.Size = UDim2.new(1, 0, 1, -80)
content.BackgroundTransparency = 1
content.BorderSizePixel = 0
content.ScrollBarThickness = 6
content.AutomaticCanvasSize = Enum.AutomaticSize.Y
content.CanvasSize = UDim2.new()
content.Parent = window

local tab = "Inventory"
local tabButtons = {}
local render -- forward

for i, name in ipairs(TABS) do
	local b = Theme.Button(tabBar, name, "Secondary", UDim2.new(0, 120, 1, 0))
	b.LayoutOrder = i
	b.TextSize = 14
	b.Activated:Connect(function()
		tab = name
		render()
	end)
	tabButtons[name] = b
end

local function setOpen(open)
	gui.Enabled = open
	if open then render() end
end
close.Activated:Connect(function() setOpen(false) end)
overlay.Activated:Connect(function() setOpen(false) end)
UserInputService.InputBegan:Connect(function(input)
	if gui.Enabled and (input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.Escape)
		and not UserInputService:GetFocusedTextBox() then
		setOpen(false)
	end
end)

-- Only your own Ops Computer prompt is shown/usable
local function claimPrompt(prompt)
	if prompt:IsA("ProximityPrompt") and prompt.Name == "ManageBusiness" then
		prompt.Enabled = prompt:GetAttribute("OwnerUserId") == player.UserId
	end
end
for _, d in ipairs(workspace:GetDescendants()) do claimPrompt(d) end
workspace.DescendantAdded:Connect(claimPrompt)
ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if prompt.Name == "ManageBusiness" and prompt:GetAttribute("OwnerUserId") == player.UserId then
		setOpen(true)
	end
end)

-- Small helpers -------------------------------------------------------------------------
local function clear()
	for _, child in ipairs(content:GetChildren()) do
		if not child:IsA("UIListLayout") then child:Destroy() end
	end
end
Theme.Stack(content, 10)

local function section(order, title)
	Theme.Label(content, title, "Label", { LayoutOrder = order })
end

local function rowCard(order, height)
	local card = Instance.new("Frame")
	card.LayoutOrder = order
	card.Size = UDim2.new(1, -12, 0, height or 0)
	if not height then card.AutomaticSize = Enum.AutomaticSize.Y end
	card.BackgroundColor3 = C.Inset
	card.Parent = content
	Theme.Corner(card, 10)
	Theme.Pad(card, 10)
	return card
end

-- A button that needs a second click within CONFIRM_SECONDS. While one is armed,
-- snapshot refreshes are paused so the button isn't rebuilt under the cursor.
local confirmArmedUntil = 0
local function confirmButton(parent, text, confirmText, variant, size, onConfirm)
	local b = Theme.Button(parent, text, variant, size)
	local armedUntil = 0
	b.Activated:Connect(function()
		if os.clock() < armedUntil then
			armedUntil = 0
			confirmArmedUntil = 0
			onConfirm()
			return
		end
		armedUntil = os.clock() + CONFIRM_SECONDS
		confirmArmedUntil = armedUntil
		b.Text = confirmText
		task.delay(CONFIRM_SECONDS, function()
			if os.clock() >= armedUntil and b.Parent then b.Text = text end
		end)
	end)
	return b
end

local function soonestArrival(data, skuId)
	local soonest
	for _, delivery in ipairs(data.deliveries) do
		if delivery.skuId == skuId and (not soonest or delivery.arrivesAt < soonest) then
			soonest = delivery.arrivesAt
		end
	end
	return soonest and Economy.DeliveryEta(data, soonest) -- dropped off by the van
end

-- Tabs -----------------------------------------------------------------------------------
local function renderStaff(data)
	local seats = Economy.Layout(data).staffSeats
	local staffCount = Economy.StaffCount(data)
	section(1, ("DESKS %d/%d  ·  WAGES %s"):format(staffCount, seats, string.upper(Format.Rate(Economy.WagesPerTick(data) / Constants.SELL_TICK_SECONDS))))
	for i, role in ipairs(ROLES) do
		local def = StaffCatalog[role]
		local have = data.staff[role] or 0
		local card = rowCard(i + 1, 64)
		Theme.Label(card, ("%s  ·  %d/%d"):format(def.name, have, def.max), "Title", { Size = UDim2.new(0.6, 0, 0, 20), TextSize = 15 })
		Theme.Label(card, ("%s  ·  %s wage each"):format(def.description, Format.Rate(def.wagePerTick / Constants.SELL_TICK_SECONDS)), "Caption", {
			Position = UDim2.new(0, 0, 0, 22),
			Size = UDim2.new(0.62, 0, 0, 20),
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		local reason = if data.facilityTier < def.unlockTier then "Needs " .. Constants.TIER_NAMES[def.unlockTier]
			elseif have >= def.max then "Max hired"
			elseif staffCount >= seats then "Needs a Desk"
			else nil
		local hire = Theme.Button(card, reason or ("Hire " .. Format.Money(def.hireCost)), "Primary", UDim2.new(0, 150, 0, 32))
		hire.AnchorPoint = Vector2.new(1, 0.5)
		hire.Position = UDim2.new(1, -90, 0.5, 0)
		Theme.SetVariant(hire, if not reason and Economy.CanInvest(data, def.hireCost) then "Primary" else "Disabled")
		hire.Activated:Connect(function() Remotes.HireStaff:FireServer(role) end)
		if have > 0 then
			local fire = Theme.Button(card, "Fire", "Secondary", UDim2.new(0, 80, 0, 32))
			fire.AnchorPoint = Vector2.new(1, 0.5)
			fire.Position = UDim2.new(1, 0, 0.5, 0)
			fire.Activated:Connect(function() Remotes.FireStaff:FireServer(role) end)
		end
	end
end

local function renderAds(data)
	section(1, "AD SPEND  ·  PAUSED WHILE A PRODUCT IS OUT OF STOCK")
	local reachCard = rowCard(2, 40)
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
	local ceilingCard = rowCard(3, 40)
	Theme.Label(ceilingCard, ("Customers: %.1f orders/min  ·  ceiling %.0f/min (more followers or a bigger facility raise it; ads cost less near it)"):format(
		customers, Economy.MarketOrdersPerMinute(data)
	), "Caption", { Size = UDim2.fromScale(1, 1), TextWrapped = true })
	local order = 4
	for _, skuId in ipairs(SKU_ORDER) do
		local inv = data.inventory[skuId]
		if inv then
			local sku = ProductCatalog[skuId]
			local card = rowCard(order, 52)
			order += 1
			Theme.Label(card, sku.name, "Title", { Size = UDim2.new(0.35, 0, 1, 0), TextSize = 15 })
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

local function productChoices(data)
	local list = { "" }
	for _, skuId in ipairs(SKU_ORDER) do
		if data.facilityTier >= ProductCatalog[skuId].unlockTier then table.insert(list, skuId) end
	end
	return list
end

local function renderInventory(data)
	local now = workspace:GetServerTimeNow()
	section(1, "STOCK  ·  RESTOCKS MUST FIT ON THE PRODUCT'S SHELVES")
	local order = 2
	for _, skuId in ipairs(SKU_ORDER) do
		local inv = data.inventory[skuId]
		if inv then
			local sku = ProductCatalog[skuId]
			local max = Economy.MaxStock(data, skuId)
			local room = Economy.RoomFor(data, skuId)
			local card = rowCard(order, 96)
			order += 1

			Theme.Label(card, sku.name, "Title", { Size = UDim2.new(0.4, 0, 0, 20), TextSize = 15 })
			local stockText = ("Stock %d / %d"):format(inv.stock, max)
			if (inv.reserved or 0) > 0 then stockText ..= ("  ·  %d held at the Dock (wholesale)"):format(inv.reserved) end
			Theme.Label(card, stockText, "Body", {
				Position = UDim2.new(0, 0, 0, 22),
				Size = UDim2.new(0.6, 0, 0, 18),
				TextColor3 = if inv.stock == 0 then C.Danger
					elseif Economy.SecondsOfStock(sku, inv, data, now) <= Constants.LOW_STOCK_SECONDS and inv.incoming == 0 then C.Warning
					else C.Text,
			})
			local track, fill = Theme.Bar(card, 6, C.Primary)
			track.Position = UDim2.new(0, 0, 0, 44)
			track.Size = UDim2.new(0.6, 0, 0, 6)
			fill.Size = UDim2.fromScale(if max > 0 then math.clamp(inv.stock / max, 0, 1) else 0, 1)

			local arrival = soonestArrival(data, skuId)
			local incomingText = if inv.incoming > 0 and arrival
				then ("+%d coming on the van in %s"):format(inv.incoming, Format.Duration(math.max(0, arrival - now)))
				else "Nothing on order"
			local shelves = {}
			local shares = Economy.ShelfShares(data, skuId)
			for _, shelf in ipairs(Economy.ShelvesFor(data, skuId)) do
				local fits = math.floor(Economy.ShelfCapacity(shelf) / sku.unitSize + 1e-6)
				table.insert(shelves, ("#%d %s %d/%d"):format(shelf.uid, Constants.SHELF_LEVEL_NAMES[shelf.level or 1], shares[shelf.uid] or 0, fits))
			end
			Theme.Label(card, incomingText .. "  ·  Shelves: " .. (if #shelves > 0 then table.concat(shelves, ", ") else "none"), "Caption", {
				Position = UDim2.new(0, 0, 0, 56),
				Size = UDim2.new(0.66, 0, 0, 18),
				TextTruncate = Enum.TextTruncate.AtEnd,
			})

			-- Restock (full, partial with confirm, or emergency)
			local emergency = Economy.EmergencyRestockSku(data) == skuId
			local units = math.min(sku.restockUnits, room)
			local cost = math.ceil(sku.restockCost * units / sku.restockUnits)
			local text, variant
			if max == 0 then
				text, variant = "No shelf", "Disabled"
			elseif room == 0 then
				text, variant = "Shelves full", "Disabled"
			elseif emergency then
				text, variant = "Emergency restock · Free", "Primary"
			elseif units < sku.restockUnits then
				text, variant = ("Restock %d · %s"):format(units, Format.Money(cost)), if data.cash >= cost then "Success" else "Disabled"
			else
				text, variant = ("Restock +%d · %s"):format(units, Format.Money(cost)), if data.cash >= cost then "Success" else "Disabled"
			end
			local restock
			if units > 0 and units < sku.restockUnits and not emergency then
				restock = confirmButton(card, text, ("Only room for %d — restock %d?"):format(units, units), variant, UDim2.new(0, 220, 0, 34), function()
					Remotes.RestockRequest:FireServer(skuId, units)
				end)
			else
				restock = Theme.Button(card, text, variant, UDim2.new(0, 220, 0, 34))
				restock.Activated:Connect(function()
					if max == 0 then
						Toast.Show("Assign a Shelf to " .. sku.name .. " first (Shelves below)")
					elseif room == 0 then
						Toast.Show("No shelf space — add or upgrade a Shelf")
					else
						Remotes.RestockRequest:FireServer(skuId, units)
					end
				end)
			end
			restock.AnchorPoint = Vector2.new(1, 0.5)
			restock.Position = UDim2.new(1, 0, 0.5, 0)
			restock.TextSize = 13

			-- Skip the van with Credits
			if inv.incoming > 0 then
				local deliveries = 0
				for _, delivery in ipairs(data.deliveries) do
					if delivery.skuId == skuId then deliveries += 1 end
				end
				local credits = deliveries * (Constants.INSTANT_DELIVERY_CREDITS[data.facilityTier] or Constants.INSTANT_DELIVERY_CREDITS[1])
				local instant = Theme.Button(card, ("Deliver now · %d Credits"):format(credits), if (data.credits or 0) >= credits then "Primary" else "Disabled", UDim2.new(0, 150, 0, 34))
				instant.AnchorPoint = Vector2.new(1, 0.5)
				instant.Position = UDim2.new(1, -228, 0.5, 0)
				instant.TextSize = 12
				instant.Activated:Connect(function()
					Remotes.InstantDelivery:FireServer(skuId)
				end)
			end
		end
	end

	-- Shelves: product assignment and upgrades
	section(order, "SHELVES  ·  ONE PRODUCT EACH  ·  REASSIGN OR SELL ONLY WHEN EMPTY")
	order += 1
	local shelves = {}
	for _, entry in ipairs(data.placed) do
		if entry.itemId == "Shelf" then table.insert(shelves, entry) end
	end
	table.sort(shelves, function(a, b) return a.uid < b.uid end)
	if #shelves == 0 then
		Theme.Label(content, "No shelves placed. Place one in Build mode.", "Caption", { LayoutOrder = order })
	end
	local choices = productChoices(data)
	for _, shelf in ipairs(shelves) do
		local card = rowCard(order, 52)
		order += 1
		local level = shelf.level or 1
		local sku = shelf.assignedSku ~= "" and ProductCatalog[shelf.assignedSku]
		local units = if sku then (Economy.ShelfShares(data, shelf.assignedSku)[shelf.uid] or 0) else 0
		Theme.Label(card, ("Shelf #%d  ·  %s (%d space)"):format(shelf.uid, Constants.SHELF_LEVEL_NAMES[level], Economy.ShelfCapacity(shelf)), "Title", {
			Size = UDim2.new(0.4, 0, 1, 0),
			TextSize = 14,
		})
		-- Product picker: click cycles through Empty + unlocked products
		local pick = Theme.Button(card, (if sku then sku.name .. (" (%d)"):format(units) else "Empty") .. "  >", "Secondary", UDim2.new(0, 190, 0, 32))
		pick.AnchorPoint = Vector2.new(1, 0.5)
		pick.Position = UDim2.new(1, -170, 0.5, 0)
		pick.TextSize = 13
		pick.Activated:Connect(function()
			if units > 0 then
				Toast.Show("This shelf still holds stock — sell it first")
				return
			end
			local index = table.find(choices, shelf.assignedSku) or 1
			Remotes.AssignShelf:FireServer(shelf.uid, choices[index % #choices + 1])
		end)
		local nextLevel = level + 1
		local upgrade
		if Constants.SHELF_CAPACITY[nextLevel] then
			local cost = Constants.SHELF_UPGRADE_COST[nextLevel]
			local locked = data.facilityTier < Constants.SHELF_LEVEL_TIER[nextLevel]
			upgrade = Theme.Button(card, if locked then ("%s: needs %s"):format(Constants.SHELF_LEVEL_NAMES[nextLevel], Constants.TIER_NAMES[Constants.SHELF_LEVEL_TIER[nextLevel]])
				else ("Upgrade: %s · %s"):format(Constants.SHELF_LEVEL_NAMES[nextLevel], Format.Money(cost)), "Primary", UDim2.new(0, 160, 0, 32))
			Theme.SetVariant(upgrade, if not locked and Economy.CanInvest(data, cost) then "Primary" else "Disabled")
			upgrade.Activated:Connect(function() Remotes.UpgradeShelf:FireServer(shelf.uid) end)
		else
			upgrade = Theme.Button(card, "Max level", "Disabled", UDim2.new(0, 160, 0, 32))
		end
		upgrade.AnchorPoint = Vector2.new(1, 0.5)
		upgrade.Position = UDim2.new(1, 0, 0.5, 0)
		upgrade.TextSize = 12
	end
end

local function renderProducts(data)
	local emptyShelves = #Economy.EmptyShelves(data)
	section(1, ("YOUR PRODUCTS  ·  %d EMPTY SHELF%s"):format(emptyShelves, if emptyShelves == 1 then "" else "S"))
	local order = 2
	local owned = 0
	for _ in pairs(data.inventory) do owned += 1 end
	for _, skuId in ipairs(SKU_ORDER) do
		local inv = data.inventory[skuId]
		if inv then
			local sku = ProductCatalog[skuId]
			local card = rowCard(order, 48)
			order += 1
			Theme.Label(card, ("%s  ·  %s each  ·  %s space per unit"):format(sku.name, Format.Money(sku.sellPrice), tostring(sku.unitSize)), "Body", {
				Size = UDim2.new(0.7, 0, 1, 0),
			})
			if owned > 1 then
				local clearance = inv.stock * sku.sellPrice * Constants.CLEARANCE_RATE * Economy.RevenueMultiplier(data)
				local b = confirmButton(card, "Discontinue", ("Confirm? +%s"):format(Format.Money(clearance)), "Secondary", UDim2.new(0, 170, 0, 30), function()
					Remotes.DiscontinueProduct:FireServer(skuId)
				end)
				b.AnchorPoint = Vector2.new(1, 0.5)
				b.Position = UDim2.new(1, 0, 0.5, 0)
				b.TextSize = 12
			end
		end
	end

	section(order, "LAUNCH A PRODUCT  ·  NEEDS AN EMPTY SHELF (OR ONE SET TO IT)")
	order += 1
	for _, skuId in ipairs(SKU_ORDER) do
		if not data.inventory[skuId] then
			local sku = ProductCatalog[skuId]
			local card = rowCard(order, 48)
			order += 1
			Theme.Label(card, ("%s  ·  earns ~%s  ·  %s space per unit"):format(sku.name, Format.Rate(Economy.RevenuePerSecond(sku, 0, data)), tostring(sku.unitSize)), "Body", {
				Size = UDim2.new(0.66, 0, 1, 0),
			})
			local hasShelf = #Economy.ShelvesFor(data, skuId) > 0 or emptyShelves > 0
			local text, variant
			if data.facilityTier < sku.unlockTier then
				text, variant = "Needs " .. Constants.TIER_NAMES[sku.unlockTier], "Disabled"
			elseif not hasShelf then
				text, variant = "Needs an empty Shelf", "Disabled"
			else
				local verb = if data.launchedSKUs[skuId] then "Relaunch" else "Launch"
				text = if sku.unlockCost == 0 then verb .. " · Free" else ("%s · %s"):format(verb, Format.Money(sku.unlockCost))
				variant = if Economy.CanInvest(data, sku.unlockCost) then "Primary" else "Disabled"
			end
			local b = Theme.Button(card, text, variant, UDim2.new(0, 190, 0, 30))
			b.AnchorPoint = Vector2.new(1, 0.5)
			b.Position = UDim2.new(1, 0, 0.5, 0)
			b.TextSize = 12
			b.Activated:Connect(function() Remotes.BuyProduct:FireServer(skuId) end)
		end
	end
end

local function renderAnalytics(data)
	local analytics = data.analytics
	section(1, "REVENUE PER MINUTE  ·  LAST 10 MINUTES")
	local chart = rowCard(2, 170)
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
		local w, h = plot.AbsoluteSize.X, plot.AbsoluteSize.Y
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

	section(3, "TOP PRODUCTS THIS RUN")
	local ranked = {}
	for skuId, revenue in pairs(analytics.skuRevenue) do
		if ProductCatalog[skuId] then table.insert(ranked, { skuId = skuId, revenue = revenue }) end
	end
	table.sort(ranked, function(a, b) return a.revenue > b.revenue end)
	local top = rowCard(4)
	Theme.Stack(top, 4)
	if #ranked == 0 then Theme.Label(top, "No sales yet", "Caption") end
	for i = 1, math.min(3, #ranked) do
		Theme.Label(top, ("#%d  %s  —  %s"):format(i, ProductCatalog[ranked[i].skuId].name, Format.Money(ranked[i].revenue)), "Body", { LayoutOrder = i })
	end

	section(5, "ORDERS MISSED THIS RUN")
	local missed = rowCard(6, 40)
	Theme.Label(missed, ("%d  ·  expired or arrived when the queue was full"):format(analytics.ordersMissed), "Body", { Size = UDim2.new(1, 0, 1, 0) })

	section(7, "TOP BRANDS  ·  LIFETIME REVENUE")
	local brands = rowCard(8)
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

-- Store: Credits, Robux packs, loans, sign styles, premium decor, gamepasses
local function storeRow(order, title, detail, buttonText, variant, onClick, height)
	local card = rowCard(order, height or 52)
	Theme.Label(card, title, "Title", { Size = UDim2.new(0.62, 0, 0, 20), TextSize = 15 })
	Theme.Label(card, detail, "Caption", {
		Position = UDim2.new(0, 0, 0, 20),
		Size = UDim2.new(0.62, 0, 0, 16),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	if buttonText then
		local b = Theme.Button(card, buttonText, variant, UDim2.new(0, 190, 0, 32))
		b.AnchorPoint = Vector2.new(1, 0.5)
		b.Position = UDim2.new(1, 0, 0.5, 0)
		b.TextSize = 13
		if onClick then b.Activated:Connect(onClick) end
		return card, b
	end
	return card
end

local function renderStore(data)
	local credits = data.credits or 0
	local order = 1
	local function nextOrder()
		order += 1
		return order
	end

	-- Credits
	local rewards = Constants.DAILY_CREDITS
	local streak = data.daily and data.daily.streak or 0
	section(nextOrder(), "CREDITS")
	storeRow(nextOrder(), ("%s Credits"):format(Format.Count(credits)),
		("Daily login: day %d streak · tomorrow +%d · +%d per move · +%d per Sell the Brand"):format(
			streak, rewards[math.min(streak + 1, #rewards)], Constants.CREDITS_PER_MOVE, Constants.CREDITS_PER_REBIRTH))
	for _, pack in ipairs(Constants.CREDIT_PACKS) do
		storeRow(nextOrder(), pack.name, ("+%d Credits"):format(pack.credits), "Buy with Robux", "Success", function()
			Purchases.PromptProduct(pack.id)
		end)
	end

	-- Loans
	local loan = data.loan or { size = "", owed = 0, borrowed = 0 }
	section(nextOrder(), ("LOANS  ·  %d%% FEE  ·  REPAID FROM %d%% OF EACH VAN PAYOUT  ·  ONE AT A TIME"):format(Constants.LOAN_FEE * 100, Constants.LOAN_REPAY_SHARE * 100))
	if loan.owed > 0 then
		storeRow(nextOrder(), ("%s loan open"):format(loan.size),
			("Borrowed %s · %s left to repay · Sell the Brand is blocked until it's paid"):format(Format.Money(loan.borrowed), Format.Money(loan.owed)),
			("Repay now · %s"):format(Format.Money(math.min(data.cash, loan.owed))), if data.cash > 0 then "Primary" else "Disabled", function()
				Remotes.RepayLoan:FireServer()
			end)
	end
	for _, def in ipairs(Constants.LOANS) do
		local amount = Economy.LoanAmount(data, def)
		local detail = ("%d min of income: %s now · repay %s"):format(def.minutes, Format.Money(amount), Format.Money(amount * (1 + Constants.LOAN_FEE)))
		if data.facilityTier < def.tier then
			storeRow(nextOrder(), def.size .. " loan", detail, ("Needs %s"):format(Constants.TIER_NAMES[def.tier]), "Disabled")
		elseif not (data.loanUnlocks and data.loanUnlocks[def.size]) then
			storeRow(nextOrder(), def.size .. " loan", detail, ("Unlock · %d Credits"):format(def.unlockCredits), if credits >= def.unlockCredits then "Primary" else "Disabled", function()
				Remotes.UnlockLoan:FireServer(def.size)
			end)
		elseif loan.owed > 0 then
			storeRow(nextOrder(), def.size .. " loan", detail, "Repay current loan first", "Disabled")
		else
			-- Two clicks: borrowing is a commitment
			local card = storeRow(nextOrder(), def.size .. " loan", detail)
			local b = confirmButton(card, "Borrow " .. Format.Money(amount), ("Confirm? Repay %s"):format(Format.Money(amount * (1 + Constants.LOAN_FEE))),
				"Success", UDim2.new(0, 190, 0, 32), function()
					Remotes.TakeLoan:FireServer(def.size)
				end)
			b.AnchorPoint = Vector2.new(1, 0.5)
			b.Position = UDim2.new(1, 0, 0.5, 0)
			b.TextSize = 13
		end
	end

	-- Brand sign styles
	section(nextOrder(), "BRAND SIGN STYLES  ·  FACILITY SIGN AND VAN")
	for i, style in ipairs(Constants.SIGN_STYLES) do
		local owned = i == 1 or (data.unlockedSignStyles and data.unlockedSignStyles[tostring(i)])
		local inUse = (data.signStyle or 1) == i
		local card = storeRow(nextOrder(), style.name, if owned then "Owned" else ("%d Credits"):format(style.credits),
			if inUse then "In use" elseif owned then "Use" else ("Buy · %d Credits"):format(style.credits),
			if inUse then "Disabled" elseif owned or credits >= style.credits then "Primary" else "Disabled",
			function()
				if not inUse then Remotes.SetSignStyle:FireServer(i) end
			end)
		-- Preview swatch
		local swatch = Theme.Label(card, data.brandName ~= "" and data.brandName or "Your Brand", "Title", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -200, 0.5, 0),
			Size = UDim2.new(0, 140, 0, 30),
			BackgroundTransparency = 0,
			BackgroundColor3 = style.back,
			TextColor3 = style.text,
			Font = Enum.Font[style.font],
			TextScaled = true,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		Theme.Corner(swatch, 6)
	end

	-- Premium decor
	section(nextOrder(), "PREMIUM DECOR  ·  UNLOCK ONCE, PLACE IN BUILD MODE")
	local decorIds = {}
	for itemId, def in pairs(DecorCatalog) do
		if def.premium and def.credits then table.insert(decorIds, itemId) end
	end
	table.sort(decorIds, function(a, b) return DecorCatalog[a].credits < DecorCatalog[b].credits end)
	for _, itemId in ipairs(decorIds) do
		local def = DecorCatalog[itemId]
		local owned = data.gamepasses.PremiumDecor or (data.unlockedDecor and data.unlockedDecor[itemId])
		storeRow(nextOrder(), def.name, ("+%d appeal"):format(def.appeal or 0),
			if owned then "Unlocked" else ("Unlock · %d Credits"):format(def.credits),
			if owned then "Disabled" elseif credits >= def.credits then "Primary" else "Disabled",
			function()
				if not owned then Remotes.UnlockDecor:FireServer(itemId) end
			end)
	end

	-- Robux: gamepasses and boosts
	section(nextOrder(), "GAMEPASSES")
	for _, pass in ipairs(Purchases.GAMEPASSES) do
		local owned = data.gamepasses[pass.key]
		storeRow(nextOrder(), pass.name, pass.text, if owned then "Owned" else "Buy with Robux", if owned then "Disabled" else "Success", function()
			if not owned then Purchases.PromptPass(pass.id) end
		end)
	end
	section(nextOrder(), "BOOSTS")
	for _, product in ipairs(Purchases.PRODUCTS) do
		storeRow(nextOrder(), product.name, product.text, "Buy with Robux", "Success", function()
			Purchases.PromptProduct(product.id)
		end)
	end
end

function render()
	local data = ClientState.data
	if not gui.Enabled or not data then return end
	for name, b in pairs(tabButtons) do
		Theme.SetVariant(b, if name == tab then "Primary" else "Secondary")
	end
	local scroll = content.CanvasPosition
	clear()
	if tab == "Staff" then renderStaff(data)
	elseif tab == "Ads" then renderAds(data)
	elseif tab == "Inventory" then renderInventory(data)
	elseif tab == "Products" then renderProducts(data)
	elseif tab == "Store" then renderStore(data)
	else renderAnalytics(data) end
	content.CanvasPosition = scroll
end

ClientState.Changed.Event:Connect(function()
	if gui.Enabled and os.clock() >= confirmArmedUntil then render() end
end)
ClientState.LeaderboardChanged.Event:Connect(function()
	if gui.Enabled and tab == "Analytics" then render() end
end)

Remotes.ActionResult.OnClientEvent:Connect(function(action, ok, value)
	if not ok then return end
	if action == "HireStaff" then
		Toast.Show("Hired!")
	elseif action == "FireStaff" then
		Toast.Show("Staff member let go")
	elseif action == "DiscontinueProduct" then
		Toast.Show(("Discontinued · %s clearance added to Pending"):format(Format.Money(value or 0)))
	elseif action == "UpgradeShelf" then
		Toast.Show("Shelf upgraded")
	elseif action == "TakeLoan" then
		Toast.Show(("Loan taken · +%s cash"):format(Format.Money(value or 0)))
	elseif action == "RepayLoan" then
		Toast.Show("Loan repayment made")
	elseif action == "UnlockLoan" then
		Toast.Show("Loan unlocked")
	elseif action == "UnlockDecor" then
		Toast.Show("Unlocked — place it from Build > Decor")
	elseif action == "SetSignStyle" then
		Toast.Show("Sign style updated")
	elseif action == "InstantDelivery" then
		Toast.Show("Delivered straight to your Shelves")
	end
end)
