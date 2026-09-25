-- Client-only shipping visuals at your facility's Dock:
--   * Parcel pile on the Dock part, sized from pendingBalance on a log scale (max MAX_BOXES)
--   * A delivery van drives in VAN_LEAD_SECONDS before each payout and parks at VanDock
--     (ReplicatedStorage/Vehicles/DeliveryVan if present, otherwise a placeholder van)
--   * Payout / Ship Now: parcels fly into the van (~1s), the van drives off, then
--     ShippingSignals.CashArrived fires so the dashboard counts cash up
-- Timing comes from the server (nextPayoutAt + PayoutReceived).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Constants = require(ReplicatedStorage.Shared.Constants)
local ClientState = require(script.Parent.ClientState)
local ShippingSignals = require(script.Parent.ShippingSignals)

local DRIVE_SECONDS = Constants.VAN_LEAD_SECONDS
local QUICK_DRIVE_SECONDS = 0.8 -- Ship Now: van rushes in
local LOAD_SECONDS = 1
local MAX_BOXES = 40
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

-- How many boxes to show for a pending amount: grows fast at first, slowly for big numbers
local function boxesFor(pending)
	if pending < 1 then return 0 end
	return math.min(MAX_BOXES, math.max(1, math.floor(7 * math.log10(1 + pending / 4))))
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

-- Grow/shrink the pile toward the target count
local function syncPile(pending)
	if loading then return end
	local _, _, dock = findPoints()
	if not dock then return end
	local target = boxesFor(pending)
	while #boxes < target do
		local slot = slotCFrame(dock, #boxes + 1)
		local box = newBox(slot * CFrame.new(0, 3, 0))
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
end

-- Van ----------------------------------------------------------------------------------
local van = nil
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
	model.PrimaryPart = body
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

local function drive(model, from, to, seconds, onDone)
	local value = Instance.new("CFrameValue")
	value.Value = from
	value.Changed:Connect(function(cf)
		if model.Parent then model:PivotTo(cf) end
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
	local template = folder and folder:FindFirstChild("DeliveryVan")
	van = if template then template:Clone() else placeholderVan()
	for _, d in ipairs(van:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored, d.CanCollide = true, false
		end
	end
	-- Brand name on the van's Sign part (Right face on the placeholder, Front otherwise)
	local sign = van:FindFirstChild("Sign", true)
	local data = ClientState.data
	if sign and sign:IsA("BasePart") and data and data.brandName ~= "" then
		local gui = Instance.new("SurfaceGui")
		gui.Face = if template then Enum.NormalId.Front else Enum.NormalId.Right
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundTransparency = 1
		text.Font = Enum.Font.GothamBlack
		text.TextScaled = true
		text.TextColor3 = Color3.fromRGB(37, 99, 235)
		text.Text = data.brandName
		text.Parent = gui
		gui.Parent = sign
	end
	van:PivotTo(spawnAt.WorldCFrame)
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

-- Payout sequence: (van rushes in if needed) → load → drive off → cash counts up
local sequenceRunning = false
local function shipSequence(amount)
	if sequenceRunning then
		ShippingSignals.CashArrived:Fire(amount)
		return
	end
	sequenceRunning = true
	local function finish()
		sequenceRunning = false
		ShippingSignals.CashArrived:Fire(amount)
		if ClientState.data then syncPile(ClientState.data.pendingBalance) end
	end
	local function loadAndGo()
		loadParcels(function()
			leave(finish)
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
	if source == "payout" or source == "shipNow" then
		if not sequenceRunning then
			loading = true -- freeze the pile before the pending = 0 snapshot arrives
		end
		shipSequence(amount)
	else
		-- Wholesale payouts etc. go straight to cash
		ShippingSignals.CashArrived:Fire(amount)
	end
end)

ClientState.Changed.Event:Connect(function(data)
	syncPile(data.pendingBalance)
end)

RunService.Heartbeat:Connect(function()
	local data = ClientState.data
	if not data or data.nextPayoutAt == 0 or sequenceRunning then return end
	local untilPayout = data.nextPayoutAt - workspace:GetServerTimeNow()
	if not van and data.pendingBalance > 0 and untilPayout <= DRIVE_SECONDS and untilPayout > 0 then
		arrive(data.nextPayoutAt, DRIVE_SECONDS)
	elseif van and vanForPayoutAt and vanForPayoutAt ~= data.nextPayoutAt and untilPayout > DRIVE_SECONDS then
		-- The payout was rescheduled without a PayoutReceived (e.g. nothing was pending)
		leave()
	end
end)
