-- Robux purchase prompts. Grants happen on the server (GamepassService /
-- DevProductService ProcessReceipt); the client only opens Roblox's prompt.
-- Ids of 0 are placeholders (Constants) — say so instead of prompting.
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local Toast = require(script.Parent.Toast)

local Purchases = {}

Purchases.GAMEPASSES = {
	{ key = "DoubleCash", name = "Double Cash", id = Constants.GAMEPASS_DOUBLE_CASH_ID, text = "×2 all revenue" },
	{ key = "AutoRestock", name = "Auto Restock", id = Constants.GAMEPASS_AUTO_RESTOCK_ID, text = "Empty products restock themselves" },
	{ key = "PremiumAdReach", name = "Premium Ad Reach", id = Constants.GAMEPASS_AD_REACH_ID, text = "Unlocks ad level 3" },
	{ key = "PremiumDecor", name = "Premium Decor", id = Constants.GAMEPASS_PREMIUM_DECOR_ID, text = "Every premium decor item" },
	{ key = "VIPBrandPack", name = "VIP Brand Pack", id = Constants.GAMEPASS_VIP_BRAND_PACK_ID, text = "Black-and-gold facility trim, gold van, VIP tag (cosmetic)" },
}

Purchases.PRODUCTS = {
	{ name = "Instant Restock", id = Constants.DEVPRODUCT_INSTANT_RESTOCK, text = "+50 stock on every product (what fits)" },
	{ name = "Ad Boost 24h", id = Constants.DEVPRODUCT_AD_BOOST, text = "+1 free ad level for 24 hours" },
}

function Purchases.PromptPass(id)
	if id == 0 then
		Toast.Show("This pass isn't set up yet (placeholder id)")
		return
	end
	pcall(MarketplaceService.PromptGamePassPurchase, MarketplaceService, Players.LocalPlayer, id)
end

function Purchases.PromptProduct(id)
	if id == 0 then
		Toast.Show("This product isn't set up yet (placeholder id)")
		return
	end
	pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, Players.LocalPlayer, id)
end

return Purchases
