-- Product models for all 15 SKUs (Phase 8 art pass), shown on Shelves by ShelfStockController.
--   Products.Build(skuId) -> Model named skuId. Installed to ReplicatedStorage/ProductModels.
-- ShelfStockController scales each model so its largest side is the product's box size
-- (0.5–1.4 studs) and puts the pivot 0.4 × that size above the board, so every model's pivot
-- sits 0.4 × its largest side above its base: it lands flush on the board at any scale.
-- Products face −X (Shelves are open on ±X). Built at a comfortable ~2–3 stud design size.
local Kit = require(script.Parent.ArtKit)

local Products = {}

local GOLD = Color3.fromRGB(212, 175, 55)
local CANVAS = Color3.fromRGB(232, 222, 202)
local HEATHER = Color3.fromRGB(150, 152, 156)
local AMBER = Color3.fromRGB(196, 140, 72)

local function p(m, name, size, cf, color, material, opts)
	opts = opts or {}
	opts.collide, opts.query = false, false
	return Kit.box(m, name, size, cf, color, material, opts)
end
local function cyl(m, name, length, diameter, cf, color, material, opts)
	opts = opts or {}
	opts.collide, opts.query = false, false
	return Kit.cyl(m, name, length, diameter, cf, color, material, opts)
end
local function ball(m, name, d, cf, color, material, opts)
	opts = opts or {}
	opts.collide, opts.query = false, false
	return Kit.ball(m, name, d, cf, color, material, opts)
end

-- World-space bounding box of every part (rotated boxes included)
local function bounds(m)
	local lo, hi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			local h = d.Size / 2
			for _, sx in ipairs({ -1, 1 }) do
				for _, sy in ipairs({ -1, 1 }) do
					for _, sz in ipairs({ -1, 1 }) do
						local c = d.CFrame * Vector3.new(sx * h.X, sy * h.Y, sz * h.Z)
						lo = Vector3.new(math.min(lo.X, c.X), math.min(lo.Y, c.Y), math.min(lo.Z, c.Z))
						hi = Vector3.new(math.max(hi.X, c.X), math.max(hi.Y, c.Y), math.max(hi.Z, c.Z))
					end
				end
			end
		end
	end
	return lo, hi
end

local function finish(m, primary)
	local lo, hi = bounds(m)
	local size = hi - lo
	local biggest = math.max(size.X, size.Y, size.Z)
	m.PrimaryPart = primary
	m.WorldPivot = CFrame.new((lo.X + hi.X) / 2, lo.Y + 0.4 * biggest, (lo.Z + hi.Z) / 2)
	return m
end

-- Folded garment: slab with a fold line, collar notch at the front (−X) end
local function folded(m, name, color, y, w, d, h)
	local slab = p(m, name, Vector3.new(w, h, d), CFrame.new(0, y + h / 2, 0), color, Kit.Fabric)
	p(m, name .. "Fold", Vector3.new(w + 0.02, 0.04, 0.06), CFrame.new(0, y + h * 0.55, -d * 0.18), color:Lerp(Color3.new(0, 0, 0), 0.15), Kit.Fabric)
	p(m, name .. "Fold", Vector3.new(w + 0.02, 0.04, 0.06), CFrame.new(0, y + h * 0.55, d * 0.18), color:Lerp(Color3.new(0, 0, 0), 0.15), Kit.Fabric)
	return slab
end

local BUILD = {}

function BUILD.basic_tshirt(m)
	local base = folded(m, "TeeBottom", Kit.BLACK, 0, 2.2, 2.6, 0.32)
	folded(m, "TeeTop", Kit.WHITE, 0.32, 2.2, 2.6, 0.32)
	p(m, "Collar", Vector3.new(0.5, 0.06, 0.9), CFrame.new(-0.75, 0.67, 0), Kit.STONE, Kit.Fabric)
	p(m, "Print", Vector3.new(0.6, 0.03, 0.6), CFrame.new(0.15, 0.655, 0), Kit.ACCENT, Kit.Fabric)
	return base
end

function BUILD.phone_case(m)
	-- Retail card standing upright with the case clipped to its front
	local card = p(m, "Card", Vector3.new(0.06, 2.8, 1.5), CFrame.new(0.1, 1.4, 0), Kit.WHITE)
	p(m, "HangTab", Vector3.new(0.07, 0.35, 0.6), CFrame.new(0.1, 2.95, 0), Kit.WHITE)
	p(m, "Case", Vector3.new(0.14, 2.1, 1.05), CFrame.new(0, 1.3, 0), Kit.BLACK)
	p(m, "CameraBump", Vector3.new(0.06, 0.45, 0.45), CFrame.new(-0.09, 2.05, 0.2), Kit.CHARCOAL)
	p(m, "Logo", Vector3.new(0.02, 0.2, 0.2), CFrame.new(-0.08, 1.2, 0), Kit.ACCENT, Kit.Neon)
	p(m, "Base", Vector3.new(0.6, 0.08, 1.5), CFrame.new(0.1, 0.04, 0), Kit.WHITE)
	return card
end

function BUILD.hoodie(m)
	local base = folded(m, "Hoodie", HEATHER, 0, 2.4, 2.8, 0.55)
	cyl(m, "Hood", 1.6, 0.6, Kit.alongZ(CFrame.new(-0.85, 0.75, 0)), HEATHER:Lerp(Color3.new(0, 0, 0), 0.1), Kit.Fabric)
	for _, z in ipairs({ -0.25, 0.25 }) do
		p(m, "Drawstring", Vector3.new(0.7, 0.05, 0.06), CFrame.new(-0.6, 0.58, z), Kit.WHITE, Kit.Fabric)
	end
	p(m, "Pocket", Vector3.new(0.7, 0.03, 1.4), CFrame.new(0.55, 0.565, 0), HEATHER:Lerp(Color3.new(0, 0, 0), 0.12), Kit.Fabric)
	return base
end

function BUILD.candle(m)
	local jar = cyl(m, "Jar", 1.8, 1.5, Kit.up(CFrame.new(0, 0.9, 0)), Kit.GLASS, Kit.Glass, { transparency = 0.35 })
	cyl(m, "Wax", 1.5, 1.38, Kit.up(CFrame.new(0, 0.78, 0)), Kit.OFFWHITE, Kit.Smooth)
	cyl(m, "Lid", 0.25, 1.56, Kit.up(CFrame.new(0, 1.93, 0)), Kit.WOOD, Kit.Wood)
	cyl(m, "Label", 0.7, 1.52, Kit.up(CFrame.new(0, 0.85, 0)), Kit.BLACK, Kit.Smooth)
	p(m, "LabelMark", Vector3.new(0.02, 0.25, 0.4), CFrame.new(-0.77, 0.85, 0), Kit.WHITE)
	return jar
end

-- One sneaker pointing −Z at x offset `x`
local function sneaker(m, x)
	local sole = p(m, "Sole", Vector3.new(0.9, 0.28, 2.4), CFrame.new(x, 0.14, 0), Kit.WHITE, Kit.Rubber)
	p(m, "Upper", Vector3.new(0.84, 0.7, 1.5), CFrame.new(x, 0.62, 0.4), Kit.BLACK, Kit.Fabric)
	local toe = Instance.new("WedgePart")
	toe.Name = "Toe"
	toe.Anchored, toe.CanCollide, toe.CanQuery = true, false, false
	toe.Size = Vector3.new(0.84, 0.5, 0.85)
	toe.CFrame = CFrame.new(x, 0.53, -0.75)
	toe.Color = Kit.BLACK
	toe.Material = Kit.Fabric
	toe.Parent = m
	p(m, "Collar", Vector3.new(0.86, 0.12, 0.7), CFrame.new(x, 0.98, 0.75), Kit.CHARCOAL, Kit.Fabric)
	p(m, "Heel", Vector3.new(0.86, 0.5, 0.1), CFrame.new(x, 0.7, 1.15), Kit.ACCENT, Kit.Fabric)
	for i = 0, 2 do
		p(m, "Lace", Vector3.new(0.5, 0.04, 0.06), CFrame.new(x, 0.98 - i * 0.1, -0.05 + i * 0.25) * CFrame.Angles(math.rad(-20), 0, 0), Kit.WHITE)
	end
	p(m, "Swoosh", Vector3.new(0.02, 0.12, 0.8), CFrame.new(x - 0.43 * math.sign(x), 0.55, 0.3), Kit.WHITE)
	return sole
end

function BUILD.sneakers(m)
	local first = sneaker(m, -0.5)
	sneaker(m, 0.5)
	return first
end

function BUILD.fragrance(m)
	local bottle = p(m, "Bottle", Vector3.new(1, 1.6, 1.4), CFrame.new(0, 0.8, 0), AMBER, Kit.Glass, { transparency = 0.25, reflectance = 0.15 })
	p(m, "Liquid", Vector3.new(0.85, 1.2, 1.25), CFrame.new(0, 0.66, 0), AMBER:Lerp(Color3.new(0, 0, 0), 0.25), Kit.Smooth, { transparency = 0.2 })
	cyl(m, "Collar", 0.15, 0.5, Kit.up(CFrame.new(0, 1.68, 0)), GOLD, Kit.Metal)
	p(m, "Cap", Vector3.new(0.7, 0.75, 0.7), CFrame.new(0, 2.12, 0), Kit.BLACK)
	p(m, "Label", Vector3.new(0.02, 0.45, 0.8), CFrame.new(-0.51, 0.8, 0), Kit.OFFWHITE)
	return bottle
end

function BUILD.smartwatch(m)
	-- Watch on a white display stand, face towards −X
	local stand = p(m, "Stand", Vector3.new(1, 0.15, 1.2), CFrame.new(0.1, 0.075, 0), Kit.WHITE)
	p(m, "Pillar", Vector3.new(0.5, 1.6, 0.9), CFrame.new(0.15, 0.95, 0), Kit.WHITE)
	p(m, "Strap", Vector3.new(0.62, 1.9, 0.7), CFrame.new(0.15, 1, 0), Kit.BLACK, Kit.Rubber)
	p(m, "Case", Vector3.new(0.22, 1, 0.85), CFrame.new(-0.24, 1.25, 0), Kit.BLACK, Kit.Metal)
	p(m, "Face", Vector3.new(0.02, 0.85, 0.7), CFrame.new(-0.36, 1.25, 0), Color3.fromRGB(24, 30, 42))
	p(m, "Ring", Vector3.new(0.02, 0.3, 0.3), CFrame.new(-0.375, 1.3, 0), Kit.ACCENT, Kit.Neon)
	p(m, "Crown", Vector3.new(0.12, 0.15, 0.08), CFrame.new(-0.24, 1.35, 0.47), Kit.STONE, Kit.Metal)
	return stand
end

function BUILD.stickers(m)
	local base
	for i = 0, 3 do
		local sheet = p(m, "Sheet", Vector3.new(1.8, 0.06, 2.3), CFrame.new(0, 0.03 + i * 0.07, 0) * CFrame.Angles(0, math.rad(i * 4 - 6), 0), Kit.WHITE)
		base = base or sheet
	end
	local dots = { { -0.4, -0.6, Kit.ACCENT }, { 0.35, -0.5, Kit.BLACK }, { -0.3, 0.4, Kit.WOOD }, { 0.4, 0.55, Kit.ACCENT }, { 0, 0, Kit.BLACK } }
	for _, d in ipairs(dots) do
		cyl(m, "Sticker", 0.04, 0.6, Kit.up(CFrame.new(d[1], 0.3, d[2])), d[3])
	end
	return base
end

function BUILD.snapback(m)
	local crown = cyl(m, "Crown", 1, 1.9, Kit.up(CFrame.new(0, 0.5, 0)), Kit.BLACK, Kit.Fabric)
	ball(m, "Dome", 1.9, CFrame.new(0, 0.95, 0), Kit.BLACK, Kit.Fabric)
	p(m, "Brim", Vector3.new(1.2, 0.08, 1.7), CFrame.new(-1.3, 0.12, 0) * CFrame.Angles(0, 0, math.rad(-6)), Kit.BLACK, Kit.Fabric)
	p(m, "UnderBrim", Vector3.new(1.15, 0.03, 1.6), CFrame.new(-1.3, 0.07, 0) * CFrame.Angles(0, 0, math.rad(-6)), Kit.ACCENT, Kit.Fabric)
	p(m, "Patch", Vector3.new(0.05, 0.4, 0.7), CFrame.new(-0.94, 0.8, 0), Kit.WHITE, Kit.Fabric)
	cyl(m, "Button", 0.1, 0.25, Kit.up(CFrame.new(0, 1.92, 0)), Kit.BLACK, Kit.Fabric)
	return crown
end

function BUILD.water_bottle(m)
	local body = cyl(m, "Body", 2.4, 0.95, Kit.up(CFrame.new(0, 1.2, 0)), Kit.WHITE, Kit.Metal)
	cyl(m, "Shoulder", 0.25, 0.75, Kit.up(CFrame.new(0, 2.52, 0)), Kit.WHITE, Kit.Metal)
	cyl(m, "Cap", 0.45, 0.7, Kit.up(CFrame.new(0, 2.85, 0)), Kit.BLACK, Kit.Smooth)
	p(m, "Loop", Vector3.new(0.12, 0.35, 0.5), CFrame.new(0, 3.2, 0), Kit.BLACK)
	cyl(m, "Band", 0.25, 0.97, Kit.up(CFrame.new(0, 0.5, 0)), Kit.ACCENT, Kit.Smooth)
	return body
end

function BUILD.tote_bag(m)
	local bag = p(m, "Bag", Vector3.new(0.4, 2, 1.9), CFrame.new(0, 1, 0), CANVAS, Kit.Fabric)
	for _, z in ipairs({ -0.5, 0.5 }) do
		-- Two straps rising from the top edge into a loop
		p(m, "Strap", Vector3.new(0.12, 0.9, 0.12), CFrame.new(0, 2.4, z - 0.2) * CFrame.Angles(math.rad(15), 0, 0), Kit.BLACK, Kit.Fabric)
		p(m, "Strap", Vector3.new(0.12, 0.9, 0.12), CFrame.new(0, 2.4, z + 0.2) * CFrame.Angles(math.rad(-15), 0, 0), Kit.BLACK, Kit.Fabric)
	end
	p(m, "Print", Vector3.new(0.02, 0.7, 0.7), CFrame.new(-0.21, 1.05, 0), Kit.BLACK, Kit.Fabric)
	p(m, "PrintDot", Vector3.new(0.02, 0.25, 0.25), CFrame.new(-0.22, 1.05, 0), Kit.ACCENT, Kit.Fabric)
	return bag
end

function BUILD.headphones(m)
	-- Over-ear headphones standing up, cups at ±Z, band arching over the top
	local r = 1.05
	local first
	for i = 0, 8 do
		local a = math.rad(180 * i / 8)
		local cf = CFrame.new(0, 1.2 + math.sin(a) * r, math.cos(a) * r) * CFrame.Angles(math.pi / 2 - a, 0, 0)
		local seg = p(m, "Band", Vector3.new(0.35, 0.16, 0.42), cf, Kit.BLACK, Kit.Smooth)
		first = first or seg
	end
	for _, sz in ipairs({ -1, 1 }) do
		cyl(m, "Cup", 0.45, 1.05, Kit.alongZ(CFrame.new(0, 0.75, sz * 1.05)), Kit.BLACK, Kit.Smooth)
		cyl(m, "Cushion", 0.18, 0.9, Kit.alongZ(CFrame.new(0, 0.75, sz * 0.78)), Kit.CHARCOAL, Kit.Fabric)
		cyl(m, "CupRing", 0.05, 0.6, Kit.alongZ(CFrame.new(0, 0.75, sz * 1.29)), Kit.STONE, Kit.Metal)
		p(m, "Yoke", Vector3.new(0.12, 0.5, 0.12), CFrame.new(0, 1.25, sz * 1.05), Kit.STONE, Kit.Metal)
	end
	return first
end

function BUILD.jacket(m)
	local base = folded(m, "Jacket", Kit.BLACK, 0, 2.5, 2.9, 0.6)
	p(m, "Zip", Vector3.new(2.1, 0.03, 0.05), CFrame.new(0.15, 0.615, 0), Kit.STONE, Kit.Metal)
	for _, sz in ipairs({ -1, 1 }) do
		p(m, "Collar", Vector3.new(0.6, 0.18, 0.75), CFrame.new(-0.95, 0.66, sz * 0.4) * CFrame.Angles(0, math.rad(sz * 20), 0), Kit.CHARCOAL, Kit.Fabric)
		p(m, "Pocket", Vector3.new(0.05, 0.03, 0.7), CFrame.new(0.4, 0.615, sz * 0.75), Kit.CHARCOAL, Kit.Fabric)
	end
	p(m, "Tag", Vector3.new(0.3, 0.02, 0.3), CFrame.new(-0.6, 0.61, 0), Kit.ACCENT, Kit.Fabric)
	return base
end

function BUILD.gaming_chair(m)
	-- Faces −X: seat, tall bucket back with accent stripes, headrest, gas lift, five-star base
	local seat = p(m, "Seat", Vector3.new(1.6, 0.3, 1.5), CFrame.new(0, 1.4, 0), Kit.BLACK, Kit.Fabric)
	for _, sz in ipairs({ -1, 1 }) do
		p(m, "Bolster", Vector3.new(1.5, 0.25, 0.2), CFrame.new(0, 1.62, sz * 0.7), Kit.ACCENT, Kit.Fabric)
		p(m, "BackWing", Vector3.new(0.3, 2.3, 0.25), CFrame.new(0.82, 2.75, sz * 0.62) * CFrame.Angles(0, 0, math.rad(-8)), Kit.BLACK, Kit.Fabric)
		p(m, "Stripe", Vector3.new(0.05, 2.2, 0.12), CFrame.new(0.66, 2.75, sz * 0.38) * CFrame.Angles(0, 0, math.rad(-8)), Kit.ACCENT, Kit.Fabric)
		p(m, "Armrest", Vector3.new(1, 0.12, 0.2), CFrame.new(-0.05, 2.05, sz * 0.9), Kit.CHARCOAL)
		p(m, "ArmPost", Vector3.new(0.12, 0.45, 0.12), CFrame.new(0.1, 1.8, sz * 0.9), Kit.CHARCOAL)
	end
	p(m, "Back", Vector3.new(0.3, 2.6, 1.15), CFrame.new(0.85, 2.9, 0) * CFrame.Angles(0, 0, math.rad(-8)), Kit.BLACK, Kit.Fabric)
	p(m, "Headrest", Vector3.new(0.2, 0.35, 0.7), CFrame.new(0.62, 3.75, 0) * CFrame.Angles(0, 0, math.rad(-8)), Kit.WHITE, Kit.Fabric)
	cyl(m, "Lift", 0.9, 0.22, Kit.up(CFrame.new(0, 0.85, 0)), Kit.STONE, Kit.Metal)
	for i = 0, 4 do
		local a = math.rad(i * 72)
		local tip = Vector3.new(math.cos(a) * 0.95, 0.25, math.sin(a) * 0.95)
		Kit.bar(m, "BaseLeg", Vector3.new(0, 0.4, 0), tip, 0.14, Kit.BLACK, Kit.Smooth, { collide = false, query = false })
		ball(m, "Caster", 0.25, CFrame.new(tip.X, 0.125, tip.Z), Kit.CHARCOAL, Kit.Rubber)
	end
	return seat
end

function BUILD.luxury_watch(m)
	-- Open presentation box: black shell, cream lining, three gold watches on pillows, lid open
	local box = p(m, "Box", Vector3.new(1.9, 0.6, 2.6), CFrame.new(0, 0.3, 0), Kit.BLACK, Kit.Smooth)
	p(m, "Lining", Vector3.new(1.7, 0.05, 2.4), CFrame.new(0, 0.61, 0), Kit.OFFWHITE, Kit.Fabric)
	p(m, "Lid", Vector3.new(0.15, 1.7, 2.6), CFrame.new(1.05, 1.2, 0) * CFrame.Angles(0, 0, math.rad(-12)), Kit.BLACK, Kit.Smooth)
	p(m, "LidLining", Vector3.new(0.03, 1.5, 2.4), CFrame.new(0.95, 1.2, 0) * CFrame.Angles(0, 0, math.rad(-12)), Kit.OFFWHITE, Kit.Fabric)
	for i, z in ipairs({ -0.8, 0, 0.8 }) do
		p(m, "Pillow", Vector3.new(0.9, 0.3, 0.55), CFrame.new(-0.15, 0.78, z), Kit.OFFWHITE, Kit.Fabric)
		cyl(m, "Bezel", 0.18, 0.55, Kit.up(CFrame.new(-0.15, 1.02, z)), GOLD, Kit.Metal)
		cyl(m, "Dial", 0.02, 0.42, Kit.up(CFrame.new(-0.15, 1.115, z)), if i == 2 then Kit.ACCENT else Color3.fromRGB(24, 30, 42), Kit.Smooth)
		p(m, "Band", Vector3.new(0.92, 0.06, 0.3), CFrame.new(-0.15, 0.95, z), GOLD, Kit.Metal)
	end
	return box
end

Products.Names = {
	"basic_tshirt", "phone_case", "hoodie", "candle", "sneakers", "fragrance", "smartwatch", "stickers",
	"snapback", "water_bottle", "tote_bag", "headphones", "jacket", "gaming_chair", "luxury_watch",
}

function Products.Build(skuId)
	local builder = BUILD[skuId]
	assert(builder, "Products.Build: no model for " .. tostring(skuId))
	local m = Kit.model(skuId)
	return finish(m, builder(m))
end

return Products
