-- Generated creators and wholesale buyers for Phone messages, plus message wording.
-- Scam "tells" only ever appear in scam messages; normal messages never use them.
local CreatorPool = {}

local FIRST = { "mia", "jay", "luna", "kai", "zoe", "leo", "ava", "max", "ivy", "rex", "nova", "sky", "remi", "tia", "cole", "bea" }
local STYLE = { "styles", "daily", "vibes", "hauls", "reviews", "unboxed", "picks", "finds", "fits", "tech", "loves", "tried" }
local BUYERS = {
	"Northwind Retail", "Bluebird Outfitters", "Metro Market Co.", "Harbor & Pine", "Summit Supply",
	"Crescent Goods", "Brightline Stores", "Oakridge Trading", "Cobalt Commerce", "Maple Street Shops",
}

-- Follower ranges and the facility tier each creator size appears from
CreatorPool.Sizes = {
	Small = { min = 1000, max = 50000, tier = 1 },
	Mid = { min = 50000, max = 1000000, tier = 2 },
	Big = { min = 1000000, max = 20000000, tier = 3 },
}

-- Scam tells (at most 2 per scam message)
CreatorPool.Tells = { "CashUpfront", "RoundFollowers", "Guaranteed", "NoProduct" }

function CreatorPool.Handle(rng)
	local a = FIRST[rng:NextInteger(1, #FIRST)]
	local b = STYLE[rng:NextInteger(1, #STYLE)]
	local sep = if rng:NextNumber() < 0.5 then "." else "_"
	return "@" .. a .. sep .. b
end

function CreatorPool.Buyer(rng)
	return BUYERS[rng:NextInteger(1, #BUYERS)]
end

-- Log-uniform follower count in the size's range. `round` = a suspiciously round number.
function CreatorPool.Followers(rng, size, round)
	local range = CreatorPool.Sizes[size]
	local value = math.exp(rng:NextNumber(math.log(range.min), math.log(range.max)))
	if round then
		local step = 10 ^ math.floor(math.log10(value))
		return math.max(range.min, math.floor(value / step) * step)
	end
	value = math.floor(value)
	if value % 1000 == 0 then value += rng:NextInteger(1, 999) end -- never accidentally round
	return value
end

-- Message text for a creator offer. `tells` is a set { [tell] = true } (empty for real offers).
function CreatorPool.OfferText(rng, productName, askType, askAmountText, tells)
	local lines = {}
	if tells.NoProduct or not productName then
		table.insert(lines, "Hey! Love what your brand is doing. Want a feature on my page?")
	else
		local openers = {
			"Hey! Just tried your %s and my followers would love it.",
			"Hi there, I'd love to feature your %s in my next post.",
			"Your %s looks great. Can I review it for my audience?",
		}
		table.insert(lines, openers[rng:NextInteger(1, #openers)]:format(productName))
	end
	if tells.Guaranteed then
		table.insert(lines, "Guaranteed results — 10K new followers or your money back!")
	end
	if askType == "CashFee" then
		if tells.CashUpfront then
			table.insert(lines, ("Send %s upfront and I'll post today."):format(askAmountText))
		else
			table.insert(lines, ("My rate for a post is %s."):format(askAmountText))
		end
	elseif askType == "FreeStock" then
		table.insert(lines, ("Could you send me %s to show on camera?"):format(askAmountText))
	else
		table.insert(lines, "No charge, I just like the product.")
	end
	return table.concat(lines, " ")
end

return CreatorPool
