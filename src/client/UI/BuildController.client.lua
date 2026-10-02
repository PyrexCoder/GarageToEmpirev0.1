-- Build mode (bottom centre). Only works while you stand on your own plot.
--   Stations / Decor: pick an item, then click the floor to place it (R rotates).
--   Click a placed item (with nothing selected) to Move or Sell it.
--   Floor: click tiles to buy (concrete) or upgrade (epoxy → polished).
--   Style: wall/floor paint and your brand name.
-- Esc, Q or right-click cancels the current tool; Esc/Q with no tool exits build mode.
-- Touch (no mouse): picking a tool hides the item cards and shows a bar (Rotate · Place · Cancel).
-- The ghost starts in the middle of the screen; a tap moves it, tapping the same cell again
-- (or Place) confirms. Tap a placed item (no tool) for Move / Sell. The panel stays clear of
-- the jump button.
-- The ghost preview uses shared BuildRules, the same checks the server runs.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Constants = require(ReplicatedStorage.Shared.Constants)
local Grid = require(ReplicatedStorage.Shared.Grid)
local BuildRules = require(ReplicatedStorage.Shared.BuildRules)
local StationCatalog = require(ReplicatedStorage.Shared.StationCatalog)
local ProductCatalog = require(ReplicatedStorage.Shared.ProductCatalog)
local DecorCatalog = require(ReplicatedStorage.Shared.DecorCatalog)
local Economy = require(ReplicatedStorage.Shared.Economy)
local ClientState = require(script.Parent.ClientState)
local Format = require(script.Parent.Format)
local Toast = require(script.Parent.Toast)
local Theme = require(script.Parent.Theme)
local Panels = require(script.Parent.Panels)
local TutorialTargets = require(script.Parent.TutorialTargets)
local UIEvents = require(script.Parent.UIEvents)
local Prompts = require(script.Parent.Prompts)

local player = Players.LocalPlayer
local TILE_NAMES = { "Concrete", "Epoxy", "Polished" }
local COLORS = {
	Panel = Theme.Colors.Card,
	Card = Theme.Colors.Inset,
	Selected = Color3.fromRGB(219, 234, 254),
	Text = Theme.Colors.Text,
	SubText = Theme.Colors.SubText,
	Primary = Theme.Colors.Primary,
	Valid = Color3.fromRGB(34, 197, 94),
	Invalid = Theme.Colors.Danger,
}

-- Catalogs in display order (cheapest first)
local function sortedIds(catalog)
	local ids = {}
	for id, def in pairs(catalog) do
		if not def.hidden then table.insert(ids, id) end
	end
	table.sort(ids, function(a, b)
		local da, db = catalog[a], catalog[b]
		if da.tierUnlock ~= db.tierUnlock then return da.tierUnlock < db.tierUnlock end
		return da.baseCost < db.baseCost
	end)
	return ids
end
local STATION_IDS = sortedIds(StationCatalog)
local DECOR_IDS = sortedIds(DecorCatalog)

-- State ----------------------------------------------------------------------
local active = false
local tool = nil -- "place" | "move" | "tiles" | "sellTiles" | nil
local selectedId = nil -- item being placed
local movingUid = nil -- placed item being moved
local rotation = 0
local tab = "Stations"
local aimScreen = nil -- touch: screen point the tool aims at (below the top bar inset)

local function touchMode()
	return Theme.IsTouch()
end

-- Plot helpers -----------------------------------------------------------------
local function myPlot()
	local plots = workspace:FindFirstChild("Plots")
	if not plots then return nil end
	for _, plot in ipairs(plots:GetChildren()) do
		if plot:GetAttribute("OwnerUserId") == player.UserId then return plot end
	end
	return nil
end

local function myBuildArea()
	local plot = myPlot()
	return plot and plot:FindFirstChild("BuildArea", true)
end

local function onOwnPlot()
	local plot = myPlot()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not plot or not root or not plot:IsA("BasePart") then return false end
	local p = plot.CFrame:PointToObjectSpace(root.Position)
	return math.abs(p.X) <= plot.Size.X / 2 + 2 and math.abs(p.Z) <= plot.Size.Z / 2 + 2
end

-- Where the tool points, in screen coordinates below the top bar inset (like InputObject.Position):
-- the mouse on desktop, the last tapped spot on touch
local function pointerPosition()
	if touchMode() then
		local camera = workspace.CurrentCamera
		return aimScreen or (camera.ViewportSize - GuiService:GetGuiInset()) / 2
	end
	return UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
end

-- Cell under the pointer on the BuildArea's top surface
local function cellUnderPointer(buildArea, tier)
	local at = pointerPosition()
	local ray = workspace.CurrentCamera:ScreenPointToRay(at.X, at.Y)
	local planePoint = (buildArea.CFrame * CFrame.new(0, buildArea.Size.Y / 2, 0)).Position
	local normal = buildArea.CFrame.UpVector
	local denom = ray.Direction:Dot(normal)
	if math.abs(denom) < 1e-4 then return nil end
	local t = (planePoint - ray.Origin):Dot(normal) / denom
	if t < 0 then return nil end
	return Grid.CellAt(buildArea, tier, ray.Origin + ray.Direction * t)
end

-- UI -------------------------------------------------------------------------
local gui = Theme.Screen("Build", player:WaitForChild("PlayerGui"))

local function corner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function textButton(parent, text, size, color)
	local b = Instance.new("TextButton")
	b.Size = size
	b.BackgroundColor3 = color or COLORS.Primary
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Theme.Fonts.Bold
	b.TextSize = 14
	b.Text = text
	b.AutoButtonColor = true
	b.Parent = parent
	corner(b, 8)
	return b
end

local toggle = textButton(gui, "Build", UDim2.new(0, 120, 0, 40))
toggle.AnchorPoint = Vector2.new(0.5, 1)
toggle.Position = UDim2.new(0.5, 0, 1, -16)
toggle.TextSize = 16
TutorialTargets.Tag(toggle, "BuildButton")

-- Sits right of the left Stats/Facility column (16 + 280 + 12) so it never covers it
local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0, 1)
panel.Position = UDim2.new(0, 308, 1, -64)
panel.Size = UDim2.new(1, -324, 0, 170)
local panelLimit = Instance.new("UISizeConstraint")
panelLimit.MaxSize = Vector2.new(760, 170)
panelLimit.Parent = panel
-- On touch the right end stops short of the jump button
Theme.OnResize(function()
	panel.Size = UDim2.new(1, -(324 + Theme.TouchReserve().X), 0, 170)
end)
panel.BackgroundColor3 = COLORS.Panel
panel.Visible = false
panel.Parent = gui
corner(panel, Theme.Radius)
local panelStroke = Instance.new("UIStroke")
panelStroke.Color = Theme.Colors.Stroke
panelStroke.Parent = panel

local hint = Instance.new("TextLabel")
hint.AnchorPoint = Vector2.new(1, 0)
hint.Position = UDim2.new(1, -12, 0, 10)
hint.Size = UDim2.new(1, -400, 0, 18)
hint.TextTruncate = Enum.TextTruncate.AtEnd
hint.BackgroundTransparency = 1
hint.Font = Theme.Fonts.Medium
hint.TextSize = 13
hint.TextXAlignment = Enum.TextXAlignment.Right
hint.TextColor3 = COLORS.SubText
hint.Parent = panel

local tabRow = Instance.new("Frame")
tabRow.Position = UDim2.new(0, 12, 0, 6)
tabRow.Size = UDim2.new(0, 360, 0, 26)
tabRow.BackgroundTransparency = 1
tabRow.Parent = panel
local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.Padding = UDim.new(0, 6)
tabLayout.Parent = tabRow

local content = Instance.new("ScrollingFrame")
content.Position = UDim2.new(0, 12, 0, 40)
content.Size = UDim2.new(1, -24, 1, -50)
content.BackgroundTransparency = 1
content.BorderSizePixel = 0
content.ScrollBarThickness = 5
content.ScrollingDirection = Enum.ScrollingDirection.X
content.AutomaticCanvasSize = Enum.AutomaticSize.X
content.CanvasSize = UDim2.new()
content.Parent = panel

-- Floating cost label next to the mouse
local cursorLabel = Instance.new("TextLabel")
cursorLabel.AutomaticSize = Enum.AutomaticSize.X
cursorLabel.Size = UDim2.new(0, 0, 0, 24)
cursorLabel.BackgroundColor3 = Color3.fromRGB(24, 24, 28)
cursorLabel.TextColor3 = Color3.new(1, 1, 1)
cursorLabel.Font = Theme.Fonts.Medium
cursorLabel.TextSize = 13
cursorLabel.Visible = false
cursorLabel.ZIndex = 5
cursorLabel.Parent = gui
corner(cursorLabel, 6)
local cursorPadding = Instance.new("UIPadding")
cursorPadding.PaddingLeft = UDim.new(0, 8)
cursorPadding.PaddingRight = UDim.new(0, 8)
cursorPadding.Parent = cursorLabel

-- Move / Sell popup for a placed item
local popup = Instance.new("Frame")
popup.Size = UDim2.new(0, 170, 0, 0)
popup.AutomaticSize = Enum.AutomaticSize.Y
popup.BackgroundColor3 = COLORS.Panel
popup.Visible = false
popup.ZIndex = 6
popup.Parent = gui
corner(popup, 10)
local popupLayout = Instance.new("UIListLayout")
popupLayout.Padding = UDim.new(0, 6)
popupLayout.SortOrder = Enum.SortOrder.LayoutOrder
popupLayout.Parent = popup
local popupPadding = Instance.new("UIPadding")
popupPadding.PaddingTop = UDim.new(0, 8)
popupPadding.PaddingBottom = UDim.new(0, 8)
popupPadding.PaddingLeft = UDim.new(0, 8)
popupPadding.PaddingRight = UDim.new(0, 8)
popupPadding.Parent = popup
local popupTitle = Instance.new("TextLabel")
popupTitle.LayoutOrder = 1
popupTitle.Size = UDim2.new(1, 0, 0, 20)
popupTitle.BackgroundTransparency = 1
popupTitle.Font = Theme.Fonts.Bold
popupTitle.TextSize = 14
popupTitle.TextColor3 = COLORS.Text
popupTitle.ZIndex = 6
popupTitle.Parent = popup
local moveBtn = textButton(popup, "Move", UDim2.new(1, 0, 0, 28))
moveBtn.LayoutOrder = 2
moveBtn.ZIndex = 6
local sellBtn = textButton(popup, "Sell", UDim2.new(1, 0, 0, 28), COLORS.Invalid)
sellBtn.LayoutOrder = 3
sellBtn.ZIndex = 6
-- Colour swatches for colourable decor (Couch, Rug)
local swatchRow = Instance.new("Frame")
swatchRow.LayoutOrder = 4
swatchRow.Size = UDim2.new(1, 0, 0, 0)
swatchRow.AutomaticSize = Enum.AutomaticSize.Y
swatchRow.BackgroundTransparency = 1
swatchRow.Visible = false
swatchRow.ZIndex = 6
swatchRow.Parent = popup
local swatchGrid = Instance.new("UIGridLayout")
swatchGrid.CellSize = UDim2.new(0, 34, 0, 24)
swatchGrid.CellPadding = UDim2.new(0, 4, 0, 4)
swatchGrid.SortOrder = Enum.SortOrder.LayoutOrder
swatchGrid.Parent = swatchRow
local popupUid = nil

-- Touch action bar (above the Build button while a tool is active)
local touchBar = Instance.new("Frame")
touchBar.AnchorPoint = Vector2.new(0.5, 1)
touchBar.Position = UDim2.new(0.5, 0, 1, -64)
touchBar.Size = UDim2.new(0, 420, 0, 44)
touchBar.BackgroundTransparency = 1
touchBar.Visible = false
touchBar.Parent = gui
local touchLayout = Instance.new("UIListLayout")
touchLayout.FillDirection = Enum.FillDirection.Horizontal
touchLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
touchLayout.Padding = UDim.new(0, 8)
touchLayout.SortOrder = Enum.SortOrder.LayoutOrder
touchLayout.Parent = touchBar
local rotateBtn = textButton(touchBar, "Rotate", UDim2.new(0, 90, 1, 0), Theme.Colors.SubText)
rotateBtn.LayoutOrder = 1
local confirmBtn = textButton(touchBar, "Place", UDim2.new(0, 210, 1, 0), COLORS.Valid)
confirmBtn.LayoutOrder = 2
confirmBtn.TextWrapped = true
confirmBtn.TextSize = 13
TutorialTargets.Tag(confirmBtn, "BuildConfirm")
local cancelBtn = textButton(touchBar, "Cancel", UDim2.new(0, 90, 1, 0), COLORS.Invalid)
cancelBtn.LayoutOrder = 3

-- Ghost preview
local ghost = Instance.new("Part")
ghost.Name = "BuildGhost"
ghost.Anchored = true
ghost.CanCollide = false
ghost.CanQuery = false
ghost.CanTouch = false
ghost.Material = Enum.Material.ForceField
ghost.Transparency = 0.3

local function hideGhost()
	ghost.Parent = nil
	cursorLabel.Visible = false
end

local function setTool(newTool, itemId, uid)
	tool, selectedId, movingUid = newTool, itemId, uid
	popup.Visible = false
	aimScreen = nil -- touch: the ghost starts in the middle of the screen
	if not newTool then hideGhost() end
	-- Touch: the cards make way for the floor while a tool is active (the bar has Cancel)
	panel.Visible = active and not (touchMode() and newTool ~= nil)
	touchBar.Visible = active and touchMode() and newTool ~= nil
	if touchMode() then
		hint.Text = if newTool then "Tap the floor to aim · tap again or use the button to confirm"
			else "Tap a placed item to move or sell it"
	else
		hint.Text = if newTool == "place" then "Click to place · R rotate · Q / right-click cancel"
			elseif newTool == "move" then "Click to move here · R rotate · Q / right-click cancel"
			elseif newTool == "tiles" then "Click a tile to buy or upgrade · Q / right-click cancel"
			elseif newTool == "sellTiles" then "Click an epoxy/polished tile to sell its upgrade · Q / right-click cancel"
			else "Click a placed item to move or sell it"
	end
end

local renderContent -- forward declaration

local function setActive(on)
	if on and not onOwnPlot() then
		Toast.Show("Go to your own plot to build")
		return
	end
	active = on
	-- In-world prompts (Shelf, Desk, Ops Computer) sit right on the items and would eat the
	-- click meant to select them; they come back when Build closes
	ProximityPromptService.Enabled = not on
	panel.Visible = on
	toggle.Text = if on then "Done" else "Build"
	TutorialTargets.Tag(toggle, "BuildButton", on)
	setTool(nil)
	if on then
		Panels.Opened("Build")
		renderContent()
	end
end

Panels.OnOtherOpened("Build", function()
	if active then setActive(false) end
end)

toggle.Activated:Connect(function()
	setActive(not active)
end)

-- Content cards ----------------------------------------------------------------
local function clearContent()
	for _, child in ipairs(content:GetChildren()) do
		if not child:IsA("UIListLayout") then child:Destroy() end
	end
end

local contentLayout = Instance.new("UIListLayout")
contentLayout.FillDirection = Enum.FillDirection.Horizontal
contentLayout.Padding = UDim.new(0, 8)
contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
contentLayout.Parent = content

local function card(order, title, lines, selected, onClick)
	local b = Instance.new("TextButton")
	b.LayoutOrder = order
	b.Size = UDim2.new(0, 130, 1, -8)
	b.BackgroundColor3 = if selected then COLORS.Selected else COLORS.Card
	b.Text = ""
	b.AutoButtonColor = true
	b.Parent = content
	corner(b, 10)
	local t = Instance.new("TextLabel")
	t.Position = UDim2.new(0, 8, 0, 6)
	t.Size = UDim2.new(1, -16, 0, 18)
	t.BackgroundTransparency = 1
	t.Font = Theme.Fonts.Bold
	t.TextSize = 14
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.TextColor3 = COLORS.Text
	t.TextTruncate = Enum.TextTruncate.AtEnd
	t.Text = title
	t.Parent = b
	local body = Instance.new("TextLabel")
	body.Position = UDim2.new(0, 8, 0, 26)
	body.Size = UDim2.new(1, -16, 1, -32)
	body.BackgroundTransparency = 1
	body.Font = Theme.Fonts.Medium
	body.TextSize = 12
	body.TextWrapped = true
	body.TextXAlignment = Enum.TextXAlignment.Left
	body.TextYAlignment = Enum.TextYAlignment.Top
	body.TextColor3 = COLORS.SubText
	body.Text = table.concat(lines, "\n")
	body.Parent = b
	b.Activated:Connect(onClick)
	return b
end

-- Why an item can't be bought right now, or nil
local function lockReason(data, itemId, def)
	if data.facilityTier < def.tierUnlock then return "Needs " .. Constants.TIER_NAMES[def.tierUnlock] end
	if not BuildRules.DecorUnlocked(data, itemId) then return ("Premium: unlock in Phone > Store (%d Credits)"):format(def.credits or 0) end
	if def.max and BuildRules.OwnedCount(data, itemId) >= def.max and not BuildRules.StoredEntry(data, itemId) then
		return ("Max %d owned"):format(def.max)
	end
	return nil
end

local function itemCards(data, ids, catalog)
	for i, itemId in ipairs(ids) do
		local def = catalog[itemId]
		local stored = 0
		for _, e in ipairs(data.storage) do
			if e.itemId == itemId then stored += 1 end
		end
		local lock = lockReason(data, itemId, def)
		local price = if stored > 0 then ("Free · %d in storage"):format(stored) else Format.Money(BuildRules.ItemCost(data, itemId))
		local lines = { lock or price }
		if def.description then table.insert(lines, def.description) end
		if def.appeal then table.insert(lines, ("+%d appeal (Facility Rating: Decor)"):format(def.appeal)) end
		table.insert(lines, ("Sells back for %d%%"):format(Constants.SELL_REFUND * 100))
		local picked = selectedId == itemId and tool == "place"
		local b = card(i, def.name, lines, picked, function()
			if lock then
				Toast.Show(def.name .. ": " .. lock)
				-- Premium decor: straight to the Store, where it's unlocked
				if data.facilityTier >= def.tierUnlock and not BuildRules.DecorUnlocked(data, itemId) then
					setActive(false)
					UIEvents.OpenStore:Fire()
				end
				return
			end
			rotation = 0
			setTool("place", itemId)
			renderContent()
		end)
		TutorialTargets.Tag(b, "Build_" .. itemId, picked)
	end
end

local function floorCards(data)
	local tier = data.facilityTier
	local lines = {}
	for level = 1, Constants.MAX_TILE_LEVEL do
		table.insert(lines, ("%s %s"):format(TILE_NAMES[level], Format.Money(BuildRules.TileCost(tier, level))))
	end
	table.insert(lines, "Rating: concrete 1 pt, epoxy 2, polished 3")
	local tiles = card(1, "Buy / upgrade tiles", lines, tool == "tiles", function()
		setTool(if tool == "tiles" then nil else "tiles")
		renderContent()
	end)
	TutorialTargets.Tag(tiles, "BuildTiles", tool == "tiles")
	local sellLines = { ("Refunds %d%% of an upgrade"):format(Constants.SELL_REFUND * 100) }
	for level = 2, Constants.MAX_TILE_LEVEL do
		table.insert(sellLines, ("%s: +%s"):format(TILE_NAMES[level], Format.Money(math.floor(BuildRules.TileCost(tier, level) * Constants.SELL_REFUND))))
	end
	table.insert(sellLines, "Concrete can't be sold")
	card(2, "Sell upgrades", sellLines, tool == "sellTiles", function()
		setTool(if tool == "sellTiles" then nil else "sellTiles")
		renderContent()
	end)
end

local function styleCards(data)
	local order = 0
	local function swatchRow(title, target)
		order += 1
		local frame = Instance.new("Frame")
		frame.LayoutOrder = order
		frame.Size = UDim2.new(0, 190, 1, -8)
		frame.BackgroundColor3 = COLORS.Card
		frame.Parent = content
		corner(frame, 10)
		local label = Instance.new("TextLabel")
		label.Position = UDim2.new(0, 8, 0, 6)
		label.Size = UDim2.new(1, -16, 0, 18)
		label.BackgroundTransparency = 1
		label.Font = Theme.Fonts.Bold
		label.TextSize = 14
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextColor3 = COLORS.Text
		label.Text = title
		label.Parent = frame
		local grid = Instance.new("Frame")
		grid.Position = UDim2.new(0, 8, 0, 30)
		grid.Size = UDim2.new(1, -16, 1, -36)
		grid.BackgroundTransparency = 1
		grid.Parent = frame
		local layout = Instance.new("UIGridLayout")
		layout.CellSize = UDim2.new(0, 36, 0, 30)
		layout.CellPadding = UDim2.new(0, 6, 0, 6)
		layout.Parent = grid
		for index, paint in ipairs(Constants.PAINT_COLORS) do
			local swatch = Instance.new("TextButton")
			swatch.Text = ""
			if data.paint[target] == index then
				-- Selected: thick outline (no ✓ glyph in the font)
				local ring = Instance.new("UIStroke")
				ring.Thickness = 3
				ring.Color = COLORS.Text
				ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
				ring.Parent = swatch
			end
			swatch.Font = Theme.Fonts.Bold
			swatch.TextSize = 16
			swatch.TextColor3 = COLORS.Text
			swatch.BackgroundColor3 = paint.color
			swatch.Parent = grid
			corner(swatch, 6)
			swatch.Activated:Connect(function()
				Remotes.SetPaint:FireServer(target, index)
			end)
		end
	end
	swatchRow("Wall paint", "walls")
	swatchRow("Floor paint", "floor")

	order += 1
	local nameFrame = Instance.new("Frame")
	nameFrame.LayoutOrder = order
	nameFrame.Size = UDim2.new(0, 200, 1, -8)
	nameFrame.BackgroundColor3 = COLORS.Card
	nameFrame.Parent = content
	corner(nameFrame, 10)
	local label = Instance.new("TextLabel")
	label.Position = UDim2.new(0, 8, 0, 6)
	label.Size = UDim2.new(1, -16, 0, 18)
	label.BackgroundTransparency = 1
	label.Font = Theme.Fonts.Bold
	label.TextSize = 14
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextColor3 = COLORS.Text
	label.Text = "Brand name"
	label.Parent = nameFrame
	local box = Instance.new("TextBox")
	box.Position = UDim2.new(0, 8, 0, 30)
	box.Size = UDim2.new(1, -16, 0, 30)
	box.BackgroundColor3 = Color3.new(1, 1, 1)
	box.Font = Theme.Fonts.Medium
	box.TextSize = 14
	box.TextColor3 = COLORS.Text
	box.PlaceholderText = "Up to " .. Constants.BRAND_NAME_MAX_LENGTH .. " characters"
	box.Text = data.brandName
	box.ClearTextOnFocus = false
	box.Parent = nameFrame
	corner(box, 6)
	local save = textButton(nameFrame, "Save name", UDim2.new(1, -16, 0, 30))
	save.Position = UDim2.new(0, 8, 0, 68)
	save.Activated:Connect(function()
		Remotes.SetBrandName:FireServer(box.Text)
	end)
end

local TABS = { "Stations", "Decor", "Floor", "Style" }
local tabButtons = {}
for i, name in ipairs(TABS) do
	local b = textButton(tabRow, name, UDim2.new(0, 84, 1, 0), COLORS.Card)
	b.LayoutOrder = i
	b.TextSize = 13
	b.TextColor3 = COLORS.Text
	b.Activated:Connect(function()
		tab = name
		setTool(nil)
		renderContent()
	end)
	tabButtons[name] = b
end

function renderContent()
	local data = ClientState.data
	if not data or not active then return end
	for name, b in pairs(tabButtons) do
		b.BackgroundColor3 = if name == tab then COLORS.Primary else COLORS.Card
		b.TextColor3 = if name == tab then Color3.new(1, 1, 1) else COLORS.Text
		TutorialTargets.Tag(b, "BuildTab_" .. name, name == tab)
	end
	clearContent()
	if tab == "Stations" then
		itemCards(data, STATION_IDS, StationCatalog)
	elseif tab == "Decor" then
		itemCards(data, DECOR_IDS, DecorCatalog)
	elseif tab == "Floor" then
		floorCards(data)
	else
		styleCards(data)
	end
end

ClientState.Changed.Event:Connect(function()
	-- Style tab has a text box; don't rebuild it under the player's cursor every tick
	if active and tab ~= "Style" then renderContent() end
end)

-- Popup actions --------------------------------------------------------------
local function placedEntry(uid)
	local data = ClientState.data
	if not data then return nil end
	for _, entry in ipairs(data.placed) do
		if entry.uid == uid then return entry end
	end
	return nil
end

moveBtn.Activated:Connect(function()
	local entry = placedEntry(popupUid)
	if not entry then return end
	rotation = entry.rotation
	setTool("move", entry.itemId, entry.uid)
end)

sellBtn.Activated:Connect(function()
	local entry = placedEntry(popupUid)
	popup.Visible = false
	if entry then Remotes.SellItem:FireServer(entry.uid) end
end)

local function openPopup(entry, screenPos)
	local def = BuildRules.Item(entry.itemId)
	popupUid = entry.uid
	popupTitle.Text = def and def.name or entry.itemId
	if entry.itemId == "Shelf" and entry.assignedSku and entry.assignedSku ~= "" then
		local sku = ProductCatalog[entry.assignedSku]
		popupTitle.Text ..= " · " .. (sku and sku.name or entry.assignedSku)
	end
	sellBtn.Visible = not (def and def.locked)
	-- Fabric swatches (selected one outlined)
	for _, child in ipairs(swatchRow:GetChildren()) do
		if child:IsA("GuiButton") then child:Destroy() end
	end
	swatchRow.Visible = def ~= nil and def.colorable == true
	if swatchRow.Visible then
		for index, fabric in ipairs(Constants.FABRIC_COLORS) do
			local swatch = Instance.new("TextButton")
			swatch.LayoutOrder = index
			swatch.Text = ""
			swatch.BackgroundColor3 = fabric.color
			swatch.ZIndex = 7
			swatch.Parent = swatchRow
			corner(swatch, 6)
			if (entry.color or 1) == index then
				local ring = Instance.new("UIStroke")
				ring.Thickness = 2
				ring.Color = COLORS.Text
				ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
				ring.Parent = swatch
			end
			swatch.Activated:Connect(function()
				Remotes.SetItemColor:FireServer(entry.uid, index)
				popup.Visible = false
			end)
		end
	end
	sellBtn.Text = ("Sell for %s"):format(Format.Money(math.floor((entry.paid or 0) * Constants.SELL_REFUND)))
	local k = Theme.ScreenScale() -- the Build screen is scaled; screen positions are not
	popup.Position = UDim2.new(0, screenPos.X / k + 12, 0, screenPos.Y / k - 20)
	popup.Visible = true
end

-- Placed item under a screen point (only on your own plot). The ray only looks at the placed
-- items (walls, beams and the roof can't get in the way); if it slips through a gap (wire
-- shelves, chair legs) the item covering the grid cell under the pointer is used.
local function itemAt(screenPos)
	local plot = myPlot()
	if not plot or not screenPos then return nil end
	local items = plot:FindFirstChild("Items", true)
	local ray = workspace.CurrentCamera:ScreenPointToRay(screenPos.X, screenPos.Y)
	if items then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { items }
		local hit = workspace:Raycast(ray.Origin, ray.Direction * 500, params)
		local node = hit and hit.Instance
		while node and node ~= items do
			local uid = node:GetAttribute("ItemUid")
			if uid then return placedEntry(uid) end
			node = node.Parent
		end
	end
	local data, buildArea = ClientState.data, myBuildArea()
	if not data or not buildArea then return nil end
	local planePoint = (buildArea.CFrame * CFrame.new(0, buildArea.Size.Y / 2, 0)).Position
	local normal = buildArea.CFrame.UpVector
	local denom = ray.Direction:Dot(normal)
	if math.abs(denom) < 1e-4 then return nil end
	local t = (planePoint - ray.Origin):Dot(normal) / denom
	if t < 0 then return nil end
	local cx, cz = Grid.CellAt(buildArea, data.facilityTier, ray.Origin + ray.Direction * t)
	for _, entry in ipairs(data.placed) do
		local def = BuildRules.Item(entry.itemId)
		local x, z = Grid.Parse(entry.cell)
		if def and x then
			for _, c in ipairs(Grid.Cells(def.footprint, x, z, entry.rotation)) do
				if c[1] == cx and c[2] == cz then return entry end
			end
		end
	end
	return nil
end

-- Preview -----------------------------------------------------------------------
-- What the current tool would do at the pointer: { key, valid, text, size, cframe } or nil
local function evaluate(data, buildArea)
	local tier = data.facilityTier
	local cx, cz = cellUnderPointer(buildArea, tier)
	if not cx then return nil end

	if tool == "tiles" or tool == "sellTiles" then
		if not Grid.InBounds(tier, cx, cz) then return nil end
		local key = Grid.Key(cx, cz)
		local level = data.tiles[key] or 0
		local text, valid
		if tool == "sellTiles" then
			if level <= 1 then
				text, valid = if level == 1 then "Concrete can't be sold" else "Not bought", false
			else
				local refund = math.floor(BuildRules.TileCost(tier, level) * Constants.SELL_REFUND)
				text, valid = ("Sell %s to %s  +%s"):format(TILE_NAMES[level], TILE_NAMES[level - 1], Format.Money(refund)), true
			end
		elseif level >= Constants.MAX_TILE_LEVEL then
			text, valid = "Polished (max)", false
		else
			local cost = BuildRules.TileCost(tier, level + 1)
			local payErr
			valid, payErr = Economy.CanInvest(data, cost)
			text = ("%s %s %s"):format(if level == 0 then "Buy" else "Upgrade to", TILE_NAMES[level + 1], Format.Money(cost))
			if payErr == "restock_reserve" then
				text ..= (" · keeping %s for restocks"):format(Format.Money(Economy.RestockReserve(data)))
			elseif payErr then
				text ..= " · not enough cash"
			end
		end
		return {
			key = key, valid = valid, text = text,
			size = Vector3.new(Grid.CELL - 0.1, 0.5, Grid.CELL - 0.1),
			cframe = Grid.FootprintCFrame(buildArea, tier, { 1, 1 }, cx, cz, 0) * CFrame.new(0, 0.3, 0),
		}
	end

	-- place / move
	local def = BuildRules.Item(selectedId)
	if not def then return nil end
	local w, d = Grid.Dims(def.footprint, rotation)
	local ax, az = cx - math.floor((w - 1) / 2), cz - math.floor((d - 1) / 2)
	local key = Grid.Key(ax, az)
	local ok, err = BuildRules.CanPlace(data, selectedId, key, rotation, movingUid)
	local text
	if tool == "place" then
		local stored = BuildRules.StoredEntry(data, selectedId)
		local cost = if stored then 0 else BuildRules.ItemCost(data, selectedId)
		if ok and cost > 0 then ok, err = Economy.CanInvest(data, cost) end
		text = def.name .. " · " .. (if stored then "Free (storage)" else Format.Money(cost))
	else
		text = "Move " .. def.name
	end
	if not ok then
		text ..= " · " .. (({
			out_of_bounds = "doesn't fit",
			tile_not_bought = "buy the floor first",
			cell_occupied = "space taken",
			insufficient_funds = "not enough cash",
			restock_reserve = ("keeping %s for restocks"):format(Format.Money(Economy.RestockReserve(data))),
		})[err] or "can't place")
	end
	local height = math.max(def.height, 0.5)
	return {
		key = key, valid = ok, text = text,
		size = Vector3.new(def.footprint[1] * Grid.CELL - 0.3, height, def.footprint[2] * Grid.CELL - 0.3),
		cframe = Grid.FootprintCFrame(buildArea, tier, def.footprint, ax, az, rotation) * CFrame.new(0, height / 2, 0),
	}
end

local hoverCell = nil -- latest evaluate() result

-- Touch action bar: "Place · $400" / "Buy Concrete $10" etc. for the aimed cell
local function refreshTouchBar()
	touchBar.Visible = active and touchMode() and tool ~= nil
	if not touchBar.Visible then return end
	rotateBtn.Visible = tool == "place" or tool == "move"
	local label = if tool == "move" then "Move here" elseif tool == "sellTiles" then "Sell upgrade" elseif tool == "tiles" then "Buy / upgrade" else "Place"
	if hoverCell then
		label = if hoverCell.valid then hoverCell.text else "Can't: " .. hoverCell.text
	end
	confirmBtn.Text = label
	confirmBtn.BackgroundColor3 = if hoverCell and hoverCell.valid then COLORS.Valid else Theme.Colors.Disabled
end

RunService.RenderStepped:Connect(function()
	hoverCell = nil
	if not active then return end
	if not onOwnPlot() then
		setActive(false)
		Toast.Show("Build mode closed — you left your plot")
		return
	end
	local data = ClientState.data
	local buildArea = myBuildArea()
	if data and buildArea and tool then hoverCell = evaluate(data, buildArea) end
	refreshTouchBar()
	if not hoverCell then
		hideGhost()
		return
	end
	ghost.Size = hoverCell.size
	ghost.CFrame = hoverCell.cframe
	ghost.Color = if hoverCell.valid then COLORS.Valid else COLORS.Invalid
	ghost.Parent = workspace
	-- Cost label next to the pointer (the Build screen is scaled; screen points are not)
	local at = pointerPosition()
	local k = Theme.ScreenScale()
	cursorLabel.Position = UDim2.new(0, at.X / k + 16, 0, at.Y / k - 36)
	cursorLabel.Text = hoverCell.text
	cursorLabel.Visible = true
end)

-- Input ------------------------------------------------------------------------
local function cancelOrExit()
	if tool or popup.Visible then
		setTool(nil)
		renderContent()
	else
		setActive(false)
	end
end

-- Click (desktop) or Place button / second tap on the aimed cell (touch)
local function confirm()
	local data = ClientState.data
	if not data then return end
	if tool == "sellTiles" then
		if hoverCell and hoverCell.valid then
			Remotes.SellTileUpgrade:FireServer(hoverCell.key)
		end
	elseif tool == "tiles" then
		if hoverCell then
			local level = (data.tiles[hoverCell.key] or 0)
			if level == 0 then
				Remotes.BuyTile:FireServer(hoverCell.key)
			elseif level < Constants.MAX_TILE_LEVEL then
				Remotes.UpgradeTile:FireServer(hoverCell.key)
			end
		end
	elseif tool == "place" then
		if hoverCell and hoverCell.valid then
			Remotes.PlaceItem:FireServer(selectedId, hoverCell.key, rotation)
		end
	elseif tool == "move" then
		if hoverCell and hoverCell.valid then
			Remotes.MoveItem:FireServer(movingUid, hoverCell.key, rotation)
			setTool(nil)
			renderContent()
		end
	end
end

-- With no tool: click / tap a placed item for Move / Sell
local function selectAt(screenPos)
	local entry = itemAt(screenPos)
	if entry then
		openPopup(entry, screenPos)
	else
		popup.Visible = false
	end
end

UserInputService.InputBegan:Connect(function(input, processed)
	if not active then return end
	if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.Q then
		if not UserInputService:GetFocusedTextBox() then cancelOrExit() end
		return
	end
	if processed then return end

	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		if tool then
			setTool(nil)
			renderContent()
		end
	elseif input.KeyCode == Enum.KeyCode.R and (tool == "place" or tool == "move") then
		rotation = (rotation + 1) % 4
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 and not touchMode() then
		if tool then confirm() else selectAt(pointerPosition()) end
	end
end)

-- Touch: a tap aims the tool at that spot (tapping the aimed cell again confirms);
-- with no tool it selects a placed item. Drags turn the camera as usual.
UserInputService.TouchTap:Connect(function(positions, processed)
	if not active or processed or not touchMode() or #positions == 0 then return end
	local at = Vector2.new(positions[1].X, positions[1].Y)
	if not tool then
		selectAt(at)
		return
	end
	local data = ClientState.data
	local buildArea = myBuildArea()
	if not data or not buildArea then return end
	local before = hoverCell
	aimScreen = at
	local after = evaluate(data, buildArea)
	hoverCell = after
	if before and after and before.key == after.key then confirm() end
end)

rotateBtn.Activated:Connect(function()
	rotation = (rotation + 1) % 4
end)
confirmBtn.Activated:Connect(confirm)
cancelBtn.Activated:Connect(function()
	setTool(nil)
	renderContent()
end)

-- Couch / Rug prompt (outside Build too): next fabric colour
Prompts.On("ColorAction", function(prompt)
	local entry = placedEntry(prompt:GetAttribute("ItemUid"))
	if entry then
		Remotes.SetItemColor:FireServer(entry.uid, (entry.color or 1) % #Constants.FABRIC_COLORS + 1)
	end
end)

-- Feedback for sells
Remotes.ActionResult.OnClientEvent:Connect(function(action, ok, value)
	if (action == "SellItem" or action == "SellTileUpgrade") and ok then
		Toast.Show(("Sold for %s"):format(Format.Money(value or 0)))
	elseif action == "SetItemColor" and ok then
		Toast.Show("Colour changed")
	elseif action == "SetBrandName" and ok then
		Toast.Show(("Brand renamed to %s"):format(tostring(value)))
	end
end)

setTool(nil)
