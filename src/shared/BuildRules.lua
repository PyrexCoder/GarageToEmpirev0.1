-- Placement rules shared by the server (authoritative) and client (ghost preview).
local Constants = require(script.Parent.Constants)
local Grid = require(script.Parent.Grid)
local StationCatalog = require(script.Parent.StationCatalog)
local DecorCatalog = require(script.Parent.DecorCatalog)
local Perks = require(script.Parent.Perks)

local BuildRules = {}

function BuildRules.Item(itemId)
	return StationCatalog[itemId] or DecorCatalog[itemId]
end

-- How many of an item the player owns (placed + stored)
function BuildRules.OwnedCount(data, itemId)
	local n = 0
	for _, entry in ipairs(data.placed) do
		if entry.itemId == itemId then n += 1 end
	end
	for _, entry in ipairs(data.storage) do
		if entry.itemId == itemId then n += 1 end
	end
	return n
end

function BuildRules.StoredEntry(data, itemId)
	for i, entry in ipairs(data.storage) do
		if entry.itemId == itemId then return entry, i end
	end
	return nil
end

-- Price of buying one more (ignores storage, which is free to place)
function BuildRules.ItemCost(data, itemId)
	local def = BuildRules.Item(itemId)
	if not def then return math.huge end
	local owned = BuildRules.OwnedCount(data, itemId)
	return math.floor(def.baseCost * def.costGrowth ^ (owned - 1) * (1 - Perks.Total(data, "build"))) -- Contractor perk
end

function BuildRules.DecorUnlocked(data, itemId)
	local def = DecorCatalog[itemId]
	if not def or not def.premium then return true end
	return data.gamepasses.PremiumDecor == true or data.unlockedDecor[itemId] == true
end

-- Cost to raise a tile to `level` at the current tier
function BuildRules.TileCost(tier, level)
	return Constants.TILE_BUY_COST[tier] * Constants.TILE_LEVEL_COST_MULT[level]
end

-- Can `itemId` go at cellKey/rotation? `ignoreUid` skips the item being moved.
-- Returns ok, errorCode
function BuildRules.CanPlace(data, itemId, cellKey, rotation, ignoreUid)
	local def = BuildRules.Item(itemId)
	if not def then return false, "invalid_item" end
	if type(rotation) ~= "number" or rotation ~= math.floor(rotation) or rotation < 0 or rotation > 3 then
		return false, "invalid_cell"
	end
	local x, z = Grid.Parse(cellKey)
	if not x then return false, "invalid_cell" end
	if data.facilityTier < def.tierUnlock then return false, "tier_locked" end
	if not BuildRules.DecorUnlocked(data, itemId) then return false, "decor_locked" end

	local occupied = {}
	for _, entry in ipairs(data.placed) do
		if entry.uid ~= ignoreUid then
			local other = BuildRules.Item(entry.itemId)
			local ex, ez = Grid.Parse(entry.cell)
			if other and ex then
				for _, c in ipairs(Grid.Cells(other.footprint, ex, ez, entry.rotation)) do
					occupied[Grid.Key(c[1], c[2])] = true
				end
			end
		end
	end

	for _, c in ipairs(Grid.Cells(def.footprint, x, z, rotation)) do
		if not Grid.InBounds(data.facilityTier, c[1], c[2]) then return false, "out_of_bounds" end
		local key = Grid.Key(c[1], c[2])
		if (data.tiles[key] or 0) < 1 then return false, "tile_not_bought" end
		if occupied[key] then return false, "cell_occupied" end
	end
	return true
end

return BuildRules
