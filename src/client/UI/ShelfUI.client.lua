-- Shelf screen, from a Shelf's ProximityPrompt on your plot:
--   * Empty Shelf ("Launch product"): put an existing product here, or launch a new one
--     (product type → quality Budget / Standard / Premium → your name for it)
--   * Shelf with a product ("Restock <name>"): stock, restock (full, partial with confirm,
--     emergency), Deliver now with Credits, Shelf upgrade, relaunch at another quality or
--     rename, empty the Shelf, discontinue
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Constants = require(ReplicatedStorage.Shared.Constants)
local Economy = require(ReplicatedStorage.Shared.Economy)
local ProductCatalog = require(ReplicatedStorage.Shared.ProductCatalog)
local ClientState = require(script.Parent.ClientState)
local Format = require(script.Parent.Format)
local Theme = require(script.Parent.Theme)
local Toast = require(script.Parent.Toast)
local Modal = require(script.Parent.Modal)
local Prompts = require(script.Parent.Prompts)
local TutorialTargets = require(script.Parent.TutorialTargets)

local C = Theme.Colors
local QUALITY_TEXT = {
	Budget = "Cheaper restocks, 0.75× price, fewer 4–5★ customers",
	Standard = "Normal price and restock cost",
	Premium = "1.5× price, 1.5× restock cost, more 4–5★ customers, reviews give 1.5× followers",
}

local SKU_ORDER = {}
for skuId in pairs(ProductCatalog) do table.insert(SKU_ORDER, skuId) end
table.sort(SKU_ORDER, function(a, b)
	local sa, sb = ProductCatalog[a], ProductCatalog[b]
	if sa.unlockTier ~= sb.unlockTier then return sa.unlockTier < sb.unlockTier end
	return sa.unlockCost < sb.unlockCost
end)

local m = Modal.new("ShelfUI", { width = 640, height = 620 })
local shelfUid = nil
local launching = nil -- skuId being launched (quality + name step)
local pickedQuality = "Standard"
local nameText = ""
local render -- forward

local function findShelf(data)
	for _, entry in ipairs(data.placed) do
		if entry.uid == shelfUid and entry.itemId == "Shelf" then return entry end
	end
	return nil
end

-- A text box for product names (kept across re-renders)
local function nameBox(parent, placeholder)
	local box = Instance.new("TextBox")
	box.Size = UDim2.new(1, 0, 0, 34)
	box.BackgroundColor3 = C.Card
	box.Font = Theme.Fonts.Medium
	box.TextSize = 15
	box.TextColor3 = C.Text
	box.PlaceholderText = placeholder
	box.PlaceholderColor3 = C.SubText
	box.Text = nameText
	box.ClearTextOnFocus = false
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.Parent = parent
	Theme.Corner(box, 8)
	Theme.Pad(box, 8)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		if utf8.len(box.Text) and utf8.len(box.Text) > Constants.PRODUCT_NAME_MAX_LENGTH then
			box.Text = string.sub(box.Text, 1, Constants.PRODUCT_NAME_MAX_LENGTH)
		end
		nameText = box.Text
	end)
	return box
end

-- Three quality buttons; `current` highlighted
local function qualityPicker(parent, current, onPick)
	local row = Theme.Group(parent, 34)
	for i, quality in ipairs(Constants.QUALITY_ORDER) do
		local b = Theme.Button(row, quality, if quality == current then "Primary" else "Secondary", UDim2.new(1 / 3, -6, 1, 0))
		b.Position = UDim2.new((i - 1) / 3, if i == 1 then 0 else 3, 0, 0)
		b.TextSize = 13
		b.Activated:Connect(function() onPick(quality) end)
	end
	return row
end

-- Launch step: quality + name for `skuId`
local function renderLaunch(data, shelf)
	local sku = ProductCatalog[launching]
	m.setTitle("Launch " .. sku.name)
	local card = m.row(1)
	Theme.Stack(card, 8)
	Theme.Label(card, "QUALITY", "Label", { LayoutOrder = 1 })
	qualityPicker(card, pickedQuality, function(quality)
		pickedQuality = quality
		render(true)
	end).LayoutOrder = 2
	local q = Constants.QUALITY[pickedQuality]
	local restockUnits = sku.restockUnits
	local restockCost = math.ceil(sku.restockCost * q.restock)
	Theme.Label(card, ("%s each  ·  restock %d for %s  ·  %s"):format(
		Format.Money(sku.sellPrice * q.price), restockUnits, Format.Money(restockCost), QUALITY_TEXT[pickedQuality]
	), "Caption", { LayoutOrder = 3, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y })
	Theme.Label(card, ("YOUR NAME FOR IT  ·  UP TO %d CHARACTERS"):format(Constants.PRODUCT_NAME_MAX_LENGTH), "Label", { LayoutOrder = 4 })
	nameBox(card, sku.name).LayoutOrder = 5

	local buttons = Theme.Group(card, 36)
	buttons.LayoutOrder = 6
	local back = Theme.Button(buttons, "Back", "Secondary", UDim2.new(0, 100, 1, 0))
	back.Activated:Connect(function()
		launching = nil
		render(true)
	end)
	local price = if sku.unlockCost == 0 then "Free" else Format.Money(sku.unlockCost)
	local ok = Economy.CanInvest(data, sku.unlockCost)
	local go = Theme.Button(buttons, ("Launch · %s"):format(price), if ok then "Success" else "Disabled", UDim2.new(0, 220, 1, 0))
	go.AnchorPoint = Vector2.new(1, 0)
	go.Position = UDim2.new(1, 0, 0, 0)
	go.Activated:Connect(function()
		Remotes.BuyProduct:FireServer(launching, pickedQuality, nameText, shelf.uid)
	end)
	TutorialTargets.Tag(go, "LaunchGo")
end

local function upgradeRow(order, data, shelf)
	local level = shelf.level or 1
	local nextLevel = level + 1
	local title = ("Shelf  ·  %s (%d space)"):format(Constants.SHELF_LEVEL_NAMES[level], Economy.ShelfCapacity(shelf))
	if not Constants.SHELF_CAPACITY[nextLevel] then
		m.actionRow(order, title, "Fully upgraded", "Max level", "Disabled")
		return
	end
	local cost = Constants.SHELF_UPGRADE_COST[nextLevel]
	local locked = data.facilityTier < Constants.SHELF_LEVEL_TIER[nextLevel]
	m.actionRow(order, title, ("%s holds %d space"):format(Constants.SHELF_LEVEL_NAMES[nextLevel], Constants.SHELF_CAPACITY[nextLevel]),
		if locked then "Needs " .. Constants.TIER_NAMES[Constants.SHELF_LEVEL_TIER[nextLevel]] else ("Upgrade · %s"):format(Format.Money(cost)),
		if not locked and Economy.CanInvest(data, cost) then "Primary" else "Disabled",
		function() Remotes.UpgradeShelf:FireServer(shelf.uid) end)
end

local function renderEmpty(data, shelf)
	m.setTitle(("Empty Shelf  ·  %s"):format(Constants.SHELF_LEVEL_NAMES[shelf.level or 1]))
	local order = 1
	local function nextOrder()
		order += 1
		return order
	end
	local owned = {}
	for _, skuId in ipairs(SKU_ORDER) do
		if data.inventory[skuId] then table.insert(owned, skuId) end
	end
	if #owned > 0 then
		m.section(nextOrder(), "PUT ONE OF YOUR PRODUCTS HERE (MORE SPACE FOR IT)")
		for _, skuId in ipairs(owned) do
			m.actionRow(nextOrder(), Economy.ProductName(data, skuId), ("%s  ·  stock %d / %d"):format(Economy.QualityOf(data, skuId), data.inventory[skuId].stock, Economy.MaxStock(data, skuId)),
				"Use this Shelf", "Primary", function() Remotes.AssignShelf:FireServer(shelf.uid, skuId) end)
		end
	end
	m.section(nextOrder(), "LAUNCH A NEW PRODUCT  ·  YOUR BRAND, YOUR NAME")
	local tagged = false
	for _, skuId in ipairs(SKU_ORDER) do
		if not data.inventory[skuId] then
			local sku = ProductCatalog[skuId]
			local locked = data.facilityTier < sku.unlockTier
			local _, choose = m.actionRow(nextOrder(), sku.name, ("%s each  ·  earns ~%s  ·  %s space per unit"):format(
				Format.Money(sku.sellPrice), Format.Rate(Economy.RevenuePerSecond(sku, 0, data)), tostring(sku.unitSize)
			), if locked then "Needs " .. Constants.TIER_NAMES[sku.unlockTier] else "Choose", if locked then "Disabled" else "Primary", function()
				if locked then return end
				launching = skuId
				pickedQuality = "Standard"
				nameText = ""
				render(true)
			end)
			-- The tutorial points at the first (cheapest) product you can launch
			if not locked and not tagged then
				tagged = true
				TutorialTargets.Tag(choose, "LaunchChoose")
			end
		end
	end
	m.section(nextOrder(), "SHELF")
	upgradeRow(nextOrder(), data, shelf)
end

local function renderStocked(data, shelf)
	local skuId = shelf.assignedSku
	local inv = data.inventory[skuId]
	local sku = ProductCatalog[skuId]
	local name = Economy.ProductName(data, skuId)
	local quality = Economy.QualityOf(data, skuId)
	m.setTitle(name)
	local now = workspace:GetServerTimeNow()
	local max = Economy.MaxStock(data, skuId)
	local room = Economy.RoomFor(data, skuId)
	local here = Economy.ShelfShares(data, skuId)[shelf.uid] or 0

	-- Stock + restock
	local card = m.row(1, 118)
	Theme.Label(card, ("%s  ·  %s  ·  %s each"):format(sku.name, quality, Format.Money(Economy.UnitPrice(data, skuId))), "Caption", { Size = UDim2.new(1, 0, 0, 16) })
	Theme.Label(card, ("Stock %d / %d  ·  %d on this Shelf"):format(inv.stock, max, here), "Title", {
		Position = UDim2.new(0, 0, 0, 20),
		Size = UDim2.new(0.6, 0, 0, 20),
		TextSize = 15,
		TextColor3 = if inv.stock == 0 then C.Danger else C.Text,
	})
	local track, fill = Theme.Bar(card, 6, C.Primary)
	track.Position = UDim2.new(0, 0, 0, 46)
	track.Size = UDim2.new(0.55, 0, 0, 6)
	fill.Size = UDim2.fromScale(if max > 0 then math.clamp(inv.stock / max, 0, 1) else 0, 1)
	local soonest
	for _, delivery in ipairs(data.deliveries) do
		if delivery.skuId == skuId and (not soonest or delivery.arrivesAt < soonest) then soonest = delivery.arrivesAt end
	end
	local info = if inv.incoming > 0 and soonest
		then ("+%d coming on the van in %s"):format(inv.incoming, Format.Duration(math.max(0, Economy.DeliveryEta(data, soonest) - now)))
		else "Nothing on order"
	if (inv.legacyUnits or 0) > 0 then
		info ..= ("  ·  %d %s units sell first"):format(inv.legacyUnits, inv.legacyQuality)
	end
	Theme.Label(card, info, "Caption", { Position = UDim2.new(0, 0, 0, 58), Size = UDim2.new(0.58, 0, 0, 16), TextTruncate = Enum.TextTruncate.AtEnd })

	local emergency = Economy.EmergencyRestockSku(data) == skuId
	local units = math.min(sku.restockUnits, room)
	local cost = Economy.RestockCost(data, skuId, math.max(units, 1))
	local text, variant
	if room == 0 then
		text, variant = "Shelves full", "Disabled"
	elseif emergency then
		text, variant = "Emergency restock · Free", "Primary"
	else
		text, variant = ("Restock %d · %s"):format(units, Format.Money(cost)), if data.cash >= cost then "Success" else "Disabled"
	end
	local restock
	if units > 0 and units < sku.restockUnits and not emergency then
		restock = m.confirm(card, text, ("Only room for %d — restock %d?"):format(units, units), variant, UDim2.new(0, 220, 0, 34), function()
			Remotes.RestockRequest:FireServer(skuId, units)
		end)
	else
		restock = Theme.Button(card, text, variant, UDim2.new(0, 220, 0, 34))
		restock.Activated:Connect(function()
			if room == 0 then
				Toast.Show("No shelf space — upgrade this Shelf or give the product another one")
			else
				Remotes.RestockRequest:FireServer(skuId, units)
			end
		end)
	end
	restock.AnchorPoint = Vector2.new(1, 0)
	restock.Position = UDim2.new(1, 0, 0, 16)
	restock.TextSize = 13
	TutorialTargets.Tag(restock, "ShelfRestock")
	if inv.incoming > 0 then
		local deliveries = 0
		for _, delivery in ipairs(data.deliveries) do
			if delivery.skuId == skuId then deliveries += 1 end
		end
		local credits = deliveries * (Constants.INSTANT_DELIVERY_CREDITS[data.facilityTier] or Constants.INSTANT_DELIVERY_CREDITS[1])
		local instant = Theme.Button(card, ("Deliver now · %d Credits"):format(credits), if (data.credits or 0) >= credits then "Primary" else "Disabled", UDim2.new(0, 220, 0, 30))
		instant.AnchorPoint = Vector2.new(1, 0)
		instant.Position = UDim2.new(1, 0, 0, 56)
		instant.TextSize = 12
		instant.Activated:Connect(function() Remotes.InstantDelivery:FireServer(skuId) end)
	end

	m.section(2, "SHELF")
	upgradeRow(3, data, shelf)
	if here == 0 then
		m.actionRow(4, "Free up this Shelf", "Empty it so another product can use it", "Empty Shelf", "Secondary", function()
			Remotes.AssignShelf:FireServer(shelf.uid, "")
		end)
	end

	-- Relaunch / rename
	m.section(5, ("RELAUNCH  ·  CHANGING QUALITY COSTS %s  ·  STOCK ON HAND SELLS AT ITS OLD QUALITY"):format(
		Format.Money(math.floor(sku.unlockCost * Constants.RELAUNCH_FEE_SHARE))
	))
	local relaunch = m.row(6)
	Theme.Stack(relaunch, 8)
	qualityPicker(relaunch, pickedQuality, function(q)
		pickedQuality = q
		render(true)
	end).LayoutOrder = 1
	Theme.Label(relaunch, QUALITY_TEXT[pickedQuality], "Caption", { LayoutOrder = 2, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y })
	nameBox(relaunch, name).LayoutOrder = 3
	local changes = pickedQuality ~= quality or (nameText ~= "" and nameText ~= inv.customName)
	local fee = if pickedQuality ~= quality then math.floor(sku.unlockCost * Constants.RELAUNCH_FEE_SHARE) else 0
	local label = if pickedQuality ~= quality then ("Relaunch as %s · %s"):format(pickedQuality, if fee > 0 then Format.Money(fee) else "Free") else "Save name"
	local apply = m.confirm(relaunch, label, "Confirm?", if changes then "Primary" else "Disabled",
		UDim2.new(0, 220, 0, 34), function()
			if changes then Remotes.RelaunchProduct:FireServer(skuId, pickedQuality, nameText) end
		end)
	apply.LayoutOrder = 4

	local ownedCount = 0
	for _ in pairs(data.inventory) do ownedCount += 1 end
	if ownedCount > 1 then
		local clearance = inv.stock * Economy.UnitPrice(data, skuId) * Constants.CLEARANCE_RATE * Economy.RevenueMultiplier(data)
		local card2 = m.actionRow(7, "Discontinue " .. name, ("Leftover stock clears at %d%%"):format(Constants.CLEARANCE_RATE * 100))
		local b = m.confirm(card2, "Discontinue", ("Confirm? +%s"):format(Format.Money(clearance)), "Secondary", UDim2.new(0, 190, 0, 32), function()
			Remotes.DiscontinueProduct:FireServer(skuId)
		end)
		b.AnchorPoint = Vector2.new(1, 0.5)
		b.Position = UDim2.new(1, 0, 0.5, 0)
		b.TextSize = 13
	end
end

-- force = re-render even while typing (after a button press)
function render(force)
	local data = ClientState.data
	if not m.isOpen() or not data then return end
	if not force and (m.armed() or UserInputService:GetFocusedTextBox()) then return end
	local shelf = findShelf(data)
	if not shelf then
		m.setOpen(false)
		return
	end
	local scroll = m.content.CanvasPosition
	m.clear()
	local stocked = shelf.assignedSku ~= "" and data.inventory[shelf.assignedSku]
	if stocked then
		launching = nil
		renderStocked(data, shelf)
	elseif launching and not data.inventory[launching] then
		renderLaunch(data, shelf)
	else
		launching = nil
		renderEmpty(data, shelf)
	end
	m.content.CanvasPosition = scroll
end

Prompts.On("ShelfAction", function(prompt)
	shelfUid = prompt:GetAttribute("ItemUid")
	launching = nil
	nameText = ""
	local data = ClientState.data
	local shelf = data and findShelf(data)
	pickedQuality = if shelf and shelf.assignedSku ~= "" then Economy.QualityOf(data, shelf.assignedSku) else "Standard"
	m.setOpen(true)
	render(true)
end)

ClientState.Changed.Event:Connect(function()
	render(false)
end)

Remotes.ActionResult.OnClientEvent:Connect(function(action, ok, value)
	if not ok then return end
	if action == "BuyProduct" then
		Toast.Show("Launched! Customers can order it now")
		nameText = ""
	elseif action == "RelaunchProduct" then
		Toast.Show("Relaunched")
		nameText = ""
	elseif action == "DiscontinueProduct" then
		Toast.Show(("Discontinued · %s clearance added to Pending"):format(Format.Money(value or 0)))
	elseif action == "UpgradeShelf" then
		Toast.Show("Shelf upgraded")
	elseif action == "InstantDelivery" then
		Toast.Show("Delivered straight to your Shelves")
	end
end)
