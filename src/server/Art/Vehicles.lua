-- Delivery van (Phase 8 art pass): a modern high-roof electric van, ~15 studs long.
--   Vehicles.Build("DeliveryVan") / Vehicles.Build("DeliveryVanVIP") (gold body, black trim)
-- Installed to ReplicatedStorage/Vehicles. ShippingController uses DeliveryVanVIP for VIP
-- Brand Pack owners (falling back to recolouring the normal van).
-- Contract: pivot on the ground under the van's centre, front facing −Z (it drives nose-first
-- into the VanDock attachment); body panels carry Paint = "body"; `Sign` parts (one per side)
-- get the brand name on their Front face.
local Kit = require(script.Parent.ArtKit)

local Vehicles = {}

local GOLD = Color3.fromRGB(212, 175, 55)

local function van(name, body, trim, stripe, bodyMaterial)
	local m = Kit.model(name)
	local W, rideY = 6, 1.3 -- body width; underside height
	local function panel(partName, size, cf)
		local p = Kit.box(m, partName, size, cf, body, bodyMaterial)
		p:SetAttribute("Paint", "body")
		return p
	end

	-- Cargo body (high roof) and the cab nose
	local cargo = panel("Body", Vector3.new(W, 6.7, 11.4), CFrame.new(0, rideY + 3.35, 1.8))
	panel("Cab", Vector3.new(W, 2.7, 3.3), CFrame.new(0, rideY + 1.35, -5.75))
	Kit.deco(m, "RoofCap", Vector3.new(W - 0.4, 0.15, 11), CFrame.new(0, rideY + 6.77, 1.8), if body == Kit.WHITE then Kit.OFFWHITE else trim)
	-- Windscreen slopes from the bonnet up to the roof; wedges fill the A-pillars
	local glassBottom, glassTop = Vector3.new(0, rideY + 2.7, -5.9), Vector3.new(0, rideY + 6.3, -3.95)
	local span = (glassTop - glassBottom).Magnitude
	Kit.box(m, "Windscreen", Vector3.new(W - 0.5, span, 0.12),
		CFrame.lookAt((glassBottom + glassTop) / 2, (glassBottom + glassTop) / 2 + Vector3.new(0, glassTop.Z - glassBottom.Z, -(glassTop.Y - glassBottom.Y))),
		Color3.fromRGB(40, 48, 60), Kit.Glass, { transparency = 0.15, reflectance = 0.2, collide = false, query = false })
	for _, sx in ipairs({ -1, 1 }) do
		local pillar = Instance.new("WedgePart")
		pillar.Name = "Pillar"
		pillar.Anchored = true
		pillar.Size = Vector3.new(0.25, glassTop.Y - glassBottom.Y, glassTop.Z - glassBottom.Z + 0.05)
		pillar.CFrame = CFrame.new(sx * (W / 2 - 0.125), (glassTop.Y + glassBottom.Y) / 2, (glassTop.Z + glassBottom.Z) / 2 - 0.02)
		pillar.Color = body
		pillar.Material = bodyMaterial or Kit.Smooth
		pillar.CanCollide = false
		pillar.CanQuery = false
		pillar:SetAttribute("Paint", "body")
		pillar.Parent = m
		-- Cab door window and mirror
		Kit.deco(m, "DoorWindow", Vector3.new(0.06, 2.1, 2.2), CFrame.new(sx * (W / 2 + 0.02), rideY + 4.5, -2.6), Color3.fromRGB(40, 48, 60), Kit.Glass,
			{ transparency = 0.1, reflectance = 0.2 })
		Kit.deco(m, "Mirror", Vector3.new(0.5, 0.7, 0.2), CFrame.new(sx * (W / 2 + 0.3), rideY + 3.6, -4.6), trim)
		Kit.deco(m, "DoorSeam", Vector3.new(0.04, 4.6, 0.06), CFrame.new(sx * (W / 2 + 0.02), rideY + 2.6, -1.3), trim)
		-- Low accent stripe along each side
		Kit.deco(m, "Stripe", Vector3.new(0.05, 0.35, 14.6), CFrame.new(sx * (W / 2 + 0.03), rideY + 1.1, 0.1), stripe)
		-- Sliding-door handle
		Kit.deco(m, "Handle", Vector3.new(0.08, 0.15, 0.7), CFrame.new(sx * (W / 2 + 0.05), rideY + 2.4, 0.2), trim)
		-- Brand sign panel on the cargo side (Front face looks outwards)
		local sign = Kit.box(m, "Sign", Vector3.new(7.2, 2.6, 0.05),
			CFrame.new(sx * (W / 2 + 0.04), rideY + 4.4, 2.6) * CFrame.Angles(0, math.rad(-90 * sx), 0), body, Kit.Smooth,
			{ transparency = 1, collide = false, query = false })
		sign:SetAttribute("Side", if sx > 0 then "Right" else "Left")
	end
	-- Front: grille, headlights, bumper. Rear: doors seam, lights, bumper
	Kit.deco(m, "Grille", Vector3.new(4.2, 0.9, 0.08), CFrame.new(0, rideY + 1.2, -7.42), trim)
	Kit.deco(m, "LightBar", Vector3.new(W - 0.8, 0.12, 0.06), CFrame.new(0, rideY + 2.1, -7.42), Kit.WARM_LIGHT, Kit.Neon)
	for _, sx in ipairs({ -1, 1 }) do
		Kit.deco(m, "Headlight", Vector3.new(1.1, 0.35, 0.08), CFrame.new(sx * 2.2, rideY + 1.85, -7.43), Kit.WARM_LIGHT, Kit.Neon)
		Kit.deco(m, "TailLight", Vector3.new(0.35, 1.8, 0.06), CFrame.new(sx * (W / 2 - 0.3), rideY + 2.4, 7.53), Color3.fromRGB(170, 40, 40), Kit.Neon)
	end
	Kit.deco(m, "BumperFront", Vector3.new(W + 0.2, 0.7, 0.5), CFrame.new(0, rideY + 0.2, -7.45), trim)
	Kit.deco(m, "BumperRear", Vector3.new(W + 0.2, 0.7, 0.5), CFrame.new(0, rideY + 0.2, 7.6), trim)
	Kit.deco(m, "RearSeam", Vector3.new(0.06, 6, 0.04), CFrame.new(0, rideY + 3.2, 7.52), trim)
	Kit.deco(m, "Undertray", Vector3.new(W - 0.6, 0.5, 14), CFrame.new(0, rideY - 0.1, 0.1), Kit.CHARCOAL)
	-- Wheels with arches
	for _, sx in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -5, 4.9 }) do
			Kit.cyl(m, "Tyre", 0.9, 2.5, CFrame.new(sx * (W / 2 - 0.4), 1.25, z), Kit.CHARCOAL, Kit.Rubber, { collide = false, query = false })
			Kit.cyl(m, "Hub", 0.94, 1.2, CFrame.new(sx * (W / 2 - 0.4), 1.25, z), if name == "DeliveryVanVIP" then GOLD else Kit.STONE, Kit.Metal,
				{ collide = false, query = false })
			Kit.deco(m, "Arch", Vector3.new(0.1, 0.4, 3.1), CFrame.new(sx * (W / 2 + 0.04), 2.75, z), trim)
		end
	end
	return Kit.finish(m, cargo)
end

function Vehicles.Build(name)
	if name == "DeliveryVanVIP" then
		return van("DeliveryVanVIP", GOLD, Kit.BLACK, Kit.BLACK, Kit.Metal)
	end
	return van("DeliveryVan", Kit.WHITE, Kit.BLACK, Kit.ACCENT, Kit.Smooth)
end

Vehicles.Names = { "DeliveryVan", "DeliveryVanVIP" }

return Vehicles
