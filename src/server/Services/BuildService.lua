-- Facility grid: tiles, placing/moving/selling stations and decor, moving to the
-- next facility tier, paint and brand name, and Ring Light followers.
-- All placement rules live in shared/BuildRules so the client preview matches.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local Grid = require(ReplicatedStorage.Shared.Grid)
local BuildRules = require(ReplicatedStorage.Shared.BuildRules)
local Economy = require(ReplicatedStorage.Shared.Economy)
local ProductCatalog = require(ReplicatedStorage.Shared.ProductCatalog)
local DataService = require(script.Parent.DataService)
local FacilityService = require(script.Parent.FacilityService)
local CreditService = require(script.Parent.CreditService)
local TextFilter = require(script.Parent.TextFilter)

local BRAND_NAME_COOLDOWN = 5

local BuildService = {}
local lastBrandNameAt = {}

local function changed(player, data)
	data.layoutVersion += 1
	FacilityService.RenderLayout(player)
	DataService.Sync(player)
end

local function newUid(data)
	local uid = data.nextItemUid
	data.nextItemUid += 1
	return uid
end

local function findPlaced(data, uid)
	for i, entry in ipairs(data.placed) do
		if entry.uid == uid then return entry, i end
	end
	return nil
end

-- Fresh tiles plus the free starter kit (Packing Table at the Dock, Shelf beside it)
-- Stored copy of a placed entry (shelves keep their level and product)
local placeFreeShelf -- defined below (used by starterLayout)

local function toStorage(entry)
	return { uid = entry.uid, itemId = entry.itemId, paid = entry.paid, level = entry.level, assignedSku = entry.assignedSku, color = entry.color }
end

-- Best free spot for the Ops Computer: the middle of the back wall, or as far back as the
-- bought floor allows (rows back to front, columns from the centre outward)
local function opsSpot(data)
	local cols, rows = Grid.Size(data.facilityTier)
	local centre = math.floor((cols - 2) / 2)
	for z = rows - 2, 0, -1 do
		for d = 0, cols do
			for _, x in ipairs(if d == 0 then { centre } else { centre - d, centre + d }) do
				local key = Grid.Key(x, z)
				if x >= 0 and x <= cols - 2 and BuildRules.CanPlace(data, "OpsComputer", key, 0) then
					return key
				end
			end
		end
	end
	return nil
end

-- The Ops Computer is always placed. `relocate` = move an existing one to the back wall
-- (used for every new facility); otherwise only places one if it's missing.
local function ensureOpsComputer(data, relocate)
	for i = #data.storage, 1, -1 do
		if data.storage[i].itemId == "OpsComputer" then table.remove(data.storage, i) end
	end
	local uid
	for i, entry in ipairs(data.placed) do
		if entry.itemId == "OpsComputer" then
			if not relocate then return end
			uid = entry.uid
			table.remove(data.placed, i)
			break
		end
	end
	local key = opsSpot(data)
	if key then
		table.insert(data.placed, { uid = uid or newUid(data), itemId = "OpsComputer", cell = key, rotation = 0, paid = 0 })
		data.layoutVersion += 1
		return
	end
	-- No free bought spot (shouldn't happen): buy the corner and put it there
	for _, c in ipairs(Grid.Cells({ 2, 2 }, 0, 0, 0)) do
		data.tiles[Grid.Key(c[1], c[2])] = math.max(data.tiles[Grid.Key(c[1], c[2])] or 0, 1)
	end
	table.insert(data.placed, { uid = uid or newUid(data), itemId = "OpsComputer", cell = Grid.Key(0, 0), rotation = 0, paid = 0 })
	data.layoutVersion += 1
end

-- A free empty Shelf on the first spot that fits (Head Start perk), nearest the Dock first
placeFreeShelf = function(data)
	local cols, rows = Grid.Size(data.facilityTier)
	for z = 0, rows - 1 do
		for x = 0, cols - 1 do
			local key = Grid.Key(x, z)
			if BuildRules.CanPlace(data, "Shelf", key, 0) then
				table.insert(data.placed, { uid = newUid(data), itemId = "Shelf", cell = key, rotation = 0, paid = 0, level = 1, assignedSku = "" })
				data.layoutVersion += 1
				return true
			end
		end
	end
	return false
end

-- Fresh tiles plus the free starter kit: Ops Computer, Packing Table at the Dock,
-- and a Shelf beside it already holding the starter product
local function starterLayout(data)
	local tier = data.facilityTier
	data.tiles = Grid.StartingTiles(tier)
	data.gridTier = tier
	data.placed = {}
	data.storage = {}
	local _, dockStart = Grid.DockCells(tier)
	table.insert(data.placed, { uid = newUid(data), itemId = "PackingTable", cell = Grid.Key(dockStart, 0), rotation = 0, paid = 0 })
	table.insert(data.placed, {
		uid = newUid(data), itemId = "Shelf", cell = Grid.Key(dockStart + 2, 0), rotation = 0, paid = 0,
		level = 1, assignedSku = Constants.STARTER_SKUS[1],
	})
	ensureOpsComputer(data, true)
	-- Head Start perk: extra free empty Shelves
	for _ = 1, Economy.PerkStacks(data, "shelf") do
		placeFreeShelf(data)
	end
	data.layoutVersion += 1
end

-- Saves from before shelves had levels/products: give every shelf a level, then
-- put owned products that have no shelf onto empty ones
local function migrateShelves(data)
	for _, entry in ipairs(data.placed) do
		if entry.itemId == "Shelf" then
			entry.level = entry.level or 1
			if entry.assignedSku == nil or (entry.assignedSku ~= "" and not data.inventory[entry.assignedSku]) then
				entry.assignedSku = ""
			end
		end
	end
	for skuId in pairs(data.inventory) do
		if #Economy.ShelvesFor(data, skuId) == 0 then
			local empty = Economy.EmptyShelves(data)[1]
			if empty then empty.assignedSku = skuId end
		end
	end
	data.layoutVersion += 1
end

-- Call after load: sets up the grid for new players and saves from before the grid existed
function BuildService.OnLoaded(player)
	local data = DataService.Get(player)
	if not data then return end
	if data.gridTier == 0 then
		starterLayout(data)
	elseif data.gridTier ~= data.facilityTier then
		-- Tier changed without a move (e.g. old save): store everything, fresh tiles
		for _, entry in ipairs(data.placed) do
			table.insert(data.storage, toStorage(entry))
		end
		data.placed = {}
		data.tiles = Grid.StartingTiles(data.facilityTier)
		data.gridTier = data.facilityTier
		data.layoutVersion += 1
	end
	migrateShelves(data)
	ensureOpsComputer(data)
end

-- Rebirth: tiles, placed items and storage back to the starter kit (tier already reset)
function BuildService.ResetForRebirth(data)
	starterLayout(data)
end

function BuildService.PlaceFreeShelf(player)
	local data = DataService.Get(player)
	if data and placeFreeShelf(data) then changed(player, data) end
end

-- Saved layouts ("Rebuild Layout" after Sell the Brand) ------------------------

-- Remembers this facility's tiles and placed items (not the Ops Computer), per tier
function BuildService.SaveLayout(data)
	local items = {}
	for _, entry in ipairs(data.placed) do
		if entry.itemId ~= "OpsComputer" then
			table.insert(items, { itemId = entry.itemId, cell = entry.cell, rotation = entry.rotation, level = entry.level, color = entry.color })
		end
	end
	data.savedLayouts[tostring(data.facilityTier)] = { tiles = table.clone(data.tiles), items = items }
end

-- Re-buys the saved layout for the current tier: floor tiles first (front rows first), then
-- items in their saved order and Shelf levels, as far as cash (above the restock reserve) allows.
-- Returns true, { placed, skipped }.
function BuildService.RebuildLayout(player)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local layout = data.savedLayouts[tostring(data.facilityTier)]
	if not layout then return false, "no_layout" end

	local keys = {}
	for key in pairs(layout.tiles) do table.insert(keys, key) end
	table.sort(keys, function(a, b)
		local ax, az = Grid.Parse(a)
		local bx, bz = Grid.Parse(b)
		if az ~= bz then return (az or 0) < (bz or 0) end
		return (ax or 0) < (bx or 0)
	end)
	for _, key in ipairs(keys) do
		local x, z = Grid.Parse(key)
		if x and Grid.InBounds(data.facilityTier, x, z) then
			while (data.tiles[key] or 0) < layout.tiles[key] do
				local nextLevel = (data.tiles[key] or 0) + 1
				local cost = BuildRules.TileCost(data.facilityTier, nextLevel)
				if not Economy.CanInvest(data, cost) then break end
				data.cash -= cost
				data.tiles[key] = nextLevel
			end
		end
	end
	data.layoutVersion += 1

	local placedCount, skipped = 0, 0
	for _, item in ipairs(layout.items) do
		local already = false
		for _, entry in ipairs(data.placed) do
			if entry.itemId == item.itemId and entry.cell == item.cell and entry.rotation == item.rotation then
				already = true
				break
			end
		end
		if not already then
			local ok = BuildRules.CanPlace(data, item.itemId, item.cell, item.rotation)
			local cost = BuildRules.ItemCost(data, item.itemId)
			local stored = BuildRules.StoredEntry(data, item.itemId)
			local def = BuildRules.Item(item.itemId)
			local underMax = stored or not def.max or BuildRules.OwnedCount(data, item.itemId) < def.max
			if ok and underMax and (stored or Economy.CanInvest(data, cost)) then
				local _, index = BuildRules.StoredEntry(data, item.itemId)
				local entry
				if stored then
					entry = table.remove(data.storage, index)
					entry.assignedSku = if entry.assignedSku and data.inventory[entry.assignedSku] then entry.assignedSku else ""
				else
					data.cash -= cost
					entry = { uid = newUid(data), itemId = item.itemId, paid = cost }
				end
				entry.cell, entry.rotation = item.cell, item.rotation
				entry.color = item.color or entry.color
				if item.itemId == "Shelf" then
					entry.level = entry.level or 1
					entry.assignedSku = entry.assignedSku or ""
					-- Shelf upgrades up to the saved level
					while (item.level or 1) > entry.level do
						local nextLevel = entry.level + 1
						local upCost = Constants.SHELF_UPGRADE_COST[nextLevel]
						if not upCost or data.facilityTier < Constants.SHELF_LEVEL_TIER[nextLevel] or not Economy.CanInvest(data, upCost) then break end
						data.cash -= upCost
						entry.level = nextLevel
					end
				end
				table.insert(data.placed, entry)
				data.layoutVersion += 1
				placedCount += 1
			else
				skipped += 1
			end
		end
	end
	FacilityService.SetTier(player, data.facilityTier) -- redraw tiles and items
	DataService.Sync(player)
	return true, { placed = placedCount, skipped = skipped }
end

function BuildService.BuyTile(player, cellKey)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local x, z = Grid.Parse(cellKey)
	if not x or not Grid.InBounds(data.facilityTier, x, z) then return false, "invalid_cell" end
	if (data.tiles[cellKey] or 0) >= 1 then return false, "already_bought" end
	local cost = BuildRules.TileCost(data.facilityTier, 1)
	local canPay, payErr = Economy.CanInvest(data, cost)
	if not canPay then return false, payErr end
	data.cash -= cost
	data.tiles[cellKey] = 1
	data.layoutVersion += 1
	FacilityService.UpdateTile(player, cellKey)
	DataService.Sync(player)
	return true
end

function BuildService.UpgradeTile(player, cellKey)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local x, z = Grid.Parse(cellKey)
	if not x or not Grid.InBounds(data.facilityTier, x, z) then return false, "invalid_cell" end
	local level = data.tiles[cellKey] or 0
	if level < 1 then return false, "tile_not_bought" end
	if level >= Constants.MAX_TILE_LEVEL then return false, "max_level" end
	local cost = BuildRules.TileCost(data.facilityTier, level + 1)
	local canPay, payErr = Economy.CanInvest(data, cost)
	if not canPay then return false, payErr end
	data.cash -= cost
	data.tiles[cellKey] = level + 1
	data.layoutVersion += 1
	FacilityService.UpdateTile(player, cellKey)
	DataService.Sync(player)
	return true
end

-- Sells back the tile's top upgrade (polished → epoxy, epoxy → concrete) for
-- SELL_REFUND of that upgrade's cost. Concrete can't be sold (fresh facilities
-- start with free concrete, so refunding it would be free money).
function BuildService.SellTileUpgrade(player, cellKey)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local x, z = Grid.Parse(cellKey)
	if not x or not Grid.InBounds(data.facilityTier, x, z) then return false, "invalid_cell" end
	local level = data.tiles[cellKey] or 0
	if level <= 1 then return false, "cannot_sell_concrete" end
	local refund = math.floor(BuildRules.TileCost(data.facilityTier, level) * Constants.SELL_REFUND)
	data.tiles[cellKey] = level - 1
	data.cash += refund
	data.layoutVersion += 1
	FacilityService.UpdateTile(player, cellKey)
	DataService.Sync(player)
	return true, refund
end

-- Places from storage if one is stored (free), otherwise buys a new one
function BuildService.PlaceItem(player, itemId, cellKey, rotation)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local ok, err = BuildRules.CanPlace(data, itemId, cellKey, rotation)
	if not ok then return false, err end

	local stored, index = BuildRules.StoredEntry(data, itemId)
	local entry
	if stored then
		table.remove(data.storage, index)
		entry = { uid = stored.uid, itemId = itemId, paid = stored.paid, level = stored.level, assignedSku = stored.assignedSku }
		-- A stored shelf keeps its level and product (if you still sell it)
		if itemId == "Shelf" and entry.assignedSku and entry.assignedSku ~= "" and not data.inventory[entry.assignedSku] then
			entry.assignedSku = ""
		end
	else
		local def = BuildRules.Item(itemId)
		if def.max and BuildRules.OwnedCount(data, itemId) >= def.max then return false, "max_owned" end
		local cost = BuildRules.ItemCost(data, itemId)
		local canPay, payErr = Economy.CanInvest(data, cost)
		if not canPay then return false, payErr end
		data.cash -= cost
		entry = { uid = newUid(data), itemId = itemId, paid = cost }
	end
	if itemId == "Shelf" then
		entry.level = entry.level or 1
		entry.assignedSku = entry.assignedSku or ""
	end
	entry.cell = cellKey
	entry.rotation = rotation
	table.insert(data.placed, entry)
	changed(player, data)
	return true
end

-- Colourable decor (Couch, Rug): pick one of Constants.FABRIC_COLORS. Free, cosmetic.
function BuildService.SetItemColor(player, uid, colorIndex)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local entry = findPlaced(data, uid)
	if not entry then return false, "invalid_item" end
	local def = BuildRules.Item(entry.itemId)
	if not def or not def.colorable then return false, "not_colorable" end
	if type(colorIndex) ~= "number" or not Constants.FABRIC_COLORS[colorIndex] then return false, "invalid_paint" end
	entry.color = colorIndex
	FacilityService.RenderLayout(player)
	DataService.Sync(player)
	return true
end

function BuildService.MoveItem(player, uid, cellKey, rotation)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local entry = findPlaced(data, uid)
	if not entry then return false, "invalid_item" end
	local ok, err = BuildRules.CanPlace(data, entry.itemId, cellKey, rotation, uid)
	if not ok then return false, err end
	entry.cell = cellKey
	entry.rotation = rotation
	changed(player, data)
	return true
end

-- Refunds SELL_REFUND of what was paid (starter kit items were free, so refund 0)
function BuildService.SellItem(player, uid)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local entry, index = findPlaced(data, uid)
	if not entry then return false, "invalid_item" end
	local def = BuildRules.Item(entry.itemId)
	if def and def.locked then return false, "cant_sell" end
	if entry.itemId == "Shelf" and entry.assignedSku ~= "" and (Economy.ShelfShares(data, entry.assignedSku)[entry.uid] or 0) > 0 then
		return false, "shelf_not_empty"
	end
	if entry.itemId == "Desk" then
		for _, hire in ipairs(data.hires) do
			if hire.deskUid == uid then return false, "desk_occupied" end
		end
	end
	table.remove(data.placed, index)
	local refund = math.floor((entry.paid or 0) * Constants.SELL_REFUND)
	data.cash += refund
	changed(player, data)
	return true, refund
end

-- Moves to the next facility tier when revenue, rating and cash requirements are all met
function BuildService.MoveFacility(player, skipRequirements)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local req = Economy.MoveRequirements(data)
	if not req then return false, "max_tier" end
	if not skipRequirements then
		if not req.revenueOk then return false, "revenue_too_low" end
		if not req.ratingOk then return false, "rating_too_low" end
		if not req.cashOk then return false, select(2, Economy.CanInvest(data, req.cost)) end
		data.cash -= req.cost
	end

	-- The base expands: tiles and items keep their spots, shifted so they stay lined up
	-- with the Dock (centred on the front edge). New cells start unbought.
	BuildService.SaveLayout(data) -- this facility's layout, for Rebuild after a rebirth
	local _, oldDock = Grid.DockCells(data.facilityTier)
	local _, newDock = Grid.DockCells(req.nextTier)
	local shift = newDock - oldDock
	data.facilityTier = req.nextTier
	local tiles = {}
	for key, level in pairs(data.tiles) do
		local x, z = Grid.Parse(key)
		if x and Grid.InBounds(req.nextTier, x + shift, z) then tiles[Grid.Key(x + shift, z)] = level end
	end
	data.tiles = tiles
	local kept = {}
	for _, entry in ipairs(data.placed) do
		local x, z = Grid.Parse(entry.cell)
		local def = BuildRules.Item(entry.itemId)
		local fits = x ~= nil and def ~= nil
		if fits then
			local w, d = Grid.Dims(def.footprint, entry.rotation)
			fits = Grid.InBounds(req.nextTier, x + shift, z) and Grid.InBounds(req.nextTier, x + shift + w - 1, z + d - 1)
		end
		if fits then
			entry.cell = Grid.Key(x + shift, z)
			table.insert(kept, entry)
		elseif entry.itemId ~= "OpsComputer" then
			table.insert(data.storage, toStorage(entry))
		end
	end
	data.placed = kept
	data.gridTier = req.nextTier
	ensureOpsComputer(data, true) -- back wall of the new facility
	data.layoutVersion += 1
	CreditService.Award(player, Constants.CREDITS_PER_MOVE, "Moved to a bigger facility")

	FacilityService.SetTier(player, req.nextTier)
	DataService.Sync(player)
	return true
end

-- Put a product on a shelf ("" empties it). Only when that shelf holds none of its current product.
function BuildService.AssignShelf(player, uid, skuId)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local entry = findPlaced(data, uid)
	if not entry or entry.itemId ~= "Shelf" then return false, "invalid_item" end
	if skuId ~= "" then
		local sku = ProductCatalog[skuId]
		if not sku then return false, "invalid_sku" end
		if data.facilityTier < sku.unlockTier then return false, "tier_locked" end
	end
	if entry.assignedSku == skuId then return true end
	if entry.assignedSku ~= "" and (Economy.ShelfShares(data, entry.assignedSku)[entry.uid] or 0) > 0 then
		return false, "shelf_not_empty"
	end
	entry.assignedSku = skuId
	changed(player, data)
	return true
end

function BuildService.UpgradeShelf(player, uid)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local entry = findPlaced(data, uid)
	if not entry or entry.itemId ~= "Shelf" then return false, "invalid_item" end
	local nextLevel = (entry.level or 1) + 1
	if not Constants.SHELF_CAPACITY[nextLevel] then return false, "max_level" end
	if data.facilityTier < Constants.SHELF_LEVEL_TIER[nextLevel] then return false, "tier_locked" end
	local cost = Constants.SHELF_UPGRADE_COST[nextLevel]
	local canPay, payErr = Economy.CanInvest(data, cost)
	if not canPay then return false, payErr end
	data.cash -= cost
	entry.level = nextLevel
	changed(player, data)
	return true
end

function BuildService.SetPaint(player, target, colorIndex)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	if target ~= "walls" and target ~= "floor" then return false, "invalid_paint" end
	if type(colorIndex) ~= "number" or not Constants.PAINT_COLORS[colorIndex] then return false, "invalid_paint" end
	data.paint[target] = colorIndex
	FacilityService.ApplyCustomization(player)
	DataService.Sync(player)
	return true
end

-- Filtered with TextService; rejected if filtering fails
function BuildService.SetBrandName(player, text)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local now = os.clock()
	if lastBrandNameAt[player] and now - lastBrandNameAt[player] < BRAND_NAME_COOLDOWN then
		return false, "too_fast"
	end
	lastBrandNameAt[player] = now

	local ok, filtered = TextFilter.Name(player, text, Constants.BRAND_NAME_MAX_LENGTH)
	if not ok then return false, filtered end

	data.brandName = filtered
	FacilityService.ApplyCustomization(player)
	DataService.Sync(player)
	return true, filtered
end

-- Tick: Ring Lights earn followers
function BuildService.Tick(player, dt)
	local data = DataService.Get(player)
	if not data then return end
	local perMinute = Economy.Layout(data).followersPerMinute
	if perMinute > 0 then
		data.followers += perMinute * dt / 60
	end
end

function BuildService.PlayerRemoving(player)
	lastBrandNameAt[player] = nil
end

return BuildService
