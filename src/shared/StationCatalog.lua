-- Placeable stations. Effects are applied in Economy.Layout.
-- footprint = { width, depth } in grid cells. Cost of the next one you buy:
-- baseCost × costGrowth ^ (owned − 1), where owned counts placed + stored.
-- Replace the placeholder look by adding a model named after the id to
-- ServerStorage/StationModels (pivot at base centre).
return {
	Shelf = {
		name = "Shelf", description = "Holds one product (20 space; upgrade to Metal 45 / Pallet 100). +5% sell rate when linked to a Packing Table",
		footprint = { 1, 2 }, tierUnlock = 1, baseCost = 400, costGrowth = 1.6,
		height = 7, color = Color3.fromRGB(148, 113, 78),
	},
	PackingTable = {
		name = "Packing Table", description = "−1s payout cycle (+10% at the Dock). Boosts touching Shelves",
		footprint = { 2, 2 }, tierUnlock = 1, baseCost = 300, costGrowth = 1.5,
		height = 3.5, color = Color3.fromRGB(203, 213, 225),
	},
	-- Free, always placed (starter kit and every new facility); movable, not sellable or storable
	OpsComputer = {
		name = "Ops Computer", description = "Manage Business: staff, ads, inventory, products, analytics",
		footprint = { 2, 2 }, tierUnlock = 1, baseCost = 0, costGrowth = 1, max = 1,
		height = 4, color = Color3.fromRGB(51, 65, 85), locked = true, hidden = true,
	},
	Desk = {
		name = "Desk", description = "Hire one staff member here (Post Job)",
		footprint = { 2, 2 }, tierUnlock = 1, baseCost = 1000, costGrowth = 1,
		height = 3, color = Color3.fromRGB(71, 85, 105),
	},
	RingLight = {
		name = "Ring Light", description = "Earns followers every minute",
		footprint = { 1, 1 }, tierUnlock = 1, baseCost = 500, costGrowth = 1,
		height = 6, color = Color3.fromRGB(250, 250, 250),
	},
	Conveyor = {
		name = "Conveyor", description = "Chain from a Shelf to a Packing Table: the chain lights up blue, boxes ride it, and the Shelf counts as linked (+5% sales)",
		footprint = { 1, 1 }, tierUnlock = 3, baseCost = 250, costGrowth = 1,
		height = 1.5, color = Color3.fromRGB(30, 41, 59),
	},
	ServerRack = {
		name = "Server Rack", description = "+1 inbox message and −15% inbox wait (max 3)",
		footprint = { 1, 2 }, tierUnlock = 4, baseCost = 50000, costGrowth = 1, max = 3,
		height = 8, color = Color3.fromRGB(15, 23, 42),
	},
}
