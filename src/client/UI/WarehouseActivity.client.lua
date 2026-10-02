-- Visible work on your floor (client only; the server's numbers don't depend on it):
--   * Conveyors: when an order is accepted for a product whose Shelf is linked by a Conveyor
--     chain (Economy.Layout().routes), a box rides from the Shelf along the chain to the
--     Packing Table
--   * Packers: one walking figure per Packer hire. They take jobs from a queue:
--       pack   — order with no conveyor route: Shelf → Packing Table (pack) → Dock
--       carry  — a parcel that arrived at a Packing Table by conveyor → Dock (without
--                Packers it hops onto the Dock pile by itself)
--       unload — restock crates the van drops at the Dock → their Shelf
--     Paths come from PathfindingService (they walk around the item colliders); idle Packers
--     wait next to their Desk. Without Packers, ShippingController flies the crates as before.
--   * Parcels on their way are held off the Dock pile (ShippingSignals.Hold) and set down on
--     it when they arrive (Land), so the pile grows as the boxes get there
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Economy = require(ReplicatedStorage.Shared.Economy)
local Grid = require(ReplicatedStorage.Shared.Grid)
local ClientState = require(script.Parent.ClientState)
local ShippingSignals = require(script.Parent.ShippingSignals)

local player = Players.LocalPlayer

local WALK_SPEED = 9 -- studs/s
local BOX_SPEED = 6 -- on conveyors
local PACK_SECONDS = 1.2
local MAX_JOBS = 10
local MAX_RIDING = 12
local KRAFT = Color3.fromRGB(196, 160, 112)
local CRATE = Color3.fromRGB(161, 120, 72)
local SHIRT = Color3.fromRGB(246, 246, 243)
local APRON = Color3.fromRGB(37, 99, 235)
local TROUSERS = Color3.fromRGB(58, 60, 64)
local SKIN = { Color3.fromRGB(241, 194, 150), Color3.fromRGB(198, 134, 66), Color3.fromRGB(141, 85, 36), Color3.fromRGB(224, 172, 105), Color3.fromRGB(255, 219, 172) }

local folder = Instance.new("Folder")
folder.Name = "WarehouseActivity"
folder.Parent = workspace

-- World lookups ---------------------------------------------------------------------------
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

local function buildArea()
	local plot = myPlot()
	return plot and plot:FindFirstChild("BuildArea", true)
end

local function floorY()
	local area = buildArea()
	return if area then area.Position.Y + area.Size.Y / 2 + 0.2 else 0
end

local function onFloor(position)
	return Vector3.new(position.X, floorY(), position.Z)
end

local function dockPoint()
	local plot = myPlot()
	local dock = plot and plot:FindFirstChild("Dock", true)
	return dock and onFloor(dock.Position)
end

-- Where to stand to use an item: Shelves are open on their local ±X (pick the side nearer
-- `from`), tables and desks are used from their local −Z side
local function accessPoint(uid, from)
	local m = itemModel(uid)
	if not m then return nil end
	local pivot = m:GetPivot()
	local _, size = m:GetBoundingBox()
	local id = m:GetAttribute("ItemId")
	if id == "Shelf" then
		local a = pivot * Vector3.new(size.X / 2 + 1.6, 0, 0)
		local b = pivot * Vector3.new(-(size.X / 2 + 1.6), 0, 0)
		if from and (b - from).Magnitude < (a - from).Magnitude then a = b end
		return onFloor(a)
	end
	return onFloor(pivot * Vector3.new(0, 0, -(size.Z / 2 + 1.4)))
end

local function topOf(uid, lift)
	local m = itemModel(uid)
	if not m then return nil end
	local cf, size = m:GetBoundingBox()
	return cf.Position + Vector3.new(0, size.Y / 2 + (lift or 0.4), 0)
end

local function nearestTable(data, from)
	local best, bestDist = nil, math.huge
	for _, entry in ipairs(data.placed) do
		if entry.itemId == "PackingTable" then
			local p = accessPoint(entry.uid)
			if p and (not from or (p - from).Magnitude < bestDist) then
				best, bestDist = entry.uid, if from then (p - from).Magnitude else 0
			end
		end
	end
	return best
end

local function box(color, size)
	local p = Instance.new("Part")
	p.Name = "Box"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Size = size or Vector3.new(1, 0.8, 1)
	p.Color = color or KRAFT
	p.Material = Enum.Material.Cardboard
	p.Parent = folder
	return p
end

-- Fade a box out where it is (into the parcel pile / onto a shelf)
local function dropBox(part)
	local tween = TweenService:Create(part, TweenInfo.new(0.35), { Transparency = 1, Size = part.Size * 0.6 })
	tween.Completed:Connect(function() part:Destroy() end)
	tween:Play()
end

-- Set a parcel down on the Dock pile: it moves onto the pile's next slot, then the pile takes
-- over (ShippingSignals.Land grows it by the order's units)
local PARCEL = Vector3.new(1.6, 1.6, 1.6) -- ShippingController's pile box
local function landOnPile(part, token)
	local slot = ShippingSignals.NextSlot()
	if not slot then
		dropBox(part)
		ShippingSignals.Land(token)
		return
	end
	local tween = TweenService:Create(part, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { CFrame = slot, Size = PARCEL })
	tween.Completed:Connect(function()
		if ShippingSignals.Land(token) then
			part:Destroy()
		else
			dropBox(part) -- the van already took this one
		end
	end)
	tween:Play()
end

-- Packer figures ---------------------------------------------------------------------------
local workers = {} -- [deskUid] = worker
local jobs = {} -- queue of job step lists

local function newFigure(hire)
	local m = Instance.new("Model")
	m.Name = "Packer_" .. hire.name
	local function piece(name, size, color, shape)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.Size = size
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		if shape then p.Shape = shape end
		p.Parent = m
		return p
	end
	local skin = SKIN[(#hire.name % #SKIN) + 1]
	local parts = {
		torso = piece("Torso", Vector3.new(1.6, 1.8, 0.9), SHIRT),
		apron = piece("Apron", Vector3.new(1.4, 1.9, 0.06), APRON),
		head = piece("Head", Vector3.new(1.15, 1.15, 1.15), skin, Enum.PartType.Ball),
		armL = piece("ArmL", Vector3.new(0.45, 1.6, 0.45), SHIRT),
		armR = piece("ArmR", Vector3.new(0.45, 1.6, 0.45), SHIRT),
		legL = piece("LegL", Vector3.new(0.6, 1.8, 0.6), TROUSERS),
		legR = piece("LegR", Vector3.new(0.6, 1.8, 0.6), TROUSERS),
	}
	local label = Instance.new("BillboardGui")
	label.Size = UDim2.new(0, 140, 0, 20)
	label.StudsOffset = Vector3.new(0, 1.2, 0)
	label.MaxDistance = 45
	label.Parent = parts.head
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBold
	text.TextScaled = true
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextStrokeTransparency = 0.4
	text.Text = hire.name .. " · Packer"
	text.Parent = label
	m.Parent = folder
	return m, parts
end

local function pose(w, dt)
	local moving = w.path and #w.path > 0
	if moving then w.clock += dt end
	local swing = if moving then math.sin(w.clock * 9) * 0.55 else 0
	local root = CFrame.new(w.pos) * CFrame.Angles(0, w.yaw, 0)
	local p = w.parts
	p.legL.CFrame = root * CFrame.new(-0.35, 1.8, 0) * CFrame.Angles(swing, 0, 0) * CFrame.new(0, -0.9, 0)
	p.legR.CFrame = root * CFrame.new(0.35, 1.8, 0) * CFrame.Angles(-swing, 0, 0) * CFrame.new(0, -0.9, 0)
	p.torso.CFrame = root * CFrame.new(0, 2.7, 0)
	p.apron.CFrame = root * CFrame.new(0, 2.55, -0.48)
	p.head.CFrame = root * CFrame.new(0, 4.2, 0)
	-- Carrying: both arms reach forward (−Z) under the box. A positive X rotation swings the
	-- hanging arm forward
	local armAngle = if w.carry then math.rad(70) else -swing
	p.armL.CFrame = root * CFrame.new(-1.03, 3.45, 0) * CFrame.Angles(armAngle, 0, 0) * CFrame.new(0, -0.75, 0)
	p.armR.CFrame = root * CFrame.new(1.03, 3.45, 0) * CFrame.Angles(if w.carry then armAngle else swing, 0, 0) * CFrame.new(0, -0.75, 0)
	if w.carry then
		w.carry.CFrame = root * CFrame.new(0, 3.2, -1.25)
	end
end

-- Walk path (yields while computing); falls back to a straight line
local function computePath(from, to)
	local path = PathfindingService:CreatePath({ AgentRadius = 1.3, AgentHeight = 5, AgentCanJump = false, WaypointSpacing = 3 })
	local ok = pcall(function() path:ComputeAsync(from, to) end)
	if ok and path.Status == Enum.PathStatus.Success then
		local points = {}
		for _, wp in ipairs(path:GetWaypoints()) do
			table.insert(points, Vector3.new(wp.Position.X, to.Y, wp.Position.Z))
		end
		if #points > 0 then return points end
	end
	return { to }
end

local function startStep(w)
	local step = w.steps[1]
	if not step then
		w.steps = nil
		return
	end
	if step.kind == "goto" then
		local target = step.target()
		if not target then
			table.remove(w.steps, 1)
			return
		end
		w.busy = true
		local token = w.token
		task.spawn(function()
			local points = computePath(w.pos, target)
			if w.dead or w.token ~= token then return end -- redirected meanwhile
			w.path = points
			w.busy = false
		end)
	elseif step.kind == "pickup" then
		w.carry = step.make()
		table.remove(w.steps, 1)
	elseif step.kind == "wait" then
		w.waitUntil = os.clock() + step.seconds
		if step.onStart then step.onStart(w) end
		table.remove(w.steps, 1)
	elseif step.kind == "drop" then
		if w.carry then
			if step.token then landOnPile(w.carry, step.token) else dropBox(w.carry) end
		end
		w.carry = nil
		table.remove(w.steps, 1)
	end
end

local function update(dt)
	for _, w in pairs(workers) do
		if w.path and #w.path > 0 then
			local target = w.path[1]
			local delta = Vector3.new(target.X - w.pos.X, 0, target.Z - w.pos.Z)
			local dist = delta.Magnitude
			local stepLen = WALK_SPEED * dt
			if dist <= stepLen then
				w.pos = target
				table.remove(w.path, 1)
				if #w.path == 0 and w.steps and w.steps[1] and w.steps[1].kind == "goto" then
					table.remove(w.steps, 1) -- arrived
				end
			else
				w.pos += delta.Unit * stepLen
				w.yaw = math.atan2(-delta.X, -delta.Z)
			end
		elseif w.waitUntil and os.clock() < w.waitUntil then
			-- packing / pausing
		elseif not w.busy then
			w.waitUntil = nil
			if w.steps then
				startStep(w)
			elseif #jobs > 0 then
				w.idle = false
				w.steps = table.remove(jobs, 1)
			elseif not w.idle then
				-- Nothing to do: walk back and wait by the Desk
				w.idle = true
				w.steps = { { kind = "goto", target = function() return accessPoint(w.deskUid) end } }
			end
		end
		pose(w, dt)
	end
end

local function queue(steps)
	if #jobs >= MAX_JOBS then return false end
	table.insert(jobs, steps)
	for _, w in pairs(workers) do
		if w.idle then
			-- Drop the walk back to the desk; the next update takes the job
			w.idle = false
			w.steps, w.path, w.busy = nil, nil, false
			w.token = (w.token or 0) + 1
		end
	end
	return true
end

local function syncWorkers(data)
	local wanted = {}
	for _, hire in ipairs(data.hires or {}) do
		if hire.role == "Packer" then wanted[hire.deskUid] = hire end
	end
	for deskUid, w in pairs(workers) do
		if not wanted[deskUid] then
			w.dead = true
			if w.carry then w.carry:Destroy() end
			w.model:Destroy()
			workers[deskUid] = nil
		end
	end
	for deskUid, hire in pairs(wanted) do
		if not workers[deskUid] then
			local start = accessPoint(deskUid)
			if start then
				local model, parts = newFigure(hire)
				local w = { deskUid = deskUid, model = model, parts = parts, pos = start, yaw = 0, clock = 0, idle = true, token = 0 }
				workers[deskUid] = w
				pose(w, 0)
			end
		end
	end
end

local function packerCount()
	local n = 0
	for _ in pairs(workers) do n += 1 end
	return n
end

-- Jobs ------------------------------------------------------------------------------------
local function packJob(data, shelfUid, color, units)
	local dock = dockPoint()
	if not dock or #jobs >= MAX_JOBS then return end
	local steps = {
		{ kind = "goto", target = function() return accessPoint(shelfUid, dock) end },
		{ kind = "pickup", make = function() return box(color, Vector3.new(0.9, 0.7, 0.9)) end },
	}
	local tableUid = nearestTable(data, dock)
	if tableUid then
		table.insert(steps, { kind = "goto", target = function() return accessPoint(tableUid) end })
		table.insert(steps, { kind = "wait", seconds = PACK_SECONDS, onStart = function(w)
			-- Packed: the product becomes a taped kraft parcel
			if w.carry then w.carry.Color = KRAFT end
		end })
	end
	table.insert(steps, { kind = "goto", target = dockPoint })
	table.insert(steps, { kind = "drop", token = ShippingSignals.Hold(units) })
	queue(steps)
end

-- A parcel waiting on a Packing Table (it came by Conveyor): a Packer walks it to the Dock
local function carryJob(tableUid, parcel, token)
	return queue({
		{ kind = "goto", target = function() return accessPoint(tableUid) end },
		{ kind = "pickup", make = function()
			if parcel.Parent then parcel:Destroy() end
			return box(KRAFT)
		end },
		{ kind = "goto", target = dockPoint },
		{ kind = "drop", token = token },
	})
end

-- No Packers: the parcel hops off the Packing Table onto the Dock pile by itself
local function slideToDock(part, token)
	local slot = ShippingSignals.NextSlot()
	local dock = dockPoint()
	if not slot and not dock then
		dropBox(part)
		ShippingSignals.Land(token)
		return
	end
	local goal = if slot then slot.Position else dock + Vector3.new(0, 1, 0)
	local from = part.Position
	local mid = (from + goal) / 2 + Vector3.new(0, 3, 0)
	local seconds = math.clamp((goal - from).Magnitude / 14, 0.35, 1.2)
	local first = TweenService:Create(part, TweenInfo.new(seconds / 2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = CFrame.new(mid) })
	first.Completed:Connect(function()
		local land = TweenService:Create(part, TweenInfo.new(seconds / 2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = CFrame.new(goal) })
		land.Completed:Connect(function()
			landOnPile(part, token)
		end)
		land:Play()
	end)
	first:Play()
end

local function unloadJob(shelfUid, crate)
	queue({
		{ kind = "goto", target = dockPoint },
		{ kind = "pickup", make = function()
			if crate.Parent then crate:Destroy() end
			return box(CRATE, Vector3.new(1.3, 1.1, 1.3))
		end },
		{ kind = "goto", target = function() return accessPoint(shelfUid, dockPoint()) end },
		{ kind = "drop" },
	})
end

-- Conveyor rides ----------------------------------------------------------------------------
local riding = 0

local function cellPoint(data, key)
	local area = buildArea()
	local x, z = Grid.Parse(key)
	if not area or not x then return nil end
	return (Grid.FootprintCFrame(area, data.facilityTier, { 1, 1 }, x, z, 0) * CFrame.new(0, 1.95, 0)).Position
end

local function ride(data, shelfUid, route, color, units)
	if riding >= MAX_RIDING then return false end
	local points = {}
	local start = topOf(shelfUid, -1.5)
	if start then table.insert(points, start) end
	for _, key in ipairs(route.cells) do
		local p = cellPoint(data, key)
		if p then table.insert(points, p) end
	end
	local finish = topOf(route.table)
	if not finish or #points == 0 then return false end
	table.insert(points, finish)
	riding += 1
	local token = ShippingSignals.Hold(units)
	local part = box(color, Vector3.new(0.9, 0.7, 0.9))
	part.CFrame = CFrame.new(points[1])
	task.spawn(function()
		for i = 2, #points do
			local seconds = (points[i] - points[i - 1]).Magnitude / BOX_SPEED
			local tween = TweenService:Create(part, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { CFrame = CFrame.new(points[i]) })
			tween:Play()
			tween.Completed:Wait()
		end
		-- Packed at the table: a kraft parcel, then off to the Dock
		part.Color = KRAFT
		part.Size = Vector3.new(1, 0.8, 1)
		task.wait(0.4)
		riding -= 1
		if packerCount() > 0 and carryJob(route.table, part, token) then
			-- Waits on the table for a Packer; cleared if nobody comes (Packer fired, tier move)
			task.delay(45, function()
				if part.Parent then part:Destroy() end
			end)
		else
			slideToDock(part, token)
		end
	end)
	return true
end

-- Product colour for the carried box (the shelf boxes use the same idea)
local function productColor(skuId)
	local template = ReplicatedStorage:FindFirstChild("ProductModels")
	local m = template and template:FindFirstChild(skuId)
	local p = m and m:FindFirstChildWhichIsA("BasePart", true)
	return p and p.Color or KRAFT
end

Remotes:WaitForChild("OrderPlaced").OnClientEvent:Connect(function(skuId, units)
	local data = ClientState.data
	if not data or type(skuId) ~= "string" then return end
	units = if type(units) == "number" then units else 1
	local shelves = Economy.ShelvesFor(data, skuId)
	if #shelves == 0 then return end
	local layout = Economy.Layout(data)
	local color = productColor(skuId)
	for _, shelf in ipairs(shelves) do
		local route = layout.routes and layout.routes[shelf.uid]
		if route and #route.cells > 0 and ride(data, shelf.uid, route, color, units) then return end
	end
	if packerCount() > 0 then
		packJob(data, shelves[math.random(1, #shelves)].uid, color, units)
	end
end)

-- Restock crates the van leaves at the Dock (ShippingController fires this when Packers work here)
ShippingSignals.Unload.Event:Connect(function(delivered)
	local data = ClientState.data
	local dock = dockPoint()
	if not data or not dock then return end
	local count = 0
	for skuId, units in pairs(delivered or {}) do
		local shelf = Economy.ShelvesFor(data, skuId)[1]
		if shelf then
			for _ = 1, math.min(units, 3) do
				count += 1
				if count > 6 then return end
				local crate = box(CRATE, Vector3.new(1.3, 1.1, 1.3))
				crate.CFrame = CFrame.new(dock + Vector3.new((count % 3 - 1) * 1.5, 0.55 + (count > 3 and 1.1 or 0), 0))
				unloadJob(shelf.uid, crate)
			end
		end
	end
end)

ClientState.Changed.Event:Connect(function(data)
	syncWorkers(data)
end)
if ClientState.data then syncWorkers(ClientState.data) end

-- Respawn at the desks after a tier move (the floor moved)
local lastTier = nil
ClientState.Changed.Event:Connect(function(data)
	if lastTier and data.facilityTier ~= lastTier then
		for deskUid, w in pairs(workers) do
			w.dead = true
			if w.carry then w.carry:Destroy() end
			w.model:Destroy()
			workers[deskUid] = nil
		end
		table.clear(jobs)
		syncWorkers(data)
	end
	lastTier = data.facilityTier
end)

RunService.Heartbeat:Connect(update)

-- Used by ShippingController: crates go to the Packers instead of flying in
ShippingSignals.HasPackers = packerCount
