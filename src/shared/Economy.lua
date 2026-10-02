-- Sales/ad/layout math shared by server (the real numbers) and client (display only),
-- so what the UI shows always matches what the server pays out.
local Constants = require(script.Parent.Constants)
local Grid = require(script.Parent.Grid)
local StationCatalog = require(script.Parent.StationCatalog)
local ProductCatalog = require(script.Parent.ProductCatalog)
local StaffCatalog = require(script.Parent.StaffCatalog)
local DecorCatalog = require(script.Parent.DecorCatalog)
local Perks = require(script.Parent.Perks)

local Economy = {}

-- Layout effects -------------------------------------------------------------

local layoutCache = setmetatable({}, { __mode = "k" }) -- [data] = result for data.layoutVersion

local function neighbourKeys(cells)
	local own, out = {}, {}
	for _, c in ipairs(cells) do
		own[Grid.Key(c[1], c[2])] = true
	end
	for _, c in ipairs(cells) do
		for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
			local key = Grid.Key(c[1] + d[1], c[2] + d[2])
			if not own[key] then out[key] = true end
		end
	end
	return out
end

-- Effects of the placed stations: product slots, staff seats, sell multiplier,
-- payout cycle reduction, followers/min, server racks. Cached per data.layoutVersion.
function Economy.Layout(data)
	local cached = layoutCache[data]
	if cached and cached.version == data.layoutVersion then return cached end

	local tier = data.facilityTier
	local stations = {}
	local occupant = {} -- cellKey -> station
	for _, entry in ipairs(data.placed) do
		local def = StationCatalog[entry.itemId]
		local x, z = Grid.Parse(entry.cell)
		if def and x then
			local cells = Grid.Cells(def.footprint, x, z, entry.rotation)
			-- Tile bonus uses the lowest tile level under the station
			local lowest = Constants.MAX_TILE_LEVEL
			for _, c in ipairs(cells) do
				lowest = math.min(lowest, data.tiles[Grid.Key(c[1], c[2])] or 0)
			end
			local station = { id = entry.itemId, uid = entry.uid, cells = cells, bonus = 1 + Constants.TILE_EFFECT_BONUS * lowest }
			table.insert(stations, station)
			for _, c in ipairs(cells) do
				occupant[Grid.Key(c[1], c[2])] = station
			end
		end
	end

	local dock = {}
	for _, c in ipairs(Grid.DockCells(tier)) do
		dock[Grid.Key(c[1], c[2])] = true
	end

	-- Packing Tables plus every Conveyor chained to one count as "linked"
	local linked = {}
	local queue = {}
	for _, s in ipairs(stations) do
		if s.id == "PackingTable" then
			linked[s] = true
			table.insert(queue, s)
		end
	end
	while #queue > 0 do
		local s = table.remove(queue)
		for key in pairs(neighbourKeys(s.cells)) do
			local n = occupant[key]
			if n and n.id == "Conveyor" and not linked[n] then
				linked[n] = true
				table.insert(queue, n)
			end
		end
	end

	local result = {
		version = data.layoutVersion,
		skuSlots = 0,
		staffSeats = 0,
		sellMultiplier = 1,
		payoutReduction = 0,
		followersPerMinute = 0,
		serverRacks = 0,
		linkedShelves = 0,
	}
	for _, s in ipairs(stations) do
		if s.id == "Shelf" then
			result.skuSlots += 1
			for key in pairs(neighbourKeys(s.cells)) do
				if occupant[key] and linked[occupant[key]] then
					result.linkedShelves += 1
					result.sellMultiplier += Constants.SHELF_LINK_SELL_BONUS * s.bonus
					break
				end
			end
		elseif s.id == "PackingTable" then
			local atDock = false
			for key in pairs(neighbourKeys(s.cells)) do
				if dock[key] then
					atDock = true
					break
				end
			end
			local reduction = Constants.PACKING_TABLE_PAYOUT_REDUCTION_SECONDS * s.bonus
			result.payoutReduction += if atDock then reduction * (1 + Constants.DOCK_BONUS) else reduction
		elseif s.id == "Desk" then
			result.staffSeats += 1
		elseif s.id == "RingLight" then
			result.followersPerMinute += (Constants.RINGLIGHT_FOLLOWERS_PER_MIN[tier] or 0) * s.bonus
		elseif s.id == "ServerRack" then
			result.serverRacks = math.min(StationCatalog.ServerRack.max, result.serverRacks + 1)
		end
	end

	-- Conveyor network (for drawing and the boxes that ride it):
	--   conveyors[cellKey] = { x, z, linked, e, w, n, s } — e/w/n/s: connects to a Conveyor, Shelf
	--     or Packing Table on that side (e = +x, n = +z)
	--   routes[shelfUid] = { cells = { cellKey… } along the conveyors, table = Packing Table uid }
	--     for every Shelf that's linked (empty cells when it touches the table directly)
	result.conveyors, result.routes = {}, {}
	local SIDES = { e = { 1, 0 }, w = { -1, 0 }, n = { 0, 1 }, s = { 0, -1 } }
	local dist, nextKey, tableOf = {}, {}, {} -- BFS from table-adjacent conveyors outward
	local frontier = {}
	for _, st in ipairs(stations) do
		if st.id == "Conveyor" then
			local c = st.cells[1]
			local info = { x = c[1], z = c[2], linked = linked[st] == true }
			for side, d in pairs(SIDES) do
				local n = occupant[Grid.Key(c[1] + d[1], c[2] + d[2])]
				info[side] = n ~= nil and (n.id == "Conveyor" or n.id == "Shelf" or n.id == "PackingTable")
				if n and n.id == "PackingTable" and dist[Grid.Key(c[1], c[2])] == nil then
					dist[Grid.Key(c[1], c[2])] = 0
					tableOf[Grid.Key(c[1], c[2])] = n.uid
					table.insert(frontier, Grid.Key(c[1], c[2]))
				end
			end
			result.conveyors[Grid.Key(c[1], c[2])] = info
		end
	end
	local head = 1
	while head <= #frontier do
		local key = frontier[head]
		head += 1
		local x, z = Grid.Parse(key)
		for _, d in pairs(SIDES) do
			local nk = Grid.Key(x + d[1], z + d[2])
			local n = occupant[nk]
			if n and n.id == "Conveyor" and dist[nk] == nil then
				dist[nk] = dist[key] + 1
				nextKey[nk] = key
				tableOf[nk] = tableOf[key]
				table.insert(frontier, nk)
			end
		end
	end
	for _, st in ipairs(stations) do
		if st.id == "Shelf" and st.uid then
			local best, bestDist, direct = nil, math.huge, nil
			for key in pairs(neighbourKeys(st.cells)) do
				local n = occupant[key]
				if n and n.id == "PackingTable" then direct = n.uid end
				if dist[key] and dist[key] < bestDist then best, bestDist = key, dist[key] end
			end
			if direct then
				result.routes[st.uid] = { cells = {}, table = direct }
			elseif best then
				local cells, key = {}, best
				while key do
					table.insert(cells, key)
					key = nextKey[key]
				end
				result.routes[st.uid] = { cells = cells, table = tableOf[best] }
			end
		end
	end

	layoutCache[data] = result
	return result
end

function Economy.SkuSlots(data)
	return Economy.Layout(data).skuSlots
end

-- Facility Rating parts, each 0–1 (weights in Constants.RATING_WEIGHTS):
--   floors     — concrete 1 pt, epoxy 2, polished 3; points / (cells × 2), capped at 1
--   decor      — total decor appeal / DECOR_APPEAL_TARGET[tier], capped at 1
--   operations — half for Shelves holding stock, half for Shelves linked to a Packing Table
function Economy.RatingBreakdown(data)
	local cols, rows = Grid.Size(data.facilityTier)
	local points = 0
	for _, level in pairs(data.tiles) do
		points += level
	end
	local floors = math.min(1, points / (cols * rows * 2))

	local appeal = 0
	local shelves, stocked = 0, 0
	for _, entry in ipairs(data.placed) do
		local decor = DecorCatalog[entry.itemId]
		if decor then
			appeal += decor.appeal or 0
		elseif entry.itemId == "Shelf" then
			shelves += 1
			local inv = entry.assignedSku ~= nil and entry.assignedSku ~= "" and data.inventory[entry.assignedSku]
			if inv and inv.stock > 0 then stocked += 1 end
		end
	end
	local target = Constants.DECOR_APPEAL_TARGET[data.facilityTier] or Constants.DECOR_APPEAL_TARGET[1]
	local decor = math.min(1, appeal / target)
	local operations = if shelves > 0
		then 0.5 * stocked / shelves + 0.5 * math.min(1, Economy.Layout(data).linkedShelves / shelves)
		else 0

	local w = Constants.RATING_WEIGHTS
	return {
		floors = floors, decor = decor, operations = operations, appeal = appeal, appealTarget = target,
		total = floors * w.floors + decor * w.decor + operations * w.operations,
	}
end

function Economy.FacilityRating(data)
	return Economy.RatingBreakdown(data).total
end

-- Requirements for moving to the next tier (nil at the top tier)
function Economy.MoveRequirements(data)
	local nextTier = data.facilityTier + 1
	local threshold = Constants.TIER_THRESHOLDS[nextTier]
	if not threshold then return nil end
	local rating = Economy.FacilityRating(data)
	local cost = Constants.MOVE_COST[nextTier]
	local req = {
		nextTier = nextTier,
		threshold = threshold,
		revenueOk = data.stats.totalRevenue >= threshold,
		rating = rating,
		ratingOk = rating >= Constants.MOVE_RATING_REQUIRED,
		cost = cost,
		cashOk = Economy.CanInvest(data, cost),
	}
	req.ready = req.revenueOk and req.ratingOk and req.cashOk
	return req
end

-- Physical stock ---------------------------------------------------------------
-- Each placed Shelf holds one product (entry.assignedSku, "" = empty) and has a
-- level (1 Wire, 2 Metal, 3 Pallet Rack) with SHELF_CAPACITY space. A product's
-- units take ProductCatalog unitSize space each. Stock + incoming must fit on the
-- product's shelves.

function Economy.ShelfCapacity(entry)
	return Constants.SHELF_CAPACITY[entry.level or 1] or Constants.SHELF_CAPACITY[1]
end

-- Placed shelves holding skuId, in fill order (by uid)
function Economy.ShelvesFor(data, skuId)
	local list = {}
	for _, entry in ipairs(data.placed) do
		if entry.itemId == "Shelf" and entry.assignedSku == skuId then
			table.insert(list, entry)
		end
	end
	table.sort(list, function(a, b) return a.uid < b.uid end)
	return list
end

function Economy.EmptyShelves(data)
	return Economy.ShelvesFor(data, "")
end

-- Most units of skuId its shelves can hold
function Economy.MaxStock(data, skuId)
	local sku = ProductCatalog[skuId]
	if not sku then return 0 end
	local space = 0
	for _, shelf in ipairs(Economy.ShelvesFor(data, skuId)) do
		space += Economy.ShelfCapacity(shelf)
	end
	return math.floor(space / sku.unitSize + 1e-6)
end

-- Units that can still be ordered in (max − stock − incoming). Wholesale-reserved
-- stock is packed at the Dock, so it doesn't take shelf space.
function Economy.RoomFor(data, skuId)
	local inv = data.inventory[skuId]
	if not inv then return 0 end
	local used = inv.stock + inv.incoming
	return math.max(0, Economy.MaxStock(data, skuId) - used)
end

-- How many units sit on each shelf: fills shelves in uid order.
-- Returns { [uid] = units }, plus units that don't fit (after shelves were removed)
function Economy.ShelfShares(data, skuId)
	local shares = {}
	local sku = ProductCatalog[skuId]
	local inv = data.inventory[skuId]
	local remaining = if inv then inv.stock else 0
	for _, shelf in ipairs(Economy.ShelvesFor(data, skuId)) do
		local fits = if sku then math.floor(Economy.ShelfCapacity(shelf) / sku.unitSize + 1e-6) else 0
		local take = math.min(remaining, fits)
		shares[shelf.uid] = take
		remaining -= take
	end
	return shares, remaining
end

-- Own-brand products (quality, names) -----------------------------------------

function Economy.QualityDef(quality)
	return Constants.QUALITY[quality] or Constants.QUALITY.Standard
end

-- The product's quality (Standard if not owned yet)
function Economy.QualityOf(data, skuId)
	local inv = data.inventory[skuId]
	return if inv and Constants.QUALITY[inv.quality] then inv.quality else "Standard"
end

-- The player's name for a product, or the catalog name
function Economy.ProductName(data, skuId)
	local inv = data and data.inventory[skuId]
	if inv and type(inv.customName) == "string" and inv.customName ~= "" then return inv.customName end
	local sku = ProductCatalog[skuId]
	return if sku then sku.name else tostring(skuId)
end

-- Sell price per unit at a quality (default: the product's current quality)
function Economy.UnitPrice(data, skuId, quality)
	local sku = ProductCatalog[skuId]
	if not sku then return 0 end
	return sku.sellPrice * Economy.QualityDef(quality or Economy.QualityOf(data, skuId)).price
end

-- Founder Perk total (shared/Perks.lua: the sum of the values picked, capped)
function Economy.PerkTotal(data, perkId)
	return Perks.Total(data, perkId)
end

-- Cost of restocking `units` (quality and the Supplier Friend perk apply), rounded up
function Economy.RestockCost(data, skuId, units)
	local sku = ProductCatalog[skuId]
	if not sku then return math.huge end
	units = units or sku.restockUnits
	local discount = math.max(0.3, 1 - Perks.Total(data, "restock"))
	local cost = sku.restockCost * units / sku.restockUnits * Economy.QualityDef(Economy.QualityOf(data, skuId)).restock * discount
	return math.max(1, math.ceil(cost))
end

-- Customer stars --------------------------------------------------------------

-- Moves `points` of weight from 1★ to 4★/5★ (negative moves the other way), never below 0
local function shiftStars(w, points)
	if points > 0 then
		local moved = math.min(points, w[1])
		w[1] -= moved
		w[4] += moved / 2
		w[5] += moved / 2
	elseif points < 0 then
		local take4, take5 = math.min(-points / 2, w[4]), math.min(-points / 2, w[5])
		w[4] -= take4
		w[5] -= take5
		w[1] += take4 + take5
	end
end

-- Star weights (1★..5★) for an order of `quality`: quality, followers, Loyal Customers perk
function Economy.StarWeights(data, quality)
	local w = table.clone(Constants.STAR_WEIGHTS)
	shiftStars(w, Economy.QualityDef(quality).starShift)
	local followers = math.max(1, data.followers or Constants.STARTING_FOLLOWERS)
	shiftStars(w, Constants.STAR_FOLLOWER_SHIFT * math.clamp(math.log10(followers / 100) / 4, 0, 1))
	local perk = math.min(w[1], Perks.Total(data, "stars"))
	w[1] -= perk
	w[5] += perk
	return w
end

-- Rolls 1–5 stars with `rng` (a Random)
function Economy.RollStars(data, quality, rng)
	local w = Economy.StarWeights(data, quality)
	local total = 0
	for _, v in ipairs(w) do total += v end
	local roll = rng:NextNumber() * total
	for stars, v in ipairs(w) do
		roll -= v
		if roll <= 0 then return stars end
	end
	return 5
end

-- Stock not already promised to queued orders (what a creator shipment can use)
function Economy.FreeStock(data, skuId)
	local inv = data.inventory[skuId]
	if not inv then return 0 end
	local free = inv.stock
	for _, order in ipairs(data.orderQueue or {}) do
		if order.skuId == skuId then free -= order.units or 0 end
		if order.skuId2 == skuId then free -= order.units2 or 0 end
	end
	return math.max(0, free)
end

-- Soft-lock safety net --------------------------------------------------------

-- Cheapest restock among owned products (skuId, cost), or nil if none owned
function Economy.CheapestRestock(data)
	local bestId, bestCost = nil, math.huge
	for skuId in pairs(data.inventory) do
		local cost = Economy.RestockCost(data, skuId)
		if cost < bestCost then
			bestId, bestCost = skuId, cost
		end
	end
	return bestId, bestCost
end

-- Cash kept back for restocking: investments (tiles, stations, decor, launches,
-- moving) can't take cash below the cheapest restock of an owned product.
-- Restocks, ads and wages are not limited by it.
function Economy.RestockReserve(data)
	local _, cost = Economy.CheapestRestock(data)
	return if cost == math.huge then 0 else cost
end

function Economy.SpendableCash(data)
	return math.max(0, data.cash - Economy.RestockReserve(data))
end

-- ok, errorCode for an investment of `cost`
function Economy.CanInvest(data, cost)
	if data.cash < cost then return false, "insufficient_funds" end
	if cost > 0 and data.cash - cost < Economy.RestockReserve(data) then return false, "restock_reserve" end
	return true
end

-- Returns the skuId that gets a free emergency restock when the player can't
-- earn anything: every product out of stock, nothing on the way, no pending
-- sales, and not enough cash for the cheapest restock. Otherwise nil.
function Economy.EmergencyRestockSku(data)
	if data.pendingBalance >= 1 then return nil end
	for _, inv in pairs(data.inventory) do
		if inv.stock > 0 or inv.incoming > 0 then return nil end
	end
	local skuId, cost = Economy.CheapestRestock(data)
	if skuId and data.cash < cost then return skuId end
	return nil
end

-- Staff ---------------------------------------------------------------------

-- Staff are hired at Desks (data.hires); each has a speed (0.8–1.2) that scales their effect

function Economy.StaffCount(data)
	return #(data.hires or {})
end

-- Number of hires in a role
function Economy.RoleCount(data, role)
	local n = 0
	for _, hire in ipairs(data.hires or {}) do
		if hire.role == role then n += 1 end
	end
	return n
end

-- Sum of speeds in a role: 2 Packers at 1.1 = 2.2 Packers' worth of effect
function Economy.StaffPower(data, role)
	local power = 0
	for _, hire in ipairs(data.hires or {}) do
		if hire.role == role then power += hire.speed or 1 end
	end
	return power
end

-- Total wages per sell tick
function Economy.WagesPerTick(data)
	local total = 0
	for _, hire in ipairs(data.hires or {}) do
		total += hire.wage or 0
	end
	return total * (1 - Perks.Total(data, "wages")) -- Great Culture perk
end

-- Wage per tick for a candidate of `role` at `speed`
function Economy.WageFor(role, speed)
	local def = StaffCatalog[role]
	return if def then def.wagePerTick * speed else 0
end

-- Multiplier on restock supply delay (Packers; the SupplierDelay event doubles the next one)
function Economy.SupplyDelayMultiplier(data)
	local packers = Economy.StaffPower(data, "Packer")
	return math.max(0.1, 1 - packers * Constants.PACKER_SUPPLY_DELAY_REDUCTION)
end

-- Sales ---------------------------------------------------------------------

-- Demand for one SKU before the customer ceiling
local function rawSellRate(sku, adLevel, data)
	local rate = sku.baseSellRate * Constants.DEMAND_SCALE * (1 + adLevel * sku.adSellBoost)
	if data then
		rate *= Constants.RATING_DEMAND_MIN + Constants.RATING_DEMAND_RANGE * Economy.FacilityRating(data)
		local marketers = Economy.StaffPower(data, "Marketer")
		rate *= Economy.Layout(data).sellMultiplier * (1 + marketers * Constants.MARKETER_SELL_BONUS)
		rate *= Economy.FollowerMultiplier(data)
		rate *= 1 + Perks.Total(data, "sales") -- Brand Buzz perk
		if data.badRep and (data.badRep[sku.id] or 0) > os.time() then
			rate *= 0.5 -- a Big creator called this product out
		end
	end
	return rate
end

-- Order size: 1..ORDER_UNITS_MAX[tier] units, so bigger facilities get bigger orders
function Economy.OrderUnitsMax(data)
	return Constants.ORDER_UNITS_MAX[data.facilityTier] or Constants.ORDER_UNITS_MAX[1]
end

-- Units per order for a product: its own orderUnits range, else 1 .. ORDER_UNITS_MAX[tier]
function Economy.OrderUnitsRange(data, sku)
	if sku and sku.orderUnits then return sku.orderUnits[1], sku.orderUnits[2] end
	return 1, Economy.OrderUnitsMax(data)
end

function Economy.AverageOrderUnits(data, sku)
	local low, high = Economy.OrderUnitsRange(data, sku)
	return (low + high) / 2
end

-- Customer orders per second for a SKU (units/s ÷ average order size)
function Economy.OrderRate(sku, adLevel, data)
	return Economy.SellRate(sku, adLevel, data) / Economy.AverageOrderUnits(data, sku)
end

-- People reached by ads per second (only products in stock run ads)
function Economy.ReachPerSecond(data)
	local total = 0
	for skuId, inv in pairs(data.inventory) do
		local sku = ProductCatalog[skuId]
		if sku then total += Economy.ActiveAdCostPerSecond(sku, inv) * Constants.REACH_PER_AD_DOLLAR end
	end
	return total * Economy.ReachMultiplier(data)
end

-- Viral Founder perk: more people reached per ad dollar
function Economy.ReachMultiplier(data)
	return 1 + Perks.Total(data, "reach")
end

-- Demand before the customer ceiling (Retail Placement sells outside the ceiling)
function Economy.RawSellRate(sku, adLevel, data)
	return rawSellRate(sku, adLevel, data)
end

-- Customer ceiling for the whole business (orders/min): grows with tier and followers
function Economy.MarketOrdersPerMinute(data)
	local base = Constants.MARKET_ORDERS_PER_MIN[data.facilityTier] or Constants.MARKET_ORDERS_PER_MIN[1]
	return base * Economy.FollowerMultiplier(data)
end

-- Share of raw demand that actually shows up. Total raw orders/min across products in
-- stock (plus `skuId` at `adLevel`, e.g. a product being previewed) levels off toward the
-- ceiling, so more products and ads always help, but less and less.
local function saturation(data, skuId, adLevel)
	local now = os.time()
	local sku = ProductCatalog[skuId]
	local raw = rawSellRate(sku, adLevel, data) / Economy.AverageOrderUnits(data, sku) * 60
	for otherId, inv in pairs(data.inventory) do
		local other = ProductCatalog[otherId]
		if other and otherId ~= skuId and inv.stock > 0 then
			raw += rawSellRate(other, Economy.EffectiveAdLevel(data, inv, now), data) / Economy.AverageOrderUnits(data, other) * 60
		end
	end
	if raw <= 0 then return 1 end
	local cap = Economy.MarketOrdersPerMinute(data)
	return cap * (1 - math.exp(-raw / cap)) / raw
end

-- Units per second a SKU sells at the given ad level (with the player's bonuses when data
-- is given). Customer demand: ads, followers, Facility Rating, linked Shelves, Marketers,
-- bad reputation, then the business's customer ceiling.
function Economy.SellRate(sku, adLevel, data)
	local rate = rawSellRate(sku, adLevel, data)
	if data then
		rate *= saturation(data, sku.id, adLevel)
	end
	return rate
end

-- Followers → sell-rate multiplier: 1 + log10(followers/100) × 0.3, clamped 0.5–4.0
function Economy.FollowerMultiplier(data)
	local followers = math.max(1, data.followers or Constants.STARTING_FOLLOWERS)
	local mult = 1 + math.log10(followers / 100) * Constants.FOLLOWER_SELL_SCALE
	return math.clamp(mult, Constants.FOLLOWER_MULT_MIN, Constants.FOLLOWER_MULT_MAX)
end

-- Ad level actually applied: the player's level, +1 while the AdBoost dev product
-- is active, +1 during a Viral event (both free — ad cost uses inv.adSpendLevel)
function Economy.EffectiveAdLevel(data, inv, now)
	local boosted = now < (data.adBoostExpiresAt or 0)
	local viral = data.events ~= nil and now < (data.events.viralUntil or 0)
	return inv.adSpendLevel + (boosted and 1 or 0) + (viral and 1 or 0)
end

-- Rebirth and DoubleCash multipliers applied to all revenue
function Economy.RevenueMultiplier(data)
	local manager = 1 + Constants.MANAGER_REVENUE_BONUS * Economy.StaffPower(data, "Manager")
	return data.rebirthMultiplier * (data.gamepasses.DoubleCash and 2 or 1) * manager
end

-- Cash per second from sales while the SKU is in stock
function Economy.RevenuePerSecond(sku, adLevel, data)
	return Economy.SellRate(sku, adLevel, data) * Economy.UnitPrice(data, sku.id) * Economy.RevenueMultiplier(data)
end

-- Seconds between payouts: shorter at higher tiers, with Packers and Packing Tables; never below the minimum
function Economy.PayoutCycleSeconds(data)
	local base = Constants.PAYOUT_CYCLE_SECONDS[data.facilityTier] or Constants.PAYOUT_CYCLE_SECONDS[1]
	local packers = Economy.StaffPower(data, "Packer")
	local reduction = packers * Constants.PACKER_PAYOUT_REDUCTION_SECONDS + Economy.Layout(data).payoutReduction
		+ Perks.Total(data, "van")
	return math.max(Constants.PAYOUT_MIN_CYCLE_SECONDS, base - reduction)
end

-- When the van will drop off a delivery that's ready at arrivesAt (the first van visit at or after it)
function Economy.DeliveryEta(data, arrivesAt)
	local t = data.nextPayoutAt
	if t <= 0 then return arrivesAt end
	local cycle = Economy.PayoutCycleSeconds(data)
	while t < arrivesAt do
		t += cycle
	end
	return t
end

-- Cash per second spent on ads at the player's chosen level (scaled with demand).
-- With data: ads are pay-per-customer, so near the customer ceiling they cost less too.
function Economy.AdCostPerSecond(sku, adLevel, data)
	local cost = sku.adCostPerLevel * adLevel * Constants.DEMAND_SCALE
	if data and cost > 0 then
		cost *= saturation(data, sku.id, adLevel) * (1 - Perks.Total(data, "ads")) -- Ad Wizard perk
	end
	return cost
end

-- What ads actually cost right now: paused (free) while the SKU is out of stock.
-- Without data: the full price (used for reach — ads reach people either way)
function Economy.ActiveAdCostPerSecond(sku, inv, data)
	if inv.stock <= 0 then return 0 end
	return Economy.AdCostPerSecond(sku, inv.adSpendLevel, data)
end

-- Loans ---------------------------------------------------------------------

-- Current income per minute (sales of products in stock, before running costs)
function Economy.IncomePerMinute(data)
	local now = os.time()
	local total = 0
	for skuId, inv in pairs(data.inventory) do
		local sku = ProductCatalog[skuId]
		if sku and inv.stock > 0 then
			total += Economy.RevenuePerSecond(sku, Economy.EffectiveAdLevel(data, inv, now), data) * 60
		end
	end
	return total
end

-- Cash a loan option (Constants.LOANS entry) pays out right now
function Economy.LoanAmount(data, def)
	return math.max(Constants.LOAN_MIN_AMOUNT, math.floor(Economy.IncomePerMinute(data) * def.minutes))
end

-- Seconds until the SKU sells out at its current rate (math.huge if not selling)
function Economy.SecondsOfStock(sku, inv, data, now)
	local rate = Economy.SellRate(sku, Economy.EffectiveAdLevel(data, inv, now), data)
	if rate <= 0 then return math.huge end
	return inv.stock / rate
end

return Economy
