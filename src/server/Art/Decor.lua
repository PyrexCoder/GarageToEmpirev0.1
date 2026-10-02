-- Decor models (Phase 8 art pass), built at the origin, pivot at the base centre, facing −Z.
--   Decor.Build(itemId) for every DecorCatalog id. Installed to ServerStorage/StationModels
--   (FacilityService looks decor up there too). Footprints match DecorCatalog at rotation 0.
-- Style: white and oak planters, real greens, off-white textiles, the blue accent for neon.
local Kit = require(script.Parent.ArtKit)

local Decor = {}

local GOLD = Color3.fromRGB(212, 175, 55)
local LEAF = Color3.fromRGB(74, 128, 66)
local LEAF_DARK = Color3.fromRGB(52, 98, 50)
local TRUNK = Color3.fromRGB(150, 118, 84)

local function deco(...) return Kit.deco(...) end

-- Planter with three short oak legs
local function planter(m, diameter, height, color, material, legs)
	local lift = if legs then 0.6 else 0
	local pot = Kit.cyl(m, "Pot", height, diameter, Kit.up(CFrame.new(0, lift + height / 2, 0)), color, material)
	Kit.cyl(m, "Soil", 0.05, diameter - 0.25, Kit.up(CFrame.new(0, lift + height - 0.1, 0)), Kit.CHARCOAL, Kit.Smooth, { collide = false, query = false })
	if legs then
		for i = 0, 2 do
			local a = math.rad(i * 120 + 30)
			Kit.bar(m, "PotLeg", Vector3.new(math.cos(a) * diameter * 0.3, lift + 0.1, math.sin(a) * diameter * 0.3),
				Vector3.new(math.cos(a) * diameter * 0.45, 0, math.sin(a) * diameter * 0.45), 0.14, Kit.WOOD, Kit.Wood, { collide = false, query = false })
		end
	end
	return pot, lift + height
end

-- Snake plant in a white planter on oak legs
function Decor.PottedPlant()
	local m = Kit.model("PottedPlant")
	local pot, top = planter(m, 1.8, 1.4, Kit.WHITE, Kit.Smooth, true)
	local blades = { { 0, 0, 2.4, 0 }, { 0.35, 0.1, 2.0, 12 }, { -0.35, -0.1, 2.1, -10 }, { 0.1, -0.4, 1.8, 8 }, { -0.15, 0.4, 2.2, -6 },
		{ 0.45, -0.3, 1.6, 18 }, { -0.45, 0.25, 1.7, -16 } }
	for i, b in ipairs(blades) do
		local cf = CFrame.new(b[1], top + b[3] / 2 - 0.1, b[2]) * CFrame.Angles(math.rad(b[4] * 0.6), math.rad(i * 40), math.rad(b[4]))
		deco(m, "Leaf", Vector3.new(0.38, b[3], 0.08), cf, if i % 2 == 0 then LEAF_DARK else LEAF, Kit.Grass)
	end
	return Kit.finish(m, pot)
end

-- Palm in a tall oak-banded planter: segmented trunk, drooping fronds
function Decor.Palm()
	local m = Kit.model("Palm")
	local pot, top = planter(m, 2.6, 2, Kit.WHITE, Kit.Smooth, false)
	Kit.cyl(m, "PotBand", 0.3, 2.64, Kit.up(CFrame.new(0, 1.7, 0)), Kit.WOOD, Kit.Wood, { collide = false, query = false })
	local y = top
	for i = 1, 6 do
		Kit.cyl(m, "Trunk", 0.95, 0.55 - i * 0.03, Kit.up(CFrame.new(i * 0.06, y + 0.45, 0)), TRUNK, Kit.Wood, { collide = false, query = false })
		y += 0.9
	end
	local crown = CFrame.new(0.4, y, 0)
	for i = 0, 7 do
		local droop = if i % 2 == 0 then -28 else -12
		local cf = crown * CFrame.Angles(0, math.rad(i * 45 + 10), 0) * CFrame.Angles(math.rad(droop), 0, 0) * CFrame.new(0, 0, -1.25)
		deco(m, "Frond", Vector3.new(0.8, 0.06, 2.5), cf, if i % 2 == 0 then LEAF else LEAF_DARK, Kit.Grass)
		deco(m, "FrondRib", Vector3.new(0.08, 0.08, 2.5), cf * CFrame.new(0, 0.04, 0), LEAF_DARK, Kit.Grass)
	end
	Kit.ball(m, "Crown", 0.7, crown, TRUNK, Kit.Wood, { collide = false, query = false })
	return Kit.finish(m, pot)
end

-- Framed print on a black easel: off-white paper, black circle, accent block
function Decor.Poster()
	local m = Kit.model("Poster")
	local tilt = CFrame.Angles(math.rad(-8), 0, 0)
	local base = CFrame.new(0, 3.2, 0.1) * tilt
	local frame = Kit.box(m, "Frame", Vector3.new(3, 4.2, 0.18), base, Kit.WOOD, Kit.Wood)
	deco(m, "Paper", Vector3.new(2.6, 3.8, 0.02), base * CFrame.new(0, 0, -0.1), Kit.OFFWHITE)
	Kit.cyl(m, "Circle", 0.02, 1.4, base * CFrame.new(-0.2, 0.5, -0.115) * CFrame.Angles(0, math.rad(90), 0), Kit.BLACK, Kit.Smooth,
		{ collide = false, query = false })
	deco(m, "Block", Vector3.new(1.1, 1.5, 0.02), base * CFrame.new(0.45, -0.7, -0.12), Kit.ACCENT)
	deco(m, "Line", Vector3.new(2, 0.08, 0.02), base * CFrame.new(0, -1.6, -0.12), Kit.BLACK)
	-- Easel: two front legs and a back leg, a ledge the frame rests on
	for _, sx in ipairs({ -1, 1 }) do
		Kit.bar(m, "EaselLeg", Vector3.new(sx * 1.2, 0, -0.35), Vector3.new(sx * 0.5, 5.6, 0.35), 0.14, Kit.BLACK, Kit.Smooth, { collide = false, query = false })
	end
	Kit.bar(m, "EaselLeg", Vector3.new(0, 0, 1.6), Vector3.new(0, 5.2, 0.4), 0.14, Kit.BLACK, Kit.Smooth, { collide = false, query = false })
	deco(m, "Ledge", Vector3.new(3.2, 0.12, 0.45), CFrame.new(0, 1.05, -0.05), Kit.BLACK)
	return Kit.finish(m, frame)
end

-- Parts players can recolour (Build popup swatches → Constants.FABRIC_COLORS)
local function fabric(part)
	part:SetAttribute("Paint", "fabric")
	return part
end

-- Two-seat sofa (8 × 4): oak plinth on black legs, off-white cushions (recolourable), two pillows
function Decor.Couch()
	local m = Kit.model("Couch")
	local W, D = 7.4, 3.4
	local base = Kit.box(m, "Base", Vector3.new(W, 0.35, D), CFrame.new(0, 0.85, 0), Kit.WOOD, Kit.Wood)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			Kit.box(m, "Leg", Vector3.new(0.2, 0.7, 0.2), CFrame.new(sx * (W / 2 - 0.4), 0.35, sz * (D / 2 - 0.4)), Kit.BLACK)
		end
		fabric(Kit.box(m, "Arm", Vector3.new(0.7, 1.3, D), CFrame.new(sx * (W / 2 - 0.35), 1.65, 0), Kit.OFFWHITE, Kit.Fabric))
	end
	fabric(Kit.box(m, "Back", Vector3.new(W - 1.4, 1.7, 0.75), CFrame.new(0, 1.85, D / 2 - 0.4), Kit.OFFWHITE, Kit.Fabric))
	for _, sx in ipairs({ -1, 1 }) do
		fabric(Kit.box(m, "SeatCushion", Vector3.new((W - 1.5) / 2, 0.55, D - 0.85), CFrame.new(sx * (W - 1.4) / 4, 1.3, -0.35), Kit.OFFWHITE, Kit.Fabric))
		fabric(Kit.box(m, "BackCushion", Vector3.new((W - 1.5) / 2, 1.2, 0.5), CFrame.new(sx * (W - 1.4) / 4, 2.15, D / 2 - 1.0) * CFrame.Angles(math.rad(-10), 0, 0),
			Kit.OFFWHITE, Kit.Fabric, { collide = false, query = false }))
	end
	deco(m, "Pillow", Vector3.new(1.1, 1, 0.35), CFrame.new(-2.3, 2.05, 0.35) * CFrame.Angles(math.rad(-15), math.rad(15), 0), Kit.ACCENT, Kit.Fabric)
	deco(m, "Pillow", Vector3.new(1.1, 1, 0.35), CFrame.new(2.3, 2.05, 0.35) * CFrame.Angles(math.rad(-15), math.rad(-15), 0), Kit.BLACK, Kit.Fabric)
	return Kit.finish(m, base)
end

-- Rug (8 × 12): off-white wool with a black border and one accent stripe
function Decor.Rug()
	local m = Kit.model("Rug")
	local W, D = 7.6, 11.6
	local rug = fabric(Kit.box(m, "Rug", Vector3.new(W, 0.12, D), CFrame.new(0, 0.06, 0), Kit.OFFWHITE, Kit.Fabric))
	for _, sx in ipairs({ -1, 1 }) do
		deco(m, "Border", Vector3.new(0.25, 0.02, D - 0.8), CFrame.new(sx * (W / 2 - 0.5), 0.13, 0), Kit.BLACK, Kit.Fabric)
		deco(m, "Border", Vector3.new(W - 0.75, 0.02, 0.25), CFrame.new(0, 0.13, sx * (D / 2 - 0.5)), Kit.BLACK, Kit.Fabric)
	end
	deco(m, "Stripe", Vector3.new(W - 2, 0.02, 0.5), CFrame.new(0, 0.13, -D / 6), Kit.ACCENT, Kit.Fabric)
	deco(m, "Stripe", Vector3.new(W - 2, 0.02, 0.15), CFrame.new(0, 0.13, -D / 6 + 0.6), Kit.BLACK, Kit.Fabric)
	return Kit.finish(m, rug)
end

-- Neon sign: an accent "#" on an oak board, standing on two black legs
function Decor.NeonSign()
	local m = Kit.model("NeonSign")
	local c = CFrame.new(0, 3.4, 0)
	local board = Kit.box(m, "Board", Vector3.new(3.4, 2.8, 0.15), c, Kit.WOOD, Kit.Wood)
	for _, sx in ipairs({ -1, 1 }) do
		Kit.box(m, "Leg", Vector3.new(0.12, 2.1, 0.12), CFrame.new(sx * 1.3, 1.05, 0.05), Kit.BLACK)
		deco(m, "Foot", Vector3.new(0.14, 0.1, 1.2), CFrame.new(sx * 1.3, 0.05, 0.05), Kit.BLACK)
		deco(m, "Tube", Vector3.new(0.14, 1.9, 0.12), c * CFrame.new(sx * 0.35, 0, -0.14) * CFrame.Angles(0, 0, math.rad(-10)), Kit.ACCENT, Kit.Neon)
		deco(m, "Tube", Vector3.new(1.9, 0.14, 0.12), c * CFrame.new(0, sx * 0.35, -0.14), Kit.ACCENT, Kit.Neon)
	end
	deco(m, "Glow", Vector3.new(2.4, 2.2, 0.02), c * CFrame.new(0, 0, -0.085), Color3.fromRGB(196, 214, 250), Kit.Smooth)
	return Kit.finish(m, board)
end

-- Neon strip (12 × 4): a low black channel on the floor with an accent light line
function Decor.NeonStrip()
	local m = Kit.model("NeonStrip")
	local channel = Kit.box(m, "Channel", Vector3.new(11.4, 0.3, 0.7), CFrame.new(0, 0.15, 0), Kit.BLACK, Kit.Metal)
	deco(m, "Light", Vector3.new(11.2, 0.12, 0.3), CFrame.new(0, 0.33, 0), Kit.ACCENT, Kit.Neon)
	for _, sx in ipairs({ -1, 1 }) do
		deco(m, "EndCap", Vector3.new(0.15, 0.36, 0.72), CFrame.new(sx * 5.7, 0.18, 0), Kit.CHARCOAL, Kit.Metal)
	end
	return Kit.finish(m, channel)
end

-- Gold Plant: faceted gold planter on a black plinth with a sculpted olive tree
function Decor.GoldPlant()
	local m = Kit.model("GoldPlant")
	local plinth = Kit.box(m, "Plinth", Vector3.new(2.2, 0.6, 2.2), CFrame.new(0, 0.3, 0), Kit.BLACK)
	Kit.box(m, "Pot", Vector3.new(1.7, 1.4, 1.7), CFrame.new(0, 1.3, 0) * CFrame.Angles(0, math.rad(45), 0), GOLD, Kit.Metal, { reflectance = 0.1 })
	deco(m, "PotRim", Vector3.new(1.8, 0.12, 1.8), CFrame.new(0, 2.02, 0) * CFrame.Angles(0, math.rad(45), 0), GOLD, Kit.Metal)
	Kit.cyl(m, "Trunk", 1.6, 0.25, Kit.up(CFrame.new(0, 2.8, 0)) * CFrame.Angles(0, 0, math.rad(8)), TRUNK, Kit.Wood, { collide = false, query = false })
	for _, b in ipairs({ { 0, 4.1, 0, 1.8 }, { 0.7, 3.8, 0.3, 1.2 }, { -0.6, 3.9, -0.3, 1.3 }, { 0.1, 4.6, -0.4, 1.0 } }) do
		Kit.ball(m, "Canopy", b[4], CFrame.new(b[1], b[2], b[3]), LEAF, Kit.Grass, { collide = false, query = false })
	end
	Kit.ball(m, "GoldLeaf", 0.5, CFrame.new(0.55, 4.5, -0.6), GOLD, Kit.Metal, { collide = false, query = false })
	return Kit.finish(m, plinth)
end

Decor.Names = { "PottedPlant", "Palm", "Poster", "Couch", "Rug", "NeonSign", "NeonStrip", "GoldPlant" }

function Decor.Build(itemId)
	local builder = Decor[itemId]
	assert(type(builder) == "function" and itemId ~= "Build", "Decor.Build: unknown item " .. tostring(itemId))
	return builder()
end

return Decor
