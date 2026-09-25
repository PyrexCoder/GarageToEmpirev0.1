-- Lists owned SKUs: stock, incoming, ad level, Restock button.
-- TODO (Phase 1): render rows from ClientState.data.inventory; wire buttons below.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ClientState = require(script.Parent.ClientState)

local InventoryPanel = {}

function InventoryPanel.Restock(skuId)
	Remotes.RestockRequest:FireServer(skuId)
end

function InventoryPanel.Buy(skuId)
	Remotes.BuyProduct:FireServer(skuId)
end

ClientState.Changed.Event:Connect(function(data)
	-- rebuild rows here
end)

return InventoryPanel
