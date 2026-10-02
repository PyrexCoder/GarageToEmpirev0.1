-- Client-side hand-off between the shipping animation (ShippingController) and
-- the cash display (DashboardController): cash only counts up once the parcels
-- are loaded and the van has left.
--   ShippingSignals.CashArrived:Fire(amount)  -- ShippingController, after the sequence
local ShippingSignals = {}
ShippingSignals.CashArrived = Instance.new("BindableEvent")
-- Restock crates left at the Dock for the Packers to carry ({ [skuId] = units });
-- HasPackers() is set by WarehouseActivity (number of walking Packers)
ShippingSignals.Unload = Instance.new("BindableEvent")
ShippingSignals.HasPackers = function() return 0 end

-- Parcels still on their way to the Dock (riding a Conveyor, or carried by a Packer) aren't
-- drawn on the pile yet: WarehouseActivity calls Hold(units) when the order's box sets off and
-- Land(token) when it reaches the Dock, and the pile grows then. A van visit takes everything
-- (Clear). Holds lapse after HOLD_SECONDS in case a box never arrives.
local HOLD_SECONDS = 45
local holds = {} -- [token] = { units, at }
local nextToken = 0
ShippingSignals.PileChanged = Instance.new("BindableEvent") -- (landed: true when a box just arrived)

function ShippingSignals.Hold(units)
	nextToken += 1
	holds[nextToken] = { units = units, at = os.clock() }
	return nextToken
end

function ShippingSignals.Land(token)
	if token and holds[token] then
		holds[token] = nil
		ShippingSignals.PileChanged:Fire(true)
		return true
	end
	return false
end

function ShippingSignals.Held()
	local total, now = 0, os.clock()
	for token, hold in pairs(holds) do
		if now - hold.at > HOLD_SECONDS then
			holds[token] = nil
		else
			total += hold.units
		end
	end
	return total
end

function ShippingSignals.Clear()
	table.clear(holds)
end

-- Where the next parcel lands on the pile (set by ShippingController), or nil
ShippingSignals.NextSlot = function() return nil end

return ShippingSignals
