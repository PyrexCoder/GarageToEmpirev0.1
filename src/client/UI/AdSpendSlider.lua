-- Per-SKU ad level control (0–3). Level 3 is locked without PremiumAdReach.
-- Pressing past the cap opens the Premium Ad Reach purchase prompt.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Constants = require(ReplicatedStorage.Shared.Constants)
local ClientState = require(script.Parent.ClientState)
local Toast = require(script.Parent.Toast)
local Purchases = require(script.Parent.Purchases)

local AdSpendSlider = {}

function AdSpendSlider.MaxLevel()
	local d = ClientState.data
	return (d and d.gamepasses.PremiumAdReach) and Constants.MAX_AD_LEVEL or Constants.AD_LEVEL_FREE_CAP
end

function AdSpendSlider.Set(skuId, level)
	if level < 0 or level > Constants.MAX_AD_LEVEL then return end
	if level > AdSpendSlider.MaxLevel() then
		Toast.Show("Ad level " .. level .. " needs the Premium Ad Reach pass")
		Purchases.PromptPass(Constants.GAMEPASS_AD_REACH_ID)
		return
	end
	Remotes.SetAdSpend:FireServer(skuId, level)
end

return AdSpendSlider
