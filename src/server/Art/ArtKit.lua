-- Shared palette and part helpers for the code-built art (Phase 8).
-- Style: clean, bright, modern startup. Soft whites, light wood, matte black, one accent
-- (the game's blue). Real-world proportions: 1 m ≈ 3 studs (a character is ~5.5 studs tall).
--
--   local m = Kit.model("Desk")
--   Kit.box(m, "Top", Vector3.new(6, 0.2, 3), CFrame.new(0, 3, 0), Kit.WOOD, Kit.Wood)
--   Kit.cyl(m, "Leg", 2.8, 0.2, Kit.up(CFrame.new(1, 1.4, 0)), Kit.BLACK)   -- vertical cylinder
--   Kit.finish(m, primaryPart)   -- pivot at the centre of the base (origin)
-- Builders always work at the origin with the model's front facing −Z.
local Kit = {}

-- Palette ------------------------------------------------------------------------------
Kit.WHITE = Color3.fromRGB(246, 246, 243) -- soft white (walls, furniture)
Kit.OFFWHITE = Color3.fromRGB(232, 230, 224) -- panels, cushions
Kit.CONCRETE = Color3.fromRGB(214, 213, 208) -- floors, aprons
Kit.STONE = Color3.fromRGB(176, 176, 172) -- kerbs, plinths
Kit.WOOD = Color3.fromRGB(209, 174, 128) -- light oak
Kit.WOOD_LIGHT = Color3.fromRGB(226, 199, 158) -- birch / ply edges
Kit.BLACK = Color3.fromRGB(34, 34, 36) -- matte black steel and plastic
Kit.CHARCOAL = Color3.fromRGB(58, 60, 64) -- screens off, rubber
Kit.GLASS = Color3.fromRGB(196, 222, 236)
Kit.ACCENT = Color3.fromRGB(37, 99, 235) -- the one accent colour (matches the UI's Primary)
Kit.GREEN = Color3.fromRGB(86, 140, 74) -- plants only
Kit.KRAFT = Color3.fromRGB(196, 160, 112) -- cardboard
Kit.WARM_LIGHT = Color3.fromRGB(255, 244, 222) -- light fixtures (Neon)

-- Materials used everywhere (kept together so the look is consistent)
Kit.Smooth = Enum.Material.SmoothPlastic
Kit.Wood = Enum.Material.Wood
Kit.Metal = Enum.Material.Metal
Kit.Glass = Enum.Material.Glass
Kit.Neon = Enum.Material.Neon
Kit.Concrete = Enum.Material.Concrete
Kit.Fabric = Enum.Material.Fabric
Kit.Cardboard = Enum.Material.Cardboard
Kit.Grass = Enum.Material.Grass -- classic part grass takes the part colour (LeafyGrass looked like wood)
Kit.Rubber = Enum.Material.Rubber
Kit.Plaster = Enum.Material.Plaster

function Kit.model(name)
	local m = Instance.new("Model")
	m.Name = name
	return m
end

-- A part. opts: collide (default true), query (default true), transparency, shadow (default true),
-- reflectance. Decorative pieces overhead should pass { collide = false, query = false }.
function Kit.box(parent, name, size, cframe, color, material, opts)
	opts = opts or {}
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Kit.Smooth
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = opts.collide ~= false
	p.CanQuery = opts.query ~= false
	p.CanTouch = false
	if opts.transparency then p.Transparency = opts.transparency end
	if opts.reflectance then p.Reflectance = opts.reflectance end
	if opts.shadow == false then p.CastShadow = false end
	p.Parent = parent
	return p
end

-- Decorative piece: no collision, not raycast (camera and clicks pass through)
function Kit.deco(parent, name, size, cframe, color, material, opts)
	opts = opts or {}
	opts.collide = false
	opts.query = false
	return Kit.box(parent, name, size, cframe, color, material, opts)
end

-- Turns a CFrame so a cylinder (whose axis is the part's X) stands upright / runs along Z
function Kit.up(cframe)
	return cframe * CFrame.Angles(0, 0, math.rad(90))
end
function Kit.alongZ(cframe)
	return cframe * CFrame.Angles(0, math.rad(90), 0)
end

-- Cylinder: `length` along the part's X axis (use Kit.up / Kit.alongZ to turn it)
function Kit.cyl(parent, name, length, diameter, cframe, color, material, opts)
	local p = Kit.box(parent, name, Vector3.new(length, diameter, diameter), cframe, color, material, opts)
	p.Shape = Enum.PartType.Cylinder
	return p
end

function Kit.ball(parent, name, diameter, cframe, color, material, opts)
	local p = Kit.box(parent, name, Vector3.new(diameter, diameter, diameter), cframe, color, material, opts)
	p.Shape = Enum.PartType.Ball
	return p
end

-- A straight bar between two points (thin box), for frames, legs at angles, handles
function Kit.bar(parent, name, a, b, thickness, color, material, opts)
	local length = (b - a).Magnitude
	local cf = CFrame.lookAt((a + b) / 2, b)
	return Kit.box(parent, name, Vector3.new(thickness, thickness, length), cf, color, material, opts)
end

-- Evenly spaced values from `from` to `to` (inclusive), about `step` apart
function Kit.spaced(from, to, step)
	local count = math.max(1, math.floor((to - from) / step + 0.5))
	local out = {}
	for i = 0, count do
		table.insert(out, from + (to - from) * i / count)
	end
	return out
end

-- Sets the model's pivot. With a PrimaryPart, Roblox uses PrimaryPart.CFrame * PivotOffset as
-- the model's pivot and ignores WorldPivot, so the offset is what has to be set.
function Kit.setPivot(model, primary, pivot)
	primary.PivotOffset = primary.CFrame:Inverse() * pivot
	model.PrimaryPart = primary
	model.WorldPivot = pivot
	return model
end

-- Pivot at the base centre (origin), facing −Z
function Kit.finish(model, primary)
	return Kit.setPivot(model, primary, CFrame.new(0, 0, 0))
end

return Kit
