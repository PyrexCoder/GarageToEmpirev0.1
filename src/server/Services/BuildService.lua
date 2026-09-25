-- Facility grid: tiles, placing/moving/selling stations and decor, moving to the
-- next facility tier, paint and brand name, and Ring Light followers.
-- All placement rules live in shared/BuildRules so the client preview matches.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local Constants = require(ReplicatedStorage.Shared.Constants)
local Grid = require(ReplicatedStorage.Shared.Grid)
local BuildRules = require(ReplicatedStorage.Shared.BuildRules)
local Economy = require(ReplicatedStorage.Shared.Economy)
local ProductCatalog = require(ReplicatedStorage.Shared.ProductCatalog)
local DataService = require(script.Parent.DataService)
local FacilityService = require(script.Parent.FacilityService)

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
local function toStorage(entry)
	return { uid = entry.uid, itemId = entry.itemId, paid = entry.paid, level = entry.level, assignedSku = entry.assignedSku }
end

-- The Ops Computer is always placed: first free 2×2 spot on bought tiles, front rows first
local function ensureOpsComputer(data)
	for i = #data.storage, 1, -1 do
		if data.storage[i].itemId == "OpsComputer" then table.remove(data.storage, i) end
	end
	for _, entry in ipairs(data.placed) do
		if entry.itemId == "OpsComputer" then return end
	end
	local cols, rows = Grid.Size(data.facilityTier)
	for z = 0, rows - 2 do
		for x = 0, cols - 2 do
			local key = Grid.Key(x, z)
			if BuildRules.CanPlace(data, "OpsComputer", key, 0) then
				table.insert(data.placed, { uid = newUid(data), itemId = "OpsComputer", cell = key, rotation = 0, paid = 0 })
				data.layoutVersion += 1
				return
			end
		end
	end
	-- No free bought spot (shouldn't happen): buy the corner and put it there
	for _, c in ipairs(Grid.Cells({ 2, 2 }, 0, 0, 0)) do
		data.tiles[Grid.Key(c[1], c[2])] = math.max(data.tiles[Grid.Key(c[1], c[2])] or 0, 1)
	end
	table.insert(data.placed, { uid = newUid(data), itemId = "OpsComputer", cell = Grid.Key(0, 0), rotation = 0, paid = 0 })
	data.layoutVersion += 1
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
	ensureOpsComputer(data)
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

	data.facilityTier = req.nextTier
	for _, entry in ipairs(data.placed) do
		if entry.itemId ~= "OpsComputer" then
			table.insert(data.storage, toStorage(entry))
		end
	end
	data.placed = {}
	data.tiles = Grid.StartingTiles(req.nextTier)
	data.gridTier = req.nextTier
	ensureOpsComputer(data) -- auto-placed in every facility
	data.layoutVersion += 1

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
	if type(text) ~= "string" then return false, "invalid_name" end
	text = text:gsub("^%s+", ""):gsub("%s+$", "")
	if #text == 0 or utf8.len(text) == nil or utf8.len(text) > Constants.BRAND_NAME_MAX_LENGTH then
		return false, "invalid_name"
	end
	local now = os.clock()
	if lastBrandNameAt[player] and now - lastBrandNameAt[player] < BRAND_NAME_COOLDOWN then
		return false, "too_fast"
	end
	lastBrandNameAt[player] = now

	local ok, filtered = pcall(function()
		local result = TextService:FilterStringAsync(text, player.UserId, Enum.TextFilterContext.PublicChat)
		return result:GetNonChatStringForBroadcastAsync()
	end)
	if not ok or type(filtered) ~= "string" then return false, "filter_failed" end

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
