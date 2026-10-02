-- Client-only shipping visuals at your facility's Dock:
--   * Parcel pile on the Dock part: one box per packed unit (data.parcels, max MAX_BOXES
--     drawn) with a "N parcels" label; creator shipments are pink with a ribbon, retail
--     shipments violet (data.parcelTags)
--   * The delivery van drives in VAN_LEAD_SECONDS before each visit when there are parcels
--     or a restock is ready, and parks at VanDock
--     (ReplicatedStorage/Vehicles/DeliveryVan if present, otherwise a placeholder van)
--   * VanVisit (scheduled or Ship Now): restock crates fly from the van to their Shelves,
--     parcels fly into the van, the van drives off, then ShippingSignals.CashArrived fires
--     so the dashboard counts cash up
-- Timing comes from the server (nextPayoutAt + VanVisit).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Constants = require(ReplicatedStorage.Shared.Constants)
local ClientState = require(script.Parent.ClientState)
local Economy = require(ReplicatedStorage.Shared.Economy)
local ShippingSignals = require(script.Parent.ShippingSignals)

local DRIVE_SECONDS = Constants.VAN_LEAD_SECONDS
local QUICK_DRIVE_SECONDS = 0.8 -- Ship Now: van rushes in
local LOAD_SECONDS = 1
local MAX_BOXES = 60
local MAX_CRATES = 24 -- restock crates drawn per visit
local BOX_SIZE = 1.6
local BOX_GAP = 0.25
local player = Players.LocalPlayer

-- Plot helpers ---------------------------------------------------------------------
local function myPlot()
	local plots = workspace:FindFirstChild("Plots")
	if not plots then return nil end
	for _, plot in ipairs(plots:GetChildren()) do
		if plot:GetAttribute("OwnerUserId") == player.UserId then return plot end
	end
	return nil
end

local function findPoints()
	local plot = myPlot()
	if not plot then return nil end
	local spawnAt = plot:FindFirstChild("VanSpawn", true)
	local dockAt = plot:FindFirstChild("VanDock", true)
	local dockPart = plot:FindFirstChild("Dock", true)
	if not (spawnAt and spawnAt:IsA("Attachment") and dockAt and dockAt:IsA("Attachment")) then
		spawnAt, dockAt = nil, nil
	end
	return spawnAt, dockAt, (dockPart and dockPart:IsA("BasePart")) and dockPart or nil
end

-- Parcel pile ------------------------------------------------------------------------
local pileFolder = Instance.new("Folder")
pileFolder.Name = "ParcelPile"
pileFolder.Parent = workspace
local boxes = {}
local loading = false -- pile is frozen while the van is being loaded

-- Label above the pile with the real count (the pile stops growing at MAX_BOXES)
local pileLabel, pileText
local function setPileLabel(dock, count, tags)
	if not pileLabel then
		pileLabel = Instance.new("BillboardGui")
		pileLabel.Size = UDim2.new(0, 110, 0, 22)
		pileLabel.StudsOffset = Vector3.new(0, 4, 0)
		pileLabel.MaxDistance = 60
		pileText = Instance.new("TextLabel")
		pileText.Size = UDim2.fromScale(1, 1)
		pileText.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		pileText.BackgroundTransparency = 0.15
		pileText.Font = Enum.Font.GothamBold
		pileText.TextSize = 13
		pileText.TextColor3 = Color3.fromRGB(15, 23, 42)
		pileText.Parent = pileLabel
		Instance.new("UICorner", pileText).CornerRadius = UDim.new(0, 6)
		pileLabel.Parent = pileFolder
	end
	pileLabel.Adornee = dock
	pileLabel.Enabled = count > 0
	local text = ("%d parcel%s"):format(count, if count == 1 then "" else "s")
	if (tags.creator or 0) > 0 then text ..= (" · %d for creators"):format(tags.creator) end
	if (tags.retail or 0) > 0 then text ..= (" · %d for stores"):format(tags.retail) end
	pileText.Text = text
	pileLabel.Size = UDim2.new(0, if (tags.creator or 0) + (tags.retail or 0) > 0 then 260 else 110, 0, 22)
end

-- Neat grid on top of the Dock part, filling layers bottom-up
local function slotCFrame(dock, index)
	local step = BOX_SIZE + BOX_GAP
	local cols = math.max(1, math.floor(dock.Size.X / step))
	local rows = math.max(1, math.floor(dock.Size.Z / step))
	local perLayer = cols * rows
	local layer = (index - 1) // perLayer
	local within = (index - 1) % perLayer
	local col, row = within % cols, within // cols
	local x = (col - (cols - 1) / 2) * step
	local z = (row - (rows - 1) / 2) * step
	local y = dock.Size.Y / 2 + BOX_SIZE / 2 + layer * BOX_SIZE
	return dock.CFrame * CFrame.new(x, y, z)
end

local function newBox(cf)
	local box = Instance.new("Part")
	box.Name = "Parcel"
	box.Size = Vector3.new(BOX_SIZE, BOX_SIZE, BOX_SIZE)
	box.Anchored = true
	box.CanCollide = false
	box.CanQuery = false
	box.Color = Color3.fromRGB(196, 150, 98)
	box.Material = Enum.Material.Cardboard
	box.CFrame = cf
	-- Tape stripe
	local tape = Instance.new("Part")
	tape.Size = Vector3.new(BOX_SIZE + 0.02, 0.05, 0.35)
	tape.Anchored, tape.CanCollide, tape.CanQuery = true, false, false
	tape.Color = Color3.fromRGB(230, 214, 170)
	tape.CFrame = cf * CFrame.new(0, BOX_SIZE / 2, 0)
	tape.Parent = box
	box.Parent = pileFolder
	return box
end

local function setBoxCFrame(box, cf)
	box.CFrame = cf
	local tape = box:FindFirstChildOfClass("Part")
	if tape then tape.CFrame = cf * CFrame.new(0, BOX_SIZE / 2, 0) end
end

-- Box looks: plain cardboard for orders, pink with a white ribbon for creator shipments,
-- violet for retail (store) shipments
local BOX_LOOKS = {
	order = { Color3.fromRGB(196, 150, 98), Color3.fromRGB(230, 214, 170), Enum.Material.Cardboard },
	creator = { Color3.fromRGB(236, 72, 153), Color3.fromRGB(255, 255, 255), Enum.Material.SmoothPlastic },
	retail = { Color3.fromRGB(124, 58, 237), Color3.fromRGB(221, 214, 254), Enum.Material.SmoothPlastic },
}
local function paintBoxes(tags)
	local creator, retail = tags.creator or 0, tags.retail or 0
	for i, box in ipairs(boxes) do
		local kind = if i <= creator then "creator" elseif i <= creator + retail then "retail" else "order"
		local look = BOX_LOOKS[kind]
		box.Color, box.Material = look[1], look[3]
		local tape = box:FindFirstChildOfClass("Part")
		if tape then
			tape.Color = look[2]
			tape.Size = Vector3.new(BOX_SIZE + 0.02, 0.05, if kind == "creator" then 0.6 else 0.35)
		end
	end
end

-- Grow/shrink the pile toward the parcel count (one box per unit).
-- If the Dock moved (new facility after a tier move), the pile is rebuilt on the new one.
local pileDock, pileDockCFrame = nil, nil
local function syncPile(parcels, tags, landed)
	tags = tags or {}
	if loading then return end
	local _, _, dock = findPoints()
	if not dock then return end
	if dock ~= pileDock or dock.CFrame ~= pileDockCFrame then
		for _, box in ipairs(boxes) do box:Destroy() end
		table.clear(boxes)
		pileDock, pileDockCFrame = dock, dock.CFrame
	end
	-- Boxes still riding a Conveyor or in a Packer's hands join the pile when they get here
	local onPile = math.max(0, parcels - ShippingSignals.Held())
	setPileLabel(dock, parcels, tags)
	local target = math.min(MAX_BOXES, onPile)
	while #boxes < target do
		local slot = slotCFrame(dock, #boxes + 1)
		-- A carried box was just set down on this slot: no drop-in
		local box = newBox(if landed then slot else slot * CFrame.new(0, 3, 0))
		table.insert(boxes, box)
		-- Drop into place
		local value = Instance.new("CFrameValue")
		value.Value = box.CFrame
		value.Changed:Connect(function(cf) setBoxCFrame(box, cf) end)
		local tween = TweenService:Create(value, TweenInfo.new(0.35, Enum.EasingStyle.Bounce), { Value = slot })
		tween.Completed:Connect(function() value:Destroy() end)
		tween:Play()
	end
	while #boxes > target do
		local box = table.remove(boxes)
		if box then box:Destroy() end
	end
	paintBoxes(tags)
end

ShippingSignals.NextSlot = function()
	local _, _, dock = findPoints()
	if not dock or #boxes >= MAX_BOXES then return nil end
	return slotCFrame(dock, #boxes + 1)
end
ShippingSignals.PileChanged.Event:Connect(function(landed)
	local data = ClientState.data
	if data then syncPile(data.parcels or 0, data.parcelTags, landed) end
end)

local van = nil

-- Restock crates fly from the van to the product's first Shelf
local function unloadCrates(delivered, onDone)
	-- Packers carry restocks in on foot (WarehouseActivity); the van just drops them at the Dock
	if ShippingSignals.HasPackers() > 0 and next(delivered or {}) then
		ShippingSignals.Unload:Fire(delivered)
		onDone()
		return
	end
	local data = ClientState.data
	local plot = myPlot()
	local items = plot and plot:FindFirstChild("Items", true)
	local from = if van then van:GetPivot() * CFrame.new(0, 3, 2) else nil
	local flights = {}
	for skuId, units in pairs(delivered or {}) do
		local shelf = data and Economy.ShelvesFor(data, skuId)[1]
		local target
		if shelf and items then
			for _, m in ipairs(items:GetChildren()) do
				if m:GetAttribute("ItemUid") == shelf.uid then target = m:GetPivot() * CFrame.new(0, 4, 0) end
			end
		end
		if target then
			for _ = 1, math.min(units, MAX_CRATES) do
				table.insert(flights, target)
			end
		end
	end
	if not from or #flights == 0 then
		onDone()
		return
	end
	local total = math.min(#flights, MAX_CRATES)
	local stagger = (LOAD_SECONDS * 0.6) / total
	for i = 1, total do
		task.delay((i - 1) * stagger, function()
			local crate = Instance.new("Part")
			crate.Size = Vector3.new(1.4, 1.4, 1.4)
			crate.Anchored, crate.CanCollide, crate.CanQuery = true, false, false
			crate.Color = Color3.fromRGB(161, 120, 72)
			crate.Material = Enum.Material.WoodPlanks
			crate.CFrame = from
			crate.Parent = pileFolder
			local tween = TweenService:Create(crate, TweenInfo.new(LOAD_SECONDS * 0.5, Enum.EasingStyle.Quad), { CFrame = flights[i] })
			tween.Completed:Connect(function() crate:Destroy() end)
			tween:Play()
		end)
	end
	task.delay(LOAD_SECONDS, onDone)
end

-- Van ----------------------------------------------------------------------------------
local vanForPayoutAt = nil
local vanParked = false

local function placeholderVan()
	local model = Instance.new("Model")
	model.Name = "DeliveryVan"
	local function piece(name, size, pos, color, material)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = CFrame.new(pos)
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.Parent = model
		return p
	end
	-- Built at the origin facing -Z (the attachments look into the building)
	local body = piece("Body", Vector3.new(6, 5, 9), Vector3.new(0, 3.5, 1.5), Color3.fromRGB(248, 250, 252))
	piece("Cab", Vector3.new(6, 3.5, 3), Vector3.new(0, 2.75, -4.5), Color3.fromRGB(37, 99, 235))
	piece("Windshield", Vector3.new(5.6, 1.6, 0.2), Vector3.new(0, 3.6, -6.05), Color3.fromRGB(30, 41, 59), Enum.Material.Glass)
	for _, x in ipairs({ -3, 3 }) do
		for _, z in ipairs({ -4.5, 3.5 }) do
			local wheel = piece("Wheel", Vector3.new(1, 2, 2), Vector3.new(x, 1, z), Color3.fromRGB(17, 24, 39))
			wheel.Shape = Enum.PartType.Cylinder
		end
	end
	local sign = piece("Sign", Vector3.new(0.1, 3, 7), Vector3.new(3.06, 3.8, 1.5), Color3.fromRGB(248, 250, 252))
	sign.Transparency = 1
	body.PivotOffset = body.CFrame:Inverse() -- pivot at the base centre (WorldPivot is ignored with a PrimaryPart)
	model.PrimaryPart = body
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

-- The van's wheels stay on whatever is under it (apron, plot, road), whatever height the
-- VanSpawn / VanDock attachments are at
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.IgnoreWater = true
local function onGround(model, cf)
	local ignore = { model, pileFolder }
	for _, other in ipairs(Players:GetPlayers()) do
		if other.Character then table.insert(ignore, other.Character) end
	end
	for _, name in ipairs({ "WarehouseActivity", "ShelfStock" }) do
		local f = workspace:FindFirstChild(name)
		if f then table.insert(ignore, f) end
	end
	groundParams.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(cf.Position + Vector3.new(0, 3, 0), Vector3.new(0, -30, 0), groundParams)
	if not hit then return cf end
	return cf + Vector3.new(0, hit.Position.Y - cf.Position.Y, 0)
end

local function drive(model, from, to, seconds, onDone)
	local value = Instance.new("CFrameValue")
	value.Value = from
	value.Changed:Connect(function(cf)
		if model.Parent then model:PivotTo(onGround(model, cf)) end
	end)
	local tween = TweenService:Create(value, TweenInfo.new(seconds, Enum.EasingStyle.Sine), { Value = to })
	tween.Completed:Connect(function()
		value:Destroy()
		if onDone then onDone() end
	end)
	tween:Play()
end

local function arrive(payoutAt, seconds, onParked)
	local spawnAt, dockAt = findPoints()
	if not spawnAt then
		if onParked then onParked() end
		return
	end
	local folder = ReplicatedStorage:FindFirstChild("Vehicles")
	local data = ClientState.data
	local vip = data and data.gamepasses and data.gamepasses.VIPBrandPack
	-- VIP Brand Pack: the gold van when there is one (else the normal van gets recoloured below)
	local vipTemplate = vip and folder and folder:FindFirstChild("DeliveryVanVIP")
	local template = vipTemplate or (folder and folder:FindFirstChild("DeliveryVan"))
	van = if template then template:Clone() else placeholderVan()
	for _, d in ipairs(van:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored, d.CanCollide = true, false
		end
	end
	-- Brand name on every Sign part (one per side; Right face on the placeholder, Front otherwise)
	for _, sign in ipairs(van:GetDescendants()) do
		if sign.Name == "Sign" and sign:IsA("BasePart") and data and data.brandName ~= "" then
			local gui = Instance.new("SurfaceGui")
			gui.Face = if template then Enum.NormalId.Front else Enum.NormalId.Right
			local text = Instance.new("TextLabel")
			text.Size = UDim2.fromScale(1, 1)
			-- Same sign style as the facility sign
			local style = Constants.SIGN_STYLES[data.signStyle or 1] or Constants.SIGN_STYLES[1]
			text.BackgroundColor3 = style.back
			text.Font = Enum.Font[style.font]
			text.TextScaled = true
			text.TextColor3 = style.text
			text.Text = data.brandName
			text.Parent = gui
			gui.Parent = sign
		end
	end
	-- VIP Brand Pack without a gold van model: recolour the body
	if vip and not vipTemplate then
		for _, d in ipairs(van:GetDescendants()) do
			if d:IsA("BasePart") and (d.Name == "Body" or d.Name == "Cab" or d:GetAttribute("Paint") == "body") then
				d.Color = Color3.fromRGB(212, 175, 55)
				d.Material = Enum.Material.Metal
			end
		end
	end
	van:PivotTo(onGround(van, spawnAt.WorldCFrame))
	van.Parent = workspace
	vanForPayoutAt = payoutAt
	vanParked = false
	drive(van, spawnAt.WorldCFrame, dockAt.WorldCFrame, seconds, function()
		vanParked = true
		if onParked then onParked() end
	end)
end

local function leave(onGone)
	local leaving = van
	van, vanForPayoutAt, vanParked = nil, nil, false
	local spawnAt = findPoints()
	if not leaving then
		if onGone then onGone() end
		return
	end
	if not spawnAt then
		leaving:Destroy()
		if onGone then onGone() end
		return
	end
	drive(leaving, leaving:GetPivot(), spawnAt.WorldCFrame, DRIVE_SECONDS * 0.8, function()
		leaving:Destroy()
	end)
	-- Cash counts up as the van pulls away
	task.delay(0.4, function()
		if onGone then onGone() end
	end)
end

-- Parcels fly into the van (or towards the road if there's no van), then clear
local function loadParcels(onLoaded)
	loading = true
	local target
	if van then
		target = van:GetPivot() * CFrame.new(0, 3, 2)
	else
		local _, dockAt, dock = findPoints()
		target = if dockAt then dockAt.WorldCFrame * CFrame.new(0, 3, 0) elseif dock then dock.CFrame * CFrame.new(0, 3, -8) else nil
	end
	local count = #boxes
	if count == 0 or not target then
		for _, box in ipairs(boxes) do box:Destroy() end
		table.clear(boxes)
		loading = false
		onLoaded()
		return
	end
	local stagger = (LOAD_SECONDS * 0.5) / count
	for i = #boxes, 1, -1 do
		local box = boxes[i]
		task.delay((count - i) * stagger, function()
			local value = Instance.new("CFrameValue")
			value.Value = box.CFrame
			value.Changed:Connect(function(cf) setBoxCFrame(box, cf) end)
			local tween = TweenService:Create(value, TweenInfo.new(LOAD_SECONDS * 0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Value = target })
			tween.Completed:Connect(function()
				value:Destroy()
				box:Destroy()
			end)
			tween:Play()
		end)
	end
	table.clear(boxes)
	task.delay(LOAD_SECONDS, function()
		loading = false
		onLoaded()
	end)
end

-- Van visit: (van rushes in if needed) → unload restocks → load parcels → drive off → cash counts up
local sequenceRunning = false
local function shipSequence(visit)
	local amount = visit.amount or 0
	if sequenceRunning then
		if amount > 0 then ShippingSignals.CashArrived:Fire(amount) end
		return
	end
	sequenceRunning = true
	local function finish()
		sequenceRunning = false
		if amount > 0 then ShippingSignals.CashArrived:Fire(amount) end
		if ClientState.data then syncPile(ClientState.data.parcels or 0, ClientState.data.parcelTags) end
	end
	local function loadAndGo()
		unloadCrates(visit.delivered, function()
			loadParcels(function()
				leave(finish)
			end)
		end)
	end
	if van and vanParked then
		loadAndGo()
	elseif van then
		-- Still driving in: give it a moment, then load
		task.delay(0.6, loadAndGo)
	else
		arrive(nil, QUICK_DRIVE_SECONDS, loadAndGo)
	end
end

Remotes:WaitForChild("PayoutReceived").OnClientEvent:Connect(function(amount, source)
	-- Van payouts count up when the van leaves (VanVisit); anything else goes straight to cash
	if source ~= "payout" and source ~= "shipNow" then
		ShippingSignals.CashArrived:Fire(amount)
	end
end)

Remotes:WaitForChild("VanVisit").OnClientEvent:Connect(function(visit)
	local hasDelivery = next(visit.delivered or {}) ~= nil
	if (visit.parcels or 0) == 0 and not hasDelivery then
		-- Nothing to carry: no trip (but still count up any cash)
		if van and not sequenceRunning then leave() end
		if (visit.amount or 0) > 0 then ShippingSignals.CashArrived:Fire(visit.amount) end
		return
	end
	if not sequenceRunning then
		loading = true -- freeze the pile before the parcels = 0 snapshot arrives
	end
	ShippingSignals.Clear() -- the van takes boxes still on their way too
	shipSequence(visit)
end)

ClientState.Changed.Event:Connect(function(data)
	syncPile(data.parcels or 0, data.parcelTags)
end)

-- True if the next van has something to bring or take
local function vanNeeded(data)
	if (data.parcels or 0) > 0 then return true end
	for _, delivery in ipairs(data.deliveries) do
		if delivery.arrivesAt <= data.nextPayoutAt then return true end
	end
	return false
end

-- A new facility model can arrive after the snapshot: re-check the Dock every second
local lastDockCheck = 0
RunService.Heartbeat:Connect(function()
	local data = ClientState.data
	if data and not loading and os.clock() - lastDockCheck > 1 then
		lastDockCheck = os.clock()
		local _, _, dock = findPoints()
		if dock and (dock ~= pileDock or dock.CFrame ~= pileDockCFrame) then
			-- A van parked at the old Dock would now sit inside the bigger building
			if van and not sequenceRunning then
				van:Destroy()
				van, vanForPayoutAt, vanParked = nil, nil, false
			end
			syncPile(data.parcels or 0, data.parcelTags)
		end
	end
	if not data or data.nextPayoutAt == 0 or sequenceRunning then return end
	local untilPayout = data.nextPayoutAt - workspace:GetServerTimeNow()
	if not van and vanNeeded(data) and untilPayout <= DRIVE_SECONDS and untilPayout > 0 then
		arrive(data.nextPayoutAt, DRIVE_SECONDS)
	elseif van and vanForPayoutAt and vanForPayoutAt ~= data.nextPayoutAt and untilPayout > DRIVE_SECONDS then
		-- The visit was rescheduled without a VanVisit
		leave()
	end
end)
