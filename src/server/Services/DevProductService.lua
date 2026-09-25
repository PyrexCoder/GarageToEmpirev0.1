-- The ONLY ProcessReceipt handler in the game.
-- Idempotent: each granted PurchaseId is remembered in the player's own data
-- (data.receipts, last MAX_RECEIPTS) and saved together with the grant, so a retried
-- receipt is never granted twice. PurchaseGranted is only returned once that save succeeds.
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)
local CreditService = require(script.Parent.CreditService)
local DecorCatalog = require(ReplicatedStorage.Shared.DecorCatalog)

local MAX_RECEIPTS = 50

local DevProductService = {}

local function grant(player, data, productId)
	for _, pack in ipairs(Constants.CREDIT_PACKS) do
		if pack.id ~= 0 and pack.id == productId then
			CreditService.Award(player, pack.credits, pack.name)
			return true
		end
	end
	if productId == Constants.DEVPRODUCT_INSTANT_RESTOCK then
		return InventoryService.InstantRestockAll(player, 50)
	elseif productId == Constants.DEVPRODUCT_AD_BOOST then
		data.adBoostExpiresAt = math.max(os.time(), data.adBoostExpiresAt or 0) + 86400
	elseif productId == Constants.DEVPRODUCT_PREMIUM_DECOR then
		for itemId, def in pairs(DecorCatalog) do
			if def.premium then data.unlockedDecor[itemId] = true end
		end
	elseif productId == Constants.DEVPRODUCT_REBIRTH_SKIP then
		data.stats.totalRevenue = math.max(data.stats.totalRevenue, Constants.REBIRTH_REVENUE_THRESHOLD)
	else
		return false
	end
	return true
end

function DevProductService.Start()
	MarketplaceService.ProcessReceipt = function(receiptInfo)
		local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
		local data = player and DataService.Get(player)
		if not data then return Enum.ProductPurchaseDecision.NotProcessedYet end

		local id = tostring(receiptInfo.PurchaseId)
		if not table.find(data.receipts, id) then
			if not grant(player, data, receiptInfo.ProductId) then
				return Enum.ProductPurchaseDecision.NotProcessedYet
			end
			table.insert(data.receipts, id)
			while #data.receipts > MAX_RECEIPTS do
				table.remove(data.receipts, 1)
			end
			DataService.Sync(player)
		end

		-- Only confirm once the grant is saved; if the save fails Roblox retries later and
		-- the memo above stops a second grant
		if not DataService.Save(player) then return Enum.ProductPurchaseDecision.NotProcessedYet end
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
end

return DevProductService
