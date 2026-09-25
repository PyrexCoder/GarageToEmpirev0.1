-- Plot assignment, facility model swaps on tier-up, and spawning players at their plot.
-- If Workspace/Plots is empty, placeholder plots are generated; if a tier's model is
-- missing from ServerStorage/PlayerFacilityModels, a placeholder building is used.
-- Real facility models should have their pivot at the centre of their base.
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local DataService = require(script.Parent.DataService)

local PLACEHOLDER_PLOT_COUNT = 6
local PLACEHOLDER_PLOT_SIZE = Vector3.new(80, 1, 80)
-- Placeholder building footprint and colour per tier
local PLACEHOLDER_BUILDINGS = {
	{ size = Vector3.new(20, 12, 20), color = Color3.fromRGB(148, 163, 184) },
	{ size = Vector3.new(30, 16, 28), color = Color3.fromRGB(96, 165, 250) },
	{ size = Vector3.new(44, 22, 40), color = Color3.fromRGB(52, 211, 153) },
	{ size = Vector3.new(60, 40, 56), color = Color3.fromRGB(251, 191, 36) },
}

local FacilityService = {}
local plots = {}       -- [plotPart] = player or false
local playerPlot = {}  -- [userId] = plotPart
local playerModel = {} -- [userId] = Model

local function plotsFolder()
	local folder = workspace:FindFirstChild("Plots")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Plots"
		folder.Parent = workspace
	end
	return folder
end

-- Two rows of plots either side of the world origin (where the default spawn is)
local function createPlaceholderPlots(folder)
	warn("[FacilityService] Workspace/Plots is empty, creating placeholder plots")
	for i = 1, PLACEHOLDER_PLOT_COUNT do
		local column = (i - 1) % 3 - 1 -- -1, 0, 1
		local side = if i <= 3 then -1 else 1
		local plot = Instance.new("Part")
		plot.Name = "Plot" .. i
		plot.Anchored = true
		plot.Size = PLACEHOLDER_PLOT_SIZE
		plot.Position = Vector3.new(column * 100, 0.5, side * 70)
		-- Face the building towards the road between the rows
		plot.CFrame = CFrame.lookAt(plot.Position, Vector3.new(plot.Position.X, 0.5, 0))
		plot.Color = Color3.fromRGB(226, 232, 240)
		plot.Material = Enum.Material.SmoothPlastic
		plot.TopSurface = Enum.SurfaceType.Smooth
		plot.Parent = folder
	end
end

local function initPlots()
	local folder = plotsFolder()
	if #folder:GetChildren() == 0 then
		createPlaceholderPlots(folder)
	end
	for _, plot in ipairs(folder:GetChildren()) do
		if plot:IsA("BasePart") and plots[plot] == nil then
			plots[plot] = false
		end
	end
end

-- Top surface of the plot, facing the plot's front
local function plotTop(plot)
	return plot.CFrame * CFrame.new(0, plot.Size.Y / 2, 0)
end

local function part(parent, name, size, cframe, color)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Simple building: floor, three walls, roof, a sign, and the attachments other
-- systems look for (VanSpawn/VanDock for the delivery van, EntryPoint for customers).
-- Built at the origin with its pivot at the base centre, front facing -Z.
local function buildPlaceholder(tier)
	local spec = PLACEHOLDER_BUILDINGS[tier] or PLACEHOLDER_BUILDINGS[1]
	local size, color = spec.size, spec.color
	local wall = 1
	local model = Instance.new("Model")
	model.Name = Constants.TIER_NAMES[tier] .. " (placeholder)"

	local floor = part(model, "Floor", Vector3.new(size.X, 1, size.Z), CFrame.new(0, 0.5, 0), Color3.fromRGB(71, 85, 105))
	part(model, "BackWall", Vector3.new(size.X, size.Y, wall), CFrame.new(0, size.Y / 2 + 1, size.Z / 2 - wall / 2), color)
	part(model, "LeftWall", Vector3.new(wall, size.Y, size.Z), CFrame.new(-size.X / 2 + wall / 2, size.Y / 2 + 1, 0), color)
	part(model, "RightWall", Vector3.new(wall, size.Y, size.Z), CFrame.new(size.X / 2 - wall / 2, size.Y / 2 + 1, 0), color)
	local roof = part(model, "Roof", Vector3.new(size.X, 1, size.Z), CFrame.new(0, size.Y + 1.5, 0), color:Lerp(Color3.new(1, 1, 1), 0.3))

	local sign = Instance.new("BillboardGui")
	sign.Size = UDim2.new(0, 220, 0, 50)
	sign.StudsOffset = Vector3.new(0, 4, 0)
	sign.AlwaysOnTop = false
	sign.Parent = roof
	local text = Instance.new("TextLabel")
	text.Size = UDim2.new(1, 0, 1, 0)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBold
	text.TextScaled = true
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextStrokeTransparency = 0.4
	text.Text = Constants.TIER_NAMES[tier]
	text.Parent = sign

	-- Attachments on the floor, relative to the building's open front (-Z)
	local front = -size.Z / 2
	local function attach(name, position)
		local a = Instance.new("Attachment")
		a.Name = name
		a.CFrame = CFrame.lookAt(position, position + Vector3.new(0, 0, 1))
		a.Parent = floor
	end
	attach("EntryPoint", Vector3.new(0, 0.5, front + 2))
	attach("VanDock", Vector3.new(size.X / 2 - 6, 0.5, front - 8))
	attach("VanSpawn", Vector3.new(size.X / 2 - 6, 0.5, front - 60))

	model.PrimaryPart = floor
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

-- Puts the character on the plot, in front of the building
local function spawnAtPlot(player, character)
	local plot = playerPlot[player.UserId]
	if not plot then return end
	local root = character:WaitForChild("HumanoidRootPart", 5)
	if not root or playerPlot[player.UserId] ~= plot then return end
	local spot = plotTop(plot) * CFrame.new(0, 4, -plot.Size.Z / 2 + 8)
	character:PivotTo(CFrame.lookAt(spot.Position, plotTop(plot).Position * Vector3.new(1, 0, 1) + Vector3.new(0, spot.Y, 0)))
end

function FacilityService.Assign(player)
	initPlots()
	for plot, owner in pairs(plots) do
		if not owner and plot.Parent then
			plots[plot] = player
			playerPlot[player.UserId] = plot
			plot:SetAttribute("OwnerUserId", player.UserId) -- lets the client find its own facility

			player.CharacterAdded:Connect(function(character)
				spawnAtPlot(player, character)
			end)
			if player.Character then
				task.spawn(spawnAtPlot, player, player.Character)
			end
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

	local folder = ServerStorage:FindFirstChild("PlayerFacilityModels")
	local template = folder and folder:FindFirstChild(Constants.TIER_NAMES[tier])
	local model = if template then template:Clone() else buildPlaceholder(tier)

	if playerModel[player.UserId] then playerModel[player.UserId]:Destroy() end
	model:PivotTo(plotTop(plot))
	model.Parent = plot
	playerModel[player.UserId] = model
end

-- Called each tick: auto tier-up on this run's revenue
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
