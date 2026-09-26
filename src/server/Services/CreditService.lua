-- Credits: a second currency. Earned from moves, rebirths and a daily login streak,
-- bought with Robux (DevProductService). Spent on instant restock delivery, premium
-- decor, brand sign styles and loan unlocks (LoanService). Never buys cash,
-- multipliers or revenue boosts.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local DecorCatalog = require(ReplicatedStorage.Shared.DecorCatalog)
local DataService = require(script.Parent.DataService)
local FacilityService = require(script.Parent.FacilityService)

local CreditService = {}

local function notify(player, eventId, payload)
	ReplicatedStorage.Remotes.EventFired:FireClient(player, eventId, payload or {})
end

-- Adds credits (moves, rebirths, purchases, dev tools) and tells the client why
function CreditService.Award(player, amount, reason)
	local data = DataService.Get(player)
	if not data or amount <= 0 then return end
	data.credits += amount
	notify(player, "CreditsEarned", { amount = amount, reason = reason })
end

-- Takes credits if the player has enough
local function spend(data, amount)
	if data.credits < amount then return false end
	data.credits -= amount
	return true
end

-- Called after load: one reward per UTC day; the streak continues if yesterday was claimed
function CreditService.OnLoaded(player, toastDelay)
	local data = DataService.Get(player)
	if not data then return end
	local today = os.time() // 86400
	if data.daily.lastDay == today then return end
	data.daily.streak = if data.daily.lastDay == today - 1 then data.daily.streak + 1 else 1
	data.daily.lastDay = today
	local rewards = Constants.DAILY_CREDITS
	local amount = rewards[math.min(data.daily.streak, #rewards)]
	data.credits += amount
	-- Delay so the client's listeners are connected before the toast
	task.delay(toastDelay or 4, function()
		if player.Parent then notify(player, "DailyCredits", { amount = amount, streak = data.daily.streak }) end
	end)
end

-- Skips the van: every delivery of skuId on the way goes onto the shelves now
function CreditService.InstantDelivery(player, skuId)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local inv = data.inventory[skuId]
	if not inv then return false, "not_owned" end
	local count = 0
	for _, delivery in ipairs(data.deliveries) do
		if delivery.skuId == skuId then count += 1 end
	end
	if count == 0 then return false, "nothing_on_the_way" end
	local cost = count * (Constants.INSTANT_DELIVERY_CREDITS[data.facilityTier] or Constants.INSTANT_DELIVERY_CREDITS[1])
	if not spend(data, cost) then return false, "not_enough_credits" end
	for i = #data.deliveries, 1, -1 do
		local delivery = data.deliveries[i]
		if delivery.skuId == skuId then
			table.remove(data.deliveries, i)
			inv.stock += delivery.units
			inv.incoming = math.max(0, inv.incoming - delivery.units)
		end
	end
	DataService.Sync(player)
	return true
end

-- Unlocks one premium decor item for good
function CreditService.UnlockDecor(player, itemId)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local def = DecorCatalog[itemId]
	if not def or not def.premium or not def.credits then return false, "invalid_item" end
	if data.unlockedDecor[itemId] or data.gamepasses.PremiumDecor then return false, "already_owned" end
	if not spend(data, def.credits) then return false, "not_enough_credits" end
	data.unlockedDecor[itemId] = true
	DataService.Sync(player)
	return true
end

-- Buys (if needed) and uses a brand sign style
function CreditService.SetSignStyle(player, index)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local style = type(index) == "number" and Constants.SIGN_STYLES[index]
	if not style then return false, "invalid_style" end
	local key = tostring(index)
	if index ~= 1 and not data.unlockedSignStyles[key] then
		if not spend(data, style.credits) then return false, "not_enough_credits" end
		data.unlockedSignStyles[key] = true
	end
	data.signStyle = index
	FacilityService.ApplyCustomization(player)
	DataService.Sync(player)
	return true
end

return CreditService
