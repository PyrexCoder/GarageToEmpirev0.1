local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local DataService = require(script.Parent.DataService)

local GamepassService = {}

local GAMEPASS_IDS = {
	DoubleCash = Constants.GAMEPASS_DOUBLE_CASH_ID,
	AutoRestock = Constants.GAMEPASS_AUTO_RESTOCK_ID,
	PremiumAdReach = Constants.GAMEPASS_AD_REACH_ID,
	VIPHQSkin = Constants.GAMEPASS_VIP_HQ_SKIN_ID,
	PremiumDecor = Constants.GAMEPASS_PREMIUM_DECOR_ID,
}

function GamepassService.LoadOwnership(player)
	local data = DataService.Get(player)
	if not data then return end
	for key, id in pairs(GAMEPASS_IDS) do
		if id ~= 0 then
			local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, id)
			data.gamepasses[key] = (ok and owns) or false
		end
	end
end

function GamepassService.Start()
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, gamepassId, wasPurchased)
		if not wasPurchased then return end
		local data = DataService.Get(player)
		if not data then return end
		for key, id in pairs(GAMEPASS_IDS) do
			if id == gamepassId then
				data.gamepasses[key] = true
				DataService.Sync(player)
			end
		end
	end)
end

return GamepassService
