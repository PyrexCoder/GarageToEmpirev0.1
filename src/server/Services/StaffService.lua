-- Hiring at Desks. An empty Desk's "Post Job" prompt: pick a role, see CANDIDATE_COUNT
-- candidates (name, speed 0.8–1.2 = effect multiplier, wage scaled to speed), hire one.
-- Rerolling costs CANDIDATE_REROLL_SHARE of the role's hire cost (the first list is free).
-- One hire per Desk (data.hires = { { deskUid, role, name, speed, wage } }); they sit at
-- it. The same prompt on an occupied Desk fires them (no refund).
-- Effects live in shared/Economy (StaffPower); wages are charged in AdSpendService.Tick.
-- Candidates are generated and kept on the server, so the client can't invent them.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local StaffCatalog = require(ReplicatedStorage.Shared.StaffCatalog)
local Economy = require(ReplicatedStorage.Shared.Economy)
local DataService = require(script.Parent.DataService)
local FacilityService = require(script.Parent.FacilityService)

local StaffService = {}
local rng = Random.new()
local offers = {} -- [player] = { deskUid, role, list }

local function findDesk(data, uid)
	for _, entry in ipairs(data.placed) do
		if entry.uid == uid and entry.itemId == "Desk" then return entry end
	end
	return nil
end

local function hireAt(data, deskUid)
	for i, hire in ipairs(data.hires) do
		if hire.deskUid == deskUid then return hire, i end
	end
	return nil
end

local function candidate(role)
	local names = Constants.STAFF_NAMES
	local low, high = Constants.CANDIDATE_SPEED[1], Constants.CANDIDATE_SPEED[2]
	local speed = math.floor(rng:NextNumber(low, high) * 100 + 0.5) / 100
	return { name = names[rng:NextInteger(1, #names)], role = role, speed = speed, wage = Economy.WageFor(role, speed) }
end

function StaffService.RerollCost(role)
	local def = StaffCatalog[role]
	return if def then math.ceil(def.hireCost * Constants.CANDIDATE_REROLL_SHARE) else 0
end

-- Shows candidates for `role` at an empty desk. reroll = true pays for a new list.
function StaffService.Candidates(player, deskUid, role, reroll)
	local def = StaffCatalog[role]
	if not def then return false, "invalid_role" end
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	if not findDesk(data, deskUid) then return false, "invalid_item" end
	if hireAt(data, deskUid) then return false, "desk_occupied" end
	if data.facilityTier < def.unlockTier then return false, "tier_locked" end
	if Economy.RoleCount(data, role) >= def.max then return false, "max_owned" end

	local current = offers[player]
	local same = current and current.deskUid == deskUid and current.role == role
	if same and reroll then
		local cost = StaffService.RerollCost(role)
		local canPay, payErr = Economy.CanInvest(data, cost)
		if not canPay then return false, payErr end
		data.cash -= cost
		same = false
	end
	if not same then
		local list = {}
		for i = 1, Constants.CANDIDATE_COUNT do
			list[i] = candidate(role)
		end
		current = { deskUid = deskUid, role = role, list = list }
		offers[player] = current
	end
	ReplicatedStorage.Remotes.StaffCandidates:FireClient(player, deskUid, role, current.list, StaffService.RerollCost(role))
	DataService.Sync(player)
	return true
end

function StaffService.Hire(player, deskUid, index)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local current = offers[player]
	local pick = current and current.deskUid == deskUid and current.list[index]
	if not pick then return false, "offer_gone" end
	local def = StaffCatalog[pick.role]
	if not findDesk(data, deskUid) then return false, "invalid_item" end
	if hireAt(data, deskUid) then return false, "desk_occupied" end
	if Economy.RoleCount(data, pick.role) >= def.max then return false, "max_owned" end
	local canPay, payErr = Economy.CanInvest(data, def.hireCost)
	if not canPay then return false, payErr end

	data.cash -= def.hireCost
	table.insert(data.hires, { deskUid = deskUid, role = pick.role, name = pick.name, speed = pick.speed, wage = pick.wage })
	offers[player] = nil
	FacilityService.RenderLayout(player) -- they sit at the desk
	DataService.Sync(player)
	return true, pick.name
end

-- Fires whoever works at the desk; no refund. Wages stop from the next tick.
function StaffService.Fire(player, deskUid)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local hire, index = hireAt(data, deskUid)
	if not hire then return false, "no_staff" end
	table.remove(data.hires, index)
	FacilityService.RenderLayout(player)
	DataService.Sync(player)
	return true, hire.name
end

-- After load: old saves counted staff per role (data.staff); give each a Desk (speed 1)
function StaffService.OnLoaded(player)
	local data = DataService.Get(player)
	if not data then return end
	local legacy = data.staff or {}
	local free = {}
	for _, entry in ipairs(data.placed) do
		if entry.itemId == "Desk" and not hireAt(data, entry.uid) then table.insert(free, entry.uid) end
	end
	for role, count in pairs(legacy) do
		if StaffCatalog[role] then
			for _ = 1, count do
				local c = candidate(role)
				c.speed, c.wage = 1, Economy.WageFor(role, 1)
				table.insert(data.hires, { deskUid = table.remove(free, 1) or 0, role = role, name = c.name, speed = 1, wage = c.wage })
			end
		end
	end
	data.staff = {}
end

Players.PlayerRemoving:Connect(function(player)
	offers[player] = nil
end)

return StaffService
