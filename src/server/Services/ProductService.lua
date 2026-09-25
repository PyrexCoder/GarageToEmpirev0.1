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
	-- Needs a shelf: one already set to this product, or an empty one (assigned now)
	local shelves = Economy.ShelvesFor(data, skuId)
	local emptyShelf = Economy.EmptyShelves(data)[1]
	if #shelves == 0 and not emptyShelf then return false, "no_slots" end
	local canPay, payErr = Economy.CanInvest(data, sku.unlockCost)
	if not canPay then return false, payErr end

	data.cash -= sku.unlockCost
	data.ownedSKUs[skuId] = true
	-- Free starting stock only on the first launch, so discontinue/relaunch can't farm it
	if #shelves == 0 then
		emptyShelf.assignedSku = skuId
		data.layoutVersion += 1
	end
	local stock = if data.launchedSKUs[skuId] then 0 else sku.startingStock
	data.launchedSKUs[skuId] = true
	data.inventory[skuId] = { stock = 0, incoming = 0, adSpendLevel = 0, sellCarry = 0, reserved = 0 }
	data.inventory[skuId].stock = math.min(stock, Economy.MaxStock(data, skuId)) -- starting stock only as much as fits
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
	-- Its shelves become empty, ready for another product
	for _, shelf in ipairs(Economy.ShelvesFor(data, skuId)) do
		shelf.assignedSku = ""
	end
	data.layoutVersion += 1
	DataService.Sync(player)
	return true, clearance
end

return ProductService
