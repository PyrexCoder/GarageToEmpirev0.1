-- Plot assignment + facility model swaps on tier-up.
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local DataService = require(script.Parent.DataService)

local FacilityService = {}
local plots = {}       -- [plotPart] = player or nil
local playerPlot = {}  -- [userId] = plotPart
local playerModel = {} -- [userId] = Model

local function initPlots()
	for _, plot in ipairs(workspace.Plots:GetChildren()) do
		plots[plot] = false
	end
end

function FacilityService.Assign(player)
	if next(plots) == nil then initPlots() end
	for plot, owner in pairs(plots) do
		if not owner then
			plots[plot] = player
			playerPlot[player.UserId] = plot
			plot:SetAttribute("OwnerUserId", player.UserId) -- lets the client find its own facility
			return plot
		end
	end
	warn("[FacilityService] No free plot for", player.Name)
	return nil
end

function FacilityService.Release(player)
	local plot = playerPlot[player.UserId]
	if plot then
		plots[plot] = false
		plot:SetAttribute("OwnerUserId", nil)
	end
	playerPlot[player.UserId] = nil
	if playerModel[player.UserId] then
		playerModel[player.UserId]:Destroy()
		playerModel[player.UserId] = nil
	end
end

function FacilityService.SetTier(player, tier)
	local plot = playerPlot[player.UserId]
	if not plot then return end
	local template = ServerStorage.PlayerFacilityModels:FindFirstChild(Constants.TIER_NAMES[tier])
	if not template then
		warn("[FacilityService] Missing model for tier", tier)
		return
	end
	if playerModel[player.UserId] then playerModel[player.UserId]:Destroy() end
	local model = template:Clone()
	model:PivotTo(plot.CFrame)
	model.Parent = plot
	playerModel[player.UserId] = model
end

-- Called each tick: auto tier-up on lifetime revenue
function FacilityService.CheckTierUp(player)
	local data = DataService.Get(player)
	if not data then return end
	local nextTier = data.facilityTier + 1
	local threshold = Constants.TIER_THRESHOLDS[nextTier]
	if threshold and data.stats.totalRevenue >= threshold then
		data.facilityTier = nextTier
		FacilityService.SetTier(player, nextTier)
		DataService.Sync(player)
	end
end

return FacilityService
