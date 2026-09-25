-- Gamepass ownership: cached in data.gamepasses on join, live-updated on purchase.
-- Passes with a placeholder id (0) keep their saved value (Studio dev tools can toggle them).
-- VIP Brand Pack (cosmetic): black-and-gold facility trim (FacilityService.ApplyCustomization),
-- gold van (client ShippingController) and a gold "VIP" tag above the player's head (here).
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local DataService = require(script.Parent.DataService)
local FacilityService = require(script.Parent.FacilityService)

local GamepassService = {}

local GAMEPASS_IDS = {
	DoubleCash = Constants.GAMEPASS_DOUBLE_CASH_ID,
	AutoRestock = Constants.GAMEPASS_AUTO_RESTOCK_ID,
	PremiumAdReach = Constants.GAMEPASS_AD_REACH_ID,
	VIPBrandPack = Constants.GAMEPASS_VIP_BRAND_PACK_ID,
	PremiumDecor = Constants.GAMEPASS_PREMIUM_DECOR_ID,
}

-- Gold "VIP" tag above the head, visible to everyone
local function applyTag(player, character)
	local data = DataService.Get(player)
	local head = character and character:FindFirstChild("Head")
	if not data or not head then return end
	local old = head:FindFirstChild("VIPTag")
	if old then old:Destroy() end
	if not data.gamepasses.VIPBrandPack then return end
	local tag = Instance.new("BillboardGui")
	tag.Name = "VIPTag"
	tag.Size = UDim2.new(0, 60, 0, 24)
	tag.StudsOffset = Vector3.new(0, 2.6, 0)
	tag.MaxDistance = 80
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(17, 17, 17)
	label.TextColor3 = Color3.fromRGB(212, 175, 55)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Text = "VIP"
	label.Parent = tag
	Instance.new("UICorner", label).CornerRadius = UDim.new(0, 6)
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(212, 175, 55)
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = label
	tag.Parent = head
end

-- Re-applies everything a pass changes in the world (after a purchase or dev toggle)
function GamepassService.Refresh(player)
	applyTag(player, player.Character)
	FacilityService.ApplyCustomization(player)
	DataService.Sync(player)
end

function GamepassService.LoadOwnership(player)
	local data = DataService.Get(player)
	if not data then return end
	-- Renamed pass (VIP HQ Skin → VIP Brand Pack)
	if data.gamepasses.VIPHQSkin ~= nil then
		data.gamepasses.VIPBrandPack = data.gamepasses.VIPBrandPack or data.gamepasses.VIPHQSkin
		data.gamepasses.VIPHQSkin = nil
	end
	for key, id in pairs(GAMEPASS_IDS) do
		if id ~= 0 then
			local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, id)
			data.gamepasses[key] = (ok and owns) or false
		end
	end
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Head", 10)
		applyTag(player, character)
	end)
	if player.Character then applyTag(player, player.Character) end
end

function GamepassService.Start()
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, gamepassId, wasPurchased)
		if not wasPurchased then return end
		local data = DataService.Get(player)
		if not data then return end
		for key, id in pairs(GAMEPASS_IDS) do
			if id ~= 0 and id == gamepassId then
				data.gamepasses[key] = true
				GamepassService.Refresh(player)
			end
		end
	end)
end

return GamepassService
