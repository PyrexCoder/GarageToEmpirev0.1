-- Sales/ad math shared by server (the real numbers) and client (display only),
-- so the $/sec the UI shows always matches what the server pays out.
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

-- Cash per second spent on ads at the player's chosen level
function Economy.AdCostPerSecond(sku, adLevel)
	return sku.adCostPerLevel * adLevel
end

return Economy
