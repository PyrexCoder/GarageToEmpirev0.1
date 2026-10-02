-- Decor items. Placed on the grid like stations. `appeal` counts toward the Decor part of
-- the Facility Rating (Economy.RatingBreakdown; target appeal per tier in Constants).
-- premium = true: needs the Premium Decor gamepass or dev product, or unlocking the item with
-- `credits` (data.unlockedDecor).
-- Replace the placeholder look with a model in ServerStorage/StationModels named after the id.
return {
	PottedPlant = { name = "Potted Plant", footprint = { 1, 1 }, tierUnlock = 1, baseCost = 150, costGrowth = 1, appeal = 2, height = 4, color = Color3.fromRGB(34, 197, 94), cosmetic = true },
	Palm = { name = "Palm", footprint = { 1, 1 }, tierUnlock = 1, baseCost = 400, costGrowth = 1, appeal = 4, height = 9, color = Color3.fromRGB(22, 163, 74), cosmetic = true },
	Poster = { name = "Poster", footprint = { 1, 1 }, tierUnlock = 1, baseCost = 100, costGrowth = 1, appeal = 1, height = 6, color = Color3.fromRGB(244, 114, 182), cosmetic = true },
	Couch = { name = "Couch", footprint = { 2, 1 }, tierUnlock = 1, baseCost = 600, costGrowth = 1, appeal = 5, height = 3, color = Color3.fromRGB(99, 102, 241), cosmetic = true, colorable = true },
	Rug = { name = "Rug", footprint = { 2, 3 }, tierUnlock = 1, baseCost = 300, costGrowth = 1, appeal = 3, height = 0.2, color = Color3.fromRGB(234, 88, 12), cosmetic = true, colorable = true },
	NeonSign = { name = "Neon Sign", footprint = { 1, 1 }, tierUnlock = 1, baseCost = 500, costGrowth = 1, appeal = 5, height = 5, color = Color3.fromRGB(236, 72, 153), cosmetic = true, premium = true, credits = 30, neon = true },
	NeonStrip = { name = "Neon Strip", footprint = { 3, 1 }, tierUnlock = 1, baseCost = 500, costGrowth = 1, appeal = 5, height = 0.6, color = Color3.fromRGB(56, 189, 248), cosmetic = true, premium = true, credits = 30, neon = true },
	GoldPlant = { name = "Gold Plant", footprint = { 1, 1 }, tierUnlock = 1, baseCost = 1000, costGrowth = 1, appeal = 8, height = 5, color = Color3.fromRGB(234, 179, 8), cosmetic = true, premium = true, credits = 60 },
}
