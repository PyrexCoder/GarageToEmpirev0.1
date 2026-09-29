-- Guided first five minutes (shared/Tutorial.lua; the server advances data.tutorialStep).
--   * Tip card (top right): step n/6, what to do, a one-line hustle tip, Skip (and Next on replays).
--     It moves left of an open Phone; it hides while a window (Shelf, Store…) is open, and on
--     phone-sized screens while the Phone is open (no room) — the ring still shows what to press.
--   * Screen pointer: a pulsing ring + bouncing arrow on the button to press next. Panels tag
--     their buttons with TutorialTargets; each step lists targets in priority order and the
--     first one that's on screen (and not marked skip, e.g. an already-selected tab) wins.
--   * World pointer: Highlight + floating arrow on your Shelf / the Dock / your new Shelf.
local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Tutorial = require(ReplicatedStorage.Shared.Tutorial)
local ClientState = require(script.Parent.ClientState)
local Theme = require(script.Parent.Theme)
local Toast = require(script.Parent.Toast)
local TutorialTargets = require(script.Parent.TutorialTargets)
local ShippingSignals = require(script.Parent.ShippingSignals)
local UIEvents = require(script.Parent.UIEvents)
local Modal = require(script.Parent.Modal)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local C = Theme.Colors
local GOLD = Color3.fromRGB(250, 204, 21)
local DARK = Color3.fromRGB(15, 23, 42)
local CARD_WIDTH, COMPACT_CARD_WIDTH = 320, 280
local VAN_HOLD_SECONDS = 6 -- step 3 stays up until the cash lands (or this long)

-- Input words ------------------------------------------------------------------------
local function words()
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		return "tap the prompt", "tap"
	elseif UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then
		return "press X", "select"
	end
	return "press E", "click"
end

local function fill(text)
	local press, click = words()
	return (text:gsub("{press}", press):gsub("{click}", click))
end

-- Tip card ---------------------------------------------------------------------------
-- Above modal windows (18) so it stays readable in the Shelf screen; below the Studio DEV panel (20)
local cardGui = Theme.Screen("Tutorial", playerGui, 19)
local card = Theme.Card(cardGui, UDim.new(0, CARD_WIDTH))
card.Name = "TipCard"
card.AnchorPoint = Vector2.new(1, 0)
card.Position = UDim2.new(1, -Theme.Margin, 0, 56)
card.Visible = false
card.Active = true -- clicks on the card must not reach a modal's close-on-click overlay underneath
local cardStroke = card:FindFirstChildOfClass("UIStroke") :: UIStroke
cardStroke.Color = GOLD
cardStroke.Thickness = 2
Theme.Stack(card, 6)

local stepLabel = Theme.Label(card, "", "Label", { LayoutOrder = 1, TextColor3 = Color3.fromRGB(161, 98, 7) })
local titleLabel = Theme.Label(card, "", "Title", { LayoutOrder = 2, TextSize = 17 })
local textLabel = Theme.Label(card, "", "Body", {
	LayoutOrder = 3, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0),
	TextYAlignment = Enum.TextYAlignment.Top,
})
local tipLabel = Theme.Label(card, "", "Caption", {
	LayoutOrder = 4, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0),
	TextColor3 = C.Primary, Font = Theme.Fonts.Bold,
})

-- Progress: one segment per step
local progress = Theme.Group(card, 6)
progress.LayoutOrder = 5
local segments = {}
for i = 1, #Tutorial.Steps do
	local seg = Instance.new("Frame")
	seg.BorderSizePixel = 0
	seg.Size = UDim2.new(1 / #Tutorial.Steps, -4, 1, 0)
	seg.Position = UDim2.new((i - 1) / #Tutorial.Steps, 2, 0, 0)
	seg.Parent = progress
	Theme.Corner(seg, 999)
	segments[i] = seg
end

local buttons = Theme.Group(card, 30)
buttons.LayoutOrder = 6
local skipBtn = Theme.Button(buttons, "Skip tutorial", "Ghost", UDim2.new(0, 130, 1, 0))
skipBtn.TextSize = 13
skipBtn.TextXAlignment = Enum.TextXAlignment.Left
local nextBtn = Theme.Button(buttons, "Next step", "Secondary", UDim2.new(0, 110, 1, 0))
nextBtn.AnchorPoint = Vector2.new(1, 0)
nextBtn.Position = UDim2.new(1, 0, 0, 0)
nextBtn.TextSize = 13

local skipArmedUntil = 0
local skipRequested = false
UIEvents.SkipTutorial.Event:Connect(function()
	skipRequested = true
	Remotes.TutorialCommand:FireServer("skip")
end)
skipBtn.Activated:Connect(function()
	if os.clock() < skipArmedUntil then
		skipArmedUntil = 0
		UIEvents.SkipTutorial:Fire()
		return
	end
	skipArmedUntil = os.clock() + 4
	skipBtn.Text = "Sure? Tap again"
	task.delay(4, function()
		if os.clock() >= skipArmedUntil then skipBtn.Text = "Skip tutorial" end
	end)
end)
nextBtn.Activated:Connect(function()
	Remotes.TutorialCommand:FireServer("next")
end)

-- Arrows (no arrow glyph in the font): a stem plus two bars meeting at the tip.
-- dir 1 points down, -1 points up.
local function makeArrow(parent, dir, color)
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(0, 34, 0, 40)
	frame.Parent = parent
	local function bar(size, center, rotation)
		local b = Instance.new("Frame")
		b.AnchorPoint = Vector2.new(0.5, 0.5)
		b.BorderSizePixel = 0
		b.BackgroundColor3 = color
		b.Size = size
		b.Position = UDim2.new(0, center.X, 0, center.Y)
		b.Rotation = rotation
		b.Parent = frame
		Theme.Corner(b, 3)
		local stroke = Instance.new("UIStroke")
		stroke.Color = DARK
		stroke.Thickness = 1.5
		stroke.Parent = b
	end
	local tipY = if dir == 1 then 38 else 2
	local back = 7.5 * dir -- bar centre offset from the tip along the arrow
	bar(UDim2.new(0, 7, 0, 26), Vector2.new(17, tipY - 16 * dir), 0)
	bar(UDim2.new(0, 7, 0, 21), Vector2.new(17 - 7.5, tipY - back), -45 * dir)
	bar(UDim2.new(0, 7, 0, 21), Vector2.new(17 + 7.5, tipY - back), 45 * dir)
	return frame
end

-- Screen pointer (unscaled ScreenGui so it lines up with AbsolutePosition) ---------------
local pointerGui = Instance.new("ScreenGui")
pointerGui.Name = "TutorialPointer"
pointerGui.ResetOnSpawn = false
pointerGui.DisplayOrder = 30
pointerGui.Parent = playerGui

local ring = Instance.new("Frame")
ring.BackgroundTransparency = 1
ring.Visible = false
ring.Parent = pointerGui
Theme.Corner(ring, 10)
local ringStroke = Instance.new("UIStroke")
ringStroke.Color = GOLD
ringStroke.Thickness = 3
ringStroke.Parent = ring
local arrowDown = makeArrow(pointerGui, 1, GOLD)
local arrowUp = makeArrow(pointerGui, -1, GOLD)
arrowDown.Visible, arrowUp.Visible = false, false

-- World pointer ------------------------------------------------------------------------
local worldBoard = Instance.new("BillboardGui")
worldBoard.Name = "TutorialWorldArrow"
worldBoard.AlwaysOnTop = true
worldBoard.Size = UDim2.new(0, 34, 0, 70)
worldBoard.SizeOffset = Vector2.new(0, 0.75) -- sits above the name label (24 px) rather than on it
worldBoard.LightInfluence = 0
worldBoard.Enabled = false
worldBoard.Parent = playerGui
local worldArrow = makeArrow(worldBoard, 1, GOLD)
local highlight = nil -- Highlight parented into the target (the server rebuilds items; we re-find them)

-- Targets -------------------------------------------------------------------------------
local function myPlot()
	local plots = workspace:FindFirstChild("Plots")
	if not plots then return nil end
	for _, plot in ipairs(plots:GetChildren()) do
		if plot:GetAttribute("OwnerUserId") == player.UserId then return plot end
	end
	return nil
end

local function itemModel(uid)
	local plot = myPlot()
	local items = plot and plot:FindFirstChild("Items", true)
	if not items then return nil end
	for _, m in ipairs(items:GetChildren()) do
		if m:GetAttribute("ItemUid") == uid then return m end
	end
	return nil
end

local function firstShelf(data, wantEmpty)
	for _, entry in ipairs(data.placed) do
		if entry.itemId == "Shelf" then
			local empty = (entry.assignedSku or "") == "" or not data.inventory[entry.assignedSku]
			if empty == wantEmpty then return entry end
		end
	end
	return nil
end

-- gui = tag names in priority order, world = thing to point at in the world,
-- alt = step 6 still needs a Shelf (shows textAlt)
type Targets = { gui: { string }, world: Instance?, alt: boolean? }

local function stepTargets(step, data): Targets
	if step == 1 then
		local shelf = firstShelf(data, false)
		return { gui = { "ShelfRestock" }, world = shelf and itemModel(shelf.uid) }
	elseif step == 2 then
		return { gui = { "OrderAccept", "PhoneApp_Storefront", "PhoneButton" } }
	elseif step == 3 then
		local plot = myPlot()
		return { gui = {}, world = plot and plot:FindFirstChild("Dock", true) }
	elseif step == 4 then
		return { gui = { "BuildConfirm", "BuildTiles", "BuildTab_Floor", "BuildButton" } }
	elseif step == 5 then
		return { gui = { "DMAccept", "PhoneApp_DMs", "PhoneButton" } }
	elseif step == 6 then
		local empty = firstShelf(data, true)
		if empty then
			return { gui = { "LaunchGo", "LaunchChoose" }, world = itemModel(empty.uid) }
		end
		return { gui = { "BuildConfirm", "Build_Shelf", "BuildTab_Stations", "BuildButton" }, alt = true }
	end
	return { gui = {} }
end

-- On screen: every ancestor visible, the ScreenGui enabled, inside any scrolling list and the viewport
local function onScreen(object)
	if object.AbsoluteSize.X < 2 then return false end
	local center = object.AbsolutePosition + object.AbsoluteSize / 2
	local node = object
	while node and not node:IsA("LayerCollector") do
		if node:IsA("GuiObject") then
			if not node.Visible then return false end
			if node ~= object and node:IsA("ScrollingFrame") then
				local p, s = node.AbsolutePosition, node.AbsoluteSize
				if center.X < p.X or center.Y < p.Y or center.X > p.X + s.X or center.Y > p.Y + s.Y then return false end
			end
		end
		node = node.Parent
	end
	if not node or not node:IsA("ScreenGui") or not node.Enabled then return false end
	local camera = workspace.CurrentCamera
	local view = if camera then camera.ViewportSize - GuiService:GetGuiInset() else Vector2.new(1e4, 1e4)
	return center.X >= 0 and center.Y >= 0 and center.X <= view.X and center.Y <= view.Y
end

local function findGuiTarget(names)
	local tagged = CollectionService:GetTagged(TutorialTargets.TAG)
	for _, name in ipairs(names) do
		for _, object in ipairs(tagged) do
			if object:GetAttribute("Tutorial") == name and not object:GetAttribute("TutorialSkip")
				and object:IsDescendantOf(playerGui) and onScreen(object) then
				return object
			end
		end
	end
	return nil
end

-- State + rendering -------------------------------------------------------------------------
local shownStep = nil -- step the card shows (can lag the server for the step 3 hold)
local holdUntil = 0
local lastServerStep = nil
local targets: Targets = { gui = {} }
local lastResolve = 0

local function setWorldTarget(target)
	local adornee = target
	if target and target:IsA("Model") then adornee = target.PrimaryPart or target:FindFirstChildWhichIsA("BasePart", true) end
	worldBoard.Adornee = adornee
	worldBoard.Enabled = adornee ~= nil
	if adornee then
		-- Level with the Shelf's name label (ShelfStockController: top + 1.2), shifted up by
		-- most of the arrow's own height so it points down at the label instead of covering it
		local height = if target:IsA("Model") then target:GetExtentsSize().Y else adornee.Size.Y
		worldBoard.StudsOffsetWorldSpace = Vector3.new(0, height / 2 + 1.2, 0)
	end
	if highlight and highlight.Parent ~= target then
		highlight:Destroy()
		highlight = nil
	end
	if target and not highlight then
		highlight = Instance.new("Highlight")
		highlight.Name = "TutorialHighlight"
		highlight.FillColor = GOLD
		highlight.FillTransparency = 0.75
		highlight.OutlineColor = GOLD
		highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		highlight.Parent = target
	end
end

local cardHidden = false -- a window is open, or a compact screen with the Phone open

local function renderCard(data)
	local active = shownStep ~= nil
	card.Visible = active and not cardHidden
	if not active then return end
	local def = Tutorial.Steps[shownStep]
	local holding = shownStep < (data.tutorialStep or 0)
	stepLabel.Text = ("GETTING STARTED  ·  %d/%d"):format(shownStep, #Tutorial.Steps)
	titleLabel.Text = def.title
	textLabel.Text = if holding and def.doneText then def.doneText
		elseif targets.alt and def.textAlt then fill(def.textAlt)
		else fill(def.text)
	tipLabel.Text = "\"" .. def.tip .. "\""
	for i, seg in ipairs(segments) do
		seg.BackgroundColor3 = if i < shownStep or (i == shownStep and holding) then C.Success
			elseif i == shownStep then GOLD
			else C.Track
	end
	nextBtn.Visible = data.tutorialReplay == true and not holding
end

local function update(data)
	local step = data.tutorialStep or Tutorial.DONE
	local active = Tutorial.Active(data)
	if lastServerStep and step ~= lastServerStep then
		if lastServerStep == 3 and step == 4 and not data.tutorialReplay then
			-- Keep "Ship it" up while the van leaves and the cash counts up
			holdUntil = os.clock() + VAN_HOLD_SECONDS
		end
		if not active and lastServerStep < Tutorial.DONE then
			-- After the step's own toast (e.g. "Launched!") has had its moment
			task.delay(if skipRequested then 0 else 2.6, Toast.Show, if skipRequested then Tutorial.SKIP_TEXT else Tutorial.DONE_TEXT)
		end
		skipRequested = false
	end
	lastServerStep = step
	if os.clock() < holdUntil and active then
		shownStep = math.min(step, 3)
	else
		shownStep = if active then step else nil
	end
	if shownStep then
		targets = stepTargets(shownStep, data)
		lastResolve = os.clock()
	else
		targets = { gui = {} }
	end
	setWorldTarget(shownStep and targets.world)
	renderCard(data)
end

ClientState.Changed.Event:Connect(update)
if ClientState.data then update(ClientState.data) end

ShippingSignals.CashArrived.Event:Connect(function()
	if holdUntil > os.clock() then
		holdUntil = os.clock() + 1.5 -- let the count-up play, then move on
	end
end)

RunService.RenderStepped:Connect(function()
	local data = ClientState.data
	if not data then return end
	-- Hold finished, or the server rebuilt items (new Shelf model): refresh
	if (holdUntil > 0 and os.clock() >= holdUntil) or (shownStep and os.clock() - lastResolve > 0.5) then
		if holdUntil > 0 and os.clock() >= holdUntil then holdUntil = 0 end
		update(data)
	end

	local target = shownStep and findGuiTarget(targets.gui)
	local t = os.clock()
	if not target then
		ring.Visible, arrowDown.Visible, arrowUp.Visible = false, false, false
	else
		local pos, size = target.AbsolutePosition, target.AbsoluteSize
		ring.Position = UDim2.fromOffset(pos.X - 4, pos.Y - 4)
		ring.Size = UDim2.fromOffset(size.X + 8, size.Y + 8)
		ringStroke.Transparency = 0.15 + 0.35 * (0.5 + 0.5 * math.sin(t * 6))
		ring.Visible = true
		local bob = 5 * math.sin(t * 5)
		local below = pos.Y < 70 -- no room above: point up from underneath
		arrowDown.Visible, arrowUp.Visible = not below, below
		local x = pos.X + size.X / 2 - 17
		if below then
			arrowUp.Position = UDim2.fromOffset(x, pos.Y + size.Y + 8 + bob)
		else
			arrowDown.Position = UDim2.fromOffset(x, pos.Y - 48 - bob)
		end
	end
	-- Beside an open Phone (or out of the way on small screens)
	local phoneGui = playerGui:FindFirstChild("Phone")
	local phonePanel = phoneGui and phoneGui:FindFirstChild("PhonePanel")
	local phoneOpen = phoneGui ~= nil and phoneGui:GetAttribute("Open") == true and phonePanel ~= nil
	local compact = Theme.Compact()
	card.Size = UDim2.new(0, if compact then COMPACT_CARD_WIDTH else CARD_WIDTH, 0, 0)
	local hide = Modal.AnyOpen() or (compact and phoneOpen)
	if hide ~= cardHidden then
		cardHidden = hide
		renderCard(data)
	end
	if phoneOpen and not compact then
		local left = phonePanel.AbsolutePosition.X / Theme.ScreenScale() -- scaled screen: convert to UI units
		card.Position = UDim2.new(0, left - 12, 0, 56)
	else
		card.Position = UDim2.new(1, -Theme.Margin, 0, 56)
	end

	if worldBoard.Enabled then
		worldArrow.Position = UDim2.fromOffset(0, 10 + 8 * math.sin(t * 4))
	end
end)
