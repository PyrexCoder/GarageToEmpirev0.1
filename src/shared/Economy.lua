-- Sales/ad math shared by server (the real numbers) and client (display only),
-- so the $/sec the UI shows always matches what the server pays out.
local Constants = require(script.Parent.Constants)

local Economy = {}

-- Units per second a SKU sells at the given ad level
function Economy.SellRate(sku, adLevel)
	return sku.baseSellRate * (1 + adLevel * sku.adSellBoost)
end

-- Ad level actually applied, including the AdBoost dev product while active
function Economy.EffectiveAdLevel(data, inv, now)
	local boosted = now < (data.adBoostExpiresAt or 0)
	return inv.adSpendLevel + (boosted and 1 or 0)
end

-- Rebirth and DoubleCash multipliers applied to all revenue
function Economy.RevenueMultiplier(data)
	return data.rebirthMultiplier * (data.gamepasses.DoubleCash and 2 or 1)
end

-- Cash per second from sales while the SKU is in stock
function Economy.RevenuePerSecond(sku, adLevel, data)
	return Economy.SellRate(sku, adLevel) * sku.sellPrice * Economy.RevenueMultiplier(data)
end

-- Seconds between payouts: shorter at higher tiers and with Packers, never below the minimum
function Economy.PayoutCycleSeconds(data)
	local base = Constants.PAYOUT_CYCLE_SECONDS[data.facilityTier] or Constants.PAYOUT_CYCLE_SECONDS[1]
	local packers = (data.staff and data.staff.Packer) or 0
	return math.max(Constants.PAYOUT_MIN_CYCLE_SECONDS, base - packers * Constants.PACKER_PAYOUT_REDUCTION_SECONDS)
end

-- Cash per second spent on ads at the player's chosen level
function Economy.AdCostPerSecond(sku, adLevel)
	return sku.adCostPerLevel * adLevel
end

-- What ads actually cost right now: paused (free) while the SKU is out of stock
function Economy.ActiveAdCostPerSecond(sku, inv)
	if inv.stock <= 0 then return 0 end
	return Economy.AdCostPerSecond(sku, inv.adSpendLevel)
end

-- Seconds until the SKU sells out at its current rate (math.huge if not selling)
function Economy.SecondsOfStock(sku, inv, data, now)
	local rate = Economy.SellRate(sku, Economy.EffectiveAdLevel(data, inv, now))
	if rate <= 0 then return math.huge end
	return inv.stock / rate
end

return Economy
