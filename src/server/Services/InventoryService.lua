local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProductCatalog = require(ReplicatedStorage.Shared.ProductCatalog)
local DataService = require(script.Parent.DataService)

local InventoryService = {}

function InventoryService.Restock(player, skuId)
	local sku = ProductCatalog[skuId]
	if not sku then return false, "invalid_sku" end
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local inv = data.inventory[skuId]
	if not inv then return false, "not_owned" end
	if data.cash < sku.restockCost then return false, "insufficient_funds" end

	data.cash -= sku.restockCost
	inv.incoming += sku.restockUnits

	task.delay(sku.supplyDelaySeconds, function()
		local live = DataService.Get(player)
		if live and live.inventory[skuId] then
			live.inventory[skuId].incoming = math.max(0, live.inventory[skuId].incoming - sku.restockUnits)
			live.inventory[skuId].stock += sku.restockUnits
			DataService.Sync(player)
		end
	end)

	DataService.Sync(player)
	return true
end

-- AutoRestock gamepass: called from the tick loop
function InventoryService.AutoRestockTick(player)
	local data = DataService.Get(player)
	if not data or not data.gamepasses.AutoRestock then return end
	for skuId, inv in pairs(data.inventory) do
		if inv.stock == 0 and inv.incoming == 0 then
			InventoryService.Restock(player, skuId)
		end
	end
end

function InventoryService.InstantRestockAll(player, units)
	local data = DataService.Get(player)
	if not data then return false end
	for _, inv in pairs(data.inventory) do
		inv.stock += units
	end
	DataService.Sync(player)
	return true
end

return InventoryService
