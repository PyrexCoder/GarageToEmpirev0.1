-- Own-brand products. Launching (from an empty Shelf's "Launch product" prompt) picks a
-- product type, a quality (Budget / Standard / Premium, Constants.QUALITY) and the
-- player's name for it (TextService-filtered). Changing quality later ("relaunch") costs
-- RELAUNCH_FEE_SHARE of the unlock cost; stock on hand keeps selling at its old quality
-- (inventory.legacyQuality / legacyUnits) until it's gone.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProductCatalog = require(ReplicatedStorage.Shared.ProductCatalog)
local Constants = require(ReplicatedStorage.Shared.Constants)
local Economy = require(ReplicatedStorage.Shared.Economy)
local DataService = require(script.Parent.DataService)
local TextFilter = require(script.Parent.TextFilter)
local FacilityService = require(script.Parent.FacilityService)

local ProductService = {}

local function countOwned(data)
	local n = 0
	for _ in pairs(data.ownedSKUs) do n += 1 end
	return n
end

local function findShelf(data, uid)
	for _, entry in ipairs(data.placed) do
		if entry.uid == uid and entry.itemId == "Shelf" then return entry end
	end
	return nil
end

-- Name is optional ("" or nil = the catalog name). Filtered before anything changes.
local function filterName(player, name)
	if name == nil or name == "" then return true, "" end
	return TextFilter.Name(player, name, Constants.PRODUCT_NAME_MAX_LENGTH)
end

-- Launch a product onto a Shelf. shelfUid: the empty Shelf used ("Launch product");
-- nil = any Shelf already set to it, else the first empty one.
function ProductService.BuySKU(player, skuId, quality, name, shelfUid)
	local sku = ProductCatalog[skuId]
	if not sku then return false, "invalid_sku" end
	quality = if Constants.QUALITY[quality] then quality else "Standard"
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	if data.facilityTier < sku.unlockTier then return false, "tier_locked" end
	if data.ownedSKUs[skuId] then return false, "already_owned" end
	local canPay, payErr = Economy.CanInvest(data, sku.unlockCost)
	if not canPay then return false, payErr end

	-- Filtering yields: check everything again afterwards
	local okName, nameOrErr = filterName(player, name)
	if not okName then return false, nameOrErr end
	data = DataService.Get(player)
	if not data or data.ownedSKUs[skuId] then return false, "already_owned" end

	local shelf
	if shelfUid ~= nil then
		shelf = findShelf(data, shelfUid)
		if not shelf or shelf.assignedSku ~= "" then return false, "no_slots" end
	elseif #Economy.ShelvesFor(data, skuId) == 0 then
		shelf = Economy.EmptyShelves(data)[1]
		if not shelf then return false, "no_slots" end
	end
	canPay, payErr = Economy.CanInvest(data, sku.unlockCost)
	if not canPay then return false, payErr end

	data.cash -= sku.unlockCost
	data.ownedSKUs[skuId] = true
	if shelf then
		shelf.assignedSku = skuId
		data.layoutVersion += 1
	end
	-- Free starting stock only on the first launch, so discontinue/relaunch can't farm it
	local stock = if data.launchedSKUs[skuId] then 0 else sku.startingStock
	data.launchedSKUs[skuId] = true
	data.inventory[skuId] = {
		stock = 0, incoming = 0, adSpendLevel = 0, sellCarry = 0,
		quality = quality, customName = nameOrErr, legacyQuality = "", legacyUnits = 0,
	}
	data.inventory[skuId].stock = math.min(stock, Economy.MaxStock(data, skuId)) -- starting stock only as much as fits
	FacilityService.RenderLayout(player) -- Shelf prompt now says "Restock <name>"
	DataService.Sync(player)
	return true
end

-- Change quality (and optionally the name) for RELAUNCH_FEE_SHARE × unlock cost.
-- Stock on hand keeps its old quality until sold.
function ProductService.Relaunch(player, skuId, quality, name)
	local sku = ProductCatalog[skuId]
	if not sku then return false, "invalid_sku" end
	if not Constants.QUALITY[quality] then return false, "invalid_quality" end
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local inv = data.inventory[skuId]
	if not inv then return false, "not_owned" end
	local fee = math.floor(sku.unlockCost * Constants.RELAUNCH_FEE_SHARE)
	local qualityChanged = inv.quality ~= quality
	if qualityChanged then
		local canPay, payErr = Economy.CanInvest(data, fee)
		if not canPay then return false, payErr end
	end
	local renamed = name ~= nil and name ~= "" and name ~= inv.customName
	local filtered = inv.customName
	if renamed then
		local okName, nameOrErr = filterName(player, name)
		if not okName then return false, nameOrErr end
		filtered = nameOrErr
	end
	if not qualityChanged and not renamed then return true end

	data = DataService.Get(player)
	inv = data and data.inventory[skuId]
	if not inv then return false, "not_owned" end
	if qualityChanged then
		if data.cash < fee then return false, "insufficient_funds" end
		data.cash -= fee
		-- Everything on hand now counts as old-quality stock (sold first)
		inv.legacyQuality = inv.quality
		inv.legacyUnits = inv.stock
		inv.quality = quality
	end
	inv.customName = filtered
	FacilityService.RenderLayout(player)
	DataService.Sync(player)
	return true
end

-- Frees the SKU's slot. Leftover stock sells at CLEARANCE_RATE into pending.
-- Blocked while a delivery or retail contract is on, and for the player's last product.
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
	for _, deal in ipairs(data.deals.retail) do
		if deal.skuId == skuId then return false, "deal_pending" end
	end

	local clearance = inv.stock * Economy.UnitPrice(data, skuId) * Constants.CLEARANCE_RATE * Economy.RevenueMultiplier(data)
	data.pendingBalance += clearance
	data.ownedSKUs[skuId] = nil
	data.inventory[skuId] = nil
	-- Its shelves become empty, ready for another product
	for _, shelf in ipairs(Economy.ShelvesFor(data, skuId)) do
		shelf.assignedSku = ""
	end
	data.layoutVersion += 1
	FacilityService.RenderLayout(player)
	DataService.Sync(player)
	return true, clearance
end

return ProductService
