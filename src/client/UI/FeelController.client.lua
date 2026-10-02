-- Game events → sounds and effects (Phase 7). HUD number pops live in DashboardController;
-- the phone buzz sound in PhoneUI.
--   * Cash landing: cha-ching sized by how the payout compares to your recent van payouts
--     (small / normal / big + coins); a van payout over 10× that average (after 8+ payouts and
--     at least $500) shakes the camera with a "Huge payout" pop, unless Settings turns shake off
--   * Order accepted: ding · creator result: good / bad sting
--   * Tier move: fanfare + confetti + banner · Sell the Brand: bigger fanfare + confetti + banner
--   * Purchases, build place / sell, and any failed action (error buzz)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Constants = require(ReplicatedStorage.Shared.Constants)
local ClientState = require(script.Parent.ClientState)
local ShippingSignals = require(script.Parent.ShippingSignals)
local Audio = require(script.Parent.Audio)
local Feel = require(script.Parent.Feel)
local Toast = require(script.Parent.Toast)

local SHAKE_RATIO = 10 -- payout ÷ average payout that shakes the camera
local AVERAGE_WEIGHT = 0.2 -- running average: new payouts count this much
local MIN_SAMPLES = 3 -- need a few payouts before anything counts as "big"
local SHAKE_MIN_SAMPLES = 8 -- the average needs some history before a shake means something
local SHAKE_MIN_AMOUNT = 500

-- Cash --------------------------------------------------------------------------------
local average, samples = 0, 0
local nextSource = nil -- source of the payout whose cash lands next

Remotes:WaitForChild("PayoutReceived").OnClientEvent:Connect(function(_amount, source)
	nextSource = source
end)

ShippingSignals.CashArrived.Event:Connect(function(amount)
	local isVan = nextSource == "payout" or nextSource == "shipNow"
	nextSource = nil
	local ratio = if samples >= MIN_SAMPLES and average > 0 then amount / average else 1
	if ratio >= 4 then
		Audio.Play("payoutBig", { volume = math.min(1.3, 0.9 + ratio / 40) })
	elseif ratio >= 1.5 or samples < MIN_SAMPLES then
		Audio.Play("payout")
	else
		Audio.Play("payoutSmall")
	end
	if isVan then
		local settings = ClientState.data and ClientState.data.settings
		local shakeOn = not settings or settings.shake ~= false
		if samples >= SHAKE_MIN_SAMPLES and ratio >= SHAKE_RATIO and amount >= SHAKE_MIN_AMOUNT then
			if shakeOn then Feel.Shake(math.min(3, 1 + ratio / 20), 0.7) end
			Toast.Show(("Huge payout! %dx your usual van"):format(math.floor(ratio)))
		end
		average = if samples == 0 then amount else average + (amount - average) * AVERAGE_WEIGHT
		samples += 1
	end
end)

-- Orders, creators ------------------------------------------------------------------------
Remotes:WaitForChild("OrderPlaced").OnClientEvent:Connect(function()
	Audio.Play("orderDing") -- Customer Service batches: throttled to once per 0.2s
end)

Remotes:WaitForChild("EventFired").OnClientEvent:Connect(function(eventId, payload)
	if eventId == "CreatorResult" then
		Audio.Play(if payload and payload.good then "creatorGood" else "creatorBad")
	end
end)

-- Tier moves and Sell the Brand ------------------------------------------------------------
local lastTier, lastRebirths = nil, nil
ClientState.Changed.Event:Connect(function(data)
	if lastRebirths and data.rebirths > lastRebirths then
		Audio.Play("brandSold")
		Feel.Celebrate("BRAND SOLD", ("All revenue now x%.1f  ·  spin the Founder Rolodex"):format(data.rebirthMultiplier))
	elseif lastTier and data.facilityTier > lastTier then
		Audio.Play("tierUp")
		Feel.Celebrate(("WELCOME TO THE %s"):format(string.upper(Constants.TIER_NAMES[data.facilityTier])), "Bigger floor, bigger brand")
	end
	lastTier, lastRebirths = data.facilityTier, data.rebirths
end)

-- Actions -----------------------------------------------------------------------------------
local PURCHASES = {
	BuyProduct = true, RelaunchProduct = true, RestockRequest = true, UpgradeShelf = true,
	HireCandidate = true, InstantDelivery = true, UnlockDecor = true, SetSignStyle = true,
	UnlockLoan = true, TakeLoan = true, RepayLoan = true, RebuildLayout = true,
}
local BUILD_PLACE = { PlaceItem = true, MoveItem = true, BuyTile = true, UpgradeTile = true }
local BUILD_SELL = { SellItem = true, SellTileUpgrade = true }

Remotes:WaitForChild("ActionResult").OnClientEvent:Connect(function(action, ok, err)
	if not ok then
		if err ~= "no_data" then Audio.Play("error") end
	elseif PURCHASES[action] then
		Audio.Play("purchase")
	elseif BUILD_PLACE[action] then
		Audio.Play("buildPlace")
	elseif BUILD_SELL[action] then
		Audio.Play("buildSell")
	end
end)
