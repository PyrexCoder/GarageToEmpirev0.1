local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProductCatalog = require(ReplicatedStorage.Shared.ProductCatalog)
local Constants = require(ReplicatedStorage.Shared.Constants)
local Economy = require(ReplicatedStorage.Shared.Economy)
local DataService = require(script.Parent.DataService)

local ProductService = {}

local function countOwned(data)
	local n = 0
	for _ in pairs(data.ownedSKUs) do n += 1 end
	return n
end

function ProductService.BuySKU(player, skuId)
	local sku = ProductCatalog[skuId]
	if not sku then return false, "invalid_sku" end
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	if data.facilityTier < sku.unlockTier then return false, "tier_locked" end
	if data.ownedSKUs[skuId] then return false, "already_owned" end
	-- Product slots come from placed Shelves (Economy.Layout)
	if countOwned(data) >= Economy.SkuSlots(data) then return false, "no_slots" end
	local canPay, payErr = Economy.CanInvest(data, sku.unlockCost)
	if not canPay then return false, payErr end

	data.cash -= sku.unlockCost
	data.ownedSKUs[skuId] = true
	-- Free starting stock only on the first launch, so discontinue/relaunch can't farm it
	local stock = if data.launchedSKUs[skuId] then 0 else sku.startingStock
	data.launchedSKUs[skuId] = true
	data.inventory[skuId] = { stock = stock, incoming = 0, adSpendLevel = 0, sellCarry = 0 }
	DataService.Sync(player)
	return true
end

-- Frees the SKU's slot. Leftover stock sells at CLEARANCE_RATE into pending.
-- Blocked while a delivery is on the way, and for the player's last product.
-- Returns true plus the clearance amount on success.
function ProductService.Discontinue(player, skuId)
	local sku = ProductCatalog[skuId]
	if not sku then return false, "invalid_sku" end
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local inv = data.inventory[skuId]
	if not data.ownedSKUs[skuId] or not inv then return false, "not_owned" end
	if countOwned(data) <= 1 then return false, "last_product" end
	if inv.incoming > 0 then return false, "delivery_pending" end
	if (inv.reserved or 0) > 0 then return false, "deal_pending" end

	local clearance = inv.stock * sku.sellPrice * Constants.CLEARANCE_RATE * Economy.RevenueMultiplier(data)
	data.pendingBalance += clearance
	data.ownedSKUs[skuId] = nil
	data.inventory[skuId] = nil
	DataService.Sync(player)
	return true, clearance
end

-- Sells stock for this tick. Returns { { skuId, units, revenue } } for CustomerService.
function ProductService.Tick(player, dt)
	local data = DataService.Get(player)
	if not data then return {} end
	local sales = {}
	local bulkSku = data.events.bulkOrderSku
	for skuId, inv in pairs(data.inventory) do
		local sku = ProductCatalog[skuId]
		if sku then
			local sellRate = Economy.SellRate(sku, Economy.EffectiveAdLevel(data, inv, os.time()), data)
			-- Carry fractional units between ticks so slow sell rates aren't rounded away
			local exact = sellRate * dt + inv.sellCarry
			local wanted = math.floor(exact)
			local bulk = skuId == bulkSku
			if bulk then
				-- BulkOrder event: this SKU sells 10x once (still capped by stock)
				wanted = math.max(wanted, 1) * Constants.BULK_ORDER_MULTIPLIER
			end
			local unitsSold = math.min(inv.stock, wanted)
			inv.sellCarry = if unitsSold == wanted and not bulk then exact - math.floor(exact) else 0
			if unitsSold > 0 then
				inv.stock -= unitsSold
				local revenue = unitsSold * sku.sellPrice * Economy.RevenueMultiplier(data)
				-- Sales wait in pendingBalance until the next payout (PayoutService);
				-- totalRevenue counts them now for tiers and the leaderboard
				data.pendingBalance += revenue
				data.stats.totalRevenue += revenue
				data.stats.lifetimeRevenue += revenue
				data.stats.sessionRevenue += revenue
				table.insert(sales, { skuId = skuId, units = unitsSold, revenue = revenue })
			end
		end
	end
	data.events.bulkOrderSku = "" -- a bulk order only applies to one tick
	return sales
end

return ProductService
