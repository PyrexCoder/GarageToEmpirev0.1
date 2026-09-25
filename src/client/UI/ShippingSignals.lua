-- Client-side hand-off between the shipping animation (ShippingController) and
-- the cash display (DashboardController): cash only counts up once the parcels
-- are loaded and the van has left.
--   ShippingSignals.CashArrived:Fire(amount)  -- ShippingController, after the sequence
local ShippingSignals = {}
ShippingSignals.CashArrived = Instance.new("BindableEvent")
return ShippingSignals
