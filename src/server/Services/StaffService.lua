-- Hiring and firing staff. Effects live in shared/Economy (sell rate, revenue,
-- payout cycle, supply delay) and InventoryService (Buyer auto-restock); wages
-- are charged in AdSpendService.Tick.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StaffCatalog = require(ReplicatedStorage.Shared.StaffCatalog)
local Economy = require(ReplicatedStorage.Shared.Economy)
local DataService = require(script.Parent.DataService)

local StaffService = {}

function StaffService.Hire(player, role)
	local def = StaffCatalog[role]
	if not def then return false, "invalid_role" end
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	if data.facilityTier < def.unlockTier then return false, "tier_locked" end
	if (data.staff[role] or 0) >= def.max then return false, "max_owned" end
	if Economy.StaffCount(data) >= Economy.Layout(data).staffSeats then return false, "no_seats" end
	local canPay, payErr = Economy.CanInvest(data, def.hireCost)
	if not canPay then return false, payErr end

	data.cash -= def.hireCost
	data.staff[role] = (data.staff[role] or 0) + 1
	DataService.Sync(player)
	return true
end

-- Removes one; no refund. Wages stop from the next tick.
function StaffService.Fire(player, role)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	if not StaffCatalog[role] then return false, "invalid_role" end
	if (data.staff[role] or 0) <= 0 then return false, "no_staff" end
	data.staff[role] -= 1
	DataService.Sync(player)
	return true
end

return StaffService
