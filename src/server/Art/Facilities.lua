-- Facility buildings, one per tier, built in code (Phase 8 art pass).
--   Facilities.Build(tier) -> Model named Constants.TIER_NAMES[tier]
-- Contract used by FacilityService / ShippingController (keep it when editing):
--   * pivot at the centre of the base, front (the open side) facing −Z
--   * `BuildArea` part: (columns × 4) × (rows × 4) from Constants.GRID_SIZES, top at y = 1.2
--   * `Dock` part centred on the BuildArea's front edge (DOCK_WIDTH cells)
--   * `Wall…` parts take the player's wall paint; nothing else is named Wall… or Sign
--   * `Sign` part with a `BrandGui` SurfaceGui on its Front face (brand name)
--   * `EntryPoint`, `VanDock` (on the apron), `VanSpawn` Attachments on the Floor
-- The grid sits inside a 4-stud margin (1-stud walls + 3 studs): wall dressing stays in it.
-- Style: soft white walls, light oak, matte black steel, the blue accent on the Dock and sign glow.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local Grid = require(ReplicatedStorage.Shared.Grid)
local Kit = require(script.Parent.ArtKit)

local WALL_HEIGHT = { 12, 16, 22, 30 }
local APRON_LENGTH = 10
local MARGIN = 4 -- studs between the grid and the outside of the walls

local Facilities = {}

-- Shared shell ----------------------------------------------------------------------------
-- Floor, three paintable walls (optionally only `wallHeight` tall), wall cap, black front portal
-- with the header beam, apron with van bay lines, BuildArea, Dock, Sign, attachments.
local function shell(m, tier, s)
	local W, D, H = s.W, s.D, s.H
	local wallH = s.wallHeight or H
	local floor = Kit.box(m, "Floor", Vector3.new(W, 1, D), CFrame.new(0, 0.5, 0), Kit.CONCRETE, Kit.Concrete)
	local walls = {
		-- Back wall fits between the side walls (overlapping ends would share faces and flicker)
		Kit.box(m, "WallBack", Vector3.new(W - 2, wallH, 1), CFrame.new(0, wallH / 2 + 1, D / 2 - 0.5), Kit.WHITE, Kit.Plaster),
		Kit.box(m, "WallLeft", Vector3.new(1, wallH, D), CFrame.new(-W / 2 + 0.5, wallH / 2 + 1, 0), Kit.WHITE, Kit.Plaster),
		Kit.box(m, "WallRight", Vector3.new(1, wallH, D), CFrame.new(W / 2 - 0.5, wallH / 2 + 1, 0), Kit.WHITE, Kit.Plaster),
	}
	-- Black plinth along the outside foot of the walls
	for _, side in ipairs({ -1, 1 }) do
		Kit.deco(m, "Plinth", Vector3.new(0.3, 0.8, D), CFrame.new(side * (W / 2 + 0.15), 1.4, 0), Kit.BLACK)
	end
	Kit.deco(m, "Plinth", Vector3.new(W + 0.6, 0.8, 0.3), CFrame.new(0, 1.4, D / 2 + 0.15), Kit.BLACK)
	-- Thin black coping on top of the walls (HQ draws its own roof edge)
	if not s.noCap then
		for _, side in ipairs({ -1, 1 }) do
			Kit.deco(m, "Coping", Vector3.new(1.3, 0.35, D + 0.3), CFrame.new(side * (W / 2 - 0.5), H + 1.17, 0.15), Kit.BLACK)
		end
		Kit.deco(m, "Coping", Vector3.new(W + 0.3, 0.35, 1.3), CFrame.new(0, H + 1.17, D / 2 - 0.5), Kit.BLACK)
	end
	-- Front portal: two posts and the header beam the sign sits on. They stand 0.05 proud of the
	-- wall faces so no two faces share a plane (coplanar faces flicker)
	for _, side in ipairs({ -1, 1 }) do
		Kit.box(m, "PortalPost", Vector3.new(1.3, H, 1.3), CFrame.new(side * (W / 2 - 0.6), H / 2 + 1, -D / 2 + 0.6), Kit.BLACK)
	end
	Kit.box(m, "HeaderBeam", Vector3.new(W + 0.1, 1.6, 1.3), CFrame.new(0, H + 0.2, -D / 2 + 0.6), Kit.BLACK, Kit.Smooth, { query = false })

	-- Apron (where the van parks) with two white bay lines either side of the Dock
	Kit.box(m, "Apron", Vector3.new(W, 1, APRON_LENGTH), CFrame.new(0, 0.5, -D / 2 - APRON_LENGTH / 2), Kit.STONE, Kit.Concrete)
	local cols, rows = Grid.Size(tier)
	local areaW, areaD = cols * Grid.CELL, rows * Grid.CELL
	local _, dockStart = Grid.DockCells(tier)
	local dockX = (dockStart + Constants.DOCK_WIDTH / 2) * Grid.CELL - areaW / 2
	local bay = Constants.DOCK_WIDTH * Grid.CELL / 2 + 1.5
	for _, side in ipairs({ -1, 1 }) do
		Kit.deco(m, "BayLine", Vector3.new(0.35, 0.04, APRON_LENGTH - 1), CFrame.new(dockX + side * bay, 1.02, -D / 2 - APRON_LENGTH / 2), Kit.WHITE, Kit.Smooth, { shadow = false })
	end

	local buildArea = Kit.box(m, "BuildArea", Vector3.new(areaW, 0.2, areaD), CFrame.new(0, 1.1, 0), Color3.new(1, 1, 1), Kit.Smooth,
		{ collide = false, query = false, transparency = 1 })
	buildArea.CastShadow = false

	-- Dock: the one accent colour, with a black rubber edge facing the van
	Kit.box(m, "Dock", Vector3.new(Constants.DOCK_WIDTH * Grid.CELL, 0.4, Grid.CELL),
		CFrame.new(dockX, 1.2, -areaD / 2 - Grid.CELL / 2), Kit.ACCENT, Kit.Smooth)
	Kit.deco(m, "DockEdge", Vector3.new(Constants.DOCK_WIDTH * Grid.CELL, 0.5, 0.4), CFrame.new(dockX, 1.25, -D / 2 + 0.2), Kit.BLACK, Kit.Rubber)

	-- Sign on the header beam; FacilityService.ApplyCustomization restyles it with the brand
	local signW = math.min(W * (s.signShare or 0.55), s.signMax or 36)
	local signH = s.signHeight or 4.5
	local sign = Kit.box(m, "Sign", Vector3.new(signW, signH, 0.5), CFrame.new(0, H + 1 + signH / 2, -D / 2 + 0.55), Color3.fromRGB(15, 23, 42), Kit.Smooth, { query = false })
	local gui = Instance.new("SurfaceGui")
	gui.Name = "BrandGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = sign
	local text = Instance.new("TextLabel")
	text.Name = "Text"
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBlack
	text.TextScaled = true
	text.TextColor3 = Color3.new(1, 1, 1)
	text.Text = Constants.TIER_NAMES[tier]
	text.Parent = gui

	local function attach(name, position)
		local a = Instance.new("Attachment")
		a.Name = name
		a.CFrame = CFrame.lookAt(position, position + Vector3.new(0, 0, 1))
		a.Parent = floor
	end
	attach("EntryPoint", Vector3.new(0, 0.5, -D / 2 + 1))
	attach("VanDock", Vector3.new(dockX, 0.5, -D / 2 - 8))
	attach("VanSpawn", Vector3.new(dockX, 0.5, -D / 2 - 60))

	return floor, walls, sign
end

-- A window on a side wall: black frame and glass, on both faces of the wall
local function sideWindow(m, side, W, z, y, w, h)
	-- On both faces of the wall; frame, glass and bar each stand a little further out so no
	-- faces are coplanar (which flickers)
	for _, face in ipairs({ 1, -1 }) do
		local wallFace = side * (W / 2 - 0.5 + face * 0.5)
		local out = side * face
		Kit.deco(m, "WindowFrame", Vector3.new(0.1, h + 0.6, w + 0.6), CFrame.new(wallFace + out * 0.07, y, z), Kit.BLACK)
		Kit.deco(m, "WindowGlass", Vector3.new(0.04, h, w), CFrame.new(wallFace + out * 0.15, y, z), Kit.GLASS, Kit.Glass, { transparency = 0.15, reflectance = 0.1 })
		Kit.deco(m, "WindowBar", Vector3.new(0.06, h, 0.15), CFrame.new(wallFace + out * 0.2, y, z), Kit.BLACK)
	end
end

-- Wall light: black arm with a warm glowing shade, on the front face of a portal post
local function sconce(m, x, y, z)
	Kit.deco(m, "Sconce", Vector3.new(0.5, 0.5, 0.8), CFrame.new(x, y, z - 0.4), Kit.BLACK)
	Kit.deco(m, "SconceGlow", Vector3.new(0.4, 0.15, 0.6), CFrame.new(x, y - 0.3, z - 0.45), Kit.WARM_LIGHT, Kit.Neon)
end

-- Roll-up door housing under the header, with guide rails down both sides of the opening
local function rollDoor(m, W, D, H, housingColor)
	Kit.deco(m, "DoorHousing", Vector3.new(W - 2.6, 1.6, 1.4), CFrame.new(0, H - 1.4, -D / 2 + 1.5), housingColor)
	for _, side in ipairs({ -1, 1 }) do
		Kit.deco(m, "DoorRail", Vector3.new(0.3, H - 1, 0.4), CFrame.new(side * (W / 2 - 1.35), (H - 1) / 2 + 1, -D / 2 + 1.4), Kit.BLACK)
	end
end

-- Vertical light-oak slats on the inside of the back wall (feature wall)
local function slatWall(m, D, width, height, y, step)
	for _, x in ipairs(Kit.spaced(-width / 2, width / 2, step)) do
		Kit.deco(m, "Slat", Vector3.new(step * 0.55, height, 0.35), CFrame.new(x, y, D / 2 - 1.18), Kit.WOOD, Kit.Wood)
	end
	Kit.deco(m, "SlatBacking", Vector3.new(width + step, height, 0.1), CFrame.new(0, y, D / 2 - 1.05), Kit.BLACK)
end

-- Pendant light hanging from `top` down to `y`
local function pendant(m, x, z, top, y)
	Kit.deco(m, "PendantCord", Vector3.new(0.08, top - y, 0.08), CFrame.new(x, (top + y) / 2, z), Kit.BLACK)
	Kit.cyl(m, "PendantShade", 0.7, 2.4, Kit.up(CFrame.new(x, y, z)), Kit.BLACK, Kit.Smooth, { collide = false, query = false })
	Kit.cyl(m, "PendantGlow", 0.1, 2, Kit.up(CFrame.new(x, y - 0.36, z)), Kit.WARM_LIGHT, Kit.Neon, { collide = false, query = false })
end

-- Tiers ------------------------------------------------------------------------------------

-- Garage: bright plaster box, rolled-up door, oak roof joists, two side windows, pegboard
local function garage(m, s)
	local W, D, H = s.W, s.D, s.H
	rollDoor(m, W, D, H, Kit.WHITE)
	for _, side in ipairs({ -1, 1 }) do
		sideWindow(m, side, W, -D / 6, H * 0.55 + 1, 7, 3.6)
		sideWindow(m, side, W, D / 5, H * 0.55 + 1, 7, 3.6)
		sconce(m, side * (W / 2 - 0.6), H - 2, -D / 2)
	end
	for _, z in ipairs(Kit.spaced(-D / 2 + 6, D / 2 - 4, 8)) do
		Kit.deco(m, "Joist", Vector3.new(W - 2, 0.9, 0.5), CFrame.new(0, H + 0.4, z), Kit.WOOD, Kit.Wood)
	end
	-- Pegboard with two black shelves on the back wall
	Kit.deco(m, "Pegboard", Vector3.new(14, 5, 0.25), CFrame.new(-W / 2 + 12, 6, D / 2 - 1.15), Kit.WOOD_LIGHT, Kit.Wood)
	for _, y in ipairs({ 5, 7.2 }) do
		Kit.deco(m, "PegShelf", Vector3.new(12, 0.15, 0.9), CFrame.new(-W / 2 + 12, y, D / 2 - 1.6), Kit.BLACK)
	end
	pendant(m, 0, 0, H + 0.4, H - 2.5)
end

-- Storage Unit: white walls with black steel pilasters, matte black roll-up door left a third down
local function storage(m, s)
	local W, D, H = s.W, s.D, s.H
	rollDoor(m, W, D, H, Kit.BLACK)
	Kit.deco(m, "DoorCurtain", Vector3.new(W - 3, 3.4, 0.25), CFrame.new(0, H - 3.8, -D / 2 + 1.3), Kit.BLACK)
	for _, y in ipairs({ H - 2.8, H - 3.8, H - 4.8 }) do
		Kit.deco(m, "DoorSlat", Vector3.new(W - 3, 0.08, 0.3), CFrame.new(0, y, -D / 2 + 1.12), Kit.CHARCOAL)
	end
	for _, z in ipairs(Kit.spaced(-D / 2 + 3, D / 2 - 1, 8)) do
		for _, side in ipairs({ -1, 1 }) do
			Kit.deco(m, "Pilaster", Vector3.new(0.4, H, 0.6), CFrame.new(side * (W / 2 + 0.2), H / 2 + 1, z), Kit.BLACK)
		end
	end
	for _, x in ipairs(Kit.spaced(-W / 2 + 1, W / 2 - 1, 8)) do
		Kit.deco(m, "Pilaster", Vector3.new(0.6, H, 0.4), CFrame.new(x, H / 2 + 1, D / 2 + 0.2), Kit.BLACK)
	end
	for _, side in ipairs({ -1, 1 }) do
		sconce(m, side * (W / 2 - 0.6), H - 3, -D / 2)
		sideWindow(m, side, W, 0, H * 0.6 + 1, 12, 3)
	end
	-- Steel beams across the top and an oak band around the inside at eye level
	for _, z in ipairs(Kit.spaced(-D / 2 + 6, D / 2 - 6, 12)) do
		Kit.deco(m, "Beam", Vector3.new(W - 2, 1.2, 0.5), CFrame.new(0, H + 0.4, z), Kit.BLACK)
		pendant(m, -W / 4, z, H + 0.4, H - 3)
		pendant(m, W / 4, z, H + 0.4, H - 3)
	end
	Kit.deco(m, "OakBand", Vector3.new(W - 2.4, 2.2, 0.25), CFrame.new(0, 5, D / 2 - 1.15), Kit.WOOD, Kit.Wood)
	for _, side in ipairs({ -1, 1 }) do
		Kit.deco(m, "OakBand", Vector3.new(0.25, 2.2, D - 2.4), CFrame.new(side * (W / 2 - 1.15), 5, 0), Kit.WOOD, Kit.Wood)
	end
end

-- Warehouse: painted lower walls, clerestory glass band, black columns and trusses, slat feature wall
local function warehouse(m, s)
	local W, D, H = s.W, s.D, s.H
	local band = 4.5 -- clerestory height (wall parts stop below it)
	local lowTop = H - band + 1
	for _, side in ipairs({ -1, 1 }) do
		Kit.box(m, "Clerestory", Vector3.new(0.4, band, D), CFrame.new(side * (W / 2 - 0.5), lowTop + band / 2, 0), Kit.GLASS, Kit.Glass,
			{ transparency = 0.25, query = false })
		for _, z in ipairs(Kit.spaced(-D / 2, D / 2, 6)) do
			Kit.deco(m, "Mullion", Vector3.new(1, band, 0.25), CFrame.new(side * (W / 2 - 0.5), lowTop + band / 2, z), Kit.BLACK)
		end
	end
	Kit.box(m, "Clerestory", Vector3.new(W, band, 0.4), CFrame.new(0, lowTop + band / 2, D / 2 - 0.5), Kit.GLASS, Kit.Glass,
		{ transparency = 0.25, query = false })
	for _, x in ipairs(Kit.spaced(-W / 2, W / 2, 6)) do
		Kit.deco(m, "Mullion", Vector3.new(0.25, band, 1), CFrame.new(x, lowTop + band / 2, D / 2 - 0.5), Kit.BLACK)
	end
	rollDoor(m, W, D, H, Kit.BLACK)
	-- Columns along the inside of the side walls (in the margin) and trusses across the top
	for _, z in ipairs(Kit.spaced(-D / 2 + 3, D / 2 - 3, 16)) do
		for _, side in ipairs({ -1, 1 }) do
			Kit.box(m, "Column", Vector3.new(1.2, H, 1.2), CFrame.new(side * (W / 2 - 1.8), H / 2 + 1, z), Kit.BLACK)
		end
		local top, bottom = H + 0.8, H - 2.2
		Kit.deco(m, "TrussTop", Vector3.new(W - 2, 0.5, 0.5), CFrame.new(0, top, z), Kit.BLACK)
		Kit.deco(m, "TrussBottom", Vector3.new(W - 2, 0.4, 0.4), CFrame.new(0, bottom, z), Kit.BLACK)
		local xs = Kit.spaced(-W / 2 + 1.5, W / 2 - 1.5, 6)
		for i = 1, #xs - 1 do
			local a = Vector3.new(xs[i], if i % 2 == 1 then bottom else top, z)
			local b = Vector3.new(xs[i + 1], if i % 2 == 1 then top else bottom, z)
			Kit.bar(m, "TrussWeb", a, b, 0.25, Kit.BLACK, Kit.Smooth, { collide = false, query = false })
		end
		pendant(m, -W / 4, z, bottom, H - 5)
		pendant(m, W / 4, z, bottom, H - 5)
	end
	slatWall(m, D, 26, 11, 7.5, 0.9)
	for _, side in ipairs({ -1, 1 }) do
		sconce(m, side * (W / 2 - 0.6), H - 4, -D / 2)
	end
end

-- HQ: low painted base, floor-to-roof glass with black mullions, white roof fascia,
-- oak entrance canopy with a light line, oak planters with trees
local function hq(m, s)
	local W, D, H = s.W, s.D, s.H
	local base = s.wallHeight
	local glassH = H - base
	local y0 = base + 1
	for _, side in ipairs({ -1, 1 }) do
		Kit.box(m, "CurtainGlass", Vector3.new(0.4, glassH, D), CFrame.new(side * (W / 2 - 0.5), y0 + glassH / 2, 0), Kit.GLASS, Kit.Glass,
			{ transparency = 0.35, reflectance = 0.15, query = false })
		for _, z in ipairs(Kit.spaced(-D / 2 + 0.6, D / 2, 6)) do
			Kit.deco(m, "Mullion", Vector3.new(1, glassH, 0.3), CFrame.new(side * (W / 2 - 0.5), y0 + glassH / 2, z), Kit.BLACK)
		end
		for y = y0 + 9, H, 9 do
			Kit.deco(m, "Transom", Vector3.new(1, 0.3, D), CFrame.new(side * (W / 2 - 0.5), y, 0), Kit.BLACK)
		end
	end
	Kit.box(m, "CurtainGlass", Vector3.new(W, glassH, 0.4), CFrame.new(0, y0 + glassH / 2, D / 2 - 0.5), Kit.GLASS, Kit.Glass,
		{ transparency = 0.35, reflectance = 0.15, query = false })
	for _, x in ipairs(Kit.spaced(-W / 2, W / 2, 6)) do
		Kit.deco(m, "Mullion", Vector3.new(0.3, glassH, 1), CFrame.new(x, y0 + glassH / 2, D / 2 - 0.5), Kit.BLACK)
	end
	for y = y0 + 9, H, 9 do
		Kit.deco(m, "Transom", Vector3.new(W, 0.3, 1), CFrame.new(0, y, D / 2 - 0.5), Kit.BLACK)
	end
	-- Roof edge: thick fascia with a black shadow line. Above the glass it's the HQ's only solid
	-- wall, so it takes the wall paint too (Paint = "walls")
	local function fascia(size, cf)
		Kit.deco(m, "Fascia", size, cf, Kit.WHITE):SetAttribute("Paint", "walls")
	end
	for _, side in ipairs({ -1, 1 }) do
		fascia(Vector3.new(1.6, 2.4, D + 1.6), CFrame.new(side * (W / 2 - 0.2), H + 1.2, 0.2))
		Kit.deco(m, "FasciaLine", Vector3.new(1.7, 0.3, D + 1.7), CFrame.new(side * (W / 2 - 0.2), H - 0.15, 0.2), Kit.BLACK)
	end
	fascia(Vector3.new(W + 1.6, 2.4, 1.6), CFrame.new(0, H + 1.2, D / 2 - 0.2))
	Kit.deco(m, "FasciaLine", Vector3.new(W + 1.7, 0.3, 1.7), CFrame.new(0, H - 0.15, D / 2 - 0.2), Kit.BLACK)
	-- Entrance canopy over the apron (outside the building, so it never hides the floor). It
	-- stops 4.5 studs out, so the trees in front of it grow in the open
	local cy, depth = 13, 4.5
	Kit.deco(m, "Canopy", Vector3.new(W + 2, 0.8, depth), CFrame.new(0, cy, -D / 2 - depth / 2), Kit.WHITE)
	Kit.deco(m, "CanopySoffit", Vector3.new(W + 1.6, 0.2, depth - 0.4), CFrame.new(0, cy - 0.5, -D / 2 - depth / 2), Kit.WOOD, Kit.Wood)
	Kit.deco(m, "CanopyLight", Vector3.new(W, 0.15, 0.3), CFrame.new(0, cy - 0.65, -D / 2 - depth + 0.5), Kit.WARM_LIGHT, Kit.Neon)
	-- Two slim posts hold the canopy's outer corners (outside the side walls, clear of the van bay)
	for _, side in ipairs({ -1, 1 }) do
		Kit.box(m, "CanopyPost", Vector3.new(0.5, cy - 1.4, 0.5), CFrame.new(side * (W / 2 + 0.4), (cy - 1.4) / 2 + 1, -D / 2 - depth + 0.3), Kit.BLACK)
	end
	-- Planters: oak boxes with a tree, at the outer corners of the apron in front of the canopy
	-- (clear of the van bay; the crowns stay out from under it)
	for _, side in ipairs({ -1, 1 }) do
		local x, z = side * (W / 2 - 4.5), -D / 2 - APRON_LENGTH + 2.6
		Kit.box(m, "Planter", Vector3.new(6, 2.6, 5), CFrame.new(x, 2.3, z), Kit.WOOD, Kit.Wood)
		Kit.deco(m, "PlanterSoil", Vector3.new(5.4, 0.1, 4.4), CFrame.new(x, 3.62, z), Kit.CHARCOAL)
		Kit.cyl(m, "TreeTrunk", 6, 0.6, Kit.up(CFrame.new(x, 6.6, z)), Kit.WOOD, Kit.Wood, { collide = false, query = false })
		Kit.ball(m, "TreeCrown", 5.2, CFrame.new(x, 10.8, z), Kit.GREEN, Kit.Grass, { collide = false, query = false })
		Kit.ball(m, "TreeCrown", 3.6, CFrame.new(x + side * 1.3, 9.6, z - 0.6), Kit.GREEN, Kit.Grass, { collide = false, query = false })
	end
	slatWall(m, D, 32, base + glassH * 0.45, (base + glassH * 0.45) / 2 + 1, 1)
	-- Accent glow behind the sign
	local sign = m:FindFirstChild("Sign")
	if sign then
		local cf, size = sign.CFrame, sign.Size
		Kit.deco(m, "SignGlow", Vector3.new(size.X + 0.8, size.Y + 0.8, 0.2), cf * CFrame.new(0, 0, 0.4), Kit.ACCENT, Kit.Neon)
	end
end

local DRESS = { garage, storage, warehouse, hq }

function Facilities.Build(tier)
	tier = math.clamp(tier or 1, 1, #DRESS)
	local cols, rows = Grid.Size(tier)
	local s = {
		W = cols * Grid.CELL + MARGIN * 2,
		D = rows * Grid.CELL + MARGIN * 2,
		H = WALL_HEIGHT[tier],
	}
	if tier == 3 then s.wallHeight = s.H - 4.5 end -- clerestory above
	if tier == 4 then
		s.wallHeight, s.noCap, s.signShare, s.signMax, s.signHeight = 4, true, 0.6, 46, 6
	end
	local m = Kit.model(Constants.TIER_NAMES[tier])
	local floor = shell(m, tier, s)
	DRESS[tier](m, s)
	return Kit.finish(m, floor)
end

return Facilities
