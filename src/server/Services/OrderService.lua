-- Order queue: sales arrive as orders the player accepts (or Customer Service
-- auto-accepts). One order per SKU per tick, holding that tick's units.
--   Normal  — expires after ORDER_EXPIRY_SECONDS; missed if it expires or the queue is full
--   Rush    — +50%, expires when the next van leaves; expiring or declining costs 2% followers
--   Bundle  — two products, needs stock of both, +25% (Tier 2+)
--   Return  — accepting refunds 50% of a recent order (pending first, then cash);
--             declining or ignoring costs 1% followers (Tier 2+)
-- A BulkOrder event turns one SKU's next order into a big Normal order (gold border).
-- Accepting takes the stock and adds the order to pendingBalance (paid at the next payout).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local Economy = require(ReplicatedStorage.Shared.Economy)
local ProductCatalog = require(ReplicatedStorage.Shared.ProductCatalog)
local DataService = require(script.Parent.DataService)

local OrderService = {}
local rng = Random.new()

local function findOrder(data, id)
	for i, order in ipairs(data.orderQueue) do
		if order.id == id then return order, i end
	end
	return nil
end

local function loseFollowers(data, share)
	data.followers = math.max(1, data.followers * (1 - share))
end

local function notify(player, eventId, payload)
	ReplicatedStorage.Remotes.EventFired:FireClient(player, eventId, payload or {})
end

-- Revenue bookkeeping for an accepted order
local function record(data, skuId, amount)
	data.pendingBalance += amount
	data.stats.totalRevenue += amount
	data.stats.lifetimeRevenue += amount
	data.stats.sessionRevenue += amount

	local analytics = data.analytics
	analytics.skuRevenue[skuId] = (analytics.skuRevenue[skuId] or 0) + amount
	local minute = os.time() // 60
	local last = analytics.minutes[#analytics.minutes]
	if last and last.t == minute then
		last.revenue += amount
	else
		table.insert(analytics.minutes, { t = minute, revenue = amount })
		while #analytics.minutes > 10 do
			table.remove(analytics.minutes, 1)
		end
	end
end

local function orderValue(data, skuId, units)
	return units * ProductCatalog[skuId].sellPrice * Economy.RevenueMultiplier(data)
end

local function push(data, order)
	if #data.orderQueue >= Constants.ORDER_QUEUE_MAX then
		data.analytics.ordersMissed += 1
		return
	end
	order.id = data.nextOrderId
	data.nextOrderId += 1
	table.insert(data.orderQueue, order)
end

-- Turn a fresh Normal order into a special one when the roll hits (if allowed at this tier)
-- (forced = a kind picked by the Studio dev tools, skipping the tier check)
local function makeSpecial(data, order, stocked, now, forced)
	local tier = data.facilityTier
	local options = { "Rush" }
	if tier >= Constants.SPECIAL_ORDER_MIN_TIER.Bundle and #stocked > 1 then table.insert(options, "Bundle") end
	if tier >= Constants.SPECIAL_ORDER_MIN_TIER.Return and #data.analytics.recentTotals > 0 then table.insert(options, "Return") end
	local kind = forced or options[rng:NextInteger(1, #options)]

	if kind == "Rush" then
		order.type = "Rush"
		order.total *= 1 + Constants.RUSH_BONUS
		-- Must ship on the next van: expires when it leaves
		local vanAt = data.nextPayoutAt
		if vanAt <= now + 3 then
			-- That van is leaving now: this order goes on the one after
			vanAt = math.max(vanAt, now) + Economy.PayoutCycleSeconds(data)
		end
		order.expiresAt = vanAt
	elseif kind == "Bundle" then
		local others = {}
		for _, skuId in ipairs(stocked) do
			if skuId ~= order.skuId then table.insert(others, skuId) end
		end
		local second = others[rng:NextInteger(1, #others)]
		local units2 = math.max(1, math.min(data.inventory[second].stock, math.floor(order.units / 2)))
		order.type = "Bundle"
		order.skuId2 = second
		order.units2 = units2
		order.total = (order.total + orderValue(data, second, units2)) * (1 + Constants.BUNDLE_BONUS)
	else
		local recent = data.analytics.recentTotals
		local past = if #recent > 0 then recent[rng:NextInteger(1, #recent)] else order.total
		order.type = "Return"
		order.refund = math.floor(past * Constants.RETURN_REFUND_SHARE)
		order.total = 0
		order.units = 0
	end
end

-- Takes cash for a Return refund: pending first, then cash
local function payRefund(data, amount)
	if data.pendingBalance + data.cash < amount then return false end
	local fromPending = math.min(data.pendingBalance, amount)
	data.pendingBalance -= fromPending
	data.cash -= amount - fromPending
	return true
end

function OrderService.Accept(player, id, auto)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local order, index = findOrder(data, id)
	if not order then return false, "order_gone" end

	if order.type == "Return" then
		if not payRefund(data, order.refund) then return false, "insufficient_funds" end
		table.remove(data.orderQueue, index)
		if not auto then DataService.Sync(player) end
		return true
	end

	local inv = data.inventory[order.skuId]
	if not inv or inv.stock < order.units then return false, "not_enough_stock" end
	local inv2 = order.skuId2 and data.inventory[order.skuId2]
	if order.skuId2 and (not inv2 or inv2.stock < order.units2) then return false, "not_enough_stock" end

	inv.stock -= order.units
	if inv2 then inv2.stock -= order.units2 end
	table.remove(data.orderQueue, index)
	record(data, order.skuId, order.total)

	local recent = data.analytics.recentTotals
	table.insert(recent, order.total)
	while #recent > 10 do
		table.remove(recent, 1)
	end

	ReplicatedStorage.Remotes.OrderPlaced:FireClient(player, order.skuId, order.units + (order.units2 or 0), order.total)
	if not auto then DataService.Sync(player) end
	return true
end

function OrderService.Decline(player, id)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local order, index = findOrder(data, id)
	if not order then return false, "order_gone" end
	table.remove(data.orderQueue, index)
	if order.type == "Rush" then
		loseFollowers(data, Constants.RUSH_FAIL_FOLLOWERS)
	elseif order.type == "Return" then
		loseFollowers(data, Constants.RETURN_DECLINE_FOLLOWERS)
	end
	DataService.Sync(player)
	return true
end

-- Tick (replaces direct sales): expire old orders, generate this tick's orders,
-- then let Customer Service auto-accept Normal ones
function OrderService.Tick(player, dt)
	local data = DataService.Get(player)
	if not data then return end
	local now = os.time()

	for i = #data.orderQueue, 1, -1 do
		local order = data.orderQueue[i]
		if order.expiresAt <= now then
			table.remove(data.orderQueue, i)
			if order.type == "Rush" then
				loseFollowers(data, Constants.RUSH_FAIL_FOLLOWERS)
				notify(player, "RushMissed")
			elseif order.type == "Return" then
				loseFollowers(data, Constants.RETURN_DECLINE_FOLLOWERS)
				notify(player, "ReturnIgnored")
			else
				data.analytics.ordersMissed += 1
			end
		end
	end

	-- Units each SKU would sell this tick (carry keeps slow sell rates honest)
	local bulkSku = data.events.bulkOrderSku
	data.events.bulkOrderSku = ""
	local wanted = {}
	local stocked = {}
	for skuId, inv in pairs(data.inventory) do
		local sku = ProductCatalog[skuId]
		if sku then
			if inv.stock > 0 then
				local rate = Economy.SellRate(sku, Economy.EffectiveAdLevel(data, inv, now), data)
				local exact = rate * dt + inv.sellCarry
				wanted[skuId] = math.floor(exact)
				inv.sellCarry = exact - wanted[skuId]
				table.insert(stocked, skuId)
			else
				inv.sellCarry = 0
			end
		end
	end

	local chance = Constants.SPECIAL_ORDER_CHANCE[data.facilityTier] or 0.1
	for _, skuId in ipairs(stocked) do
		local inv = data.inventory[skuId]
		local units = wanted[skuId]
		local big = skuId == bulkSku
		if big then
			units = math.max(units, 1) * Constants.BULK_ORDER_MULTIPLIER
		end
		units = math.min(units, inv.stock)
		if units > 0 then
			local order = {
				type = "Normal", skuId = skuId, units = units, total = orderValue(data, skuId, units),
				big = big, expiresAt = now + Constants.ORDER_EXPIRY_SECONDS,
			}
			if not big and rng:NextNumber() < chance then
				makeSpecial(data, order, stocked, now)
			end
			push(data, order)
		end
	end

	-- Customer Service: up to 3 Normal orders per staff member per tick, oldest first
	local budget = (data.staff.CustomerService or 0) * Constants.CUSTOMER_SERVICE_ORDERS_PER_TICK
	local i = 1
	while budget > 0 and i <= #data.orderQueue do
		local order = data.orderQueue[i]
		if order.type == "Normal" and OrderService.Accept(player, order.id, true) then
			budget -= 1 -- the accepted order was removed, so don't advance
		else
			i += 1
		end
	end
end

-- Studio dev tools: queue a Rush / Bundle / Return order now (false if not possible)
function OrderService.DevSpecial(player, kind)
	local data = DataService.Get(player)
	if not data then return false end
	local stocked = {}
	for skuId, inv in pairs(data.inventory) do
		if inv.stock > 0 and ProductCatalog[skuId] then table.insert(stocked, skuId) end
	end
	table.sort(stocked)
	if #stocked == 0 or (kind == "Bundle" and #stocked < 2) then return false end
	local skuId = stocked[1]
	local units = math.min(2, data.inventory[skuId].stock)
	local now = os.time()
	local order = {
		type = "Normal", skuId = skuId, units = units, total = orderValue(data, skuId, units),
		big = false, expiresAt = now + Constants.ORDER_EXPIRY_SECONDS,
	}
	makeSpecial(data, order, stocked, now, kind)
	push(data, order)
	return true
end

return OrderService
