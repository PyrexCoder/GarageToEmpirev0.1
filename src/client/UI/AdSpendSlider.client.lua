-- Per-SKU ad level buttons (0–3). Level 3 shows locked without PremiumAdReach.
-- TODO (Phase 4): convert to a real slider control.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ClientState = require(script.Parent.ClientState)

local AdSpendSlider = {}

function AdSpendSlider.Set(skuId, level)
	Remotes.SetAdSpend:FireServer(skuId, level)
end

function AdSpendSlider.MaxLevel()
	local d = ClientState.data
	return (d and d.gamepasses.PremiumAdReach) and 3 or 2
end

return AdSpendSlider
