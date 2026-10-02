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
return ShippingSignals
