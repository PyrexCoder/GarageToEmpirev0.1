-- Station models (Phase 8 art pass), built at the origin, pivot at the base centre.
--   Stations.Build(name) for: Shelf, Shelf_2, Shelf_3 (Metal, Pallet Rack), PackingTable, Desk,
--   OpsComputer, RingLight, Conveyor, Conveyor_Junction, ServerRack. Installed to ServerStorage/StationModels.
-- Footprints match StationCatalog at rotation 0 (cells × 4 studs, x by z), inset 0.2 per side.
-- Contracts:
--   * Shelves: `Board1`–`Board3` parts (ShelfStockController stacks product on their tops);
--     shelves are open on both long sides (±X), so product faces both aisles
--   * Desk: chair at z = −1.6 with the seat top at y ≈ 2 (FacilityService.addStaff seats staff there)
--   * OpsComputer: FacilityService adds the "Manage Business" prompt to the PrimaryPart
-- Style: matte black steel, light oak, soft white, the blue accent used sparingly.
local Kit = require(script.Parent.ArtKit)

local Stations = {}

-- Shelves ----------------------------------------------------------------------------------
local SHELF_W, SHELF_D = 3.6, 7.6 -- x (aisle side to aisle side), z (length)

-- Wire (level 1): black wire shelving on round posts, wire decks with front lips
local function shelfWire()
	local m = Kit.model("Shelf")
	local x, z = SHELF_W / 2 - 0.15, SHELF_D / 2 - 0.15
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			Kit.cyl(m, "Post", 7, 0.22, Kit.up(CFrame.new(sx * x, 3.5, sz * z)), Kit.BLACK, Kit.Metal)
			Kit.cyl(m, "Foot", 0.12, 0.4, Kit.up(CFrame.new(sx * x, 0.06, sz * z)), Kit.CHARCOAL, Kit.Rubber)
		end
	end
	local first
	for i, y in ipairs({ 0.6, 3.1, 5.6 }) do
		local board = Kit.box(m, "Board" .. i, Vector3.new(SHELF_W - 0.1, 0.1, SHELF_D - 0.1), CFrame.new(0, y - 0.05, 0), Kit.CHARCOAL, Kit.Metal)
		first = first or board
		-- Wire lips along both aisle edges and the ends
		for _, sx in ipairs({ -1, 1 }) do
			Kit.cyl(m, "Lip", SHELF_D, 0.08, Kit.alongZ(CFrame.new(sx * (SHELF_W / 2 - 0.05), y + 0.12, 0)), Kit.BLACK, Kit.Metal,
				{ collide = false, query = false })
		end
		for _, sz in ipairs({ -1, 1 }) do
			Kit.cyl(m, "Lip", SHELF_W, 0.08, CFrame.new(0, y + 0.12, sz * (SHELF_D / 2 - 0.05)), Kit.BLACK, Kit.Metal, { collide = false, query = false })
		end
		-- Wire ribs across the deck (just under the surface)
		for _, rz in ipairs(Kit.spaced(-SHELF_D / 2 + 0.6, SHELF_D / 2 - 0.6, 0.8)) do
			Kit.deco(m, "Rib", Vector3.new(SHELF_W - 0.2, 0.04, 0.05), CFrame.new(0, y - 0.12, rz), Kit.BLACK, Kit.Metal)
		end
	end
	return Kit.finish(m, first)
end

-- Metal (level 2): white powder-coated frames with X-braced ends and solid oak shelves
local function shelfMetal()
	local m = Kit.model("Shelf_2")
	local x, z = SHELF_W / 2 - 0.2, SHELF_D / 2 - 0.2
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			Kit.box(m, "Upright", Vector3.new(0.3, 7.2, 0.3), CFrame.new(sx * x, 3.6, sz * z), Kit.WHITE, Kit.Metal)
		end
	end
	-- X braces on both ends
	for _, sz in ipairs({ -1, 1 }) do
		local zz = sz * z
		Kit.bar(m, "Brace", Vector3.new(-x, 0.8, zz), Vector3.new(x, 6.6, zz), 0.1, Kit.WHITE, Kit.Metal, { collide = false, query = false })
		Kit.bar(m, "Brace", Vector3.new(x, 0.8, zz), Vector3.new(-x, 6.6, zz), 0.1, Kit.WHITE, Kit.Metal, { collide = false, query = false })
	end
	local first
	for i, y in ipairs({ 0.7, 3.2, 5.7 }) do
		local board = Kit.box(m, "Board" .. i, Vector3.new(SHELF_W - 0.1, 0.22, SHELF_D - 0.1), CFrame.new(0, y - 0.11, 0), Kit.WOOD, Kit.Wood)
		first = first or board
		for _, sx in ipairs({ -1, 1 }) do
			Kit.deco(m, "Rail", Vector3.new(0.12, 0.3, SHELF_D - 0.1), CFrame.new(sx * (SHELF_W / 2 - 0.05), y - 0.3, 0), Kit.WHITE, Kit.Metal)
		end
	end
	Kit.box(m, "TopShelf", Vector3.new(SHELF_W - 0.1, 0.22, SHELF_D - 0.1), CFrame.new(0, 7.2, 0), Kit.WOOD, Kit.Wood)
	return Kit.finish(m, first)
end

-- Pallet Rack (level 3): black uprights, accent-blue beams, a wooden pallet on each level
local function shelfPallet()
	local m = Kit.model("Shelf_3")
	local x, z = SHELF_W / 2 - 0.2, SHELF_D / 2 - 0.2
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			Kit.box(m, "Upright", Vector3.new(0.4, 7.4, 0.4), CFrame.new(sx * x, 3.7, sz * z), Kit.BLACK, Kit.Metal)
			Kit.box(m, "BasePlate", Vector3.new(0.7, 0.1, 0.7), CFrame.new(sx * x, 0.05, sz * z), Kit.BLACK, Kit.Metal)
		end
	end
	-- Zig-zag bracing on both ends
	for _, sz in ipairs({ -1, 1 }) do
		local zz = sz * z
		local ys = { 0.4, 2.2, 4.0, 5.8, 7.2 }
		for i = 1, #ys - 1 do
			local from = if i % 2 == 1 then -x else x
			Kit.bar(m, "Brace", Vector3.new(from, ys[i], zz), Vector3.new(-from, ys[i + 1], zz), 0.12, Kit.BLACK, Kit.Metal, { collide = false, query = false })
		end
	end
	local first
	for i, y in ipairs({ 0.75, 3.25, 5.75 }) do
		-- Beams (accent) carry the pallet; ground level sits on the floor
		if i > 1 then
			for _, sx in ipairs({ -1, 1 }) do
				Kit.box(m, "Beam", Vector3.new(0.25, 0.45, SHELF_D - 0.4), CFrame.new(sx * x, y - 0.7, 0), Kit.ACCENT, Kit.Metal)
			end
		end
		-- Pallet: top deck (the Board), three stringer blocks, bottom boards
		local board = Kit.box(m, "Board" .. i, Vector3.new(SHELF_W - 0.3, 0.16, SHELF_D - 0.6), CFrame.new(0, y - 0.08, 0), Kit.WOOD_LIGHT, Kit.Wood)
		first = first or board
		for _, sz in ipairs({ -1, 0, 1 }) do
			Kit.deco(m, "PalletBlock", Vector3.new(SHELF_W - 0.4, 0.3, 0.45), CFrame.new(0, y - 0.31, sz * (SHELF_D / 2 - 0.6)), Kit.WOOD, Kit.Wood)
		end
		for _, sx in ipairs({ -1, 0, 1 }) do
			Kit.deco(m, "PalletSlat", Vector3.new(0.5, 0.1, SHELF_D - 0.6), CFrame.new(sx * (SHELF_W / 2 - 0.45), y - 0.51, 0), Kit.WOOD_LIGHT, Kit.Wood)
		end
		-- Gaps between deck boards
		for _, gx in ipairs({ -0.9, 0, 0.9 }) do
			Kit.deco(m, "PalletGap", Vector3.new(0.06, 0.02, SHELF_D - 0.6), CFrame.new(gx, y + 0.005, 0), Kit.WOOD, Kit.Wood, { shadow = false })
		end
	end
	return Kit.finish(m, first)
end

-- Packing Table -------------------------------------------------------------------------------
-- Oak workbench on a black frame: lower shelf with flat-packed boxes, an open box,
-- a tape gun and a kraft paper roll on a stand
local function packingTable()
	local m = Kit.model("PackingTable")
	local w, d, top = 7.2, 4.2, 3.3
	local slab = Kit.box(m, "Top", Vector3.new(w, 0.3, d), CFrame.new(0, top - 0.15, 0), Kit.WOOD, Kit.Wood)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			Kit.box(m, "Leg", Vector3.new(0.3, top - 0.3, 0.3), CFrame.new(sx * (w / 2 - 0.3), (top - 0.3) / 2, sz * (d / 2 - 0.3)), Kit.BLACK, Kit.Metal)
		end
		Kit.deco(m, "Stretcher", Vector3.new(0.2, 0.2, d - 0.6), CFrame.new(sx * (w / 2 - 0.3), 0.9, 0), Kit.BLACK, Kit.Metal)
	end
	Kit.box(m, "LowerShelf", Vector3.new(w - 0.8, 0.15, d - 0.8), CFrame.new(0, 0.9, 0), Kit.WHITE)
	for i = 0, 4 do
		Kit.deco(m, "FlatBox", Vector3.new(3.2, 0.08, 2.4), CFrame.new(-1.4, 1.02 + i * 0.09, 0) * CFrame.Angles(0, math.rad(i * 3 - 6), 0), Kit.KRAFT, Kit.Cardboard)
	end
	Kit.box(m, "StoredBox", Vector3.new(1.4, 1.1, 1.4), CFrame.new(1.8, 1.53, 0.2), Kit.KRAFT, Kit.Cardboard, { collide = false, query = false })
	-- Open box on top: four walls and a base
	local bx, bz, bs = -1.4, -0.4, 1.8
	Kit.deco(m, "BoxBase", Vector3.new(bs, 0.08, bs), CFrame.new(bx, top + 0.04, bz), Kit.KRAFT, Kit.Cardboard)
	for _, sx in ipairs({ -1, 1 }) do
		Kit.deco(m, "BoxWall", Vector3.new(0.06, 1.1, bs), CFrame.new(bx + sx * bs / 2, top + 0.55, bz), Kit.KRAFT, Kit.Cardboard)
		Kit.deco(m, "BoxWall", Vector3.new(bs, 1.1, 0.06), CFrame.new(bx, top + 0.55, bz + sx * bs / 2), Kit.KRAFT, Kit.Cardboard)
		Kit.deco(m, "BoxFlap", Vector3.new(0.06, 0.8, bs), CFrame.new(bx + sx * (bs / 2 + 0.3), top + 1.25, bz) * CFrame.Angles(0, 0, math.rad(sx * -40)), Kit.KRAFT, Kit.Cardboard)
	end
	-- Tape gun: black handle and a clear roll
	Kit.deco(m, "TapeGun", Vector3.new(0.9, 0.25, 0.3), CFrame.new(0.9, top + 0.3, -0.9), Kit.BLACK)
	Kit.deco(m, "TapeHandle", Vector3.new(0.25, 0.6, 0.25), CFrame.new(1.2, top + 0.15, -0.9) * CFrame.Angles(0, 0, math.rad(-20)), Kit.BLACK)
	Kit.cyl(m, "TapeRoll", 0.3, 0.6, Kit.alongZ(CFrame.new(0.65, top + 0.45, -0.9)), Kit.OFFWHITE, Kit.Smooth, { collide = false, query = false, transparency = 0.2 })
	-- Kraft paper roll on a stand at the back
	for _, sx in ipairs({ -1, 1 }) do
		Kit.deco(m, "RollStand", Vector3.new(0.15, 1.2, 0.15), CFrame.new(1.6 + sx * 1.3, top + 0.6, 1.5), Kit.BLACK, Kit.Metal)
	end
	Kit.cyl(m, "PaperRoll", 2.4, 0.8, CFrame.new(1.6, top + 1.2, 1.5), Kit.KRAFT, Kit.Cardboard, { collide = false, query = false })
	Kit.deco(m, "PaperSheet", Vector3.new(2.3, 0.02, 1.2), CFrame.new(1.6, top + 0.01, 0.9), Kit.KRAFT, Kit.Cardboard)
	return Kit.finish(m, slab)
end

-- Desk + chair + monitor ------------------------------------------------------------------
local function officeChair(m, cf)
	-- Seat top at y ≈ 2 (cf is at floor level, the chair faces +Z towards the desk)
	Kit.cyl(m, "ChairLift", 1.1, 0.25, Kit.up(cf * CFrame.new(0, 1.05, 0)), Kit.CHARCOAL, Kit.Metal)
	for i = 0, 4 do
		local a = math.rad(i * 72 + 18)
		local tip = cf * CFrame.new(math.cos(a) * 1.05, 0.3, math.sin(a) * 1.05)
		Kit.bar(m, "ChairLeg", (cf * CFrame.new(0, 0.42, 0)).Position, tip.Position, 0.16, Kit.BLACK, Kit.Smooth, { collide = false, query = false })
		Kit.ball(m, "Caster", 0.3, tip * CFrame.new(0, -0.15, 0), Kit.CHARCOAL, Kit.Rubber, { collide = false, query = false })
	end
	local seat = Kit.box(m, "Seat", Vector3.new(2, 0.4, 2), cf * CFrame.new(0, 1.8, 0), Kit.BLACK, Kit.Fabric)
	Kit.box(m, "Backrest", Vector3.new(1.9, 2.3, 0.3), cf * CFrame.new(0, 3.2, -1.05) * CFrame.Angles(math.rad(-8), 0, 0), Kit.BLACK, Kit.Fabric)
	for _, sx in ipairs({ -1, 1 }) do
		Kit.deco(m, "Armrest", Vector3.new(0.18, 0.12, 1.2), cf * CFrame.new(sx * 1.05, 2.55, -0.1), Kit.BLACK)
		Kit.deco(m, "ArmPost", Vector3.new(0.12, 0.55, 0.12), cf * CFrame.new(sx * 1.05, 2.25, -0.3), Kit.BLACK)
	end
	return seat
end

local function desk()
	local m = Kit.model("Desk")
	local top = Kit.box(m, "Desk", Vector3.new(6.4, 0.18, 3.2), CFrame.new(0, 2.91, 0.8), Kit.WOOD, Kit.Wood)
	-- Black sled legs: a closed frame on each end
	for _, sx in ipairs({ -1, 1 }) do
		local x = sx * 2.9
		Kit.box(m, "LegFront", Vector3.new(0.18, 2.82, 0.18), CFrame.new(x, 1.41, -0.55), Kit.BLACK, Kit.Metal)
		Kit.box(m, "LegBack", Vector3.new(0.18, 2.82, 0.18), CFrame.new(x, 1.41, 2.15), Kit.BLACK, Kit.Metal)
		Kit.deco(m, "LegFoot", Vector3.new(0.18, 0.18, 2.88), CFrame.new(x, 0.09, 0.8), Kit.BLACK, Kit.Metal)
	end
	Kit.deco(m, "ModestyPanel", Vector3.new(5.6, 1.2, 0.08), CFrame.new(0, 2.2, 2.2), Kit.WHITE)
	-- Monitor on a stand, screen facing the chair (−Z)
	Kit.deco(m, "MonitorFoot", Vector3.new(1, 0.06, 0.7), CFrame.new(0, 3.03, 1.8), Kit.BLACK)
	Kit.deco(m, "MonitorNeck", Vector3.new(0.18, 0.9, 0.12), CFrame.new(0, 3.5, 1.95), Kit.BLACK)
	Kit.box(m, "Monitor", Vector3.new(2.8, 1.6, 0.12), CFrame.new(0, 4.25, 1.85), Kit.BLACK, Kit.Smooth, { collide = false, query = false })
	Kit.deco(m, "Screen", Vector3.new(2.65, 1.45, 0.02), CFrame.new(0, 4.25, 1.785), Color3.fromRGB(44, 52, 66), Kit.Smooth)
	Kit.deco(m, "ScreenUI", Vector3.new(1.2, 0.12, 0.01), CFrame.new(-0.55, 4.7, 1.77), Kit.ACCENT, Kit.Neon)
	Kit.deco(m, "ScreenUI", Vector3.new(2.2, 0.06, 0.01), CFrame.new(0, 4.4, 1.77), Kit.OFFWHITE, Kit.Smooth)
	Kit.deco(m, "ScreenUI", Vector3.new(1.6, 0.06, 0.01), CFrame.new(-0.3, 4.2, 1.77), Kit.OFFWHITE, Kit.Smooth)
	Kit.deco(m, "Keyboard", Vector3.new(1.8, 0.06, 0.6), CFrame.new(-0.1, 3.03, 0.35), Kit.WHITE)
	Kit.deco(m, "Mouse", Vector3.new(0.22, 0.08, 0.34), CFrame.new(1.2, 3.04, 0.4), Kit.WHITE)
	Kit.cyl(m, "Mug", 0.45, 0.36, Kit.up(CFrame.new(-2.3, 3.23, 1.2)), Kit.WHITE, Kit.Smooth, { collide = false, query = false })
	Kit.cyl(m, "PlantPot", 0.5, 0.5, Kit.up(CFrame.new(2.4, 3.25, 1.7)), Kit.WHITE, Kit.Smooth, { collide = false, query = false })
	Kit.ball(m, "Plant", 0.7, CFrame.new(2.4, 3.75, 1.7), Kit.GREEN, Kit.Grass, { collide = false, query = false })
	officeChair(m, CFrame.new(0, 0, -1.6))
	return Kit.finish(m, top)
end

-- Ops Computer ---------------------------------------------------------------------------------
-- White standing desk with an ultrawide dashboard screen (accent charts) and a portrait screen
local function opsComputer()
	local m = Kit.model("OpsComputer")
	local topY = 3.5
	local top = Kit.box(m, "Desk", Vector3.new(6.6, 0.2, 2.8), CFrame.new(0, topY - 0.1, 0.4), Kit.WHITE)
	Kit.deco(m, "DeskEdge", Vector3.new(6.6, 0.06, 0.06), CFrame.new(0, topY - 0.18, -1), Kit.WOOD, Kit.Wood)
	for _, sx in ipairs({ -1, 1 }) do
		Kit.box(m, "Column", Vector3.new(0.35, topY - 0.2, 0.5), CFrame.new(sx * 2.6, (topY - 0.2) / 2, 0.6), Kit.BLACK, Kit.Metal)
		Kit.deco(m, "Foot", Vector3.new(0.4, 0.15, 2.6), CFrame.new(sx * 2.6, 0.08, 0.4), Kit.BLACK, Kit.Metal)
	end
	-- Ultrawide on an arm, facing −Z
	Kit.deco(m, "Arm", Vector3.new(0.15, 1.2, 0.15), CFrame.new(-0.6, topY + 0.6, 1.5), Kit.BLACK)
	Kit.box(m, "Screen", Vector3.new(4.2, 1.7, 0.14), CFrame.new(-0.6, topY + 1.55, 1.35), Kit.BLACK, Kit.Smooth, { collide = false, query = false })
	Kit.deco(m, "Display", Vector3.new(4.0, 1.5, 0.02), CFrame.new(-0.6, topY + 1.55, 1.27), Color3.fromRGB(24, 30, 42))
	for i, h in ipairs({ 0.35, 0.6, 0.45, 0.85, 0.7, 1.05 }) do
		Kit.deco(m, "Chart", Vector3.new(0.22, h, 0.01), CFrame.new(-2.2 + i * 0.32, topY + 0.85 + h / 2, 1.255), Kit.ACCENT, Kit.Neon)
	end
	Kit.deco(m, "ChartLine", Vector3.new(1.4, 0.05, 0.01), CFrame.new(0.55, topY + 1.95, 1.255), Kit.OFFWHITE)
	Kit.deco(m, "ChartLine", Vector3.new(1.1, 0.05, 0.01), CFrame.new(0.4, topY + 1.75, 1.255), Kit.OFFWHITE)
	Kit.deco(m, "KPI", Vector3.new(0.9, 0.35, 0.01), CFrame.new(0.65, topY + 1.3, 1.255), Kit.ACCENT, Kit.Neon)
	-- Portrait screen to the right
	Kit.deco(m, "Stand2", Vector3.new(0.6, 0.06, 0.5), CFrame.new(2.3, topY + 0.03, 1.2), Kit.BLACK)
	Kit.box(m, "Screen2", Vector3.new(1.1, 1.9, 0.12), CFrame.new(2.3, topY + 1.15, 1.25), Kit.BLACK, Kit.Smooth, { collide = false, query = false })
	Kit.deco(m, "Display2", Vector3.new(1.0, 1.8, 0.02), CFrame.new(2.3, topY + 1.15, 1.18), Color3.fromRGB(24, 30, 42))
	for i = 0, 4 do
		Kit.deco(m, "Feed", Vector3.new(0.8, 0.2, 0.01), CFrame.new(2.3, topY + 1.8 - i * 0.32, 1.165), if i == 0 then Kit.ACCENT else Kit.CHARCOAL, if i == 0 then Kit.Neon else Kit.Smooth)
	end
	-- Laptop (open) and a notebook
	Kit.deco(m, "LaptopBase", Vector3.new(1.4, 0.06, 1), CFrame.new(-0.4, topY + 0.03, -0.3), Kit.OFFWHITE, Kit.Metal)
	Kit.deco(m, "LaptopLid", Vector3.new(1.4, 0.9, 0.05), CFrame.new(-0.4, topY + 0.45, 0.25) * CFrame.Angles(math.rad(-15), 0, 0), Kit.OFFWHITE, Kit.Metal)
	Kit.deco(m, "Notebook", Vector3.new(0.7, 0.06, 1), CFrame.new(1.4, topY + 0.03, -0.4) * CFrame.Angles(0, math.rad(12), 0), Kit.BLACK)
	return Kit.finish(m, top)
end

-- Ring Light ----------------------------------------------------------------------------------
local function ringLight()
	local m = Kit.model("RingLight")
	local hubY, ringY, r = 2.2, 4.9, 0.95
	for i = 0, 2 do
		local a = math.rad(i * 120 + 90)
		Kit.bar(m, "TripodLeg", Vector3.new(0, hubY, 0), Vector3.new(math.cos(a) * 1.5, 0.05, math.sin(a) * 1.5), 0.14, Kit.BLACK, Kit.Metal)
	end
	local pole = Kit.cyl(m, "Pole", ringY - hubY + 0.3, 0.16, Kit.up(CFrame.new(0, (hubY + ringY) / 2, 0)), Kit.BLACK, Kit.Metal)
	Kit.cyl(m, "Hub", 0.4, 0.3, Kit.up(CFrame.new(0, hubY, 0)), Kit.BLACK, Kit.Metal)
	-- The ring: 20 short glowing segments in a circle facing −Z, with a black housing behind
	local n = 20
	local seg = 2 * math.pi * r / n * 1.08
	for i = 0, n - 1 do
		local a = 2 * math.pi * i / n
		local cf = CFrame.new(math.cos(a) * r, ringY + math.sin(a) * r, -0.05) * CFrame.Angles(0, 0, a)
		Kit.deco(m, "Ring", Vector3.new(0.2, seg, 0.12), cf, Kit.WARM_LIGHT, Kit.Neon)
		Kit.deco(m, "RingHousing", Vector3.new(0.3, seg, 0.12), cf * CFrame.new(0.03, 0, 0.12), Kit.BLACK)
	end
	-- Phone clamp in the middle
	Kit.deco(m, "Clamp", Vector3.new(0.1, 0.9, 0.1), CFrame.new(0, ringY - 0.45, 0), Kit.BLACK)
	Kit.deco(m, "Phone", Vector3.new(0.5, 0.95, 0.06), CFrame.new(0, ringY, -0.05), Kit.BLACK)
	Kit.deco(m, "PhoneScreen", Vector3.new(0.44, 0.86, 0.01), CFrame.new(0, ringY, -0.085), Color3.fromRGB(44, 52, 66))
	return Kit.finish(m, pole)
end

-- Conveyor ------------------------------------------------------------------------------------
-- FacilityService turns each Conveyor to follow its chain: straight pieces run along their
-- neighbours, corners / branches use the junction. Parts tagged Paint = "status" light up in the
-- accent when the chain reaches a Packing Table (and stay dark when it doesn't).
local function statusLight(m, size, cf)
	local p = Kit.deco(m, "Status", size, cf, Kit.CHARCOAL, Kit.Neon)
	p:SetAttribute("Paint", "status")
	return p
end

-- Straight roller conveyor running along Z
local function conveyor()
	local m = Kit.model("Conveyor")
	local len, w, y = 4, 3.2, 1.3
	local first
	for _, sx in ipairs({ -1, 1 }) do
		local rail = Kit.box(m, "Rail", Vector3.new(0.15, 0.5, len), CFrame.new(sx * w / 2, y, 0), Kit.BLACK, Kit.Metal)
		first = first or rail
		statusLight(m, Vector3.new(0.08, 0.06, len - 0.3), CFrame.new(sx * w / 2, y + 0.27, 0))
		for _, sz in ipairs({ -1, 1 }) do
			Kit.box(m, "Leg", Vector3.new(0.15, y - 0.25, 0.15), CFrame.new(sx * (w / 2 - 0.05), (y - 0.25) / 2, sz * (len / 2 - 0.4)), Kit.BLACK, Kit.Metal)
		end
	end
	Kit.deco(m, "CrossBar", Vector3.new(w, 0.12, 0.12), CFrame.new(0, 0.4, 0), Kit.BLACK, Kit.Metal)
	for _, z in ipairs(Kit.spaced(-len / 2 + 0.25, len / 2 - 0.25, 0.42)) do
		Kit.cyl(m, "Roller", w - 0.15, 0.3, CFrame.new(0, y + 0.08, z), Color3.fromRGB(196, 198, 202), Kit.Metal, { collide = false, query = false })
	end
	-- Invisible walkable top surface
	Kit.box(m, "Deck", Vector3.new(w - 0.2, 0.05, len), CFrame.new(0, y + 0.2, 0), Kit.CHARCOAL, Kit.Smooth, { transparency = 1 })
	return Kit.finish(m, first)
end

-- Junction: a ball-transfer table where the chain turns or branches (no side rails)
local function conveyorJunction()
	local m = Kit.model("Conveyor_Junction")
	local w, y = 3.6, 1.3
	local top = Kit.box(m, "Table", Vector3.new(w, 0.25, w), CFrame.new(0, y, 0), Kit.CHARCOAL, Kit.Metal)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			Kit.box(m, "Leg", Vector3.new(0.15, y - 0.12, 0.15), CFrame.new(sx * (w / 2 - 0.25), (y - 0.12) / 2, sz * (w / 2 - 0.25)), Kit.BLACK, Kit.Metal)
			Kit.deco(m, "CornerPost", Vector3.new(0.3, 0.45, 0.3), CFrame.new(sx * (w / 2 - 0.15), y + 0.3, sz * (w / 2 - 0.15)), Kit.BLACK, Kit.Metal)
		end
	end
	for _, x in ipairs(Kit.spaced(-1.2, 1.2, 0.8)) do
		for _, z in ipairs(Kit.spaced(-1.2, 1.2, 0.8)) do
			Kit.ball(m, "Ball", 0.35, CFrame.new(x, y + 0.17, z), Color3.fromRGB(196, 198, 202), Kit.Metal, { collide = false, query = false })
		end
	end
	statusLight(m, Vector3.new(1.2, 0.06, 1.2), CFrame.new(0, y + 0.14, 0))
	return Kit.finish(m, top)
end

-- Server Rack ---------------------------------------------------------------------------------
-- Two black cabinets side by side along Z, smoked glass doors facing −X, server units with LEDs
local function serverRack()
	local m = Kit.model("ServerRack")
	local h, depth, width = 7.4, 3.4, 3.7
	local first
	for i, zc in ipairs({ -width / 2 - 0.05, width / 2 + 0.05 }) do
		local cab = Kit.box(m, "Cabinet", Vector3.new(depth, h, width), CFrame.new(0.1, h / 2 + 0.15, zc), Kit.BLACK, Kit.Metal)
		first = first or cab
		Kit.deco(m, "Plinth", Vector3.new(depth - 0.2, 0.15, width - 0.2), CFrame.new(0.1, 0.075, zc), Kit.CHARCOAL)
		-- Server units (1U plates) behind the door, with a status LED pair each
		for u = 0, 11 do
			local y = 0.75 + u * 0.55
			Kit.deco(m, "ServerUnit", Vector3.new(0.05, 0.42, width - 0.6), CFrame.new(-depth / 2 + 0.07, y, zc), Color3.fromRGB(70, 74, 80), Kit.Metal)
			Kit.deco(m, "LED", Vector3.new(0.03, 0.08, 0.12), CFrame.new(-depth / 2 + 0.03, y + 0.08, zc - width / 2 + 0.55), if (u + i) % 3 == 0 then Kit.WHITE else Kit.ACCENT, Kit.Neon)
			Kit.deco(m, "LED", Vector3.new(0.03, 0.08, 0.12), CFrame.new(-depth / 2 + 0.03, y + 0.08, zc - width / 2 + 0.8), Kit.ACCENT, Kit.Neon)
		end
		Kit.deco(m, "Door", Vector3.new(0.06, h - 0.4, width - 0.3), CFrame.new(-depth / 2 - 0.05, h / 2 + 0.15, zc), Color3.fromRGB(30, 34, 40), Kit.Glass,
			{ transparency = 0.45 })
		Kit.deco(m, "Handle", Vector3.new(0.1, 1, 0.1), CFrame.new(-depth / 2 - 0.12, h / 2 + 0.3, zc + width / 2 - 0.4), Kit.CHARCOAL, Kit.Metal)
		Kit.deco(m, "TopVent", Vector3.new(depth - 0.6, 0.05, width - 0.6), CFrame.new(0.1, h + 0.17, zc), Kit.CHARCOAL)
	end
	return Kit.finish(m, first)
end

local BUILDERS = {
	Shelf = shelfWire, Shelf_2 = shelfMetal, Shelf_3 = shelfPallet,
	PackingTable = packingTable, Desk = desk, OpsComputer = opsComputer,
	RingLight = ringLight, Conveyor = conveyor, Conveyor_Junction = conveyorJunction, ServerRack = serverRack,
}
Stations.Names = { "Shelf", "Shelf_2", "Shelf_3", "PackingTable", "Desk", "OpsComputer", "RingLight", "Conveyor", "Conveyor_Junction", "ServerRack" }

function Stations.Build(name)
	local builder = BUILDERS[name]
	assert(builder, "Stations.Build: unknown station " .. tostring(name))
	return builder()
end

return Stations
