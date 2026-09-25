-- The ONLY ProcessReceipt handler in the game.
local MarketplaceService = game:GetService("MarketplaceService")
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)
local DecorCatalog = require(ReplicatedStorage.Shared.DecorCatalog)

local receiptStore
do
	local ok, result = pcall(function() return DataStoreService:GetDataStore("ProcessedReceipts_v1") end)
	if ok then
		receiptStore = result
	else
		warn("[DevProductService] Receipt store unavailable, purchases will be deferred:", result)
	end
end

local DevProductService = {}

local function grant(player, productId)
	local data = DataService.Get(player)
	if not data then return false end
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
	DataService.Sync(player)
	return true
end

function DevProductService.Start()
	MarketplaceService.ProcessReceipt = function(receiptInfo)
		-- Without the receipt store we can't guarantee a grant happens only once
		if not receiptStore then return Enum.ProductPurchaseDecision.NotProcessedYet end
		local key = receiptInfo.PlayerId .. "_" .. receiptInfo.PurchaseId
		local okCheck, already = pcall(function() return receiptStore:GetAsync(key) end)
		if okCheck and already then
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end

		local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
		if not player then return Enum.ProductPurchaseDecision.NotProcessedYet end

		local granted = grant(player, receiptInfo.ProductId)
		if not granted then return Enum.ProductPurchaseDecision.NotProcessedYet end

		DataService.Save(player)
		pcall(function() receiptStore:SetAsync(key, true) end)
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
end

return DevProductService
