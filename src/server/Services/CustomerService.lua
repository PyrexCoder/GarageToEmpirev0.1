-- Customer feedback and random events.
--   * OrderPlaced(skuId, units, revenue): one message per SKU per tick that sold
--   * Random events every EVENT_INTERVAL_MIN–MAX seconds per player, announced with
--     EventFired(eventId, payload). State lives in data.events so Economy/UI see it:
--       BulkOrder     — one in-stock SKU sells 10x on the next tick (ProductService)
--       Viral         — +1 free ad level on all SKUs for VIRAL_SECONDS (Economy.EffectiveAdLevel)
--       SupplierDelay — the next restock's delay is doubled (InventoryService.Restock)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local DataService = require(script.Parent.DataService)

local CustomerService = {}
local rng = Random.new()

local function schedule(data)
	data.events.nextEventAt = os.time() + rng:NextInteger(Constants.EVENT_INTERVAL_MIN, Constants.EVENT_INTERVAL_MAX)
end

-- Sales from ProductService.Tick
function CustomerService.OnSales(player, sales)
	local remote = ReplicatedStorage.Remotes.OrderPlaced
	for _, sale in ipairs(sales) do
		remote:FireClient(player, sale.skuId, sale.units, sale.revenue)
	end
end

local function inStockSkus(data)
	local list = {}
	for skuId, inv in pairs(data.inventory) do
		if inv.stock > 0 then table.insert(list, skuId) end
	end
	return list
end

local function fireEvent(player, data)
	local options = { "Viral", "SupplierDelay" }
	local stocked = inStockSkus(data)
	if #stocked > 0 then table.insert(options, "BulkOrder") end
	local eventId = options[rng:NextInteger(1, #options)]

	local payload = {}
	if eventId == "BulkOrder" then
		payload.skuId = stocked[rng:NextInteger(1, #stocked)]
		data.events.bulkOrderSku = payload.skuId
	elseif eventId == "Viral" then
		payload.seconds = Constants.VIRAL_SECONDS
		data.events.viralUntil = os.time() + Constants.VIRAL_SECONDS
	else
		data.events.supplierDelay = true
	end
	ReplicatedStorage.Remotes.EventFired:FireClient(player, eventId, payload)
end

-- Tick: roll a random event when it's due
function CustomerService.Tick(player)
	local data = DataService.Get(player)
	if not data then return end
	if data.events.nextEventAt == 0 then
		schedule(data)
	elseif os.time() >= data.events.nextEventAt then
		fireEvent(player, data)
		schedule(data)
	end
end

return CustomerService
