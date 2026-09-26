-- Desk screen, from a Desk's ProximityPrompt on your plot:
--   * Empty Desk ("Post Job"): pick a role → 3 candidates (name, speed, wage) from the
--     server → hire one, or reroll for a small fee
--   * Occupied Desk ("Manage <name>"): who works here, their speed and wage, Fire
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Constants = require(ReplicatedStorage.Shared.Constants)
local Economy = require(ReplicatedStorage.Shared.Economy)
local StaffCatalog = require(ReplicatedStorage.Shared.StaffCatalog)
local ClientState = require(script.Parent.ClientState)
local Format = require(script.Parent.Format)
local Toast = require(script.Parent.Toast)
local Modal = require(script.Parent.Modal)
local Prompts = require(script.Parent.Prompts)

local ROLES = {}
for role in pairs(StaffCatalog) do table.insert(ROLES, role) end
table.sort(ROLES, function(a, b) return StaffCatalog[a].order < StaffCatalog[b].order end)

local m = Modal.new("HiringUI", { width = 620, height = 560 })
local deskUid = nil
local offer = nil -- { role, list, rerollCost } from the server
local render -- forward

local function perSecond(wagePerTick)
	return Format.Rate(wagePerTick / Constants.SELL_TICK_SECONDS)
end

local function hireAt(data)
	for _, hire in ipairs(data.hires or {}) do
		if hire.deskUid == deskUid then return hire end
	end
	return nil
end

local function renderHired(data, hire)
	local def = StaffCatalog[hire.role]
	m.setTitle(("%s · %s"):format(hire.name, def.name))
	m.actionRow(1, ("%s  ·  %d%% speed"):format(def.name, math.floor(hire.speed * 100 + 0.5)),
		("%s  ·  wage %s"):format(def.description, perSecond(hire.wage)), nil, nil, nil, 56)
	local card = m.actionRow(2, "Let them go", "No refund; wages stop right away")
	local b = m.confirm(card, "Fire " .. hire.name, "Confirm?", "Secondary", UDim2.new(0, 190, 0, 32), function()
		Remotes.FireStaff:FireServer(deskUid)
	end)
	b.AnchorPoint = Vector2.new(1, 0.5)
	b.Position = UDim2.new(1, 0, 0.5, 0)
	b.TextSize = 13
	local _ = data
end

local function renderRoles(data)
	m.setTitle("Post Job")
	m.section(1, ("PICK A ROLE  ·  WAGES %s TOTAL"):format(string.upper(perSecond(Economy.WagesPerTick(data)))))
	for i, role in ipairs(ROLES) do
		local def = StaffCatalog[role]
		local have = Economy.RoleCount(data, role)
		local reason = if data.facilityTier < def.unlockTier then "Needs " .. Constants.TIER_NAMES[def.unlockTier]
			elseif have >= def.max then "Max hired"
			else nil
		m.actionRow(i + 1, ("%s  ·  %d/%d"):format(def.name, have, def.max),
			("%s  ·  hire %s  ·  about %s wage"):format(def.description, Format.Money(def.hireCost), perSecond(def.wagePerTick)),
			reason or "See candidates", if reason then "Disabled" else "Primary", function()
				if reason then return end
				Remotes.RequestCandidates:FireServer(deskUid, role, false)
			end, 56)
	end
end

local function renderCandidates(data)
	local def = StaffCatalog[offer.role]
	m.setTitle(("Candidates · %s"):format(def.name))
	m.section(1, ("HIRE COSTS %s  ·  SPEED SCALES THEIR EFFECT AND WAGE"):format(Format.Money(def.hireCost)))
	for i, c in ipairs(offer.list) do
		local canPay = Economy.CanInvest(data, def.hireCost)
		m.actionRow(i + 1, c.name, ("%d%% speed  ·  wage %s"):format(math.floor(c.speed * 100 + 0.5), perSecond(c.wage)),
			("Hire · %s"):format(Format.Money(def.hireCost)), if canPay then "Success" else "Disabled", function()
				Remotes.HireCandidate:FireServer(deskUid, i)
			end)
	end
	local canReroll = Economy.CanInvest(data, offer.rerollCost)
	m.actionRow(#offer.list + 2, "Not happy?", "See 3 new candidates",
		("Reroll · %s"):format(Format.Money(offer.rerollCost)), if canReroll then "Primary" else "Disabled", function()
			Remotes.RequestCandidates:FireServer(deskUid, offer.role, true)
		end)
	m.actionRow(#offer.list + 3, "Other roles", nil, "Back", "Secondary", function()
		offer = nil
		render()
	end)
end

function render()
	local data = ClientState.data
	if not m.isOpen() or not data or m.armed() then return end
	m.clear()
	local hire = hireAt(data)
	if hire then
		renderHired(data, hire)
	elseif offer then
		renderCandidates(data)
	else
		renderRoles(data)
	end
end

Prompts.On("DeskAction", function(prompt)
	deskUid = prompt:GetAttribute("ItemUid")
	offer = nil
	m.setOpen(true)
	render()
end)

Remotes:WaitForChild("StaffCandidates").OnClientEvent:Connect(function(desk, role, list, rerollCost)
	if desk ~= deskUid then return end
	offer = { role = role, list = list, rerollCost = rerollCost }
	render()
end)

ClientState.Changed.Event:Connect(render)

Remotes.ActionResult.OnClientEvent:Connect(function(action, ok, value)
	if not ok then return end
	if action == "HireCandidate" then
		Toast.Show(("Hired %s!"):format(tostring(value)))
		offer = nil
		m.setOpen(false)
	elseif action == "FireStaff" then
		Toast.Show(("%s was let go"):format(tostring(value)))
		m.setOpen(false)
	end
end)
