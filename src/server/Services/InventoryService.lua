-- Restocking and delivery. Deliveries are saved in data.deliveries with an
-- os.time() "ready" stamp, so stock that's on the way survives leaving/rejoining.
-- The delivery van drops ready deliveries off on its next visit (PayoutService),
-- the same visit that picks up the parcel pile.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProductCatalog = require(ReplicatedStorage.Shared.ProductCatalog)
local Economy = require(ReplicatedStorage.Shared.Economy)
local Constants = require(ReplicatedStorage.Shared.Constants)
local DataService = require(script.Parent.DataService)

local InventoryService = {}

local function addDelivery(data, skuId, units, arrivesAt)
	table.insert(data.deliveries, { skuId = skuId, units = units, arrivesAt = arrivesAt })
	data.inventory[skuId].incoming += units
end

-- Orders `units` (default: a full restock). It must fit on the product's shelves
-- (stock + reserved + incoming ≤ max); a smaller partial restock costs proportionally.
function InventoryService.Restock(player, skuId, units)
	local sku = ProductCatalog[skuId]
	if not sku then return false, "invalid_sku" end
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local inv = data.inventory[skuId]
	if not inv then return false, "not_owned" end
	units = if type(units) == "number" then math.floor(units) else sku.restockUnits
	if units < 1 or units > sku.restockUnits then return false, "invalid_units" end
	if #Economy.ShelvesFor(data, skuId) == 0 then return false, "no_shelf" end
	if units > Economy.RoomFor(data, skuId) then return false, "no_room" end
	local cost = math.ceil(sku.restockCost * units / sku.restockUnits)

	-- Safety net: a player who can't earn anything gets their cheapest restock free
	local emergency = Economy.EmergencyRestockSku(data) == skuId
	if not emergency and data.cash < cost then return false, "insufficient_funds" end

	if not emergency then
		data.cash -= cost
	end
	local delay = sku.supplyDelaySeconds * Economy.SupplyDelayMultiplier(data)
	if data.events.supplierDelay then
		-- SupplierDelay event: this restock takes twice as long, then the event is used up
		delay *= Constants.SUPPLIER_DELAY_MULTIPLIER
		data.events.supplierDelay = false
	end
	addDelivery(data, skuId, units, os.time() + delay)

	DataService.Sync(player)
	return true
end

-- Called when the van visits: moves ready deliveries into stock.
-- Returns { [skuId] = units } that were dropped off.
function InventoryService.DeliverReady(player)
	local delivered = {}
	local data = DataService.Get(player)
	if not data then return delivered end
	local now = os.time()
	for i = #data.deliveries, 1, -1 do
		local delivery = data.deliveries[i]
		if delivery.arrivesAt <= now then
			table.remove(data.deliveries, i)
			local inv = data.inventory[delivery.skuId]
			if inv then
				inv.stock += delivery.units
				inv.incoming = math.max(0, inv.incoming - delivery.units)
				delivered[delivery.skuId] = (delivered[delivery.skuId] or 0) + delivery.units
			end
		end
	end
	return delivered
end

-- Called once after load: makes each SKU's `incoming` match its pending deliveries.
-- Saves from before deliveries were tracked have `incoming` with no delivery,
-- so those units arrive right away instead of being stuck forever.
function InventoryService.Reconcile(player)
	local data = DataService.Get(player)
	if not data then return end

	-- Saves from before launchedSKUs existed: everything owned counts as launched
	for skuId in pairs(data.ownedSKUs) do
		data.launchedSKUs[skuId] = true
	end

	local pending = {}
	for i = #data.deliveries, 1, -1 do
		local delivery = data.deliveries[i]
		if data.inventory[delivery.skuId] then
			pending[delivery.skuId] = (pending[delivery.skuId] or 0) + delivery.units
		else
			table.remove(data.deliveries, i)
		end
	end

	for skuId, inv in pairs(data.inventory) do
		local tracked = pending[skuId] or 0
		local orphaned = inv.incoming - tracked
		inv.incoming = tracked
		if orphaned > 0 then
			addDelivery(data, skuId, orphaned, os.time())
		end
	end
end

-- Restocks empty products with as much as fits on their shelves (up to a full restock)
local function restockEmpty(player, data)
	for skuId, inv in pairs(data.inventory) do
		local sku = ProductCatalog[skuId]
		if sku and inv.stock == 0 and inv.incoming == 0 then
			local units = math.min(sku.restockUnits, Economy.RoomFor(data, skuId))
			if units > 0 then
				InventoryService.Restock(player, skuId, units)
			end
		end
	end
end

-- Called from the tick loop. The AutoRestock gamepass and a hired Buyer are
-- separate paths; both skip anything already on order, so they never double up.
function InventoryService.AutoRestockTick(player)
	local data = DataService.Get(player)
	if not data then return end
	if data.gamepasses.AutoRestock then
		restockEmpty(player, data)
	end
	if (data.staff.Buyer or 0) > 0 then
		restockEmpty(player, data)
	end
end

function InventoryService.InstantRestockAll(player, units)
	local data = DataService.Get(player)
	if not data then return false end
	for skuId, inv in pairs(data.inventory) do
		inv.stock += math.min(units, Economy.RoomFor(data, skuId)) -- only what fits on the shelves
	end
	DataService.Sync(player)
	return true
end

return InventoryService
