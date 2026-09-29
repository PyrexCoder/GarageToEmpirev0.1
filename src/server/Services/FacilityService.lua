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
-- Station/decor models: ServerStorage/StationModels/<itemId> (pivot at base centre), else a placeholder block.
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local Grid = require(ReplicatedStorage.Shared.Grid)
local BuildRules = require(ReplicatedStorage.Shared.BuildRules)
local Economy = require(ReplicatedStorage.Shared.Economy)
local DataService = require(script.Parent.DataService)

local PLACEHOLDER_PLOT_COUNT = 6
local PLACEHOLDER_PLOT_SIZE = Vector3.new(100, 1, 100)
local PLACEHOLDER_WALL_HEIGHT = { 12, 16, 22, 30 }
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

-- Placeholder buildings (Phase 8 art pass) ------------------------------------------
-- Open-fronted building sized to the tier's grid, with BuildArea, Dock, Sign and the
-- attachments other systems use. Built at the origin, pivot at base centre, front -Z.
-- Every tier shares the shell (paintable Wall* parts, front header beam carrying the brand
-- Sign, wall cap, concrete apron where the van parks) and gets its own dressing:
--   Garage       brick, rolled-up garage door, side windows, porch light
--   Storage Unit ribbed steel, orange roll-up door, wall ribs, yellow bollards
--   Warehouse    concrete panels, steel columns, roof trusses with high-bay lights, dock bumpers
--   HQ           glass curtain wall with mullions over a low base, parapet, lit entrance canopy, planters
-- Decorative parts are never named "Wall…" (those take the wall paint) or "Sign". Overhead
-- pieces don't collide and aren't raycast (CanQuery off), so the camera doesn't snap to them.
local FACILITY_LOOK = {
	{ wall = Enum.Material.Brick, trim = Color3.fromRGB(51, 65, 85), accent = Color3.fromRGB(250, 204, 21) },
	{ wall = Enum.Material.Metal, trim = Color3.fromRGB(71, 85, 105), accent = Color3.fromRGB(234, 88, 12) },
	{ wall = Enum.Material.Concrete, trim = Color3.fromRGB(71, 85, 105), accent = Color3.fromRGB(250, 204, 21) },
	{ wall = Enum.Material.SmoothPlastic, trim = Color3.fromRGB(17, 24, 39), accent = Color3.fromRGB(56, 189, 248) },
}
local APRON_LENGTH = 10

-- Non-structural dressing: optional collision, never raycast
local function deco(model, name, size, cframe, color, material, collide)
	local p = part(model, name, size, cframe, color)
	p.Material = material or Enum.Material.SmoothPlastic
	p.CanCollide = collide == true
	p.CanQuery = false
	p.CanTouch = false
	return p
end

-- Evenly spaced positions from -half to half (inclusive ends), about `step` apart
local function spaced(half, step)
	local count = math.max(1, math.floor(half * 2 / step))
	local out = {}
	for i = 0, count do
		table.insert(out, -half + i * (half * 2 / count))
	end
	return out
end

local function dressGarage(model, w, d, h, look)
	-- Rolled-up door drum under the header, porch light, two windows per side wall
	local drum = deco(model, "DoorRoll", Vector3.new(w - 3, 1.8, 1.8), CFrame.new(0, h - 1.4, -d / 2 + 1.6), look.trim, Enum.Material.Metal)
	drum.Shape = Enum.PartType.Cylinder
	deco(model, "PorchLight", Vector3.new(3, 0.4, 0.6), CFrame.new(0, h - 2.6, -d / 2 + 1.2), Color3.fromRGB(254, 243, 199), Enum.Material.Neon)
	for _, side in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -d / 5, d / 5 }) do
			local x = side * (w / 2 + 0.05)
			deco(model, "WindowFrame", Vector3.new(0.3, 4.4, 6.4), CFrame.new(x, h * 0.55 + 1, z), Color3.fromRGB(255, 255, 255))
			deco(model, "Window", Vector3.new(0.35, 3.6, 5.6), CFrame.new(x, h * 0.55 + 1, z), Color3.fromRGB(125, 211, 252), Enum.Material.Glass).Transparency = 0.2
		end
	end
end

local function dressStorage(model, w, d, h, look)
	-- Orange roll-up door band, vertical ribs outside the side/back walls, yellow bollards
	deco(model, "DoorRoll", Vector3.new(w - 3, 3.2, 0.5), CFrame.new(0, h - 1.8, -d / 2 + 1.3), look.accent, Enum.Material.Metal)
	for _, z in ipairs(spaced(d / 2 - 1, 10)) do
		for _, side in ipairs({ -1, 1 }) do
			deco(model, "Rib", Vector3.new(0.5, h, 0.8), CFrame.new(side * (w / 2 + 0.2), h / 2 + 1, z), look.trim, Enum.Material.Metal)
		end
	end
	for _, x in ipairs(spaced(w / 2 - 1, 10)) do
		deco(model, "Rib", Vector3.new(0.8, h, 0.5), CFrame.new(x, h / 2 + 1, d / 2 + 0.2), look.trim, Enum.Material.Metal)
	end
	for _, x in ipairs({ -w / 2 + 2, w / 2 - 2 }) do
		local post = deco(model, "Bollard", Vector3.new(3, 1.2, 1.2), CFrame.new(x, 2.5, -d / 2 - 1.5) * CFrame.Angles(0, 0, math.rad(90)), look.accent, Enum.Material.SmoothPlastic, true)
		post.Shape = Enum.PartType.Cylinder
	end
end

local function dressWarehouse(model, w, d, h, look)
	-- Panel joints outside, steel columns inside the wall margin, trusses + high-bay lights, dock bumpers
	for _, z in ipairs(spaced(d / 2, 8)) do
		for _, side in ipairs({ -1, 1 }) do
			deco(model, "PanelJoint", Vector3.new(0.2, h, 0.3), CFrame.new(side * (w / 2 + 0.05), h / 2 + 1, z), look.trim)
		end
	end
	for _, x in ipairs(spaced(w / 2, 8)) do
		deco(model, "PanelJoint", Vector3.new(0.3, h, 0.2), CFrame.new(x, h / 2 + 1, d / 2 + 0.05), look.trim)
	end
	local steel = Color3.fromRGB(30, 64, 175)
	for _, z in ipairs(spaced(d / 2 - 3, 16)) do
		for _, side in ipairs({ -1, 1 }) do
			deco(model, "Column", Vector3.new(1.4, h, 1.4), CFrame.new(side * (w / 2 - 1.8), h / 2 + 1, z), steel, Enum.Material.Metal, true)
		end
		deco(model, "Truss", Vector3.new(w - 2, 1, 0.6), CFrame.new(0, h + 0.2, z), steel, Enum.Material.Metal)
		deco(model, "TrussWeb", Vector3.new(w - 2, 0.3, 0.3), CFrame.new(0, h - 1.4, z), steel, Enum.Material.Metal)
		deco(model, "HighBayLight", Vector3.new(3, 0.3, 1.2), CFrame.new(0, h - 1.8, z), Color3.fromRGB(254, 249, 195), Enum.Material.Neon)
	end
	deco(model, "RidgeBeam", Vector3.new(0.6, 1, d - 2), CFrame.new(0, h + 0.4, 0), steel, Enum.Material.Metal)
	-- Rubber bumpers either side of the Dock and a striped threshold
	local _, dockStart = Grid.DockCells(3)
	local areaW = Grid.Size(3) * Grid.CELL
	local dockX = (dockStart + Constants.DOCK_WIDTH / 2) * Grid.CELL - areaW / 2
	for _, side in ipairs({ -1, 1 }) do
		local x = dockX + side * (Constants.DOCK_WIDTH * Grid.CELL / 2 + 0.8)
		deco(model, "DockBumper", Vector3.new(1.2, 2.4, 0.8), CFrame.new(x, 2.2, -d / 2 - 0.4), Color3.fromRGB(17, 17, 17), Enum.Material.Rubber, true)
		deco(model, "SafetyPost", Vector3.new(0.8, 5, 0.8), CFrame.new(x + side * 1.6, 3.5, -d / 2 - 0.6), look.accent, Enum.Material.SmoothPlastic, true)
	end
end

local function dressHQ(model, w, d, h, look, walls)
	-- Walls become a 5-stud base (still paintable); glass curtain wall above with mullions
	local base = 5
	for _, wall in ipairs(walls) do
		local size, cf = wall.Size, wall.CFrame
		local vertical = size.Y
		wall.Size = Vector3.new(size.X, base, size.Z)
		wall.CFrame = CFrame.new(cf.Position.X, base / 2 + 1, cf.Position.Z)
		local glass = deco(model, "Glass", Vector3.new(size.X, vertical - base, size.Z), CFrame.new(cf.Position.X, base + 1 + (vertical - base) / 2, cf.Position.Z),
			Color3.fromRGB(125, 211, 252), Enum.Material.Glass, true)
		glass.Transparency = 0.45
	end
	local metal = Color3.fromRGB(30, 41, 59)
	for _, z in ipairs(spaced(d / 2, 6)) do
		for _, side in ipairs({ -1, 1 }) do
			deco(model, "Mullion", Vector3.new(1.2, h - base, 0.4), CFrame.new(side * (w / 2 - 0.5), base + 1 + (h - base) / 2, z), metal, Enum.Material.Metal)
		end
	end
	for _, x in ipairs(spaced(w / 2, 6)) do
		deco(model, "Mullion", Vector3.new(0.4, h - base, 1.2), CFrame.new(x, base + 1 + (h - base) / 2, d / 2 - 0.5), metal, Enum.Material.Metal)
	end
	for y = base + 1 + 8, h, 8 do
		for _, side in ipairs({ -1, 1 }) do
			deco(model, "Transom", Vector3.new(1.2, 0.4, d), CFrame.new(side * (w / 2 - 0.5), y, 0), metal, Enum.Material.Metal)
		end
		deco(model, "Transom", Vector3.new(w, 0.4, 1.2), CFrame.new(0, y, d / 2 - 0.5), metal, Enum.Material.Metal)
	end
	-- Parapet around the top
	for _, side in ipairs({ -1, 1 }) do
		deco(model, "Parapet", Vector3.new(1.4, 2, d + 1.4), CFrame.new(side * (w / 2 - 0.3), h + 2, 0), look.trim, Enum.Material.Metal)
	end
	deco(model, "Parapet", Vector3.new(w + 1.4, 2, 1.4), CFrame.new(0, h + 2, d / 2 - 0.3), look.trim, Enum.Material.Metal)
	-- Entrance canopy over the open front with a light strip under its edge
	deco(model, "Canopy", Vector3.new(w + 2, 1, 6), CFrame.new(0, h - 4, -d / 2 - 2.4), look.trim, Enum.Material.Metal)
	deco(model, "CanopyLight", Vector3.new(w, 0.3, 0.5), CFrame.new(0, h - 4.6, -d / 2 - 5.1), look.accent, Enum.Material.Neon)
	-- Planters at the front corners of the apron (clear of the van path)
	for _, side in ipairs({ -1, 1 }) do
		local x = side * (w / 2 - 4)
		deco(model, "Planter", Vector3.new(5, 2.4, 5), CFrame.new(x, 2.2, -d / 2 - APRON_LENGTH + 3.5), Color3.fromRGB(226, 232, 240), Enum.Material.Concrete, true)
		local bush = deco(model, "Bush", Vector3.new(4.4, 4.4, 4.4), CFrame.new(x, 4.6, -d / 2 - APRON_LENGTH + 3.5), Color3.fromRGB(34, 139, 34), Enum.Material.Grass)
		bush.Shape = Enum.PartType.Ball
	end
end

local function buildPlaceholder(tier)
	local cols, rows = Grid.Size(tier)
	local cell = Grid.CELL
	local areaW, areaD = cols * cell, rows * cell
	local width, depth = areaW + 8, areaD + 8
	local height = PLACEHOLDER_WALL_HEIGHT[tier] or 12
	local look = FACILITY_LOOK[tier] or FACILITY_LOOK[1]
	local wallColor = Color3.fromRGB(241, 245, 249)
	local wall = 1

	local model = Instance.new("Model")
	model.Name = Constants.TIER_NAMES[tier] .. " (placeholder)"

	local floor = part(model, "Floor", Vector3.new(width, 1, depth), CFrame.new(0, 0.5, 0), Color3.fromRGB(71, 85, 105))
	floor.Material = Enum.Material.Concrete
	local walls = {
		part(model, "WallBack", Vector3.new(width, height, wall), CFrame.new(0, height / 2 + 1, depth / 2 - wall / 2), wallColor),
		part(model, "WallLeft", Vector3.new(wall, height, depth), CFrame.new(-width / 2 + wall / 2, height / 2 + 1, 0), wallColor),
		part(model, "WallRight", Vector3.new(wall, height, depth), CFrame.new(width / 2 - wall / 2, height / 2 + 1, 0), wallColor),
	}
	for _, w in ipairs(walls) do w.Material = look.wall end

	-- Shared shell: front posts + header beam (carries the Sign), wall cap, apron, base kerb
	for _, side in ipairs({ -1, 1 }) do
		deco(model, "FrontPost", Vector3.new(1.4, height, 1.4), CFrame.new(side * (width / 2 - 0.7), height / 2 + 1, -depth / 2 + 0.7), look.trim, Enum.Material.Metal, true)
		deco(model, "Cap", Vector3.new(1.4, 0.6, depth + 0.4), CFrame.new(side * (width / 2 - 0.5), height + 1.3, 0), look.trim, Enum.Material.Metal)
		deco(model, "Kerb", Vector3.new(0.6, 1, depth), CFrame.new(side * (width / 2 + 0.3), 1.5, 0), Color3.fromRGB(100, 116, 139), Enum.Material.Concrete)
	end
	deco(model, "Cap", Vector3.new(width + 0.4, 0.6, 1.4), CFrame.new(0, height + 1.3, depth / 2 - 0.5), look.trim, Enum.Material.Metal)
	deco(model, "HeaderBeam", Vector3.new(width, 2, 1.4), CFrame.new(0, height, -depth / 2 + 0.7), look.trim, Enum.Material.Metal)
	local apron = part(model, "Apron", Vector3.new(width, 1, APRON_LENGTH), CFrame.new(0, 0.5, -depth / 2 - APRON_LENGTH / 2), Color3.fromRGB(148, 163, 184))
	apron.Material = Enum.Material.Concrete

	if tier == 1 then dressGarage(model, width, depth, height, look)
	elseif tier == 2 then dressStorage(model, width, depth, height, look)
	elseif tier == 3 then dressWarehouse(model, width, depth, height, look)
	else dressHQ(model, width, depth, height, look, walls) end

	local buildArea = part(model, "BuildArea", Vector3.new(areaW, 0.2, areaD), CFrame.new(0, 1.1, 0), Color3.new(1, 1, 1))
	buildArea.Transparency = 1
	buildArea.CanCollide = false
	buildArea.CanQuery = false

	local _, dockStart = Grid.DockCells(tier)
	local dockX = (dockStart + Constants.DOCK_WIDTH / 2) * cell - areaW / 2
	local dockZ = -areaD / 2 - cell / 2
	local dock = part(model, "Dock", Vector3.new(Constants.DOCK_WIDTH * cell, 0.4, cell), CFrame.new(dockX, 1.2, dockZ), look.accent)
	dock.Material = Enum.Material.DiamondPlate

	-- Brand sign sits on the header beam (bigger with a lit border at HQ)
	local signW = math.min(width * (if tier == 4 then 0.7 else 0.6), if tier == 4 then 52 else 40)
	local signH = if tier == 4 then 7 else 5
	part(model, "Sign", Vector3.new(signW, signH, 0.6), CFrame.new(0, height + 1 + signH / 2, -depth / 2 + 0.4), Color3.fromRGB(15, 23, 42))
	if tier == 4 then
		deco(model, "SignGlow", Vector3.new(signW + 1, signH + 1, 0.3), CFrame.new(0, height + 1 + signH / 2, -depth / 2 + 0.8), look.accent, Enum.Material.Neon)
	end

	local function attach(name, position)
		local a = Instance.new("Attachment")
		a.Name = name
		a.CFrame = CFrame.lookAt(position, position + Vector3.new(0, 0, 1))
		a.Parent = floor
	end
	attach("EntryPoint", Vector3.new(0, 0.5, -depth / 2 + 1))
	attach("VanDock", Vector3.new(dockX, 0.5, -depth / 2 - 8))
	attach("VanSpawn", Vector3.new(dockX, 0.5, -depth / 2 - 60))

	model.PrimaryPart = floor
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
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
local function addPrompt(model, entry, data, ownerUserId)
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
		if hire then addStaff(model, hire) end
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
	local template = folder and folder:FindFirstChild(entry.itemId)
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
	for _, entry in ipairs(data.placed) do
		local def = BuildRules.Item(entry.itemId)
		local x, z = Grid.Parse(entry.cell)
		if def and x then
			local m = itemModel(entry, def, player.UserId)
			m.Name = entry.itemId
			m:SetAttribute("ItemUid", entry.uid)
			m:SetAttribute("ItemId", entry.itemId)
			m:PivotTo(Grid.FootprintCFrame(buildArea, data.facilityTier, def.footprint, x, z, entry.rotation))
			addPrompt(m, entry, data, player.UserId)
			m.Parent = folder
			table.insert(boxes, { m:GetBoundingBox() })
		end
	end
	-- One solid, invisible box per item: open racks (Shelf) and desks have gaps a character
	-- could walk into and get wedged in. Kept out of the item models so highlights, shelf
	-- stock and Build's click raycast (CanQuery off) only see the real parts.
	local colliders = Instance.new("Folder")
	colliders.Name = "Colliders"
	for _, box in ipairs(boxes) do
		local c = Instance.new("Part")
		c.Name = "Collider"
		c.Anchored, c.CanCollide, c.CanQuery, c.CanTouch = true, true, false, false
		c.Transparency = 1
		c.CFrame, c.Size = box[1], box[2]
		c.Parent = colliders
	end
	colliders.Parent = folder
	folder.Parent = model

	-- Anyone standing where an item now is (e.g. a Shelf placed on top of them) goes out
	-- to the front of the plot
	local plot = playerPlot[player.UserId]
	if not plot then return end
	for _, other in ipairs(Players:GetPlayers()) do
		local root = other.Character and other.Character:FindFirstChild("HumanoidRootPart")
		if root then
			for _, box in ipairs(boxes) do
				local p = box[1]:PointToObjectSpace(root.Position)
				local half = box[2] / 2 + Vector3.new(1, 2.5, 1) -- body around the root
				if math.abs(p.X) < half.X and math.abs(p.Y) < half.Y and math.abs(p.Z) < half.Z then
					local spot = plotTop(plot) * CFrame.new(0, 4, -plot.Size.Z / 2 + 6)
					other.Character:PivotTo(CFrame.lookAt(spot.Position, plotTop(plot).Position * Vector3.new(1, 0, 1) + Vector3.new(0, spot.Y, 0)))
					break
				end
			end
		end
	end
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
