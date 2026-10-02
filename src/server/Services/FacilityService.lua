-- Plot assignment, facility models, and drawing each player's build grid
-- (tiles, stations, decor, paint, brand sign). Spawns players at their plot.
--
-- If Workspace/Plots is empty, placeholder plots are generated. If a tier's model
-- is missing from ServerStorage/PlayerFacilityModels (or has no BuildArea/Dock part),
-- a placeholder building is used. Real facility models need:
--   * pivot at the centre of their base, front facing -Z
--   * a `BuildArea` part sized (columns × 4, any, rows × 4) from Constants.GRID_SIZES
--   * a `Dock` part centred on the BuildArea's front edge
--   * optional: parts named "Wall…" (take wall paint), a `Sign` part (brand name on its Front face),
--     `EntryPoint` / `VanDock` / `VanSpawn` Attachments
-- Station/decor models: ServerStorage/StationModels/<itemId> (pivot at base centre; Shelf_2 / Shelf_3
-- for upgraded Shelves), else a placeholder block. ArtLibrary installs code-built models for all of
-- these at boot (src/server/Art); models you put in those folders yourself take priority.
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local Grid = require(ReplicatedStorage.Shared.Grid)
local BuildRules = require(ReplicatedStorage.Shared.BuildRules)
local Economy = require(ReplicatedStorage.Shared.Economy)
local DataService = require(script.Parent.DataService)
local Facilities = require(script.Parent.Parent.Art.Facilities)
local ArtKit = require(script.Parent.Parent.Art.ArtKit)

local PLACEHOLDER_PLOT_COUNT = 6
local PLACEHOLDER_PLOT_SIZE = Vector3.new(100, 1, 100)
local TILE_THICKNESS = 0.2
local TILE_LOOK = {
	[0] = { material = Enum.Material.SmoothPlastic, reflectance = 0 },
	[1] = { material = Enum.Material.Concrete, reflectance = 0 },
	[2] = { material = Enum.Material.SmoothPlastic, reflectance = 0.12 },
	[3] = { material = Enum.Material.Marble, reflectance = 0.25 },
}

local FacilityService = {}
local plots = {}       -- [plotPart] = player or false
local playerPlot = {}  -- [userId] = plotPart
local playerModel = {} -- [userId] = Model
local tileParts = {}   -- [userId] = { [cellKey] = Part }

local function plotsFolder()
	local folder = workspace:FindFirstChild("Plots")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Plots"
		folder.Parent = workspace
	end
	return folder
end

-- Two rows of plots either side of the world origin (where the default spawn is)
local function createPlaceholderPlots(folder)
	warn("[FacilityService] Workspace/Plots is empty, creating placeholder plots")
	for i = 1, PLACEHOLDER_PLOT_COUNT do
		local column = (i - 1) % 3 - 1 -- -1, 0, 1
		local side = if i <= 3 then -1 else 1
		local plot = Instance.new("Part")
		plot.Name = "Plot" .. i
		plot.Anchored = true
		plot.Size = PLACEHOLDER_PLOT_SIZE
		local position = Vector3.new(column * 120, 0.5, side * 85)
		-- Face the building towards the road between the rows
		plot.CFrame = CFrame.lookAt(position, Vector3.new(position.X, 0.5, 0))
		plot.Color = Color3.fromRGB(226, 232, 240)
		plot.Material = Enum.Material.SmoothPlastic
		plot.TopSurface = Enum.SurfaceType.Smooth
		plot.Parent = folder
	end
end

local function initPlots()
	local folder = plotsFolder()
	if #folder:GetChildren() == 0 then
		createPlaceholderPlots(folder)
	end
	for _, plot in ipairs(folder:GetChildren()) do
		if plot:IsA("BasePart") and plots[plot] == nil then
			plots[plot] = false
		end
	end
end

-- Top surface of the plot, facing the plot's front
local function plotTop(plot)
	return plot.CFrame * CFrame.new(0, plot.Size.Y / 2, 0)
end

local function part(parent, name, size, cframe, color)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Fallback building when PlayerFacilityModels has no usable model for the tier: the same
-- code-built model ArtLibrary installs (src/server/Art/Facilities.lua)
local function buildPlaceholder(tier)
	return Facilities.Build(tier)
end

local function getBuildArea(player)
	local model = playerModel[player.UserId]
	return model and model:FindFirstChild("BuildArea", true)
end

-- Tiles --------------------------------------------------------------------

local function styleTile(tile, level, data)
	local look = TILE_LOOK[level] or TILE_LOOK[0]
	tile.Material = look.material
	tile.Reflectance = look.reflectance
	if level == 0 then
		tile.Color = Color3.fromRGB(203, 213, 225)
		tile.Transparency = 0.8
	else
		tile.Color = Constants.PAINT_COLORS[data.paint.floor].color
		tile.Transparency = 0
	end
end

local function renderTiles(player, data)
	local model = playerModel[player.UserId]
	local buildArea = getBuildArea(player)
	if not model or not buildArea then return end
	local old = model:FindFirstChild("Tiles")
	if old then old:Destroy() end
	local folder = Instance.new("Folder")
	folder.Name = "Tiles"

	local parts = {}
	local cols, rows = Grid.Size(data.facilityTier)
	for x = 0, cols - 1 do
		for z = 0, rows - 1 do
			local key = Grid.Key(x, z)
			local cf = Grid.FootprintCFrame(buildArea, data.facilityTier, { 1, 1 }, x, z, 0) * CFrame.new(0, TILE_THICKNESS / 2, 0)
			local tile = part(folder, key, Vector3.new(Grid.CELL - 0.15, TILE_THICKNESS, Grid.CELL - 0.15), cf, Color3.new())
			tile.CanQuery = false
			styleTile(tile, data.tiles[key] or 0, data)
			parts[key] = tile
		end
	end
	folder.Parent = model
	tileParts[player.UserId] = parts
end

function FacilityService.UpdateTile(player, cellKey)
	local data = DataService.Get(player)
	local parts = tileParts[player.UserId]
	local tile = parts and parts[cellKey]
	if data and tile then
		styleTile(tile, data.tiles[cellKey] or 0, data)
	end
end

-- Placed items -------------------------------------------------------------

local SHELF_LEVEL_COLORS = {
	Color3.fromRGB(148, 163, 184), -- Wire
	Color3.fromRGB(59, 130, 246), -- Metal
	Color3.fromRGB(234, 88, 12), -- Pallet Rack
}

-- Open rack: two end frames and three boards (Board1–3) that ShelfStockController
-- fills with product. Custom shelf models can include their own Board parts.
local function shelfModel(entry, def)
	local w, d = Grid.Dims(def.footprint, 0)
	local width, depth, height = w * Grid.CELL - 0.4, d * Grid.CELL - 0.4, def.height
	local color = SHELF_LEVEL_COLORS[entry.level or 1] or SHELF_LEVEL_COLORS[1]
	local model = Instance.new("Model")
	for _, z in ipairs({ -depth / 2 + 0.2, depth / 2 - 0.2 }) do
		part(model, "Frame", Vector3.new(width, height, 0.3), CFrame.new(0, height / 2, z), color)
	end
	local base
	for i = 1, 3 do
		local y = 0.4 + (i - 1) * (height - 0.8) / 2.4
		local board = part(model, "Board" .. i, Vector3.new(width, 0.25, depth - 0.6), CFrame.new(0, y, 0), color:Lerp(Color3.new(1, 1, 1), 0.35))
		if i == 1 then base = board end
	end
	base.PivotOffset = base.CFrame:Inverse() -- pivot at the base centre (WorldPivot is ignored with a PrimaryPart)
	model.PrimaryPart = base
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

-- Desk + monitor with the "Manage Business" prompt (only the owner's client enables it)
local function opsComputerModel(def, ownerUserId)
	local model = Instance.new("Model")
	local desk = part(model, "Desk", Vector3.new(7, 0.4, 4), CFrame.new(0, 2.8, 0), def.color)
	for _, x in ipairs({ -3.2, 3.2 }) do
		part(model, "Leg", Vector3.new(0.4, 2.6, 3.6), CFrame.new(x, 1.3, 0), def.color)
	end
	local screen = part(model, "Screen", Vector3.new(4, 2.4, 0.2), CFrame.new(0, 4.4, 1), Color3.fromRGB(15, 23, 42))
	screen.Material = Enum.Material.Neon
	screen.Color = Color3.fromRGB(56, 189, 248)
	part(model, "Stand", Vector3.new(0.4, 1.2, 0.4), CFrame.new(0, 3.4, 1.2), Color3.fromRGB(30, 41, 59))
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ManageBusiness"
	prompt.ActionText = "Manage Business"
	prompt.ObjectText = "Ops Computer"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("OwnerUserId", ownerUserId)
	prompt.Parent = screen
	desk.PivotOffset = desk.CFrame:Inverse() -- pivot at the base centre (WorldPivot is ignored with a PrimaryPart)
	model.PrimaryPart = desk
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

-- Desk: tabletop, legs and a chair (a seated staff member is added by addStaff)
local function deskModel(def)
	local model = Instance.new("Model")
	local top = part(model, "Desk", Vector3.new(6.4, 0.4, 3.2), CFrame.new(0, 2.8, 0.8), def.color)
	for _, x in ipairs({ -2.9, 2.9 }) do
		part(model, "Leg", Vector3.new(0.4, 2.6, 2.8), CFrame.new(x, 1.3, 0.8), def.color)
	end
	part(model, "Monitor", Vector3.new(2.4, 1.6, 0.2), CFrame.new(0, 3.9, 1.9), Color3.fromRGB(30, 41, 59))
	part(model, "Seat", Vector3.new(2, 0.4, 2), CFrame.new(0, 1.8, -1.6), Color3.fromRGB(51, 65, 85))
	part(model, "Backrest", Vector3.new(2, 2, 0.3), CFrame.new(0, 3, -2.6), Color3.fromRGB(51, 65, 85))
	top.PivotOffset = top.CFrame:Inverse() -- pivot at the base centre (WorldPivot is ignored with a PrimaryPart)
	model.PrimaryPart = top
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

local ROLE_COLORS = {
	CustomerService = Color3.fromRGB(14, 165, 233),
	Packer = Color3.fromRGB(245, 158, 11),
	Marketer = Color3.fromRGB(236, 72, 153),
	Buyer = Color3.fromRGB(34, 197, 94),
	Manager = Color3.fromRGB(99, 102, 241),
}

-- A simple seated figure at the desk's chair with a "Name · Role" label
local function addStaff(model, hire)
	local base = model:GetPivot()
	local seatCf = base * CFrame.new(0, 0, -1.6)
	local shirt = ROLE_COLORS[hire.role] or Color3.fromRGB(148, 163, 184)
	local torso = part(model, "StaffTorso", Vector3.new(1.8, 2, 1), seatCf * CFrame.new(0, 3, 0), shirt)
	part(model, "StaffLegs", Vector3.new(1.8, 0.8, 2), seatCf * CFrame.new(0, 2.4, 0.6), Color3.fromRGB(30, 41, 59))
	local head = part(model, "StaffHead", Vector3.new(1.2, 1.2, 1.2), seatCf * CFrame.new(0, 4.6, 0), Color3.fromRGB(234, 192, 134))
	head.Shape = Enum.PartType.Ball
	for _, p in ipairs({ torso, head }) do p.CanCollide = false end
	local label = Instance.new("BillboardGui")
	label.Size = UDim2.new(0, 150, 0, 22)
	label.StudsOffset = Vector3.new(0, 1.4, 0)
	label.MaxDistance = 50
	label.Parent = head
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBold
	text.TextScaled = true
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextStrokeTransparency = 0.4
	text.Text = ("%s · %s"):format(hire.name, hire.role == "CustomerService" and "Customer Service" or hire.role)
	text.Parent = label
end

-- In-world prompts (only the owner's client enables them):
--   Shelf: "Launch product" when empty, "Restock <name>" when set to a product
--   Desk:  "Post Job" when empty, "Manage <name>" when someone works there
--   Colourable decor (Couch, Rug): "Colour: <next>" cycles the fabric colour
local function addPrompt(model, entry, data, ownerUserId, def)
	local name, action, object
	if entry.itemId == "Shelf" then
		name = "ShelfAction"
		local skuId = entry.assignedSku or ""
		if skuId ~= "" and data.inventory[skuId] then
			action = "Restock " .. Economy.ProductName(data, skuId)
		else
			action = "Launch product"
		end
		object = "Shelf"
	elseif entry.itemId == "Desk" then
		name = "DeskAction"
		local hire
		for _, h in ipairs(data.hires or {}) do
			if h.deskUid == entry.uid then hire = h end
		end
		action = if hire then "Manage " .. hire.name else "Post Job"
		object = "Desk"
		-- Packers don't sit: they walk the floor packing and unloading (client WarehouseActivity)
		if hire and hire.role ~= "Packer" then addStaff(model, hire) end
	elseif def and def.colorable then
		-- Couch / Rug: each press switches to the next fabric colour
		name = "ColorAction"
		local next = (entry.color or 1) % #Constants.FABRIC_COLORS + 1
		action = "Colour: " .. Constants.FABRIC_COLORS[next].name
		object = def.name
	else
		return
	end
	local anchor = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	if not anchor then return end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = name
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("OwnerUserId", ownerUserId)
	prompt:SetAttribute("ItemUid", entry.uid)
	prompt.Parent = anchor
end

local function itemModel(entry, def, ownerUserId)
	local folder = ServerStorage:FindFirstChild("StationModels")
	-- Upgraded Shelves have their own models (Shelf_2 Metal, Shelf_3 Pallet Rack)
	local level = entry.level or 1
	local template = folder and ((entry.itemId == "Shelf" and level > 1 and folder:FindFirstChild("Shelf_" .. level))
		or folder:FindFirstChild(entry.itemId))
	if template then
		local clone = template:Clone()
		if entry.itemId == "OpsComputer" and not clone:FindFirstChildWhichIsA("ProximityPrompt", true) then
			local prompt = opsComputerModel(def, ownerUserId):FindFirstChildWhichIsA("ProximityPrompt", true)
			if prompt then prompt.Parent = clone.PrimaryPart or clone:FindFirstChildWhichIsA("BasePart") end
		end
		local prompt = clone:FindFirstChildWhichIsA("ProximityPrompt", true)
		if prompt then prompt:SetAttribute("OwnerUserId", ownerUserId) end
		return clone
	end
	if entry.itemId == "Shelf" then return shelfModel(entry, def) end
	if entry.itemId == "OpsComputer" then return opsComputerModel(def, ownerUserId) end
	if entry.itemId == "Desk" then return deskModel(def) end
	local w, d = Grid.Dims(def.footprint, 0)
	local model = Instance.new("Model")
	local block = part(model, "Body", Vector3.new(w * Grid.CELL - 0.4, def.height, d * Grid.CELL - 0.4), CFrame.new(0, def.height / 2, 0), def.color)
	if def.neon then block.Material = Enum.Material.Neon end
	block.PivotOffset = block.CFrame:Inverse() -- pivot at the base centre (WorldPivot is ignored with a PrimaryPart)
	model.PrimaryPart = block
	model.WorldPivot = CFrame.new(0, 0, 0)

	local label = Instance.new("BillboardGui")
	label.Size = UDim2.new(0, 120, 0, 24)
	label.StudsOffset = Vector3.new(0, def.height / 2 + 1.5, 0)
	label.MaxDistance = 60
	label.Parent = block
	local text = Instance.new("TextLabel")
	text.Size = UDim2.new(1, 0, 1, 0)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBold
	text.TextScaled = true
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextStrokeTransparency = 0.5
	text.Text = def.name
	text.Parent = label
	return model
end

local lastLayout = {} -- [userId] = { [uid] = "cell/rotation" } from the last redraw

-- Moves any character standing inside `box` ({ cframe, size }) just outside its nearest side
local function nudgeOut(box)
	local cf, size = box[1], box[2]
	for _, other in ipairs(Players:GetPlayers()) do
		local root = other.Character and other.Character:FindFirstChild("HumanoidRootPart")
		if root then
			local p = cf:PointToObjectSpace(root.Position)
			local half = size / 2
			if math.abs(p.X) < half.X + 0.5 and math.abs(p.Z) < half.Z + 0.5 and p.Y < half.Y + 1 and p.Y > -half.Y - 3 then
				-- Shortest way out along X or Z (the item's own axes), plus room for the body
				local outX, outZ = half.X + 2 - math.abs(p.X), half.Z + 2 - math.abs(p.Z)
				local offset = if outX < outZ
					then Vector3.new(if p.X >= 0 then outX else -outX, 0, 0)
					else Vector3.new(0, 0, if p.Z >= 0 then outZ else -outZ)
				local target = root.Position + cf:VectorToWorldSpace(offset)
				other.Character:PivotTo(CFrame.new(target) * (other.Character:GetPivot() - other.Character:GetPivot().Position))
			end
		end
	end
end

-- Redraws every placed station/decor item for the player
function FacilityService.RenderLayout(player)
	local data = DataService.Get(player)
	local model = playerModel[player.UserId]
	local buildArea = getBuildArea(player)
	if not data or not model or not buildArea then return end

	local old = model:FindFirstChild("Items")
	if old then old:Destroy() end
	local folder = Instance.new("Folder")
	folder.Name = "Items"
	local boxes = {} -- { cframe, size } per item
	local layout = Economy.Layout(data)
	local stationModels = ServerStorage:FindFirstChild("StationModels")
	for index, entry in ipairs(data.placed) do
		local def = BuildRules.Item(entry.itemId)
		local x, z = Grid.Parse(entry.cell)
		if def and x then
			-- Conveyors follow their chain: straight along their neighbours, a junction where the
			-- chain turns or branches; status lights glow when the chain reaches a Packing Table
			local rotation, conveyor, m = entry.rotation, nil, nil
			if entry.itemId == "Conveyor" then
				conveyor = layout.conveyors[entry.cell]
				local alongX = conveyor ~= nil and (conveyor.e or conveyor.w)
				local alongZ = conveyor ~= nil and (conveyor.n or conveyor.s)
				local junction = alongX and alongZ and stationModels and stationModels:FindFirstChild("Conveyor_Junction")
				if junction then m = junction:Clone() end
				rotation = if alongX and not alongZ then 1 elseif alongZ then 0 else entry.rotation
			end
			m = m or itemModel(entry, def, player.UserId)
			if conveyor then
				for _, d in ipairs(m:GetDescendants()) do
					if d:IsA("BasePart") and d:GetAttribute("Paint") == "status" then
						d.Color = if conveyor.linked then ArtKit.ACCENT else ArtKit.CHARCOAL
					end
				end
				m:SetAttribute("Linked", conveyor.linked)
			end
			m.Name = entry.itemId
			-- Colourable decor: parts tagged Paint = "fabric" take the chosen fabric colour
			local fabric = entry.color and Constants.FABRIC_COLORS[entry.color]
			if fabric then
				for _, d in ipairs(m:GetDescendants()) do
					if d:IsA("BasePart") and d:GetAttribute("Paint") == "fabric" then d.Color = fabric.color end
				end
			end
			m:SetAttribute("ItemUid", entry.uid)
			m:SetAttribute("ItemId", entry.itemId)
			-- On top of the floor tiles (a Rug at BuildArea height would be hidden inside them)
			m:PivotTo(Grid.FootprintCFrame(buildArea, data.facilityTier, def.footprint, x, z, rotation) * CFrame.new(0, TILE_THICKNESS, 0))
			addPrompt(m, entry, data, player.UserId, def)
			m.Parent = folder
			boxes[index] = { m:GetBoundingBox() }
		end
	end
	-- One solid, invisible box per item: open racks (Shelf) and desks have gaps a character
	-- could walk into and get wedged in. Kept out of the item models so highlights, shelf
	-- stock and Build's click raycast (CanQuery off) only see the real parts.
	local colliders = Instance.new("Folder")
	colliders.Name = "Colliders"
	for _, box in pairs(boxes) do
		local c = Instance.new("Part")
		c.Name = "Collider"
		c.Anchored, c.CanCollide, c.CanQuery, c.CanTouch = true, true, false, false
		c.Transparency = 1
		c.CFrame, c.Size = box[1], box[2]
		c.Parent = colliders
	end
	colliders.Parent = folder
	folder.Parent = model

	-- Someone standing where an item was just placed or moved to (not every redraw: hiring
	-- or restocking redraws too) is nudged out of it by the shortest way, not teleported away
	local before = lastLayout[player.UserId] or {}
	local now = {}
	for i, entry in ipairs(data.placed) do
		now[entry.uid] = entry.cell .. "/" .. tostring(entry.rotation)
		if before[entry.uid] ~= now[entry.uid] and boxes[i] then
			nudgeOut(boxes[i])
		end
	end
	lastLayout[player.UserId] = now
end

-- Paint + brand sign ---------------------------------------------------------

function FacilityService.ApplyCustomization(player)
	local data = DataService.Get(player)
	local model = playerModel[player.UserId]
	if not data or not model then return end

	-- VIP Brand Pack: black-and-gold trim around the building's exterior (every tier)
	local oldTrim = model:FindFirstChild("VIPTrim")
	if oldTrim then oldTrim:Destroy() end
	if data.gamepasses.VIPBrandPack then
		local trim = Instance.new("Model")
		trim.Name = "VIPTrim"
		local cf, size = model:GetBoundingBox()
		local gold, black = Color3.fromRGB(212, 175, 55), Color3.fromRGB(17, 17, 17)
		local w, h, d = size.X, size.Y, size.Z
		local function band(name, bandSize, offset, color)
			local p = Instance.new("Part")
			p.Name = name
			p.Anchored, p.CanCollide, p.CanQuery = true, false, false
			p.Size = bandSize
			p.CFrame = cf * CFrame.new(offset)
			p.Color = color
			p.Material = if color == gold then Enum.Material.Metal else Enum.Material.SmoothPlastic
			p.Parent = trim
		end
		for _, side in ipairs({ -1, 1 }) do
			-- Gold roofline and black base band on all four sides
			band("GoldFront", Vector3.new(w + 0.6, 0.8, 0.4), Vector3.new(0, h / 2 - 0.4, side * (d / 2 + 0.2)), gold)
			band("GoldSide", Vector3.new(0.4, 0.8, d + 0.6), Vector3.new(side * (w / 2 + 0.2), h / 2 - 0.4, 0), gold)
			band("BlackFront", Vector3.new(w + 0.6, 1.2, 0.4), Vector3.new(0, -h / 2 + 0.6, side * (d / 2 + 0.2)), black)
			band("BlackSide", Vector3.new(0.4, 1.2, d + 0.6), Vector3.new(side * (w / 2 + 0.2), -h / 2 + 0.6, 0), black)
		end
		trim.Parent = model
	end

	local wallColor = Constants.PAINT_COLORS[data.paint.walls].color
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and (d.Name:sub(1, 4) == "Wall" or d:GetAttribute("Paint") == "walls") then
			d.Color = wallColor
		end
	end
	for key, tile in pairs(tileParts[player.UserId] or {}) do
		styleTile(tile, data.tiles[key] or 0, data)
	end

	local sign = model:FindFirstChild("Sign", true)
	if sign and sign:IsA("BasePart") then
		local gui = sign:FindFirstChild("BrandGui") or Instance.new("SurfaceGui")
		gui.Name = "BrandGui"
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.Parent = sign
		local text = gui:FindFirstChild("Text") or Instance.new("TextLabel")
		text.Name = "Text"
		text.Size = UDim2.new(1, 0, 1, 0)
		text.BackgroundTransparency = 1
		local style = Constants.SIGN_STYLES[data.signStyle] or Constants.SIGN_STYLES[1]
		text.Font = Enum.Font[style.font]
		text.TextScaled = true
		text.TextColor3 = style.text
		text.Text = if data.brandName ~= "" then data.brandName else Constants.TIER_NAMES[data.facilityTier]
		sign.Color = style.back
		sign.Material = if style.neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
		text.Parent = gui
	end
end

-- Plots ----------------------------------------------------------------------

-- Puts the character on the plot, in front of the building
local function spawnAtPlot(player, character)
	local plot = playerPlot[player.UserId]
	if not plot then return end
	local root = character:WaitForChild("HumanoidRootPart", 5)
	if not root or playerPlot[player.UserId] ~= plot then return end
	local spot = plotTop(plot) * CFrame.new(0, 4, -plot.Size.Z / 2 + 6)
	character:PivotTo(CFrame.lookAt(spot.Position, plotTop(plot).Position * Vector3.new(1, 0, 1) + Vector3.new(0, spot.Y, 0)))
end

function FacilityService.Assign(player)
	initPlots()
	for plot, owner in pairs(plots) do
		if not owner and plot.Parent then
			plots[plot] = player
			playerPlot[player.UserId] = plot
			plot:SetAttribute("OwnerUserId", player.UserId) -- lets the client find its own facility

			player.CharacterAdded:Connect(function(character)
				spawnAtPlot(player, character)
			end)
			if player.Character then
				task.spawn(spawnAtPlot, player, player.Character)
			end
			return plot
		end
	end
	warn("[FacilityService] No free plot for", player.Name)
	return nil
end

function FacilityService.Release(player)
	lastLayout[player.UserId] = nil
	local plot = playerPlot[player.UserId]
	if plot then
		plots[plot] = false
		plot:SetAttribute("OwnerUserId", nil)
	end
	playerPlot[player.UserId] = nil
	tileParts[player.UserId] = nil
	if playerModel[player.UserId] then
		playerModel[player.UserId]:Destroy()
		playerModel[player.UserId] = nil
	end
end

-- Builds the tier's facility on the player's plot and draws their grid
function FacilityService.SetTier(player, tier)
	local plot = playerPlot[player.UserId]
	local data = DataService.Get(player)
	if not plot or not data then return end

	local folder = ServerStorage:FindFirstChild("PlayerFacilityModels")
	local template = folder and folder:FindFirstChild(Constants.TIER_NAMES[tier])
	if template and not (template:FindFirstChild("BuildArea", true) and template:FindFirstChild("Dock", true)) then
		warn("[FacilityService] Model", template.Name, "has no BuildArea/Dock part, using placeholder")
		template = nil
	end
	local model = if template then template:Clone() else buildPlaceholder(tier)

	if playerModel[player.UserId] then playerModel[player.UserId]:Destroy() end
	model:PivotTo(plotTop(plot))
	model.Parent = plot
	playerModel[player.UserId] = model

	renderTiles(player, data)
	FacilityService.RenderLayout(player)
	FacilityService.ApplyCustomization(player)
end

return FacilityService
